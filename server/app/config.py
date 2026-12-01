"""Server configuration, read from environment variables."""

from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path
from typing import Mapping

MIN_TOKEN_LENGTH = 16


@dataclass(frozen=True)
class Settings:
    token: str
    data_dir: Path
    format_sort: str = "res:720"
    download_pause_s: float = 5.0
    trash_days: int = 30

    @property
    def db_path(self) -> Path:
        return self.data_dir / "mixtape.db"

    @property
    def collections_dir(self) -> Path:
        return self.data_dir / "collections"

    @property
    def trash_dir(self) -> Path:
        return self.data_dir / ".trash"

    @property
    def ytdlp_dir(self) -> Path:
        return self.data_dir / "yt-dlp"

    @property
    def work_dir(self) -> Path:
        return self.data_dir / ".work"


def load_settings(env: Mapping[str, str] | None = None) -> Settings:
    env = os.environ if env is None else env
    token = env.get("MIXTAPE_TOKEN", "").strip()
    if len(token) < MIN_TOKEN_LENGTH:
        raise RuntimeError(
            f"MIXTAPE_TOKEN is missing or too short ({MIN_TOKEN_LENGTH} characters minimum)."
        )
    return Settings(
        token=token,
        data_dir=Path(env.get("MIXTAPE_DATA_DIR", "/data")),
        format_sort=env.get("MIXTAPE_FORMAT_SORT", "res:720"),
        download_pause_s=float(env.get("MIXTAPE_DOWNLOAD_PAUSE_S", "5")),
        trash_days=int(env.get("MIXTAPE_TRASH_DAYS", "30")),
    )
