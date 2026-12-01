"""Mixtape HTTP API."""

from __future__ import annotations

import hashlib
import hmac
import json
import logging
import threading
from contextlib import asynccontextmanager
from typing import Iterator

from fastapi import Depends, FastAPI, HTTPException, Request, Response
from fastapi.responses import FileResponse, JSONResponse
from pydantic import BaseModel

from . import db
from .config import Settings, load_settings
from .library import Conflict, Library, NotFound, Unsupported
from .storage import Storage
from .worker import Worker
from .ytdlp import YtDlp


class CollectionBody(BaseModel):
    name: str


class ItemBody(BaseModel):
    url: str
    collection_id: str


class ItemPatch(BaseModel):
    title: str | None = None
    collection_id: str | None = None


def create_app(
    settings: Settings | None = None,
    ytdlp: YtDlp | None = None,
    start_worker: bool = True,
) -> FastAPI:
    settings = settings or load_settings()
    ytdlp = ytdlp or YtDlp(settings)
    storage = Storage(settings)
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s %(message)s")

    def connect():
        return db.connect(settings.db_path)

    boot = connect()
    db.init(boot)
    boot.close()

    @asynccontextmanager
    async def lifespan(app: FastAPI):
        stop = threading.Event()
        thread = None
        if start_worker:
            worker = Worker(settings, connect, ytdlp)
            thread = threading.Thread(target=worker.run_forever, args=(stop,), daemon=True)
            thread.start()
        yield
        stop.set()
        if thread is not None:
            thread.join(timeout=5)

    app = FastAPI(title="Mixtape", lifespan=lifespan, docs_url=None, redoc_url=None)

    def token_ok(request: Request) -> bool:
        header = request.headers.get("authorization", "")
        scheme, _, value = header.partition(" ")
        return scheme.lower() == "bearer" and hmac.compare_digest(
            value.strip().encode(), settings.token.encode()
        )

    def auth(request: Request) -> None:
        if not token_ok(request):
            raise HTTPException(401, "missing or invalid token",
                                headers={"WWW-Authenticate": "Bearer"})

    def library() -> Iterator[Library]:
        conn = connect()
        try:
            yield Library(conn, storage)
        finally:
            conn.close()

    @app.exception_handler(NotFound)
    async def _not_found(request: Request, exc: NotFound):
        return JSONResponse({"detail": f"not found: {exc}"}, status_code=404)

    @app.exception_handler(Conflict)
    async def _conflict(request: Request, exc: Conflict):
        return JSONResponse({"detail": str(exc)}, status_code=409)

    @app.exception_handler(Unsupported)
    async def _unsupported(request: Request, exc: Unsupported):
        return JSONResponse({"detail": str(exc)}, status_code=422)

    @app.exception_handler(ValueError)
    async def _value_error(request: Request, exc: ValueError):
        return JSONResponse({"detail": str(exc)}, status_code=422)

    # ---- status --------------------------------------------------------

    @app.get("/api/health")
    def health(request: Request, lib: Library = Depends(library)):
        if not token_ok(request):
            return {"status": "ok"}
        counts = {
            row["status"]: row["n"]
            for row in lib.conn.execute("SELECT status, COUNT(*) AS n FROM items GROUP BY status")
        }
        return {"status": "ok", "ytdlp_version": ytdlp.version(), "items": counts}

    @app.get("/api/library", dependencies=[Depends(auth)])
    def get_library(request: Request, lib: Library = Depends(library)):
        body = json.dumps(lib.snapshot(), ensure_ascii=False, sort_keys=True).encode("utf-8")
        etag = '"' + hashlib.sha1(body).hexdigest() + '"'
        if request.headers.get("if-none-match") == etag:
            return Response(status_code=304, headers={"ETag": etag})
        return Response(body, media_type="application/json", headers={"ETag": etag})

    # ---- collections ---------------------------------------------------

    @app.put("/api/collections/{collection_id}", dependencies=[Depends(auth)])
    def put_collection(collection_id: str, body: CollectionBody, lib: Library = Depends(library)):
        return lib.put_collection(collection_id, body.name)

    @app.delete("/api/collections/{collection_id}", status_code=204,
                dependencies=[Depends(auth)])
    def delete_collection(collection_id: str, move_to: str | None = None,
                          lib: Library = Depends(library)):
        lib.delete_collection(collection_id, move_to)
        return Response(status_code=204)

    # ---- reels ---------------------------------------------------------

    @app.put("/api/items/{item_id}", dependencies=[Depends(auth)])
    def put_item(item_id: str, body: ItemBody, lib: Library = Depends(library)):
        item, created = lib.put_item(item_id, body.url, body.collection_id)
        return JSONResponse(item, status_code=201 if created else 200)

    @app.patch("/api/items/{item_id}", dependencies=[Depends(auth)])
    def patch_item(item_id: str, body: ItemPatch, lib: Library = Depends(library)):
        return lib.patch_item(item_id, title=body.title, collection_id=body.collection_id)

    @app.delete("/api/items/{item_id}", status_code=204, dependencies=[Depends(auth)])
    def delete_item(item_id: str, lib: Library = Depends(library)):
        lib.delete_item(item_id)
        return Response(status_code=204)

    @app.post("/api/items/{item_id}/retry", dependencies=[Depends(auth)])
    def retry_item(item_id: str, lib: Library = Depends(library)):
        return lib.retry_item(item_id)

    @app.get("/api/items/{item_id}/media", dependencies=[Depends(auth)])
    def media(item_id: str, lib: Library = Depends(library)):
        row, slug = lib.item_files(item_id)
        if row["status"] != "ready" or not row["video_file"]:
            raise HTTPException(409, "this reel is not available yet")
        path = storage.media_path(slug, row["video_file"])
        if not path.exists():
            raise HTTPException(404, "video file not found on disk")
        return FileResponse(path, media_type="video/mp4")

    @app.get("/api/items/{item_id}/thumbnail", dependencies=[Depends(auth)])
    def thumbnail(item_id: str, lib: Library = Depends(library)):
        row, slug = lib.item_files(item_id)
        if not row["thumb_file"]:
            raise HTTPException(404, "no thumbnail")
        path = storage.media_path(slug, row["thumb_file"])
        if not path.exists():
            raise HTTPException(404, "thumbnail not found on disk")
        return FileResponse(path, media_type="image/jpeg",
                            headers={"Cache-Control": "private, max-age=86400"})

    # ---- administration ------------------------------------------------

    @app.post("/api/admin/ytdlp/update", dependencies=[Depends(auth)])
    def update_ytdlp():
        try:
            return {"ytdlp_version": ytdlp.update()}
        except Exception as exc:
            raise HTTPException(502, f"update failed: {exc}") from exc

    return app
