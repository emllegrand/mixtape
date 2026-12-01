"""Library operations: collections and reels.

Every write can be replayed: the app generates the ids and can send the same
request again after a dropout without creating a duplicate.
"""

from __future__ import annotations

import re
import sqlite3
import time
from typing import Callable

from . import db
from .sources import parse_url
from .storage import Storage, slugify

TITLE_CAPTION_LENGTH = 60

_ITEM_FIELDS = (
    "id", "collection_id", "source", "source_id", "source_url", "title", "title_is_custom",
    "uploader", "caption", "duration_s", "status", "error_code", "error_message",
    "duplicate_of", "size_bytes", "created_at", "updated_at",
)


class NotFound(Exception):
    pass


class Conflict(Exception):
    pass


class Unsupported(Exception):
    pass


def now_ms() -> int:
    return int(time.time() * 1000)


def default_title(uploader: str | None, caption: str | None, source_id: str | None) -> str:
    """'account — start of the caption', or the best we have."""
    text = re.sub(r"\s+", " ", caption or "").strip()
    if len(text) > TITLE_CAPTION_LENGTH:
        text = text[:TITLE_CAPTION_LENGTH].rstrip() + "…"
    parts = [p for p in (uploader, text) if p]
    return " — ".join(parts) or (source_id or "")


def item_to_dict(row: sqlite3.Row) -> dict:
    item = {field: row[field] for field in _ITEM_FIELDS}
    item["title_is_custom"] = bool(row["title_is_custom"])
    item["has_thumbnail"] = bool(row["thumb_file"])
    return item


def collection_to_dict(row: sqlite3.Row) -> dict:
    return {
        "id": row["id"],
        "name": row["name"],
        "created_at": row["created_at"],
        "updated_at": row["updated_at"],
    }


class Library:
    def __init__(
        self,
        conn: sqlite3.Connection,
        storage: Storage,
        clock: Callable[[], int] = now_ms,
    ):
        self.conn = conn
        self.storage = storage
        self.clock = clock

    # ---- reading -------------------------------------------------------

    def snapshot(self) -> dict:
        collections = self.conn.execute(
            "SELECT * FROM collections ORDER BY created_at, id"
        ).fetchall()
        items = self.conn.execute("SELECT * FROM items ORDER BY created_at, id").fetchall()
        return {
            "collections": [collection_to_dict(c) for c in collections],
            "items": [item_to_dict(i) for i in items],
        }

    def _collection_row(self, collection_id: str) -> sqlite3.Row:
        row = self.conn.execute(
            "SELECT * FROM collections WHERE id = ?", (collection_id,)
        ).fetchone()
        if row is None:
            raise NotFound(f"collection {collection_id}")
        return row

    def _item_row(self, item_id: str) -> sqlite3.Row:
        row = self.conn.execute("SELECT * FROM items WHERE id = ?", (item_id,)).fetchone()
        if row is None:
            raise NotFound(f"item {item_id}")
        return row

    def get_item(self, item_id: str) -> dict:
        return item_to_dict(self._item_row(item_id))

    def item_files(self, item_id: str) -> tuple[sqlite3.Row, str]:
        """Raw row of the reel and slug of its collection, to serve the files."""
        row = self._item_row(item_id)
        slug = self._collection_row(row["collection_id"])["slug"]
        return row, slug

    # ---- collections ---------------------------------------------------

    def _unique_slug(self, name: str, exclude_id: str | None = None) -> str:
        base = slugify(name)
        slug, n = base, 1
        while True:
            row = self.conn.execute("SELECT id FROM collections WHERE slug = ?", (slug,)).fetchone()
            if row is None or row["id"] == exclude_id:
                return slug
            n += 1
            slug = f"{base}-{n}"

    def put_collection(self, collection_id: str, name: str) -> dict:
        name = (name or "").strip()
        if not name:
            raise ValueError("the collection name is empty")
        with db.tx(self.conn):
            row = self.conn.execute(
                "SELECT * FROM collections WHERE id = ?", (collection_id,)
            ).fetchone()
            now = self.clock()
            if row is None:
                slug = self._unique_slug(name)
                self.storage.collection_dir(slug)
                self.conn.execute(
                    "INSERT INTO collections (id, name, slug, created_at, updated_at)"
                    " VALUES (?, ?, ?, ?, ?)",
                    (collection_id, name, slug, now, now),
                )
            elif row["name"] != name:
                slug = self._unique_slug(name, exclude_id=collection_id)
                self.storage.rename_collection(row["slug"], slug)
                self.conn.execute(
                    "UPDATE collections SET name = ?, slug = ?, updated_at = ? WHERE id = ?",
                    (name, slug, now, collection_id),
                )
            return collection_to_dict(self._collection_row(collection_id))

    def delete_collection(self, collection_id: str, move_to: str | None = None) -> None:
        with db.tx(self.conn):
            row = self.conn.execute(
                "SELECT * FROM collections WHERE id = ?", (collection_id,)
            ).fetchone()
            if row is None:
                return  # already deleted: the request can be replayed
            if move_to == collection_id:
                raise Conflict("cannot move a collection into itself")
            now = self.clock()
            if move_to is not None:
                self._collection_row(move_to)
                items = self.conn.execute(
                    "SELECT id FROM items WHERE collection_id = ?", (collection_id,)
                ).fetchall()
                for item in items:
                    try:
                        self._move_item(item["id"], move_to, now)
                    except Conflict:
                        self._delete_item(item["id"], now)
            self.conn.execute("DELETE FROM items WHERE collection_id = ?", (collection_id,))
            self.storage.trash_collection(row["slug"], now)
            self.conn.execute("DELETE FROM collections WHERE id = ?", (collection_id,))

    # ---- reels ---------------------------------------------------------

    def find_by_source(
        self, collection_id: str, source: str, source_id: str, exclude_id: str | None = None
    ) -> sqlite3.Row | None:
        return self.conn.execute(
            "SELECT * FROM items WHERE collection_id = ? AND source = ? AND source_id = ?"
            " AND status != 'duplicate' AND id != ?",
            (collection_id, source, source_id, exclude_id or ""),
        ).fetchone()

    def put_item(self, item_id: str, url: str, collection_id: str) -> tuple[dict, bool]:
        """Adds a link. Returns (reel, created). A duplicate returns the existing reel."""
        with db.tx(self.conn):
            existing = self.conn.execute("SELECT * FROM items WHERE id = ?", (item_id,)).fetchone()
            if existing is not None:
                return item_to_dict(existing), False
            ref = parse_url(url)
            if ref is None:
                raise Unsupported("link not supported")
            self._collection_row(collection_id)
            if ref.source_id is not None:
                duplicate = self.find_by_source(collection_id, ref.source, ref.source_id)
                if duplicate is not None:
                    return item_to_dict(duplicate), False
            now = self.clock()
            self.conn.execute(
                "INSERT INTO items (id, collection_id, source, source_id, source_url,"
                " status, created_at, updated_at) VALUES (?, ?, ?, ?, ?, 'queued', ?, ?)",
                (item_id, collection_id, ref.source, ref.source_id, ref.url, now, now),
            )
            return self.get_item(item_id), True

    def _move_item(self, item_id: str, collection_id: str, now: int) -> None:
        row = self._item_row(item_id)
        if row["collection_id"] == collection_id:
            return
        target = self._collection_row(collection_id)
        if row["source_id"] is not None and row["status"] != "duplicate":
            if self.find_by_source(collection_id, row["source"], row["source_id"], item_id):
                raise Conflict("this reel is already in the destination collection")
        old_slug = self._collection_row(row["collection_id"])["slug"]
        self.storage.move_files((row["video_file"], row["thumb_file"]), old_slug, target["slug"])
        self.conn.execute(
            "UPDATE items SET collection_id = ?, updated_at = ? WHERE id = ?",
            (collection_id, now, item_id),
        )

    def patch_item(
        self, item_id: str, title: str | None = None, collection_id: str | None = None
    ) -> dict:
        with db.tx(self.conn):
            row = self._item_row(item_id)
            now = self.clock()
            if collection_id is not None:
                self._move_item(item_id, collection_id, now)
            if title is not None:
                title = title.strip()
                if title:
                    self.conn.execute(
                        "UPDATE items SET title = ?, title_is_custom = 1, updated_at = ?"
                        " WHERE id = ?",
                        (title, now, item_id),
                    )
                else:  # title cleared: back to the default title
                    self.conn.execute(
                        "UPDATE items SET title = ?, title_is_custom = 0, updated_at = ?"
                        " WHERE id = ?",
                        (default_title(row["uploader"], row["caption"], row["source_id"]),
                         now, item_id),
                    )
            return self.get_item(item_id)

    def _delete_item(self, item_id: str, now: int) -> None:
        row = self.conn.execute("SELECT * FROM items WHERE id = ?", (item_id,)).fetchone()
        if row is None:
            return
        slug = self._collection_row(row["collection_id"])["slug"]
        self.storage.trash_files((row["video_file"], row["thumb_file"]), slug, now)
        self.conn.execute("DELETE FROM items WHERE id = ?", (item_id,))

    def delete_item(self, item_id: str) -> None:
        with db.tx(self.conn):
            self._delete_item(item_id, self.clock())

    def retry_item(self, item_id: str) -> dict:
        with db.tx(self.conn):
            row = self._item_row(item_id)
            if row["status"] == "failed":
                self.conn.execute(
                    "UPDATE items SET status = 'queued', attempts = 0, next_attempt_at = NULL,"
                    " error_code = NULL, error_message = NULL, updated_at = ? WHERE id = ?",
                    (self.clock(), item_id),
                )
            return self.get_item(item_id)
