"""Headless test for the DM app. Run: python dm/check.py"""

import io
import json
import os
import shutil
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
import zipfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import fake_dm  # noqa: E402
import model_client  # noqa: E402
import prompts  # noqa: E402
import room  # noqa: E402
import runtime  # noqa: E402
import server  # noqa: E402
import spec  # noqa: E402

passed = 0


def check(name, condition):
    global passed
    if not condition:
        raise SystemExit("FAIL: " + name)
    passed += 1
    print("ok " + name)


# --- suggestion on this PC ---
pick = spec.suggest({"ram_gb": 15.8, "vram_gb": 8.0, "free_disk_gb": 225.0})
check("this PC gets Gemma 4 26B", pick["label"].startswith("Gemma 4 26B"))
check("this PC gets a file Ollama can pull", pick["pull"] is True)
check("this PC is told about the split", "system memory" in pick["note"])

# --- the model chooser ---
rows = spec.options({"ram_gb": 15.8, "vram_gb": 8.0, "free_disk_gb": 225.0})
check("chooser lists all eight files", len(rows) == 8)
check("chooser holds Gemma 4 26B-A4B", any(row["tag"] == "gemma4:26b" for row in rows))
check("chooser holds Gemma 4 12B", any(row["tag"] == "gemma4:12b" for row in rows))
check("chooser holds Gemma 4 E4B", any(row["tag"] == "gemma4:e4b" for row in rows))
gemma12 = [row for row in rows if row["tag"] == "gemma4:12b"][0]
check("Gemma 4 12B fits the card fully", gemma12["fits"] is True and "fits fully" in gemma12["note"])
check("Gemma 4 12B is faster than the split Qwen 4", gemma12["tokens_s"] > rows[1]["tokens_s"])
check("chooser holds the suggested file", pick["tag"] in [row["tag"] for row in rows])
check("chooser marks the 4-bit file too big", [row for row in rows if row["tag"] == "UD-Q4_K_XL"][0]["fits"] is False)
check("chooser marks the chosen file as a fit", [row for row in rows if row["tag"] == pick["tag"]][0]["fits"] is True)
check("chooser always offers the small model", rows[-1]["tag"] == "qwen3:4b" and rows[-1]["fits"] is True)
check("Gemma 4 12B can be downloaded by Ollama", gemma12["pull"] is True)
check("the Qwen 4 files cannot be downloaded by Ollama",
      [row for row in rows if row["tag"] == "UD-Q3_K_XL"][0]["pull"] is False)

# --- speed estimate ---
check("every file has a speed", all(row["tokens_s"] > 0 for row in rows))
check("words per minute follows tokens", all(
    row["words_min"] == int(round(row["tokens_s"] * 0.75 * 60)) for row in rows))
check("small model is faster than the 4-bit Qwen 4", rows[-1]["tokens_s"] > rows[1]["tokens_s"])

wide = spec.options({"ram_gb": 64.0, "vram_gb": 32.0, "free_disk_gb": 900.0})
narrow = spec.options({"ram_gb": 16.0, "vram_gb": 8.0, "free_disk_gb": 900.0})
wide_q4 = [row for row in wide if row["tag"] == "UD-Q4_K_XL"][0]
narrow_q4 = [row for row in narrow if row["tag"] == "UD-Q4_K_XL"][0]
check("a card that holds the file is faster", wide_q4["tokens_s"] > narrow_q4["tokens_s"])
check("CPU only is slow", spec.speed("4-bit", 4.0, 0.0, 4.0e9) < 20.0)
check("the suggestion carries a speed", pick["tokens_s"] > 0)

# --- other PCs ---
big = spec.suggest({"ram_gb": 64.0, "vram_gb": 32.0, "free_disk_gb": 900.0})
check("big PC gets the biggest pullable file", big["tag"] == "gemma4:26b")
check("big PC fits on the card", "fits fully" in big["note"])

mid = spec.suggest({"ram_gb": 12.0, "vram_gb": 4.0, "free_disk_gb": 500.0})
check("small memory gets Gemma 4 12B", mid["tag"] == "gemma4:12b")

low = spec.suggest({"ram_gb": 8.0, "vram_gb": 0.0, "free_disk_gb": 500.0})
check("low PC gets the small model", low["label"].startswith("qwen3:4b"))
check("no card note", "CPU" in low["note"])

full = spec.suggest({"ram_gb": 32.0, "vram_gb": 16.0, "free_disk_gb": 20.0})
check("full disk steps down to a smaller file", full["file_gb"] + 5.0 <= 20.0)
check("full disk still gets a pullable file", full["pull"] is True)

check("no suggestion needs llama.cpp", all(
    spec.suggest({"ram_gb": ram, "vram_gb": vram, "free_disk_gb": 900.0})["pull"] is True
    for ram, vram in [(8.0, 2.0), (16.0, 8.0), (32.0, 16.0), (64.0, 32.0)]))
check("the two-part files stay in the chooser with a warning", all(
    row["pull"] is False for row in rows if row["tag"].startswith("UD-")))

real = spec.read_specs()
check("RAM is read", real["ram_gb"] > 1.0)
check("free disk is read", real["free_disk_gb"] > 1.0)

# --- fake DM ---
three = fake_dm.answer(["Runa", "Bel", "Tam"], ["push the door", "cast light", "watch the stairs"])
check("story names the first hero", "Runa tries: push the door" in three)
check("story names the last hero", "Tam tries: watch the stairs" in three)
check("story has a state line", three.strip().endswith(fake_dm.STATE))

one = fake_dm.answer(["Runa"], [""])
check("one player works", "Runa tries: waits" in one)
check("no heroes still gives a story", len(fake_dm.answer([], []).splitlines()) > 1)

# --- the room ---
game = room.Room("Runa", 2, "gemma4:12b")
host = game.players[0]["token"]
check("room starts with the host", game.snapshot()["players"][0]["host"] is True)
check("room code has four digits", len(game.code) == 4 and game.code.isdigit())

guest = game.join("Bel")
check("join gives a new token", guest != host)
check("join adds the player", len(game.snapshot()["players"]) == 2)
check("room is full at the seat count", game.snapshot()["full"] is True)
try:
    game.join("Tam")
    check("a full room says no", False)
except room.RoomError:
    check("a full room says no", True)

game.action(guest, "cast light")
check("the player is ready after an action", game.snapshot()["players"][1]["ready"] is True)

try:
    game.proceed(guest)
    check("only the host proceeds", False)
except room.RoomError:
    check("only the host proceeds", True)

part = game.proceed(host)
check("proceed writes a story part", "Runa tries" in part and "Bel tries: cast light" in part)
check("proceed makes a turn", game.snapshot()["turn"] == 1)
check("proceed clears the actions", all(p["ready"] is False for p in game.snapshot()["players"]))
check("story keeps the start and the part", game.snapshot()["story"].startswith(room.START))

try:
    game.action("nonsense", "x")
    check("a bad token is refused", False)
except room.RoomError:
    check("a bad token is refused", True)

solo = room.Room("Solo", 1)
check("a solo host starts alone", solo.snapshot()["full"] is True)

# --- the server answers the way the page expects ---
httpd = ThreadingHTTPServer(("127.0.0.1", 0), server.Handler)
threading.Thread(target=httpd.serve_forever, daemon=True).start()
base = "http://127.0.0.1:%d" % httpd.server_address[1]


def post_json(base_url, path, body):
    req = urllib.request.Request(base_url + path, json.dumps(body).encode(),
                                 {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=10) as res:
        return json.loads(res.read())


def get_json(base_url, path):
    with urllib.request.urlopen(base_url + path, timeout=10) as res:
        return json.loads(res.read())


def error_code(base_url, path, body):
    try:
        post_json(base_url, path, body)
        return 0
    except urllib.error.HTTPError as err:
        return err.code


def call(path, body):
    return post_json(base, path, body)


def get(path):
    return get_json(base, path)


def call_error(path, body):
    return error_code(base, path, body)


try:
    with urllib.request.urlopen(base + "/", timeout=10) as res:
        check("page loads", b"Host a game" in res.read())

    specs = get("/specs")
    check("specs endpoint gives a suggestion", "suggestion" in specs)
    check("specs endpoint gives RAM", specs["specs"]["ram_gb"] > 1.0)
    check("specs endpoint gives the chooser", len(specs["options"]) == 8)
    check("specs endpoint gives a join address", specs["url"].startswith("http://"))

    hosted = call("/host", {"name": "Runa", "seats": 2, "model": "gemma4:12b"})
    check("host returns a token", len(hosted["token"]) == 8)
    check("host returns a room", hosted["room"]["seats"] == 2)
    check("host returns a join address", hosted["url"].startswith("http://"))
    host_token = hosted["token"]
    room_code = hosted["room"]["code"]

    check("a wrong code is refused", call_error("/join", {"code": "0000", "name": "X"}) == 404)

    joined = call("/join", {"code": room_code, "name": "Bel"})
    guest_token = joined["token"]
    check("join returns a token", guest_token != host_token)
    check("join shows the host", joined["room"]["players"][0]["host"] is True)

    check("a third player is refused", call_error("/join", {"code": room_code, "name": "Tam"}) == 409)

    after = call("/action", {"token": guest_token, "action": "cast light"})
    check("action marks the player ready", after["room"]["players"][1]["ready"] is True)
    check("action keeps the action private", "cast light" not in after["room"]["story"])

    check("a guest cannot proceed", call_error("/proceed", {"token": guest_token}) == 403)

    done = call("/proceed", {"token": host_token})
    check("proceed gives a new story part", "Bel tries: cast light" in done["room"]["story"])
    check("proceed makes turn 1", done["room"]["turn"] == 1)
    check("host sees itself as host", done["you"]["host"] is True)

    seen = call("/state", {"token": guest_token})
    check("the guest sees the new story", "Bel tries: cast light" in seen["room"]["story"])
    check("the guest is not the host", seen["you"]["host"] is False)
    check("state says the DM is fake", seen["fake"] is True)

    check("a bad token is refused by the server", call_error("/state", {"token": "bad"}) == 403)
finally:
    httpd.shutdown()
    httpd.server_close()

# --- the model runtime, against a stub Ollama (no real model needed) ---
zip_buffer = io.BytesIO()
with zipfile.ZipFile(zip_buffer, "w") as archive:
    archive.writestr("ollama.exe", b"a stand-in program")
    archive.writestr("lib/ollama/readme.txt", b"x")
ZIP_BYTES = zip_buffer.getvalue()


class StubOllama(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _send(self, data):
        body = json.dumps(data).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/api/tags":
            self._send({"models": [{"name": "stub:1b"}]})
            return
        if self.path == "/ollama.zip":
            self.send_response(200)
            self.send_header("Content-Type", "application/zip")
            self.send_header("Content-Length", str(len(ZIP_BYTES)))
            self.end_headers()
            self.wfile.write(ZIP_BYTES)
            return
        self.send_response(404)
        self.end_headers()

    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        self.rfile.read(length)
        if self.path == "/api/pull":
            self.send_response(200)
            self.end_headers()
            for chunk in ({"status": "pulling", "total": 100, "completed": 40},
                          {"status": "pulling", "total": 100, "completed": 100},
                          {"status": "success"}):
                self.wfile.write((json.dumps(chunk) + "\n").encode())
            return
        if self.path == "/api/chat":
            self._send({"message": {"content": "The stub DM speaks."}})
            return
        self.send_response(404)
        self.end_headers()


stub = ThreadingHTTPServer(("127.0.0.1", 0), StubOllama)
threading.Thread(target=stub.serve_forever, daemon=True).start()
model_client.BASE = "http://127.0.0.1:%d" % stub.server_address[1]
try:
    check("tags are read", model_client.tags() == ["stub:1b"])
    check("an installed tag is found", "stub:1b" in model_client.tags())

    events = []
    model_client.pull("stub:1b", events.append)
    check("pull streams progress", bool(events) and any(e.get("completed") == 100 for e in events))
    check("chat returns the text",
          model_client.chat("stub:1b", [{"role": "user", "content": "hi"}]) == "The stub DM speaks.")
    check("the runtime state sees the runtime", server.runtime_state()["ollama"] is True)

    text = prompts.user_message(
        "A cold room.\n\nSTATE: place: the cellar; danger: one goblin; task: find the key",
        [{"name": "Runa", "action": "push the door"}],
    )
    check("prompt keeps the state", "STATE: place: the cellar" in text)
    check("prompt carries the action", "- Runa: push the door" in text)

    live = room.Room("Runa", 2, "stub:1b")
    part = live.proceed(live.players[0]["token"], server.narrator(live))
    check("the model writes the story", "stub DM" in part)
    check("the room says the story is live", live.snapshot()["live"] is True)

    missing = room.Room("Runa", 2, "not:here")
    check("a missing model gives no narrator", server.narrator(missing) is None)
    part = missing.proceed(missing.players[0]["token"], None)
    check("a fake answer still comes", "Runa tries" in part)
    check("that room stays fake", missing.snapshot()["live"] is False)

    server.start_pull("stub:1b")
    for _ in range(40):
        download = server.DOWNLOAD.as_dict()
        if download["state"] != "running":
            break
        time.sleep(0.05)
    check("the download ends", download["state"] == "done")
    check("the download shows 100 percent", download["percent"] == 100)

    # --- getting the Ollama program itself ---
    work = tempfile.mkdtemp(prefix="dm-runtime-")
    old = (runtime.RUNTIME_DIR, runtime.PROGRAM_DIR, runtime.ZIP_PATH, runtime.asset_url)
    runtime.RUNTIME_DIR = work
    runtime.PROGRAM_DIR = os.path.join(work, "ollama")
    runtime.ZIP_PATH = os.path.join(work, "ollama.zip")
    runtime.asset_url = lambda: model_client.BASE + "/ollama.zip"
    try:
        check("no program before the install", runtime.find() == "")
        runtime.install_start()
        for _ in range(200):
            if runtime.INSTALL.state != "running":
                break
            time.sleep(0.05)
        check("the Ollama download ends", runtime.INSTALL.state == "done")
        check("the program lands on disk",
              os.path.isfile(os.path.join(runtime.PROGRAM_DIR, "ollama.exe")))
        check("the zip is removed", not os.path.exists(runtime.ZIP_PATH))
        check("the program is found", runtime.find() == os.path.join(runtime.PROGRAM_DIR, "ollama.exe"))
        check("the status shows the program", runtime.status()["found"] is True)
        check("the status shows a download size", runtime.status()["download_gb"] > 1.0)

        real_find = runtime.find
        runtime.find = lambda: ""
        try:
            runtime.start()
            check("start needs the program", False)
        except RuntimeError:
            check("start needs the program", True)
        finally:
            runtime.find = real_find
    finally:
        runtime.RUNTIME_DIR, runtime.PROGRAM_DIR, runtime.ZIP_PATH, runtime.asset_url = old
        shutil.rmtree(work, ignore_errors=True)

    httpd = ThreadingHTTPServer(("127.0.0.1", 0), server.Handler)
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    live_base = "http://127.0.0.1:%d" % httpd.server_address[1]
    try:
        state = get_json(live_base, "/runtime")
        check("runtime endpoint sees the runtime", state["ollama"] is True)
        check("runtime endpoint lists the model", state["models"] == ["stub:1b"])

        hosted = post_json(live_base, "/host", {"name": "Runa", "seats": 2, "model": "not:here"})
        token = hosted["token"]
        check("a room can start on a missing model", hosted["room"]["live"] is False)
        switched = post_json(live_base, "/model", {"token": token, "model": "stub:1b"})
        check("the host can switch the model", switched["room"]["model"] == "stub:1b")
        done = post_json(live_base, "/proceed", {"token": token})
        check("proceed uses the live model", "stub DM" in done["room"]["story"])
        check("proceed marks the story live", done["room"]["live"] is True)
    finally:
        httpd.shutdown()
        httpd.server_close()
finally:
    stub.shutdown()
    stub.server_close()

print("%d checks ok" % passed)
