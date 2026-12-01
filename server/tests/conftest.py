from __future__ import annotations

from pathlib import Path

import pytest

from app import db
from app.config import Settings
from app.library import Library
from app.storage import Storage
from app.ytdlp import DownloadError, DownloadResult

TOKEN = "test-token-0123456789"
REEL = "https://www.instagram.com/reel/DeMht9wtI1-/?cnvx=aDhhYWFsZGVuN3Q4"


class Clock:
    def __init__(self, now: int = 1_800_000_000_000):
        self.now = now

    def __call__(self) -> int:
        return self.now

    def advance(self, seconds: float) -> None:
        self.now += int(seconds * 1000)


class FakeYtDlp:
    """Stands in for yt-dlp: writes fake files, or raises the scheduled error."""

    def __init__(self):
        self.errors: list[DownloadError] = []
        self.source_id: str | None = None
        self.with_thumb = True
        self.updates = 0
        self.calls: list[str] = []
        self.before_return = None

    def fetch(self, url: str, workdir: Path, basename: str) -> DownloadResult:
        self.calls.append(url)
        if self.errors:
            raise self.errors.pop(0)
        workdir.mkdir(parents=True, exist_ok=True)
        video = workdir / f"{basename}.mp4"
        video.write_bytes(b"0123456789" * 10)
        thumb = None
        if self.with_thumb:
            thumb = workdir / f"{basename}.jpg"
            thumb.write_bytes(b"jpeg")
        if self.before_return:
            self.before_return()
        source_id = self.source_id or url.rstrip("/").split("?")[0].rstrip("/").split("/")[-1]
        return DownloadResult(
            source_id=source_id,
            uploader="stanceelements",
            caption="Let's crowd react to Miyu's Michael Jackson - Beat It round in Montreal at JOAT",
            duration_s=109.776,
            video_path=video,
            thumb_path=thumb,
            size_bytes=100,
        )

    def update(self):
        self.updates += 1
        return "2099.01.01"

    def version(self):
        return "2026.11.23"


@pytest.fixture
def settings(tmp_path) -> Settings:
    return Settings(token=TOKEN, data_dir=tmp_path, download_pause_s=0)


@pytest.fixture
def clock() -> Clock:
    return Clock()


@pytest.fixture
def conn_factory(settings):
    boot = db.connect(settings.db_path)
    db.init(boot)
    boot.close()
    return lambda: db.connect(settings.db_path)


@pytest.fixture
def lib(settings, conn_factory, clock):
    conn = conn_factory()
    yield Library(conn, Storage(settings), clock)
    conn.close()


@pytest.fixture
def fake():
    return FakeYtDlp()
