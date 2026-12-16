"""
BazarSetu V3.0 - Kaggle API Server & Tunnel Launcher
Exposes the Dual-T4 FastAPI backend to Amar's Flutter application over a secure public HTTPS tunnel.

Supports:
  1. Cloudflare Tunnel (Default - 100% Free, No token or signup required)
  2. ngrok (Optional via --ngrok_token)
"""

from __future__ import annotations
import argparse
import logging
import os
import re
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path
import urllib.request

# Ensure project root is in sys.path
PROJECT_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PROJECT_ROOT))

# Suppress noisy HTTP/HF telemetry chatter in Kaggle cell logs before importing ML libs
os.environ.setdefault("HF_HUB_DISABLE_TELEMETRY", "1")
os.environ.setdefault("TOKENIZERS_PARALLELISM", "false")

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
for _noisy_logger in ("httpx", "httpcore", "urllib3", "numexpr"):
    logging.getLogger(_noisy_logger).setLevel(logging.WARNING)
logger = logging.getLogger("BazarSetu.KaggleTunnel")

HEARTBEAT_INTERVAL_SECONDS = 300
CLOUDFLARED_STARTUP_TIMEOUT_SECONDS = 40
_TUNNEL_URL_PATTERN = re.compile(r"https://[a-zA-Z0-9-]+\.trycloudflare\.com")

def download_cloudflared() -> Path:
    """Downloads standalone cloudflared binary if not present."""
    cf_path = Path("/tmp/cloudflared") if os.path.exists("/tmp") else PROJECT_ROOT / "cloudflared"
    if cf_path.exists() and os.access(cf_path, os.X_OK):
        return cf_path

    logger.info("Downloading Cloudflared tunnel binary (standalone Linux x86_64)...")
    url = "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64"
    try:
        urllib.request.urlretrieve(url, cf_path)
        cf_path.chmod(0o755)
        logger.info("Cloudflared downloaded successfully.")
        return cf_path
    except Exception as e:
        logger.error(f"Failed to download cloudflared: {e}")
        raise

def start_uvicorn(port: int = 8000):
    """Starts the Uvicorn ASGI server hosting System 1 & BPP API."""
    import uvicorn
    from api.server import app
    logger.info(f"Starting FastAPI server on 0.0.0.0:{port}...")
    uvicorn.run(app, host="0.0.0.0", port=port, log_level="info")

def _drain_tunnel_output(
    process: subprocess.Popen,
    url_found_event: threading.Event,
    url_holder: dict,
) -> None:
    """Continuously drain cloudflared stdout/stderr so the OS pipe buffer never fills and deadlocks."""
    if process.stdout is None:
        return
    try:
        for line in process.stdout:
            match = _TUNNEL_URL_PATTERN.search(line)
            if match and "url" not in url_holder:
                url_holder["url"] = match.group(0)
                url_found_event.set()
    except Exception as exc:
        logger.debug("cloudflared log reader stopped: %s", exc)


def launch_cloudflare_tunnel(port: int = 8000) -> tuple[str, subprocess.Popen]:
    """Spawns cloudflared tunnel, starts background pipe drainer, and returns (public_url, process)."""
    cf_bin = download_cloudflared()
    logger.info(f"Opening Cloudflare tunnel to http://127.0.0.1:{port}...")

    cmd = [
        str(cf_bin),
        "tunnel",
        "--url",
        f"http://127.0.0.1:{port}",
        "--no-autoupdate",
    ]
    process = subprocess.Popen(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
    )

    url_found_event = threading.Event()
    url_holder: dict = {}
    reader_thread = threading.Thread(
        target=_drain_tunnel_output,
        args=(process, url_found_event, url_holder),
        daemon=True,
    )
    reader_thread.start()

    if not url_found_event.wait(timeout=CLOUDFLARED_STARTUP_TIMEOUT_SECONDS) or "url" not in url_holder:
        process.terminate()
        logger.error("Could not obtain trycloudflare.com tunnel URL.")
        raise RuntimeError("Cloudflare tunnel failed to initialize.")

    return url_holder["url"], process

def launch_ngrok_tunnel(token: str, port: int = 8000) -> str:
    """Spawns ngrok tunnel using pyngrok."""
    try:
        from pyngrok import ngrok
        ngrok.set_auth_token(token)
        tunnel = ngrok.connect(port)
        return tunnel.public_url.replace("http://", "https://")
    except ImportError:
        logger.error("pyngrok is not installed. Run 'pip install pyngrok'.")
        raise

def print_banner(public_url: str, port: int):
    print("\n" + "=" * 70)
    print("  🚀 BAZAARSETU AI BACKEND IS LIVE (SYSTEM 1 + SYSTEM 2) 🚀")
    print("=" * 70)
    print(f" Public HTTPS URL   : {public_url}")
    print(f" Interactive Docs   : {public_url}/docs")
    print(f" Health Check       : {public_url}/health")
    print(f" BPP Upload Bridge  : {public_url}/api/v1/bpp/upload-image")
    print(f" BPP Studio Image   : {public_url}/api/v1/bpp/studio-image")
    print(f" BPP SAM 2 Refine   : {public_url}/api/v1/bpp/products/{{product_id}}/refine")
    print(f" System 2 Analyze   : {public_url}/api/v1/system2/analyze")
    print(f" System 2 Status    : {public_url}/api/v1/system2/status/{{product_id}}")
    print(f" System 2 Verify MCQ: {public_url}/api/v1/system2/verify/{{product_id}}")
    print("-" * 70)
    print(" 📱 FLUTTER APP CONFIGURATION (.env or in-app GPU Status Sheet):")
    print(" Paste into project-zerotype/.env (or tap the GPU icon in ExploreScreen):")
    print("-" * 70)
    print(f" KAGGLE_URL={public_url}")
    print(" # Keep BPP_BACKEND_URL=https://project-zerotype-bpp.onrender.com")
    print("=" * 70 + "\n")

def main():
    os.environ.setdefault("SYSTEM2_AUTO_TRIGGER", "1")
    os.environ.setdefault("SYSTEM2_PRELOAD", "1")
    parser = argparse.ArgumentParser(description="BazarSetu V3.0 Kaggle API Tunnel Launcher")
    parser.add_argument("--port", type=int, default=8000, help="Local port for FastAPI server")
    parser.add_argument("--ngrok_token", type=str, default=None, help="Optional ngrok authtoken")
    parser.add_argument("--provider", type=str, choices=["cloudflare", "ngrok"], default="cloudflare")
    args = parser.parse_args()

    # 1. Start Uvicorn in background thread
    server_thread = threading.Thread(target=start_uvicorn, args=(args.port,), daemon=True)
    server_thread.start()

    # Wait for server to bind port
    time.sleep(2.5)

    # 2. Establish Tunnel
    cf_process: subprocess.Popen | None = None
    if args.provider == "ngrok" or args.ngrok_token:
        if not args.ngrok_token:
            logger.error("--ngrok_token is required when using ngrok provider.")
            sys.exit(1)
        public_url = launch_ngrok_tunnel(args.ngrok_token, args.port)
    else:
        public_url, cf_process = launch_cloudflare_tunnel(args.port)

    # 3. Print integration banner
    print_banner(public_url, args.port)

    # 4. Keep alive with tunnel health monitoring and periodic heartbeat
    last_heartbeat = time.time()
    try:
        while True:
            time.sleep(5)
            now = time.time()
            if cf_process is not None and cf_process.poll() is not None:
                logger.warning(
                    "Cloudflare tunnel exited unexpectedly (code=%s). Restarting tunnel...",
                    cf_process.returncode,
                )
                try:
                    public_url, cf_process = launch_cloudflare_tunnel(args.port)
                    print_banner(public_url, args.port)
                except Exception as exc:
                    logger.error("Failed to restart Cloudflare tunnel: %s", exc)
                    time.sleep(10)
            elif now - last_heartbeat >= HEARTBEAT_INTERVAL_SECONDS:
                logger.info("Kaggle API & tunnel heartbeat OK (%s).", public_url)
                last_heartbeat = now
    except KeyboardInterrupt:
        logger.info("Stopping Kaggle API tunnel server...")
    finally:
        if cf_process is not None and cf_process.poll() is None:
            cf_process.terminate()

if __name__ == "__main__":
    main()

