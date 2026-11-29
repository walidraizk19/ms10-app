"""Live end-to-end check: real yt-dlp resolve + real download via HTTP.

Run explicitly (needs network):  python3 tests/test_e2e.py
Uses a small public-domain clip from archive.org.
"""

from __future__ import annotations

import os
import sys
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

os.environ["MS10_DATA_DIR"] = "/tmp/ms10_e2e_data"

import httpx  # noqa: E402
import uvicorn  # noqa: E402

from app import main  # noqa: E402

BASE = "http://127.0.0.1:8931"
URL = "https://archive.org/download/Popeye_forPresident/Popeye_forPresident_512kb.mp4"


def main_e2e() -> None:
    config = uvicorn.Config(main.app, host="127.0.0.1", port=8931, log_level="error")
    server = uvicorn.Server(config)
    thread = threading.Thread(target=server.run, daemon=True)
    thread.start()
    for _ in range(50):
        try:
            httpx.get(f"{BASE}/api/health", timeout=1)
            break
        except Exception:
            time.sleep(0.2)

    client = httpx.Client(base_url=BASE, timeout=60)

    health = client.get("/api/health").json()
    print("health:", health)
    assert health["status"] == "ok"

    resolved = client.post("/api/resolve", json={"url": URL})
    assert resolved.status_code == 200, resolved.text
    info = resolved.json()
    print("resolved:", info["title"], "| platform:", info["platform"], "| formats:",
          [f["label"] for f in info["formats"]][:6])
    assert info["formats"], "no formats"

    video_formats = [f for f in info["formats"] if f["kind"] == "video"]
    chosen = min(video_formats, key=lambda f: f.get("filesize_bytes") or 10**12)
    print("chosen format:", chosen)

    created = client.post("/api/jobs", json={"url": URL, "format_id": chosen["format_id"]})
    assert created.status_code == 201, created.text
    job_id = created.json()["job_id"]

    deadline = time.time() + 120
    status = {}
    while time.time() < deadline:
        status = client.get(f"/api/jobs/{job_id}").json()
        if status["state"] in ("completed", "failed"):
            break
        time.sleep(1)
    print("final state:", status)
    assert status["state"] == "completed", status.get("error")

    full = client.get(f"/api/jobs/{job_id}/file")
    assert full.status_code == 200
    assert len(full.content) == status["size_bytes"]
    part = client.get(f"/api/jobs/{job_id}/file", headers={"Range": "bytes=100-"})
    assert part.status_code == 206
    assert part.content == full.content[100:]
    print("e2e OK:", status["filename"], status["size_bytes"], "bytes; range resume verified")

    server.should_exit = True


if __name__ == "__main__":
    main_e2e()
