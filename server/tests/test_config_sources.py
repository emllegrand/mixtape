import pytest

from app.config import load_settings
from app.sources import parse_url


def test_token_is_required():
    with pytest.raises(RuntimeError):
        load_settings({})
    with pytest.raises(RuntimeError):
        load_settings({"MIXTAPE_TOKEN": "short"})


def test_defaults():
    s = load_settings({"MIXTAPE_TOKEN": "x" * 16})
    assert str(s.data_dir).replace("\\", "/") == "/data"
    assert s.format_sort == "res:720"
    assert s.download_pause_s == 5
    assert s.trash_days == 30
    assert s.db_path.name == "mixtape.db"


@pytest.mark.parametrize(
    "text",
    [
        "https://www.instagram.com/reel/DeMht9wtI1-/?cnvx=aDhhYWFsZGVuN3Q4",
        "https://www.instagram.com/reels/DeMht9wtI1-/",
        "https://instagram.com/p/DeMht9wtI1-",
        "https://www.instagram.com/stanceelements/reel/DeMht9wtI1-/?igsh=abc",
        "Look at this https://www.instagram.com/reel/DeMht9wtI1-/?igsh=abc. Great!",
        "http://instagr.am/tv/DeMht9wtI1-/",
    ],
)
def test_instagram_links_give_the_same_reel(text):
    ref = parse_url(text)
    assert (ref.source, ref.source_id) == ("instagram", "DeMht9wtI1-")
    assert ref.url.startswith("http")
    assert " " not in ref.url


def test_share_link_has_no_id_yet():
    ref = parse_url("https://www.instagram.com/share/reel/BAbcDEF123")
    assert ref.source == "instagram"
    assert ref.source_id is None


@pytest.mark.parametrize(
    "text",
    [
        "",
        "no link here",
        "https://www.instagram.com/stanceelements/",
        "https://www.instagram.com/",
        "http://localhost:8000/video",
        "http://192.168.1.10/video.mp4",
        "http://server.local/video.mp4",
        "ftp://example.com/video.mp4",
        "https://www.instagram.com/reel/",
    ],
)
def test_unsupported_links(text):
    assert parse_url(text) is None


@pytest.mark.parametrize(
    "text, source",
    [
        ("https://www.tiktok.com/@account/video/7300000000000000000", "tiktok"),
        ("https://vm.tiktok.com/ZMabcdef/", "tiktok"),
        ("https://youtu.be/dQw4w9WgXcQ", "youtube"),
        ("https://www.youtube.com/watch?v=dQw4w9WgXcQ", "youtube"),
        ("https://www.bbc.co.uk/programmes/x", "bbc"),
        ("https://evil.example/www.instagram.com/reel/DeMht9wtI1-/", "evil"),
    ],
)
def test_other_sites_are_accepted_without_id(text, source):
    ref = parse_url(text)
    assert (ref.source, ref.source_id) == (source, None)
