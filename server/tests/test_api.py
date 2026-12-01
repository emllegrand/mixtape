import pytest
from fastapi.testclient import TestClient

from app.main import create_app
from app.worker import Worker

from .conftest import REEL, TOKEN

AUTH = {"Authorization": f"Bearer {TOKEN}"}


@pytest.fixture
def client(settings, fake):
    with TestClient(create_app(settings, ytdlp=fake, start_worker=False)) as c:
        yield c


@pytest.fixture
def download(settings, conn_factory, fake):
    worker = Worker(settings, conn_factory, fake)
    return worker.process_next


def test_auth_is_required(client):
    assert client.get("/api/library").status_code == 401
    assert client.get("/api/library", headers={"Authorization": "Bearer wrong"}).status_code == 401
    assert client.get("/api/library", headers={"Authorization": TOKEN}).status_code == 401
    assert client.put("/api/collections/c1", json={"name": "x"}).status_code == 401
    assert client.get("/api/items/i1/media").status_code == 401
    assert client.get("/api/library", headers=AUTH).status_code == 200


def test_health(client):
    assert client.get("/api/health").json() == {"status": "ok"}
    detailed = client.get("/api/health", headers=AUTH).json()
    assert detailed["ytdlp_version"] == "2026.11.23"
    assert detailed["items"] == {}


def test_library_etag(client):
    first = client.get("/api/library", headers=AUTH)
    etag = first.headers["etag"]
    assert first.json() == {"collections": [], "items": []}
    same = client.get("/api/library", headers={**AUTH, "If-None-Match": etag})
    assert same.status_code == 304
    client.put("/api/collections/c1", json={"name": "Music"}, headers=AUTH)
    changed = client.get("/api/library", headers={**AUTH, "If-None-Match": etag})
    assert changed.status_code == 200 and changed.headers["etag"] != etag


def test_add_item_flow(client, download):
    assert client.put("/api/collections/c1", json={"name": "Music"}, headers=AUTH).status_code == 200
    body = {"url": REEL, "collection_id": "c1"}
    created = client.put("/api/items/i1", json=body, headers=AUTH)
    assert created.status_code == 201 and created.json()["status"] == "queued"
    assert client.put("/api/items/i1", json=body, headers=AUTH).status_code == 200
    twin = client.put("/api/items/i2", json=body, headers=AUTH)
    assert twin.status_code == 200 and twin.json()["id"] == "i1"

    assert client.get("/api/items/i1/media", headers=AUTH).status_code == 409
    download()

    item = client.get("/api/library", headers=AUTH).json()["items"][0]
    assert item["status"] == "ready" and item["has_thumbnail"] is True
    assert "video_file" not in item

    full = client.get("/api/items/i1/media", headers=AUTH)
    assert full.status_code == 200 and len(full.content) == 100
    assert full.headers["content-type"] == "video/mp4"
    part = client.get("/api/items/i1/media", headers={**AUTH, "Range": "bytes=0-9"})
    assert part.status_code == 206 and part.content == b"0123456789"
    assert part.headers["content-range"] == "bytes 0-9/100"
    thumb = client.get("/api/items/i1/thumbnail", headers=AUTH)
    assert thumb.status_code == 200 and thumb.headers["content-type"] == "image/jpeg"


def test_errors(client):
    client.put("/api/collections/c1", json={"name": "Music"}, headers=AUTH)
    bad = client.put("/api/items/i1", json={"url": "http://localhost/x", "collection_id": "c1"},
                     headers=AUTH)
    assert bad.status_code == 422
    missing = client.put("/api/items/i1", json={"url": REEL, "collection_id": "nope"}, headers=AUTH)
    assert missing.status_code == 404
    assert client.put("/api/collections/c2", json={"name": "  "}, headers=AUTH).status_code == 422
    assert client.get("/api/items/nope/media", headers=AUTH).status_code == 404
    assert client.patch("/api/items/nope", json={"title": "x"}, headers=AUTH).status_code == 404


def test_rename_move_delete(client, download):
    client.put("/api/collections/c1", json={"name": "Music"}, headers=AUTH)
    client.put("/api/collections/c2", json={"name": "Calm"}, headers=AUTH)
    client.put("/api/items/i1", json={"url": REEL, "collection_id": "c1"}, headers=AUTH)
    client.put("/api/items/i2", json={"url": REEL, "collection_id": "c2"}, headers=AUTH)
    download()

    renamed = client.patch("/api/items/i1", json={"title": "My title"}, headers=AUTH)
    assert renamed.json()["title"] == "My title"
    assert client.patch("/api/items/i1", json={"collection_id": "c2"}, headers=AUTH).status_code == 409

    assert client.delete("/api/items/i2", headers=AUTH).status_code == 204
    assert client.delete("/api/items/i2", headers=AUTH).status_code == 204
    moved = client.patch("/api/items/i1", json={"collection_id": "c2"}, headers=AUTH)
    assert moved.json()["collection_id"] == "c2"
    assert client.get("/api/items/i1/media", headers=AUTH).status_code == 200

    assert client.delete("/api/collections/c2", headers=AUTH).status_code == 204
    snap = client.get("/api/library", headers=AUTH).json()
    assert [c["id"] for c in snap["collections"]] == ["c1"] and snap["items"] == []


def test_delete_collection_with_move_to(client):
    client.put("/api/collections/c1", json={"name": "Music"}, headers=AUTH)
    client.put("/api/collections/c2", json={"name": "Calm"}, headers=AUTH)
    client.put("/api/items/i1", json={"url": REEL, "collection_id": "c1"}, headers=AUTH)
    assert client.delete("/api/collections/c1?move_to=c2", headers=AUTH).status_code == 204
    snap = client.get("/api/library", headers=AUTH).json()
    assert snap["items"][0]["collection_id"] == "c2"


def test_retry_and_admin_update(client, fake):
    client.put("/api/collections/c1", json={"name": "Music"}, headers=AUTH)
    client.put("/api/items/i1", json={"url": REEL, "collection_id": "c1"}, headers=AUTH)
    assert client.post("/api/items/i1/retry", headers=AUTH).json()["status"] == "queued"
    updated = client.post("/api/admin/ytdlp/update", headers=AUTH)
    assert updated.json() == {"ytdlp_version": "2099.01.01"} and fake.updates == 1
