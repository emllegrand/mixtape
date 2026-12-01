import json
import subprocess
from pathlib import Path

import pytest

from app.ytdlp import DownloadError, YtDlp, classify


@pytest.mark.parametrize(
    "stderr, code",
    [
        ("ERROR: [Instagram] X: Requested content is not available, rate-limit reached or login required. Use --cookies", "blocked"),
        ("ERROR: This video is private. login required", "blocked"),
        ("ERROR: [Instagram] X: Instagram API is not granting access", "blocked"),
        ("ERROR: Unable to download webpage: HTTP Error 404: Not Found", "unavailable"),
        ("ERROR: [Instagram] X: There is no video in this post", "unsupported"),
        ("ERROR: The read operation timed out", "network"),
        ("ERROR: Unable to download webpage: <urlopen error [Errno -3] Temporary failure in name resolution>", "network"),
        ("ERROR: Unable to extract shared data; please report this issue", "unknown"),
        ("", "unknown"),
    ],
)
def test_classify(stderr, code):
    assert classify(stderr) == code


INFO = {
    "id": "DeMht9wtI1-",
    "uploader": "stanceelements",
    "description": "A caption",
    "formats": [{"format_id": "1"}],
    "title": "Video by stanceelements",
}


class FakeRun:
    """Mimics subprocess.run for yt-dlp, ffmpeg and ffprobe."""

    def __init__(self, info=INFO, write_thumb=True, extract_error=None):
        self.info = info
        self.write_thumb = write_thumb
        self.extract_error = extract_error
        self.commands: list[list[str]] = []

    def __call__(self, cmd, **kwargs):
        self.commands.append(cmd)
        ok = lambda out="": subprocess.CompletedProcess(cmd, 0, stdout=out, stderr="")
        if cmd[0] == "ffprobe":
            return ok("109.776443\n")
        if cmd[0] == "ffmpeg":
            Path(cmd[-1]).write_bytes(b"frame")
            return ok()
        if "-J" in cmd:
            if self.extract_error:
                return subprocess.CompletedProcess(cmd, 1, stdout="", stderr=self.extract_error)
            return ok(json.dumps(self.info))
        if "--load-info-json" in cmd:
            template = cmd[cmd.index("-o") + 1]
            Path(template.replace("%(ext)s", "mp4")).write_bytes(b"x" * 42)
            if self.write_thumb:
                Path(template.replace("%(ext)s", "jpg")).write_bytes(b"thumb")
            return ok()
        return ok("2026.11.23\n")


def test_fetch_success(settings, tmp_path):
    run = FakeRun()
    result = YtDlp(settings, run=run).fetch("https://x/reel/A", tmp_path / "w", "media")
    assert result.source_id == "DeMht9wtI1-"
    assert result.uploader == "stanceelements"
    assert result.caption == "A caption"
    assert result.duration_s == 109.776
    assert result.size_bytes == 42
    assert result.video_path.name == "media.mp4"
    assert result.thumb_path.read_bytes() == b"thumb"


def test_fetch_never_uses_cookies_or_credentials(settings, tmp_path):
    run = FakeRun()
    YtDlp(settings, run=run).fetch("https://x/reel/A", tmp_path / "w", "media")
    flat = " ".join(" ".join(cmd) for cmd in run.commands)
    for forbidden in ("--cookies", "--username", "--password", "--netrc"):
        assert forbidden not in flat
    download = next(cmd for cmd in run.commands if "--load-info-json" in cmd)
    assert download[download.index("-S") + 1] == "res:720"
    assert download[download.index("--merge-output-format") + 1] == "mp4"


def test_fetch_falls_back_to_extracted_frame(settings, tmp_path):
    run = FakeRun(write_thumb=False)
    result = YtDlp(settings, run=run).fetch("https://x/reel/A", tmp_path / "w", "media")
    assert result.thumb_path.read_bytes() == b"frame"
    assert any(cmd[0] == "ffmpeg" for cmd in run.commands)


def test_carousel_is_refused(settings, tmp_path):
    run = FakeRun(info={"_type": "playlist", "entries": [INFO, INFO]})
    with pytest.raises(DownloadError) as error:
        YtDlp(settings, run=run).fetch("https://x/p/A", tmp_path / "w", "media")
    assert error.value.code == "unsupported"


def test_single_entry_playlist_is_accepted(settings, tmp_path):
    run = FakeRun(info={"_type": "playlist", "entries": [INFO]})
    result = YtDlp(settings, run=run).fetch("https://x/p/A", tmp_path / "w", "media")
    assert result.source_id == "DeMht9wtI1-"


def test_extraction_error_is_classified(settings, tmp_path):
    run = FakeRun(extract_error="WARNING: x\nERROR: rate-limit reached or login required")
    with pytest.raises(DownloadError) as error:
        YtDlp(settings, run=run).fetch("https://x/reel/A", tmp_path / "w", "media")
    assert error.value.code == "blocked"
    assert error.value.message.startswith("ERROR")


def test_timeout_is_a_network_error(settings, tmp_path):
    def run(cmd, **kwargs):
        raise subprocess.TimeoutExpired(cmd, 1)

    with pytest.raises(DownloadError) as error:
        YtDlp(settings, run=run).fetch("https://x/reel/A", tmp_path / "w", "media")
    assert error.value.code == "network"


def test_site_name_and_title_come_from_ytdlp(settings, tmp_path):
    info = {**INFO, "id": "7300", "extractor_key": "TikTok", "title": "A real title"}
    result = YtDlp(settings, run=FakeRun(info=info)).fetch("https://x/v", tmp_path / "w", "media")
    assert (result.source, result.source_id, result.title) == ("tiktok", "7300", "A real title")


def test_instagram_title_is_ignored(settings, tmp_path):
    info = {**INFO, "extractor_key": "Instagram"}
    result = YtDlp(settings, run=FakeRun(info=info)).fetch("https://x/v", tmp_path / "w", "media")
    assert (result.source, result.title) == ("instagram", None)


def test_generic_extractor_gives_no_site_name(settings, tmp_path):
    info = {**INFO, "extractor_key": "Generic", "title": "page"}
    result = YtDlp(settings, run=FakeRun(info=info)).fetch("https://x/v", tmp_path / "w", "media")
    assert (result.source, result.title) == (None, None)


def test_live_stream_is_refused(settings, tmp_path):
    run = FakeRun(info={**INFO, "is_live": True})
    with pytest.raises(DownloadError) as error:
        YtDlp(settings, run=run).fetch("https://x/live", tmp_path / "w", "media")
    assert error.value.code == "unsupported"


def test_a_video_inside_a_list_is_taken_alone(settings, tmp_path):
    run = FakeRun()
    YtDlp(settings, run=run).fetch("https://x/watch?v=1&list=2", tmp_path / "w", "media")
    extract = next(cmd for cmd in run.commands if "-J" in cmd)
    assert "--no-playlist" in extract
