"""Files on disk: one folder per collection, plus a dated trash."""

from __future__ import annotations

import re
import shutil
import unicodedata
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Iterable

from .config import Settings

_TRASH_STAMP = "%Y%m%d-%H%M%S"
_TRASH_RE = re.compile(r"^(\d{8}-\d{6})-")


def slugify(name: str) -> str:
    """Readable, safe folder name: lowercase ASCII, hyphens."""
    ascii_name = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode("ascii")
    slug = re.sub(r"[^a-z0-9]+", "-", ascii_name.lower()).strip("-")
    return slug[:60].strip("-") or "collection"


def media_basename(source: str, source_id: str) -> str:
    safe_id = re.sub(r"[^A-Za-z0-9_-]", "_", source_id)
    return f"{source}-{safe_id}"


class Storage:
    def __init__(self, settings: Settings):
        self.settings = settings

    def collection_dir(self, slug: str) -> Path:
        path = self.settings.collections_dir / slug
        path.mkdir(parents=True, exist_ok=True)
        return path

    def rename_collection(self, old_slug: str, new_slug: str) -> None:
        if old_slug == new_slug:
            return
        old = self.settings.collections_dir / old_slug
        new = self.settings.collections_dir / new_slug
        if old.exists():
            new.parent.mkdir(parents=True, exist_ok=True)
            old.rename(new)
        else:
            new.mkdir(parents=True, exist_ok=True)

    def move_files(self, filenames: Iterable[str | None], old_slug: str, new_slug: str) -> None:
        target = self.collection_dir(new_slug)
        for name in filenames:
            if not name:
                continue
            src = self.settings.collections_dir / old_slug / name
            if src.exists():
                shutil.move(str(src), str(target / name))

    def _trash_target(self, slug: str, now_ms: int) -> Path:
        stamp = datetime.fromtimestamp(now_ms / 1000, tz=timezone.utc).strftime(_TRASH_STAMP)
        path = self.settings.trash_dir / f"{stamp}-{slug}"
        path.mkdir(parents=True, exist_ok=True)
        return path

    def trash_files(self, filenames: Iterable[str | None], slug: str, now_ms: int) -> None:
        existing = [
            self.settings.collections_dir / slug / name
            for name in filenames
            if name and (self.settings.collections_dir / slug / name).exists()
        ]
        if not existing:
            return
        target = self._trash_target(slug, now_ms)
        for src in existing:
            dest = target / src.name
            if dest.exists():
                dest.unlink()
            shutil.move(str(src), str(dest))

    def trash_collection(self, slug: str, now_ms: int) -> None:
        src = self.settings.collections_dir / slug
        if not src.exists():
            return
        if any(src.iterdir()):
            target = self._trash_target(slug, now_ms)
            for child in src.iterdir():
                dest = target / child.name
                if dest.exists():
                    dest.unlink()
                shutil.move(str(child), str(dest))
        shutil.rmtree(src, ignore_errors=True)

    def purge_trash(self, now_ms: int) -> int:
        """Deletes trash folders older than trash_days. Returns how many."""
        trash = self.settings.trash_dir
        if not trash.exists():
            return 0
        limit = datetime.fromtimestamp(now_ms / 1000, tz=timezone.utc) - timedelta(
            days=self.settings.trash_days
        )
        purged = 0
        for child in trash.iterdir():
            match = _TRASH_RE.match(child.name)
            if not match or not child.is_dir():
                continue
            stamp = datetime.strptime(match.group(1), _TRASH_STAMP).replace(tzinfo=timezone.utc)
            if stamp < limit:
                shutil.rmtree(child, ignore_errors=True)
                purged += 1
        return purged

    def media_path(self, slug: str, filename: str) -> Path:
        return self.settings.collections_dir / slug / filename
