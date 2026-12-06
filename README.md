# y2mate
start-colab [https://colab.research.google.com/drive/1wr9lLOMeW7eueSYO9ika83mFxrL-feXz](https://colab.research.google.com/drive/1wr9lLOMeW7eueSYO9ika83mFxrL-feXz)

Here is a detailed, complete `README.md` tailored specifically to your `y2mate` repository, documenting the full architecture and explaining *why* each component (GitHub Pages frontend, Google Colab compute runtime, Google Drive API v3, FFmpeg fast-remuxing, and Cloudflare Named Tunnels) is required and how they fit together.

## namecheap dns setup - example domain
https://ap.www.namecheap.com/domains/domaincontrolpanel/example.com/domain
dns records such as: 
- frank.ns.cloudflare.com
- ulla.ns.cloudflare.com

## cloudflare domain setup - example domain
https://dash.cloudflare.com/id/example.com

## cloudflare tunnel setup - example id
https://dash.cloudflare.com/id/tunnels/id/overview

## enter the id to `https://github.com/igiteam/y2mate/blob/main/Google_Drive_MP3_MP4_Downloader_API.ipynb`
```
# --- Settings ---
API_SECRET = "very-secret-key"  # Must match the key in your GitHub Pages UI
CF_TUNNEL_TOKEN = ""
PERMANENT_API_URL = "https://yt-api.domain.com"
```

# Y2Mate — Serverless YouTube to Google Drive Downloader

A lightweight, ad-free web application for converting YouTube videos and playlists into **MP3** audio and **QuickTime-compatible MP4** video, automatically saving files to Google Drive and generating shareable direct-download links.

---

## Architecture Overview

Because static web hosts like GitHub Pages cannot run heavy media-processing binaries (`yt-dlp`, `ffmpeg`, `deno`), this project splits responsibilities across four layers:

```text
┌─────────────────────────────┐
│   GitHub Pages (index.html) │  Static frontend UI (zero backend server)
└──────────────┬──────────────┘
               │ HTTPS POST /api/download (x-api-key)
               ▼
┌─────────────────────────────┐
│  Cloudflare Named Tunnel    │  Permanent HTTPS endpoint (yt-api.ofpigi.com)
│  (cloudflared + DNS CNAME)  │  Routes public traffic -> localhost:8000
└──────────────┬──────────────┘
               │ Outbound encrypted tunnel (no open firewall ports)
               ▼
┌─────────────────────────────┐
│   Google Colab Runtime      │  FastAPI + Uvicorn + yt-dlp + FFmpeg
│   (Ephemeral Linux VM)      │  Isolated per-job temp folders (/content/yt_dl_work/<id>)
└──────────────┬──────────────┘
               │ Google Drive API v3 (OAuth2 + MediaFileUpload)
               ▼
┌─────────────────────────────┐
│       Google Drive          │  Persistent cloud storage + public sharing links
│  igi1-project-files/...     │  Stores MP3/MP4 files + public_links.json manifest
└─────────────────────────────┘

```

---

## Why Each Component Is Needed

### 1. Why GitHub Pages for the Frontend (`index.html`)?

* **Zero Hosting Cost & Always Online:** GitHub Pages serves the single-file HTML/CSS/JS interface globally over HTTPS for free, even when the Colab backend is offline.
* **Client-Side State & URL Parameters:** Supports dark/light themes, local storage overrides for API credentials, and automated URL query triggers (e.g., `?url=VIDEO_ID&format=mp3`) without requiring a Node.js build step or server-side rendering.

### 2. Why Google Colab for the Python Backend (`FastAPI` + `yt-dlp` + `FFmpeg`)?

* **Free Compute & High-Speed Bandwidth:** Downloading high-bitrate streams (`yt-dlp`), solving YouTube JavaScript player challenges (`deno`), and muxing/transcoding video (`ffmpeg`) require CPU, RAM, and fast datacenter bandwidth. Google Colab provides an on-demand Ubuntu container with high-speed network throughput at no cost.
* **Asynchronous Background Worker (`FastAPI`):** Web browsers and Cloudflare proxies time out if an HTTP request hangs for several minutes while downloading a large video or playlist. FastAPI immediately returns a `job_id` (`POST /api/download`), processes the media in a background thread (`threading.Thread`), and lets the frontend poll `GET /api/status/{job_id}` every 3.5 seconds.
* **Per-Job Directory Isolation:** Each request writes temporary files to `/content/yt_dl_work/<job_id>/` and deletes the directory in a `finally` block upon completion, allowing multiple browser tabs or users to run simultaneous conversions without file collisions.

### 3. Why the Google Drive API (`googleapiclient`) Instead of Just Saving to `/content/drive`?

Mounting Google Drive (`/content/drive/MyDrive`) lets Python write files to disk, **but filesystem writes alone cannot manage permissions or retrieve file IDs**. Integrating the official **Google Drive API v3** (`build("drive", "v3")`) solves four critical problems:

1. **Programmatic Public Sharing (`permissions().create`):** Automatically applies `{"type": "anyone", "role": "reader"}` to both newly created playlist folders and uploaded media files so links work immediately in any browser without manual sharing clicks.
2. **Direct Download Link Generation:** Retrieves the exact Google Drive `file_id` upon upload completion to construct both a preview URL (`/file/d/<id>/view`) and a direct-download URL (`/uc?export=download&confirm=t&id=<id>`).
3. **Resumable Chunked Uploads (`MediaFileUpload`):** Uploads large MP4 files in 8 MB chunks with progress tracking and automatic retry handling, avoiding FUSE mount stalls that frequently occur when copying large files to `/content/drive`.
4. **Structured Playlist Folders & JSON Manifest:** Automatically creates subfolders per playlist inside `MyDrive/igi1-project-files/youtube_download/` and maintains a thread-safe `public_links.json` index of every converted file.

### 4. Why Native H.264 Fast-Remuxing (`convert_to_quicktime_mp4`)?

* **Avoiding Slow CPU Re-Encoding:** By default, `yt-dlp` often downloads VP9/WebM video streams that macOS QuickTime and iOS Safari cannot play natively. Re-encoding a 1080p/1440p video from scratch with `libx264` on Colab's 2 CPU cores takes 15–40 minutes.
* **1-Second Remux Strategy:** When `upscale_mode == "none"`, the backend instructs `yt-dlp` to prefer YouTube's native H.264 (`avc1`) + AAC (`mp4a`) streams and runs `ffmpeg -c copy -movflags +faststart`. This repackages the container for instant QuickTime/mobile streaming in **~1 second** with zero quality loss, reserving full `libx264` (`-preset veryfast`) encoding only when resolution upscaling (`1080p`, `4k`, `2x`, `ai_smooth`) is explicitly requested.

### 5. Why a Cloudflare Named Tunnel (`yt-api.ofpigi.com`)?

* **Colab Has No Static IP Address:** Google Colab containers run inside Google's private network without public inbound ports, and every new Colab session starts with a clean slate (cold start).
* **Why Quick Tunnels (`*.trycloudflare.com`) Were Replaced:** Free Cloudflare Quick Tunnels generate a brand-new random subdomain on every Colab restart, forcing you to manually copy and paste the new URL into the frontend every time.
* **Permanent Domain Routing:** Using a **Cloudflare Named Tunnel** (`cloudflared tunnel run --token ...`) paired with a domain (`ofpigi.com`) creates an outbound-only encrypted connection from Colab to Cloudflare's edge network and maps a fixed `CNAME` record (`https://yt-api.ofpigi.com` → `http://localhost:8000`). The frontend points to `https://yt-api.ofpigi.com` permanently—you only press **Play (▶)** in Colab to bring the API online.

---

## Setup Guide

### Step 1: Google Drive & Colab Backend

1. Open your notebook in **Google Colab** (`Google_Drive_MP3_MP4_Downloader.ipynb`).
2. *(Recommended)* Store your Cloudflare Tunnel token securely in Colab's **Secrets** panel (key icon in the left sidebar) as `CF_TUNNEL_TOKEN`, or paste it directly into the `CF_TUNNEL_TOKEN` variable in the script.
3. Click **Run (▶)** and approve the Google Drive OAuth authentication prompt.
4. Once `✅ Live Permanent Colab API URL: https://yt-api.ofpigi.com` appears, the backend is ready.

> **Note on Colab Session Lifetimes:** Free Google Colab runtimes remain active for up to **12 hours** while the browser tab stays open, or disconnect after **30–90 minutes** of browser inactivity. Simply re-run the cell whenever you start a new session; the URL will remain `https://yt-api.ofpigi.com`.

### Step 2: Cloudflare Tunnel & DNS (`ofpigi.com`)

1. Point your domain's nameservers at your registrar (Namecheap) to Cloudflare's nameservers.
2. In Cloudflare **Networking → Tunnels**, create a `cloudflared` tunnel (`colab-yt-api`).
3. Add a **Published Application** route:
* **Subdomain:** `yt-api`
* **Domain:** `ofpigi.com`
* **Service:** `http://localhost:8000`


4. Copy the tunnel token (`eyJhIjoi...`) into your Colab script.

### Step 3: Frontend Configuration (`index.html`)

The frontend defaults to:

* **API URL:** `https://yt-api.ofpigi.com`
* **API Secret Key:** `igi1-secret-key`

To override these temporarily or on another endpoint, click **Colab API ⚙** in the top navigation bar or pass query parameters in the URL:

```text
[https://igiteam.github.io/y2mate/?api=https://yt-api.ofpigi.com&key=igi1-secret-key](https://igiteam.github.io/y2mate/?api=https://yt-api.ofpigi.com&key=igi1-secret-key)

```

---

## URL Query Parameters (Auto-Download)

You can trigger conversions directly via URL parameters:

| Parameter | Values | Example |
| --- | --- | --- |
| `url` or `id` | Full YouTube URL, playlist URL, or 11-char video ID | `?url=dQw4w9WgXcQ` |
| `format` | `mp4`, `mp3`, `both` | `?url=dQw4w9WgXcQ&format=mp3` |
| `quality` / `q` | `none`, `720p`, `1080p`, `4k`, `2x`, `4x`, `ai_smooth` | `?url=dQw4w9WgXcQ&format=mp4&quality=1080p` |
| `api` | Custom backend base URL | `?api=https://yt-api.ofpigi.com` |
| `key` | Custom `x-api-key` header secret | `?key=igi1-secret-key` |

---

## API Reference

All endpoints require the `x-api-key` header matching `API_SECRET`.

### `POST /api/download`

Queues a new video or playlist download job.

**Request Body:**

```json
{
  "url": "[https://www.youtube.com/watch?v=dQw4w9WgXcQ](https://www.youtube.com/watch?v=dQw4w9WgXcQ)",
  "formats": ["mp3", "mp4"],
  "quicktime_mp4": true,
  "upscale_mode": "none"
}

```

**Response:**

```json
{
  "id": "a1b2c3d4",
  "status": "queued",
  "message": "Queued...",
  "results": []
}

```

### `GET /api/status/{job_id}`

Polls job progress (`queued` → `running` → `completed` | `failed`) and returns Google Drive links once finished:

```json
{
  "id": "a1b2c3d4",
  "status": "completed",
  "message": "Done! Saved 2 file(s) to igi1-project-files/youtube_download.",
  "results": [
    {
      "playlist": null,
      "format": "mp4",
      "source_url": "[https://www.youtube.com/watch?v=dQw4w9WgXcQ](https://www.youtube.com/watch?v=dQw4w9WgXcQ)",
      "filename": "Video Title.mp4",
      "drive_view_link": "[https://drive.google.com/file/d/.../view?usp=sharing](https://drive.google.com/file/d/.../view?usp=sharing)",
      "direct_download_link": "[https://drive.google.com/uc?export=download&confirm=t&id=](https://drive.google.com/uc?export=download&confirm=t&id=)..."
    }
  ]
}

```
