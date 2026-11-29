"""API tests for the MS10 server.

yt-dlp network calls are replaced with fakes so the suite runs offline;
the end-to-end test in test_e2e.py exercises the real extractor.
"""

from __future__ import annotations

import os
import sys
import threading
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

os.environ["MS10_DATA_DIR"] = "/tmp/ms10_test_data"
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from app import main  # noqa: E402


FAKE_INFO = {
    "title": "Test video",
    "uploader": "Test channel",
    "extractor_key": "Youtube",
    "extractor": "youtube",
    "duration": 125,
    "thumbnail": "https://example.com/thumb.jpg",
    "formats": [
        {"format_id": "137", "height": 1080, "ext": "mp4", "vcodec": "avc1", "acodec": "none",
         "filesize": 900000},
        {"format_id": "22", "height": 720, "ext": "mp4", "vcodec": "avc1", "acodec": "mp4a",
         "filesize": 400000},
        {"format_id": "140", "ext": "m4a", "vcodec": "none", "acodec": "mp4a", "abr": 128},
        {"format_id": "sb0", "vcodec": "none", "acodec": "none"},  # storyboard: must be skipped
    ],
}


class FakeYDL:
    def __init__(self, options):
        self.options = options

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False

    def extract_info(self, url, download=False):
        return dict(FAKE_INFO)

    def download(self, urls):
        job_dir = Path(os.environ["MS10_DATA_DIR"])
        out = job_dir / "last" / "Test video.mp4"
        out.parent.mkdir(parents=True, exist_ok=True)
        hooks = self.options.get("progress_hooks", [])
        for hook in hooks:
            hook({"status": "downloading", "total_bytes": 1000, "downloaded_bytes": 500,
                  "speed": 100.0, "eta": 5})
        out.write_bytes(bytes(range(256)) * 4)
        for hook in hooks:
            hook({"status": "finished"})


@pytest.fixture()
def client(monkeypatch, tmp_path):
    monkeypatch.setenv("MS10_DATA_DIR", str(tmp_path))
    monkeypatch.setattr(main, "DATA_DIR", tmp_path)
    monkeypatch.setattr(main.yt_dlp, "YoutubeDL", FakeYDL)
    with main.JOBS_LOCK:
        main.JOBS.clear()
    return TestClient(main.app)


def test_health(client):
    response = client.get("/api/health")
    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "ok"
    assert body["ytdlp_version"]


def test_resolve_maps_formats(client):
    response = client.post("/api/resolve", json={"url": "https://www.youtube.com/watch?v=abc"})
    assert response.status_code == 200
    body = response.json()
    assert body["title"] == "Test video"
    assert body["platform"] == "Youtube"
    assert body["duration_seconds"] == 125
    labels = {f["label"] for f in body["formats"]}
    assert labels == {"1080p", "720p", "128kbps"}
    by_label = {f["label"]: f for f in body["formats"]}
    assert by_label["1080p"]["needs_merge"] is True
    assert by_label["720p"]["has_audio"] is True
    assert by_label["128kbps"]["kind"] == "audio"


def test_resolve_rejects_bad_url(client):
    response = client.post("/api/resolve", json={"url": "not-a-url"})
    assert response.status_code == 422


def test_job_lifecycle_and_range_download(client, monkeypatch):
    # Redirect the fake's output into the per-job directory the server creates.
    def run_inline(job):
        out = Path(os.environ["MS10_DATA_DIR"]) / job.id / "Test video.mp4"
        out.parent.mkdir(parents=True, exist_ok=True)
        job.state = "running"
        job.progress = 0.5
        out.write_bytes(bytes(range(256)) * 4)
        job.path = out
        job.filename = out.name
        job.size_bytes = out.stat().st_size
        job.state = "completed"
        job.progress = 1.0
        job.finished_at = 1.0

    class InlineThread:
        def __init__(self, target, args=(), daemon=None):
            self._target = target
            self._args = args

        def start(self):
            self._target(*self._args)

    monkeypatch.setattr(main, "_run_job", run_inline)
    monkeypatch.setattr(main.threading, "Thread", InlineThread)

    created = client.post("/api/jobs", json={"url": "https://x.test/v", "format_id": "22"})
    assert created.status_code == 201
    job_id = created.json()["job_id"]

    status = client.get(f"/api/jobs/{job_id}")
    assert status.status_code == 200
    assert status.json()["state"] == "completed"
    assert status.json()["size_bytes"] == 1024

    full = client.get(f"/api/jobs/{job_id}/file")
    assert full.status_code == 200
    assert len(full.content) == 1024
    assert full.headers["Accept-Ranges"] == "bytes"

    part = client.get(f"/api/jobs/{job_id}/file", headers={"Range": "bytes=512-"})
    assert part.status_code == 206
    assert part.headers["Content-Range"] == "bytes 512-1023/1024"
    assert len(part.content) == 512
    assert part.content == full.content[512:]


def test_cancel_and_unknown_job(client):
    assert client.get("/api/jobs/nope").status_code == 404
    assert client.delete("/api/jobs/nope").status_code == 404


def test_api_key_enforced(monkeypatch, client):
    monkeypatch.setattr(main, "API_KEY", "secret")
    assert client.get("/api/health").status_code == 200  # health stays open
    assert client.post("/api/resolve", json={"url": "https://x.test"}).status_code == 401
    assert client.post(
        "/api/resolve", json={"url": "https://x.test"}, headers={"X-Api-Key": "secret"}
    ).status_code == 200
