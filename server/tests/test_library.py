import pytest

from app.library import Conflict, NotFound, Unsupported, default_title
from app.storage import Storage, slugify

from .conftest import REEL

OTHER = "https://www.instagram.com/reel/Cabcdefghij/"


def test_slugify():
    assert slugify("Été 🌞 !") == "ete"
    assert slugify("🎵") == "collection"
    assert slugify("  Soft / Music  ") == "soft-music"


def test_put_collection_is_replayable_and_renames_folder(lib, settings):
    first = lib.put_collection("c1", "Music")
    again = lib.put_collection("c1", "Music")
    assert first == again
    assert (settings.collections_dir / "music").is_dir()

    lib.put_collection("c1", "Calm")
    assert (settings.collections_dir / "calm").is_dir()
    assert not (settings.collections_dir / "music").exists()
    assert [c["name"] for c in lib.snapshot()["collections"]] == ["Calm"]


def test_same_slug_does_not_overwrite(lib, settings):
    lib.put_collection("c1", "Été")
    lib.put_collection("c2", "ete")
    assert (settings.collections_dir / "ete").is_dir()
    assert (settings.collections_dir / "ete-2").is_dir()


def test_empty_collection_name_is_refused(lib):
    with pytest.raises(ValueError):
        lib.put_collection("c1", "   ")


def test_put_item_is_replayable(lib):
    lib.put_collection("c1", "Music")
    item, created = lib.put_item("i1", REEL, "c1")
    assert created and item["status"] == "queued" and item["source_id"] == "DeMht9wtI1-"
    again, created_again = lib.put_item("i1", REEL, "c1")
    assert not created_again and again["id"] == "i1"


def test_same_reel_with_another_uuid_returns_existing(lib):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    twin, created = lib.put_item("i2", "https://www.instagram.com/reels/DeMht9wtI1-/?igsh=zz", "c1")
    assert not created and twin["id"] == "i1"
    assert len(lib.snapshot()["items"]) == 1


def test_same_reel_in_two_collections_is_allowed(lib):
    lib.put_collection("c1", "Music")
    lib.put_collection("c2", "Calm")
    lib.put_item("i1", REEL, "c1")
    _, created = lib.put_item("i2", REEL, "c2")
    assert created


def test_put_item_errors(lib):
    lib.put_collection("c1", "Music")
    with pytest.raises(Unsupported):
        lib.put_item("i1", "not a link", "c1")
    with pytest.raises(NotFound):
        lib.put_item("i1", REEL, "nope")


def _make_ready(lib, settings, item_id, slug, base):
    folder = Storage(settings).collection_dir(slug)
    (folder / f"{base}.mp4").write_bytes(b"video")
    (folder / f"{base}.jpg").write_bytes(b"thumb")
    lib.conn.execute(
        "UPDATE items SET status='ready', video_file=?, thumb_file=?, uploader='account',"
        " caption='caption' WHERE id=?",
        (f"{base}.mp4", f"{base}.jpg", item_id),
    )


def test_move_item_moves_files_and_detects_conflict(lib, settings):
    lib.put_collection("c1", "Music")
    lib.put_collection("c2", "Calm")
    lib.put_item("i1", REEL, "c1")
    _make_ready(lib, settings, "i1", "music", "instagram-DeMht9wtI1-")

    moved = lib.patch_item("i1", collection_id="c2")
    assert moved["collection_id"] == "c2"
    assert (settings.collections_dir / "calm" / "instagram-DeMht9wtI1-.mp4").exists()
    assert not (settings.collections_dir / "music" / "instagram-DeMht9wtI1-.mp4").exists()

    lib.put_item("i2", REEL, "c1")
    with pytest.raises(Conflict):
        lib.patch_item("i2", collection_id="c2")


def test_rename_item_and_reset(lib, settings):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    _make_ready(lib, settings, "i1", "music", "instagram-DeMht9wtI1-")
    renamed = lib.patch_item("i1", title="  My title ")
    assert renamed["title"] == "My title" and renamed["title_is_custom"] is True
    reset = lib.patch_item("i1", title="")
    assert reset["title"] == "account — caption" and reset["title_is_custom"] is False


def test_delete_item_goes_to_trash_and_is_replayable(lib, settings):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    _make_ready(lib, settings, "i1", "music", "instagram-DeMht9wtI1-")
    lib.delete_item("i1")
    lib.delete_item("i1")
    assert lib.snapshot()["items"] == []
    trashed = list(settings.trash_dir.glob("*-music/instagram-DeMht9wtI1-.mp4"))
    assert len(trashed) == 1


def test_delete_collection_with_move_to(lib, settings):
    lib.put_collection("c1", "Music")
    lib.put_collection("c2", "Calm")
    lib.put_item("i1", REEL, "c1")
    _make_ready(lib, settings, "i1", "music", "instagram-DeMht9wtI1-")
    lib.put_item("i2", OTHER, "c1")

    lib.delete_collection("c1", move_to="c2")
    snap = lib.snapshot()
    assert [c["id"] for c in snap["collections"]] == ["c2"]
    assert {i["id"] for i in snap["items"]} == {"i1", "i2"}
    assert all(i["collection_id"] == "c2" for i in snap["items"])
    assert (settings.collections_dir / "calm" / "instagram-DeMht9wtI1-.mp4").exists()
    assert not (settings.collections_dir / "music").exists()


def test_delete_collection_without_move_trashes_everything(lib, settings):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    _make_ready(lib, settings, "i1", "music", "instagram-DeMht9wtI1-")
    lib.delete_collection("c1")
    lib.delete_collection("c1")
    assert lib.snapshot() == {"collections": [], "items": []}
    assert len(list(settings.trash_dir.glob("*-music/instagram-DeMht9wtI1-.mp4"))) == 1


def test_delete_collection_move_to_unknown(lib):
    lib.put_collection("c1", "Music")
    with pytest.raises(NotFound):
        lib.delete_collection("c1", move_to="nope")
    assert len(lib.snapshot()["collections"]) == 1


def test_retry_only_from_failed(lib):
    lib.put_collection("c1", "Music")
    lib.put_item("i1", REEL, "c1")
    lib.conn.execute(
        "UPDATE items SET status='failed', attempts=4, error_code='blocked' WHERE id='i1'"
    )
    retried = lib.retry_item("i1")
    assert retried["status"] == "queued" and retried["error_code"] is None


def test_default_title():
    assert default_title("account", "a" * 80, "X") == "account — " + "a" * 60 + "…"
    assert default_title("account", "line 1\n\nline 2", "X") == "account — line 1 line 2"
    assert default_title(None, None, "X") == "X"
    assert default_title("account", "", "X") == "account"


def test_purge_trash_only_removes_old_folders(settings, clock):
    storage = Storage(settings)
    folder = storage.collection_dir("music")
    (folder / "a.mp4").write_bytes(b"x")
    storage.trash_files(["a.mp4"], "music", clock())
    clock.advance(29 * 86400)
    (folder / "b.mp4").write_bytes(b"x")
    storage.trash_files(["b.mp4"], "music", clock())
    clock.advance(2 * 86400)
    assert storage.purge_trash(clock()) == 1
    remaining = [p.name for p in settings.trash_dir.rglob("*.mp4")]
    assert remaining == ["b.mp4"]
