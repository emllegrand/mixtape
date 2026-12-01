#!/bin/sh
# End-to-end run with a real link, against a server that is already running.
# Usage (inside the container): sh scripts/smoke.sh <reel-link> [server-url]
# Makes real requests to Instagram: run it by hand, not in the tests.
set -eu

URL="${1:?missing reel link}"
BASE="${2:-http://localhost:8000}"
exec python - "$URL" "$BASE" <<'PY'
import json, os, sys, time, uuid, urllib.request, urllib.error

url, base = sys.argv[1], sys.argv[2]
token = os.environ["MIXTAPE_TOKEN"]

def call(method, path, body=None, headers=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(base + path, data=data, method=method)
    req.add_header("Authorization", f"Bearer {token}")
    if data:
        req.add_header("Content-Type", "application/json")
    for k, v in (headers or {}).items():
        req.add_header(k, v)
    try:
        with urllib.request.urlopen(req) as resp:
            return resp.status, resp.read(), dict(resp.headers)
    except urllib.error.HTTPError as e:
        return e.code, e.read(), dict(e.headers)

def check(label, ok, detail=""):
    print(("OK  " if ok else "FAIL"), label, detail)
    if not ok:
        sys.exit(1)

cid, iid = str(uuid.uuid4()), str(uuid.uuid4())
status, body, _ = call("GET", "/api/health")
check("health", status == 200, body.decode())
status, _, _ = call("PUT", f"/api/collections/{cid}", {"name": "Smoke test"})
check("collection created", status == 200)
status, body, _ = call("PUT", f"/api/items/{iid}", {"url": url, "collection_id": cid})
check("link added", status == 201, body.decode()[:120])

item = None
for _ in range(180):
    _, body, _ = call("GET", "/api/library")
    item = next(i for i in json.loads(body)["items"] if i["id"] == iid)
    if item["status"] in ("ready", "failed", "duplicate"):
        break
    time.sleep(2)
check("download", item["status"] == "ready",
      f'{item["status"]} {item.get("error_code")} {item.get("error_message")}')
print("     title:", item["title"])
print("     duration:", item["duration_s"], "s; size:", round(item["size_bytes"] / 1e6, 1), "MB")

status, body, headers = call("GET", f"/api/items/{iid}/media", headers={"Range": "bytes=0-99"})
check("partial read of the video", status == 206 and len(body) == 100, headers.get("Content-Range", ""))
status, body, _ = call("GET", f"/api/items/{iid}/thumbnail")
check("thumbnail", status == 200 and body[:2] == b"\xff\xd8", f"{len(body)} bytes")

status, body, _ = call("PUT", f"/api/items/{uuid.uuid4()}", {"url": url, "collection_id": cid})
check("duplicate recognized", status == 200 and json.loads(body)["id"] == iid)

status, _, _ = call("DELETE", f"/api/collections/{cid}")
check("collection deleted", status == 204)
_, body, _ = call("GET", "/api/library")
check("library cleaned up", all(i["id"] != iid for i in json.loads(body)["items"]))
print("All good. The files are in the trash (.trash) of the data folder.")
PY
