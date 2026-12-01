import pytest

from app.library import Library
from app.storage import Storage
from app.worker import Worker
from app.ytdlp import DownloadError

from .conftest import REEL

SHARE = "https://www.instagram.com/share/reel/BAbcDEF123"


@pytest.fixture
def worker(settings, conn_factory, fake, clock):
    return Worker(settings, conn_factory, fake, clock)


def item(lib, item_id="i1"):
    return lib.conn.execute("SELECT * FROM items WHERE id = ?", (item_id,)).fetchone()


def test_nothing_to_do(worker):
    assert worker.process_next() is False


def test_success(worker, lib, settings):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    assert worker.process_next() is True

    row = item(lib)
    assert row["status"] == "ready"
    assert row["title"] == (
        "stanceelements — Let's crowd react to Miyu's Michael Jackson - Beat It round…"
    )
    assert row["duration_s"] == 109.776
    assert row["video_file"] == "instagram-DeMht9wtI1-.mp4"
    assert (settings.collections_dir / "music" / "instagram-DeMht9wtI1-.mp4").exists()
    assert (settings.collections_dir / "music" / "instagram-DeMht9wtI1-.jpg").exists()
    assert not (settings.work_dir / "i1").exists()
    assert worker.process_next() is False


def test_custom_title_is_kept(worker, lib):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    lib.patch_item("i1", title="My title")
    worker.process_next()
    assert item(lib)["title"] == "My title"


def test_no_thumbnail(worker, lib, fake):
    fake.with_thumb = False
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    worker.process_next()
    assert item(lib)["status"] == "ready" and item(lib)["thumb_file"] is None


def test_blocked_is_retried_three_times_then_fails(worker, lib, fake, clock):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    fake.errors = [DownloadError("blocked", "login required")] * 4

    for delay in (60, 600, 3600):
        assert worker.process_next() is True
        row = item(lib)
        assert row["status"] == "queued"
        assert row["next_attempt_at"] == clock() + delay * 1000
        assert worker.process_next() is False  # not time yet
        clock.advance(delay)

    assert worker.process_next() is True
    row = item(lib)
    assert (row["status"], row["error_code"], row["error_message"]) == (
        "failed", "blocked", "login required",
    )
    assert fake.updates == 0


def test_retry_then_success(worker, lib, fake, clock):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    fake.errors = [DownloadError("network", "timed out")]
    worker.process_next()
    clock.advance(60)
    worker.process_next()
    row = item(lib)
    assert row["status"] == "ready" and row["error_code"] is None


def test_unknown_updates_ytdlp_then_retries_once(worker, lib, fake):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    fake.errors = [DownloadError("unknown", "broken extraction")] * 2

    worker.process_next()
    assert item(lib)["status"] == "queued" and fake.updates == 1
    worker.process_next()
    assert item(lib)["status"] == "failed" and fake.updates == 1


@pytest.mark.parametrize("code", ["unavailable", "unsupported"])
def test_definitive_errors_fail_at_once(worker, lib, fake, code):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    fake.errors = [DownloadError(code, "no")]
    worker.process_next()
    assert item(lib)["status"] == "failed" and item(lib)["error_code"] == code


def test_unexpected_exception_does_not_leave_item_stuck(worker, lib, fake):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")

    def boom(*args):
        raise OSError("disk full")

    fake.fetch = boom
    worker.process_next()
    assert item(lib)["status"] in ("queued", "failed")


def test_duplicate_discovered_after_download(worker, lib, fake, settings):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    worker.process_next()

    fake.source_id = "DeMht9wtI1-"  # the share link leads to the same reel
    lib.put_item("i2", SHARE, "c1")
    worker.process_next()

    row = item(lib, "i2")
    assert row["status"] == "duplicate" and row["duplicate_of"] == "i1"
    assert row["video_file"] is None
    assert len(list((settings.collections_dir / "music").glob("*.mp4"))) == 1


def test_item_deleted_during_download(worker, lib, fake, settings):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    fake.before_return = lambda: lib.delete_item("i1")
    worker.process_next()
    assert lib.snapshot()["items"] == []
    assert list((settings.collections_dir / "music").glob("*")) == []
    assert not (settings.work_dir / "i1").exists()


def test_item_moved_during_download(worker, lib, fake, settings):
    lib.put_collection("c1", "Music")
    lib.put_collection("c2", "Calm")
    lib.put_item("i1", REEL, "c1")
    fake.before_return = lambda: lib.patch_item("i1", collection_id="c2")
    worker.process_next()
    assert item(lib)["status"] == "ready"
    assert (settings.collections_dir / "calm" / "instagram-DeMht9wtI1-.mp4").exists()
    assert list((settings.collections_dir / "music").glob("*")) == []


def test_collection_renamed_during_download(worker, lib, fake, settings):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    fake.before_return = lambda: lib.put_collection("c1", "Calm")
    worker.process_next()
    assert (settings.collections_dir / "calm" / "instagram-DeMht9wtI1-.mp4").exists()


def test_recover_requeues_interrupted_downloads(worker, lib, fake):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    lib.conn.execute("UPDATE items SET status='downloading', attempts=1 WHERE id='i1'")
    worker.recover()
    row = item(lib)
    assert row["status"] == "queued" and row["attempts"] == 0
    worker.process_next()
    assert item(lib)["status"] == "ready"


def test_one_download_at_a_time_in_order(worker, lib, fake, clock):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    clock.advance(1)
    lib.put_item("i2", "https://www.instagram.com/reel/Cabcdefghij/", "c1")
    worker.process_next()
    assert item(lib, "i1")["status"] == "ready" and item(lib, "i2")["status"] == "queued"


def test_daily_maintenance(worker, fake, clock):
    worker.maintenance()
    assert fake.updates == 0
    clock.advance(24 * 3600 + 1)
    worker.maintenance()
    worker.maintenance()
    assert fake.updates == 1


def test_other_site_takes_its_name_and_title_from_ytdlp(worker, lib, fake, settings):
    import dataclasses

    original = fake.fetch

    def fetch(url, workdir, basename):
        result = original(url, workdir, basename)
        return dataclasses.replace(result, source="tiktok", source_id="7300", title="A real title")

    fake.fetch = fetch
    lib.put_collection("c1", "Music")
    lib.put_item("i1", "https://vm.tiktok.com/ZMabcdef/", "c1")
    worker.process_next()

    row = item(lib, "i1")
    assert (row["status"], row["source"], row["source_id"]) == ("ready", "tiktok", "7300")
    assert row["title"] == "stanceelements — A real title"
    assert (settings.collections_dir / "music" / "tiktok-7300.mp4").exists()

    # The same TikTok through its long link: recognized as a duplicate after download.
    lib.put_item("i2", "https://www.tiktok.com/@account/video/7300", "c1")
    worker.process_next()
    assert item(lib, "i2")["status"] == "duplicate"
