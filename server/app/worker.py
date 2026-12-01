"""Download queue: one reel at a time, retries, yt-dlp updates."""

from __future__ import annotations

import logging
import shutil
import sqlite3
import threading
from typing import Callable

from . import db
from .config import Settings
from .library import Library, default_title, now_ms
from .storage import Storage, media_basename
from .ytdlp import DownloadError, YtDlp, clean_dir

log = logging.getLogger("mixtape.worker")

RETRY_DELAYS_S = (60, 600, 3600)
RETRYABLE = {"network", "blocked"}
DAY_MS = 24 * 3600 * 1000
IDLE_WAIT_S = 2.0


class Worker:
    def __init__(
        self,
        settings: Settings,
        conn_factory: Callable[[], sqlite3.Connection],
        ytdlp: YtDlp,
        clock: Callable[[], int] = now_ms,
    ):
        self.settings = settings
        self.conn_factory = conn_factory
        self.ytdlp = ytdlp
        self.clock = clock
        self.storage = Storage(settings)
        self._last_maintenance = clock()

    def recover(self) -> None:
        """After a restart: whatever was in progress goes back into the queue."""
        conn = self.conn_factory()
        try:
            conn.execute(
                "UPDATE items SET status = 'queued', attempts = MAX(attempts - 1, 0),"
                " updated_at = ? WHERE status = 'downloading'",
                (self.clock(),),
            )
        finally:
            conn.close()
        clean_dir(self.settings.work_dir)

    def process_next(self) -> bool:
        """Processes the next reel in the queue. Returns False if there is nothing to do."""
        conn = self.conn_factory()
        try:
            with db.tx(conn):
                row = conn.execute(
                    "SELECT * FROM items WHERE status = 'queued'"
                    " AND (next_attempt_at IS NULL OR next_attempt_at <= ?)"
                    " ORDER BY created_at, id LIMIT 1",
                    (self.clock(),),
                ).fetchone()
                if row is None:
                    return False
                conn.execute(
                    "UPDATE items SET status = 'downloading', attempts = attempts + 1,"
                    " updated_at = ? WHERE id = ?",
                    (self.clock(), row["id"]),
                )
            item_id = row["id"]
            workdir = self.settings.work_dir / item_id
            clean_dir(workdir)
            try:
                result = self.ytdlp.fetch(row["source_url"], workdir, "media")
            except DownloadError as error:
                log.warning("failed %s: %s", item_id, error)
                self._on_failure(conn, item_id, error)
            except Exception as error:  # never leave a reel stuck in "downloading"
                log.exception("unexpected error on %s", item_id)
                self._on_failure(conn, item_id, DownloadError("unknown", str(error)[:500]))
            else:
                self._on_success(conn, item_id, result)
            finally:
                clean_dir(workdir)
            return True
        finally:
            conn.close()

    def _on_success(self, conn: sqlite3.Connection, item_id: str, result) -> None:
        library = Library(conn, self.storage, self.clock)
        with db.tx(conn):
            row = conn.execute("SELECT * FROM items WHERE id = ?", (item_id,)).fetchone()
            if row is None:
                return  # deleted during the download: the files are thrown away
            now = self.clock()
            source = result.source or row["source"]
            twin = library.find_by_source(
                row["collection_id"], source, result.source_id, exclude_id=item_id
            )
            if twin is not None:
                conn.execute(
                    "UPDATE items SET status = 'duplicate', duplicate_of = ?, source_id = NULL,"
                    " updated_at = ? WHERE id = ?",
                    (twin["id"], now, item_id),
                )
                return
            slug = conn.execute(
                "SELECT slug FROM collections WHERE id = ?", (row["collection_id"],)
            ).fetchone()["slug"]
            target = self.storage.collection_dir(slug)
            base = media_basename(source, result.source_id)
            video_name = f"{base}.mp4"
            shutil.move(str(result.video_path), str(target / video_name))
            thumb_name = None
            if result.thumb_path is not None and result.thumb_path.exists():
                thumb_name = f"{base}.jpg"
                shutil.move(str(result.thumb_path), str(target / thumb_name))
            title = row["title"]
            if not row["title_is_custom"]:
                title = default_title(
                    result.uploader, result.title or result.caption, result.source_id
                )
            conn.execute(
                "UPDATE items SET status = 'ready', source = ?, source_id = ?, uploader = ?, caption = ?,"
                " duration_s = ?, size_bytes = ?, title = ?, video_file = ?, thumb_file = ?,"
                " error_code = NULL, error_message = NULL, next_attempt_at = NULL,"
                " updated_at = ? WHERE id = ?",
                (source, result.source_id, result.uploader, result.caption, result.duration_s,
                 result.size_bytes, title, video_name, thumb_name, now, item_id),
            )

    def _on_failure(self, conn: sqlite3.Connection, item_id: str, error: DownloadError) -> None:
        row = conn.execute("SELECT * FROM items WHERE id = ?", (item_id,)).fetchone()
        if row is None:
            return
        attempts = row["attempts"]
        now = self.clock()
        retry_at: int | None = None
        retry = False
        if error.code in RETRYABLE and attempts <= len(RETRY_DELAYS_S):
            retry = True
            retry_at = now + RETRY_DELAYS_S[attempts - 1] * 1000
        elif error.code == "unknown" and attempts == 1:
            # Broken extraction: often the site has changed. Update yt-dlp and try again.
            retry = True
            try:
                self.ytdlp.update()
            except Exception:
                log.exception("could not update yt-dlp")
        conn.execute(
            "UPDATE items SET status = ?, error_code = ?, error_message = ?,"
            " next_attempt_at = ?, updated_at = ? WHERE id = ?",
            ("queued" if retry else "failed", error.code, error.message, retry_at, now, item_id),
        )

    def maintenance(self) -> None:
        """Once a day: yt-dlp update and trash purge."""
        now = self.clock()
        if now - self._last_maintenance < DAY_MS:
            return
        self._last_maintenance = now
        try:
            self.ytdlp.update()
        except Exception:
            log.exception("daily yt-dlp update failed")
        self.storage.purge_trash(now)

    def run_forever(self, stop: threading.Event) -> None:
        self.recover()
        self.storage.purge_trash(self.clock())
        while not stop.is_set():
            try:
                self.maintenance()
                worked = self.process_next()
            except Exception:
                log.exception("error in the download loop")
                worked = False
            stop.wait(self.settings.download_pause_s if worked else IDLE_WAIT_S)
