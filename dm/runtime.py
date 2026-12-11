"""Get, start and check the Ollama program.

Everything stays inside dm/runtime. No administrator rights are needed.
The program is the standalone Windows zip from the Ollama GitHub release.
"""

import json
import os
import shutil
import subprocess
import time
import urllib.request
import zipfile

import jobs
import model_client

HERE = os.path.dirname(os.path.abspath(__file__))
RUNTIME_DIR = os.path.join(HERE, "runtime")
PROGRAM_DIR = os.path.join(RUNTIME_DIR, "ollama")
ZIP_PATH = os.path.join(RUNTIME_DIR, "ollama-windows-amd64.zip")

RELEASE_API = "https://api.github.com/repos/ollama/ollama/releases/latest"
ASSET_NAME = "ollama-windows-amd64.zip"
DOWNLOAD_GB = 1.7

INSTALL = jobs.Job()
PROCESS = None


def find():
    """The full path to ollama.exe, or an empty string."""
    local = os.path.join(PROGRAM_DIR, "ollama.exe")
    if os.path.isfile(local):
        return local
    found = shutil.which("ollama")
    if found:
        return found
    home = os.environ.get("LOCALAPPDATA", "")
    if home:
        inside = os.path.join(home, "Programs", "Ollama", "ollama.exe")
        if os.path.isfile(inside):
            return inside
    return ""


def asset_url():
    """The download link of the newest Windows zip."""
    req = urllib.request.Request(RELEASE_API, headers={"User-Agent": "dungeon-master-app"})
    with urllib.request.urlopen(req, timeout=30) as res:
        data = json.loads(res.read())
    for asset in data.get("assets", []):
        if asset.get("name") == ASSET_NAME:
            return asset["browser_download_url"]
    raise RuntimeError("The newest Ollama release has no Windows zip.")


def _download(url, path, job):
    req = urllib.request.Request(url, headers={"User-Agent": "dungeon-master-app"})
    with urllib.request.urlopen(req, timeout=60) as res:
        total = int(res.headers.get("Content-Length") or 0)
        done = 0
        with open(path, "wb") as out:
            while True:
                chunk = res.read(1024 * 512)
                if not chunk:
                    break
                out.write(chunk)
                done += len(chunk)
                job.progress(done, total)


def install_start():
    """Download and unpack Ollama in the background."""

    def work(job):
        url = asset_url()
        os.makedirs(RUNTIME_DIR, exist_ok=True)
        _download(url, ZIP_PATH, job)
        os.makedirs(PROGRAM_DIR, exist_ok=True)
        with zipfile.ZipFile(ZIP_PATH) as archive:
            archive.extractall(PROGRAM_DIR)
        os.remove(ZIP_PATH)

    return INSTALL.start(work)


def api_up():
    """True when the Ollama server answers."""
    try:
        model_client.tags()
        return True
    except model_client.ModelError:
        return False


def start():
    """Run `ollama serve` and wait until it answers."""
    exe = find()
    if not exe:
        raise RuntimeError("Ollama is not installed yet.")
    if api_up():
        return True
    global PROCESS
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    PROCESS = subprocess.Popen(
        [exe, "serve"],
        cwd=os.path.dirname(exe) or None,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        creationflags=flags,
    )
    for _ in range(40):
        if api_up():
            return True
        time.sleep(0.5)
    raise RuntimeError("Ollama did not answer after 20 seconds.")


def status():
    exe = find()
    return {
        "found": bool(exe),
        "path": exe,
        "install": INSTALL.as_dict(),
        "download_gb": DOWNLOAD_GB,
    }
