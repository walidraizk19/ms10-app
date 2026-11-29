"""MS10 extraction server.

Companion service for the MS10 app: resolves video links with yt-dlp,
prepares downloads as background jobs and serves the finished files with
HTTP Range support so the app can pause and resume.
"""

from __future__ import annotations

import os
import re
import threading
import time
import uuid
from collections import defaultdict, deque
from pathlib import Path
from typing import Any, Optional

from urllib.parse import quote

import yt_dlp
from fastapi import Depends, FastAPI, Header, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, StreamingResponse
from pydantic import BaseModel

VERSION = "1.0.0"
CHUNK = 256 * 1024

DATA_DIR = Path(os.environ.get("MS10_DATA_DIR", "./ms10_data")).resolve()
DATA_DIR.mkdir(parents=True, exist_ok=True)
API_KEY = os.environ.get("MS10_API_KEY", "").strip()
JOB_TTL_SECONDS = int(os.environ.get("MS10_JOB_TTL", "3600"))

app = FastAPI(title="MS10 Server", version=VERSION)

# The web preview calls the API from a browser, so CORS must be open.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


# --------------------------------------------------------------------------
# Auth
# --------------------------------------------------------------------------

def require_key(x_api_key: Optional[str] = Header(default=None)) -> None:
    if API_KEY and x_api_key != API_KEY:
        raise HTTPException(status_code=401, detail="Invalid or missing API key")


# --------------------------------------------------------------------------
# Models
# --------------------------------------------------------------------------

class ResolveRequest(BaseModel):
    url: str


class JobRequest(BaseModel):
    url: str
    format_id: str
    audio_only: bool = False


class Job:
    def __init__(self, url: str, format_id: str, audio_only: bool) -> None:
        self.id = uuid.uuid4().hex[:12]
        self.url = url
        self.format_id = format_id
        self.audio_only = audio_only
        self.state = "queued"  # queued | running | completed | failed | canceled
        self.progress = 0.0
        self.speed_bps: Optional[float] = None
        self.eta_seconds: Optional[int] = None
        self.error: Optional[str] = None
        self.path: Optional[Path] = None
        self.filename: Optional[str] = None
        self.size_bytes: Optional[int] = None
        self.created_at = time.time()
        self.finished_at: Optional[float] = None
        self.thread: Optional[threading.Thread] = None

    def to_json(self) -> dict[str, Any]:
        return {
            "job_id": self.id,
            "state": self.state,
            "progress": round(self.progress, 4),
            "speed_bps": self.speed_bps,
            "eta_seconds": self.eta_seconds,
            "filename": self.filename,
            "size_bytes": self.size_bytes,
            "error": self.error,
        }


JOBS: dict[str, Job] = {}
JOBS_LOCK = threading.Lock()

# --------------------------------------------------------------------------
# Bounded access: this demo is public, so keep abuse unattractive.
# Per-IP rate limits + a global concurrency cap + a per-file size cap.
# --------------------------------------------------------------------------

RATE_RESOLVE = (10, 60)      # 10 resolves per minute per IP
RATE_JOB = (5, 3600)         # 5 jobs per hour per IP
MAX_CONCURRENT_JOBS = 2
MAX_JOB_BYTES = 2 * 1024 ** 3  # 2 GB per prepared file

_CALLS: dict[str, deque] = defaultdict(deque)
_CALLS_LOCK = threading.Lock()


def rate_limit(bucket: str, request: Request, limit: int, window: int) -> None:
    ip = request.client.host if request.client else "unknown"
    now = time.time()
    with _CALLS_LOCK:
        calls = _CALLS[f"{bucket}:{ip}"]
        while calls and now - calls[0] > window:
            calls.popleft()
        if len(calls) >= limit:
            raise HTTPException(status_code=429, detail="Too many requests, try again later")
        calls.append(now)


# --------------------------------------------------------------------------
# yt-dlp helpers
# --------------------------------------------------------------------------

def _platform_name(extractor: str) -> str:
    name = re.split(r"[:.]", extractor or "")[0].strip()
    return name or "web"


def _format_entry(fmt: dict[str, Any]) -> Optional[dict[str, Any]]:
    format_id = fmt.get("format_id")
    if not format_id:
        return None
    vcodec = fmt.get("vcodec")
    acodec = fmt.get("acodec")
    ext = fmt.get("ext") or ""
    if vcodec is None and acodec is None:
        # Generic extractor (direct file): decide by extension.
        is_video = ext in ("mp4", "webm", "mkv", "mov", "avi")
        is_audio_only = not is_video and ext in ("m4a", "mp3", "aac", "ogg", "opus", "flac")
        has_audio = is_video
    else:
        is_video = (vcodec or "none") != "none"
        is_audio_only = not is_video and (acodec or "none") != "none"
        has_audio = (acodec or "none") != "none"
    if not is_video and not is_audio_only:
        return None
    height = fmt.get("height")
    size = fmt.get("filesize") or fmt.get("filesize_approx")
    if is_video:
        if height:
            label = f"{height}p"
        else:
            fid = str(format_id).lower()
            note = (fmt.get("format_note") or "").strip()
            if fid in ("hd", "high") or "hd" in fid:
                label = "HD"
            elif fid in ("sd", "low") or "sd" in fid:
                label = "SD"
            elif note and note.lower() != "watermark":
                label = note
            elif "watermark" in fid or note.lower() == "watermark":
                label = "HD" if (fmt.get("width") or 0) >= 1280 else "SD"
            else:
                label = "HD" if (fmt.get("width") or 0) >= 1280 else "SD"
    else:
        abr = fmt.get("abr")
        label = f"{int(abr)}kbps" if abr else "audio"
    return {
        "format_id": str(format_id),
        "label": label,
        "ext": fmt.get("ext") or ("mp4" if is_video else "m4a"),
        "kind": "video" if is_video else "audio",
        "height": height,
        "has_audio": has_audio,
        "needs_merge": is_video and not has_audio,
        "filesize_bytes": int(size) if size else None,
        "bitrate_kbps": int(fmt["abr"]) if is_audio_only and fmt.get("abr") else None,
    }


# YouTube bot-check workaround: prefer embed/VR clients, which are less
# aggressively blocked from datacenter IPs than the default web client.
YDL_EXTRACTOR_ARGS = {"youtube": {"player_client": ["tv", "mweb", "ios", "default"]}}


def resolve_media(url: str) -> dict[str, Any]:
    options = {
        "quiet": True,
        "noprogress": True,
        "no_warnings": True,
        "noplaylist": True,
        "skip_download": True,
        "extractor_args": YDL_EXTRACTOR_ARGS,
    }
    try:
        with yt_dlp.YoutubeDL(options) as ydl:
            info = ydl.extract_info(url, download=False)
    except yt_dlp.utils.DownloadError as error:
        message = str(error)
        if "Unsupported URL" in message:
            raise HTTPException(status_code=422, detail="This link is not supported")
        raise HTTPException(status_code=422, detail="Could not read this link")
    if not info:
        raise HTTPException(status_code=422, detail="Could not read this link")

    formats = []
    seen: set[tuple[str, str]] = set()
    for fmt in info.get("formats") or []:
        entry = _format_entry(fmt)
        if entry is None:
            continue
        key = (entry["label"], entry["kind"])
        if key in seen:
            continue
        seen.add(key)
        formats.append(entry)

    def sort_key(entry: dict[str, Any]) -> int:
        return entry.get("height") or entry.get("bitrate_kbps") or 0

    formats.sort(key=sort_key, reverse=True)

    return {
        "url": url,
        "title": info.get("title") or "video",
        "uploader": info.get("uploader") or info.get("channel"),
        "platform": _platform_name(info.get("extractor_key") or info.get("extractor") or "web"),
        "duration_seconds": int(info["duration"]) if info.get("duration") else None,
        "thumbnail": info.get("thumbnail"),
        "formats": formats,
    }


def _progress_hook(job: Job):
    def hook(status: dict[str, Any]) -> None:
        with JOBS_LOCK:
            if job.state == "canceled":
                raise yt_dlp.utils.DownloadError("canceled")
            if (status.get("downloaded_bytes") or 0) > MAX_JOB_BYTES:
                raise yt_dlp.utils.DownloadError("File exceeds the 2 GB limit")
            if status.get("status") == "downloading":
                job.state = "running"
                total = status.get("total_bytes") or status.get("total_bytes_estimate")
                downloaded = status.get("downloaded_bytes") or 0
                if total:
                    job.progress = min(0.999, downloaded / total)
                    job.size_bytes = int(total)
                speed = status.get("speed")
                job.speed_bps = float(speed) if speed else None
                eta = status.get("eta")
                job.eta_seconds = int(eta) if eta else None
            elif status.get("status") == "finished":
                job.progress = 1.0
    return hook


def _run_job(job: Job) -> None:
    out_dir = DATA_DIR / job.id
    out_dir.mkdir(parents=True, exist_ok=True)
    template = str(out_dir / "%(title).80s.%(ext)s")
    options: dict[str, Any] = {
        "quiet": True,
        "noprogress": True,
        "no_warnings": True,
        "noplaylist": True,
        "outtmpl": template,
        "extractor_args": YDL_EXTRACTOR_ARGS,
        "progress_hooks": [_progress_hook(job)],
        "merge_output_format": "mp4",
    }
    if job.audio_only:
        options["format"] = job.format_id
        options["postprocessors"] = [{
            "key": "FFmpegExtractAudio",
            "preferredcodec": "mp3",
            "preferredquality": "192",
        }]
    else:
        options["format"] = f"{job.format_id}+bestaudio/{job.format_id}/best"
    try:
        with yt_dlp.YoutubeDL(options) as ydl:
            ydl.download([job.url])
    except Exception as error:  # yt-dlp raises many shapes
        with JOBS_LOCK:
            if job.state != "canceled":
                job.state = "failed"
                job.error = str(error)[:400]
            job.finished_at = time.time()
        return

    files = [p for p in out_dir.iterdir() if p.is_file() and p.suffix != ".part"]
    with JOBS_LOCK:
        if files:
            best = max(files, key=lambda p: p.stat().st_size)
            job.path = best
            job.filename = best.name
            job.size_bytes = best.stat().st_size
            job.state = "completed"
            job.progress = 1.0
        else:
            job.state = "failed"
            job.error = "No file was produced"
        job.finished_at = time.time()


def _sweeper() -> None:
    while True:
        time.sleep(300)
        now = time.time()
        with JOBS_LOCK:
            expired = [
                jid for jid, job in JOBS.items()
                if job.finished_at and now - job.finished_at > JOB_TTL_SECONDS
            ]
            for jid in expired:
                job = JOBS.pop(jid)
                if job.path and job.path.exists():
                    try:
                        job.path.unlink()
                        job.path.parent.rmdir()
                    except OSError:
                        pass


threading.Thread(target=_sweeper, daemon=True).start()


# --------------------------------------------------------------------------
# Routes
# --------------------------------------------------------------------------

@app.get("/api/health")
def health() -> dict[str, Any]:
    return {"status": "ok", "version": VERSION, "ytdlp_version": yt_dlp.version.__version__}


@app.post("/api/resolve", dependencies=[Depends(require_key)])
def resolve(body: ResolveRequest, request: Request) -> dict[str, Any]:
    rate_limit("resolve", request, *RATE_RESOLVE)
    url = body.url.strip()
    if not url.startswith(("http://", "https://")):
        raise HTTPException(status_code=422, detail="Invalid URL")
    return resolve_media(url)


@app.post("/api/jobs", status_code=201, dependencies=[Depends(require_key)])
def create_job(body: JobRequest, request: Request) -> dict[str, Any]:
    rate_limit("job", request, *RATE_JOB)
    with JOBS_LOCK:
        busy = sum(1 for j in JOBS.values() if j.state in ("queued", "running"))
    if busy >= MAX_CONCURRENT_JOBS:
        raise HTTPException(status_code=429, detail="Server is busy, try again shortly")
    job = Job(body.url.strip(), body.format_id.strip(), body.audio_only)
    with JOBS_LOCK:
        JOBS[job.id] = job
    worker = threading.Thread(target=_run_job, args=(job,), daemon=True)
    job.thread = worker
    worker.start()
    return job.to_json()


@app.get("/api/jobs/{job_id}", dependencies=[Depends(require_key)])
def job_status(job_id: str) -> dict[str, Any]:
    job = JOBS.get(job_id)
    if job is None:
        raise HTTPException(status_code=404, detail="Unknown job")
    return job.to_json()


@app.delete("/api/jobs/{job_id}", dependencies=[Depends(require_key)])
def cancel_job(job_id: str) -> dict[str, Any]:
    job = JOBS.get(job_id)
    if job is None:
        raise HTTPException(status_code=404, detail="Unknown job")
    with JOBS_LOCK:
        if job.state in ("queued", "running"):
            job.state = "canceled"
            job.finished_at = time.time()
    return {"canceled": True}


def _parse_range(header: Optional[str], size: int) -> tuple[int, int, bool]:
    if not header or not header.startswith("bytes="):
        return 0, size - 1, False
    try:
        start_s, _, end_s = header[6:].partition("-")
        start = int(start_s) if start_s else 0
        end = int(end_s) if end_s else size - 1
        end = min(end, size - 1)
        if start > end:
            return 0, size - 1, False
        return start, end, True
    except ValueError:
        return 0, size - 1, False


@app.get("/api/jobs/{job_id}/file", dependencies=[Depends(require_key)])
def job_file(job_id: str, request: Request) -> Any:
    job = JOBS.get(job_id)
    if job is None:
        raise HTTPException(status_code=404, detail="Unknown job")
    if job.state != "completed" or job.path is None or not job.path.exists():
        raise HTTPException(status_code=409, detail="File is not ready")

    size = job.path.stat().st_size
    start, end, ranged = _parse_range(request.headers.get("range"), size)
    length = end - start + 1

    def stream() -> Any:
        with open(job.path, "rb") as handle:
            handle.seek(start)
            remaining = length
            while remaining > 0:
                chunk = handle.read(min(CHUNK, remaining))
                if not chunk:
                    break
                remaining -= len(chunk)
                yield chunk

    ascii_name = re.sub(r'[^\x20-\x7e]', '_', job.filename or 'video') or 'video'
    utf8_name = quote(job.filename or 'video')
    headers = {
        "Accept-Ranges": "bytes",
        "Content-Length": str(length),
        "Content-Disposition": f"attachment; filename=\"{ascii_name}\"; filename*=UTF-8''{utf8_name}",
    }
    if ranged:
        headers["Content-Range"] = f"bytes {start}-{end}/{size}"
    return StreamingResponse(
        stream(),
        status_code=206 if ranged else 200,
        media_type="application/octet-stream",
        headers=headers,
    )


@app.exception_handler(Exception)
async def unhandled(request: Request, error: Exception) -> JSONResponse:
    if isinstance(error, HTTPException):
        raise error
    return JSONResponse(status_code=500, content={"detail": str(error)[:300]})
