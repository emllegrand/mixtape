"""Wrapper around yt-dlp, called as a subprocess.

yt-dlp is installed in the data volume (settings.ytdlp_dir), not in the
image: an update is a plain `pip install --upgrade --target`, taken into
account from the next call on, without a restart.

Project rule: never any cookies or credentials.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Callable

from .config import Settings

EXTRACT_TIMEOUT_S = 120
DOWNLOAD_TIMEOUT_S = 3600  # a long video over a slow connection
UPDATE_TIMEOUT_S = 300

_BLOCKED = (
    "login required", "login_required", "rate-limit", "rate limit", "not granting access",
    "checkpoint", "please wait a few minutes", "http error 429", "http error 401",
    "http error 403", "private", "empty media response", "log in", "sign in",
    "ip address is blocked", "not available in your country", "geo restrict",
)
_UNSUPPORTED = (
    "there is no video in this post", "no video formats found", "unsupported url",
    "drm", "no media found", "is not a valid url",
)
_UNAVAILABLE = (
    "http error 404", "does not exist", "has been removed", "video unavailable",
    "page not found", "post was removed",
)
_NETWORK = (
    "timed out", "timeout", "connection", "name resolution", "getaddrinfo",
    "network is unreachable", "http error 5", "unable to download webpage", "ssl",
)
_VIDEO_EXTS = (".mp4", ".mkv", ".webm", ".mov", ".m4v")


@dataclass(frozen=True)
class DownloadResult:
    source_id: str
    uploader: str | None
    caption: str | None
    duration_s: float | None
    video_path: Path
    thumb_path: Path | None
    size_bytes: int
    # Site name according to yt-dlp ("tiktok", "youtube"...), None if it does not recognize it.
    source: str | None = None
    # Title given by the site, when it has a real one.
    title: str | None = None


class DownloadError(Exception):
    def __init__(self, code: str, message: str):
        super().__init__(f"{code}: {message}")
        self.code = code
        self.message = message


def classify(stderr: str) -> str:
    """Classifies a yt-dlp error. Without an account, a site often answers "login required"
    for a private video as well as for a block: any ambiguous case is `blocked`, so retried."""
    text = (stderr or "").lower()
    for markers, code in (
        (_BLOCKED, "blocked"),
        (_UNSUPPORTED, "unsupported"),
        (_UNAVAILABLE, "unavailable"),
        (_NETWORK, "network"),
    ):
        if any(marker in text for marker in markers):
            return code
    return "unknown"


def _last_error_line(stderr: str) -> str:
    lines = [line.strip() for line in (stderr or "").splitlines() if line.strip()]
    errors = [line for line in lines if line.upper().startswith("ERROR")]
    return (errors or lines or ["unknown error"])[-1][:500]


class YtDlp:
    def __init__(self, settings: Settings, run: Callable = subprocess.run):
        self.settings = settings
        self._run = run

    # ---- subprocess ----------------------------------------------------

    def _env(self) -> dict:
        env = dict(os.environ)
        env["PYTHONPATH"] = str(self.settings.ytdlp_dir)
        return env

    def _ytdlp(self, args: list[str], timeout: int) -> subprocess.CompletedProcess:
        cmd = [
            sys.executable, "-m", "yt_dlp",
            "--ignore-config", "--no-warnings", "--no-progress",
            "--socket-timeout", "30", "--retries", "3",
            *args,
        ]
        try:
            return self._run(cmd, capture_output=True, text=True, timeout=timeout, env=self._env())
        except subprocess.TimeoutExpired as exc:
            raise DownloadError("network", f"yt-dlp did not answer within {timeout} s") from exc

    # ---- download ------------------------------------------------------

    def fetch(self, url: str, workdir: Path, basename: str) -> DownloadResult:
        """Downloads the video and its thumbnail into workdir. Raises DownloadError."""
        workdir.mkdir(parents=True, exist_ok=True)
        info = self._extract(url)

        info_path = workdir / f"{basename}.info.json"
        info_path.write_text(json.dumps(info), encoding="utf-8")
        proc = self._ytdlp(
            [
                "--load-info-json", str(info_path),
                "-S", self.settings.format_sort,
                "--merge-output-format", "mp4",
                "--write-thumbnail", "--convert-thumbnails", "jpg",
                "-o", str(workdir / f"{basename}.%(ext)s"),
            ],
            DOWNLOAD_TIMEOUT_S,
        )
        if proc.returncode != 0:
            raise DownloadError(classify(proc.stderr), _last_error_line(proc.stderr))

        video = self._find_video(workdir, basename)
        thumb = workdir / f"{basename}.jpg"
        if not thumb.exists():
            thumb = self._extract_frame(video, thumb)
        return DownloadResult(
            source_id=str(info["id"]),
            source=_source_name(info),
            title=_site_title(info),
            uploader=info.get("uploader") or info.get("channel") or info.get("uploader_id"),
            caption=info.get("description"),
            duration_s=info.get("duration") or self._probe_duration(video),
            video_path=video,
            thumb_path=thumb,
            size_bytes=video.stat().st_size,
        )

    def _extract(self, url: str) -> dict:
        # A "video in a playlist" link gives the video; a whole playlist is
        # refused below, without going through all of it.
        proc = self._ytdlp(["-J", "--no-playlist", "--playlist-end", "2", url], EXTRACT_TIMEOUT_S)
        if proc.returncode != 0:
            raise DownloadError(classify(proc.stderr), _last_error_line(proc.stderr))
        try:
            info = json.loads(proc.stdout)
        except (json.JSONDecodeError, TypeError) as exc:
            raise DownloadError("unknown", "unreadable yt-dlp response") from exc
        if info.get("_type") == "playlist":
            entries = [entry for entry in (info.get("entries") or []) if entry]
            if len(entries) != 1:
                raise DownloadError(
                    "unsupported", "this link holds several media items, only one is accepted"
                )
            info = entries[0]
        if info.get("is_live") or info.get("live_status") in ("is_live", "is_upcoming"):
            raise DownloadError("unsupported", "live streams are not supported")
        if not info.get("formats") and not info.get("url"):
            raise DownloadError("unsupported", "this link holds no video")
        if not info.get("id"):
            raise DownloadError("unknown", "video id not found")
        return info

    def _find_video(self, workdir: Path, basename: str) -> Path:
        mp4 = workdir / f"{basename}.mp4"
        if mp4.exists():
            return mp4
        for ext in _VIDEO_EXTS:
            other = workdir / f"{basename}{ext}"
            if other.exists():
                proc = self._run(
                    ["ffmpeg", "-y", "-loglevel", "error", "-i", str(other), "-c", "copy", str(mp4)],
                    capture_output=True, text=True, timeout=DOWNLOAD_TIMEOUT_S,
                )
                if proc.returncode == 0 and mp4.exists():
                    other.unlink()
                    return mp4
                raise DownloadError("unknown", "MP4 conversion failed")
        raise DownloadError("unknown", "yt-dlp produced no video file")

    def _extract_frame(self, video: Path, thumb: Path) -> Path | None:
        for offset in ("1", "0"):
            try:
                self._run(
                    ["ffmpeg", "-y", "-loglevel", "error", "-ss", offset, "-i", str(video),
                     "-frames:v", "1", "-q:v", "3", str(thumb)],
                    capture_output=True, text=True, timeout=60,
                )
            except (subprocess.SubprocessError, OSError):
                return None
            if thumb.exists() and thumb.stat().st_size > 0:
                return thumb
        return None

    def _probe_duration(self, video: Path) -> float | None:
        try:
            proc = self._run(
                ["ffprobe", "-v", "error", "-show_entries", "format=duration",
                 "-of", "csv=p=0", str(video)],
                capture_output=True, text=True, timeout=60,
            )
            return round(float(proc.stdout.strip()), 3)
        except (subprocess.SubprocessError, OSError, ValueError, AttributeError):
            return None

    # ---- version and update --------------------------------------------

    def version(self) -> str | None:
        try:
            proc = self._run(
                [sys.executable, "-m", "yt_dlp", "--version"],
                capture_output=True, text=True, timeout=30, env=self._env(),
            )
        except (subprocess.SubprocessError, OSError):
            return None
        return proc.stdout.strip() or None if proc.returncode == 0 else None

    def update(self) -> str | None:
        """Updates yt-dlp in the volume. Returns the installed version."""
        self.settings.ytdlp_dir.mkdir(parents=True, exist_ok=True)
        proc = self._run(
            [sys.executable, "-m", "pip", "install", "--quiet", "--no-cache-dir",
             "--disable-pip-version-check", "--upgrade",
             "--target", str(self.settings.ytdlp_dir), "yt-dlp[default]"],
            capture_output=True, text=True, timeout=UPDATE_TIMEOUT_S,
        )
        if proc.returncode != 0:
            raise RuntimeError(_last_error_line(proc.stderr))
        return self.version()


def _source_name(info: dict) -> str | None:
    """'Instagram' -> 'instagram', 'TikTok' -> 'tiktok'. The generic extractor names
    no site: the name taken from the address is then kept."""
    key = re.sub(r"[^a-z0-9]", "", str(info.get("extractor_key") or "").lower())
    return None if key in ("", "generic", "html5") else key


def _site_title(info: dict) -> str | None:
    """Instagram has no title: yt-dlp makes one up ("Video by ...") that is of no use."""
    if _source_name(info) in (None, "instagram"):
        return None
    title = str(info.get("title") or "").strip()
    return title or None


def clean_dir(path: Path) -> None:
    shutil.rmtree(path, ignore_errors=True)
