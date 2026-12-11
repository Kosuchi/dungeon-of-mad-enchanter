"""Local server: the page, the PC check, and the host/join room.

Host on a local network (the normal case):  python dm/server.py
This PC only:                                python dm/server.py --local
Open:                                        http://127.0.0.1:8765
"""

import json
import os
import socket
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import jobs  # noqa: E402
import model_client  # noqa: E402
import prompts  # noqa: E402
import room  # noqa: E402
import runtime  # noqa: E402
import spec  # noqa: E402

PAGE_DIR = os.path.join(HERE, "page")
FILES = {
    "/": ("index.html", "text/html; charset=utf-8"),
    "/app.js": ("app.js", "text/javascript; charset=utf-8"),
    "/style.css": ("style.css", "text/css; charset=utf-8"),
}
GAME = None  # the one room
DOWNLOAD = jobs.Job()


def runtime_state():
    """What the page needs to know about the model runtime."""
    state = runtime.status()
    try:
        models = model_client.tags()
        state.update({"ollama": True, "models": models, "error": ""})
    except model_client.ModelError as err:
        state.update({"ollama": False, "models": [], "error": str(err)})
    state["download"] = DOWNLOAD.as_dict()
    return state


def narrator(game):
    """A story writer for the room, or None when the model is not ready."""
    if not game.model:
        return None
    try:
        if game.model not in model_client.tags():
            return None
    except model_client.ModelError:
        return None

    def write(players, story):
        return model_client.chat(game.model, [
            {"role": "system", "content": prompts.SYSTEM},
            {"role": "user", "content": prompts.user_message(story, players)},
        ])

    return write


def start_pull(tag):
    """Download a model file in the background."""
    model_client.tags()  # fail fast when Ollama is not running

    def work(job):
        job.status = "starting"

        def on_event(event):
            job.progress(event.get("completed") or 0, event.get("total") or 0)
            if event.get("status"):
                job.status = str(event["status"])[:60]

        model_client.pull(tag, on_event)

    return DOWNLOAD.start(work, tag)


def lan_ip():
    """The address other machines on this network can use. 127.0.0.1 when offline."""
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.connect(("8.8.8.8", 80))
            return sock.getsockname()[0]
    except OSError:
        return "127.0.0.1"


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _send(self, code, body, ctype):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _json(self, data, code=200):
        self._send(code, json.dumps(data).encode("utf-8"), "application/json; charset=utf-8")

    def _body(self):
        length = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(length) or b"{}")

    def _join_url(self):
        return "http://%s:%d" % (lan_ip(), self.server.server_address[1])

    def _room_json(self, game, token):
        player = game.player(token)
        return {
            "room": game.snapshot(),
            "you": {"name": player["name"], "host": player["host"]},
            "fake": True,
        }

    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/runtime":
            self._json(runtime_state())
            return
        if path == "/specs":
            specs = spec.read_specs()
            self._json({
                "specs": specs,
                "suggestion": spec.suggest(specs),
                "options": spec.options(specs),
                "url": self._join_url(),
                "fake": True,
            })
            return
        if path not in FILES:
            self._json({"error": "not found"}, 404)
            return
        name, ctype = FILES[path]
        with open(os.path.join(PAGE_DIR, name), "rb") as handle:
            self._send(200, handle.read(), ctype)

    def do_POST(self):
        global GAME
        path = self.path.split("?")[0]
        try:
            data = self._body()
        except (ValueError, json.JSONDecodeError):
            self._json({"error": "Bad request."}, 400)
            return
        if not isinstance(data, dict):
            self._json({"error": "Bad request."}, 400)
            return

        if path == "/host":
            try:
                seats = int(data.get("seats") or 1)
            except (TypeError, ValueError):
                self._json({"error": "Bad seat count."}, 400)
                return
            GAME = room.Room(str(data.get("name") or "Host"), seats, str(data.get("model") or ""))
            answer = self._room_json(GAME, GAME.players[0]["token"])
            answer["token"] = GAME.players[0]["token"]
            answer["url"] = self._join_url()
            self._json(answer)
            return

        if path == "/join":
            code = str(data.get("code") or "").strip()
            if GAME is None or code != GAME.code:
                self._json({"error": "No room with that code."}, 404)
                return
            try:
                token = GAME.join(str(data.get("name") or ""))
            except room.RoomError as err:
                self._json({"error": str(err)}, 409)
                return
            answer = self._room_json(GAME, token)
            answer["token"] = token
            self._json(answer)
            return

        if path == "/setup":
            action = str(data.get("action") or "")
            try:
                if action == "install":
                    runtime.install_start()
                elif action == "start":
                    runtime.start()
                else:
                    self._json({"error": "Unknown action."}, 400)
                    return
            except RuntimeError as err:
                self._json({"error": str(err), "runtime": runtime_state()}, 409)
                return
            self._json({"runtime": runtime_state()})
            return

        if path == "/pull":
            tag = str(data.get("tag") or "").strip()
            if not tag:
                self._json({"error": "No model chosen."}, 400)
                return
            try:
                self._json({"download": start_pull(tag)})
            except (model_client.ModelError, RuntimeError) as err:
                self._json({"error": str(err)}, 409)
            return

        if GAME is None:
            self._json({"error": "No game yet. Host one first."}, 404)
            return

        token = str(data.get("token") or "")
        try:
            if path == "/state":
                self._json(self._room_json(GAME, token))
                return
            if path == "/action":
                GAME.action(token, str(data.get("action") or ""))
                self._json(self._room_json(GAME, token))
                return
            if path == "/proceed":
                GAME.proceed(token, narrator(GAME))
                self._json(self._room_json(GAME, token))
                return
            if path == "/model":
                GAME.set_model(token, str(data.get("model") or ""))
                self._json(self._room_json(GAME, token))
                return
        except room.RoomError as err:
            self._json({"error": str(err)}, 403)
            return
        self._json({"error": "not found"}, 404)


def port_busy(port):
    """True if a program already answers on this port."""
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=0.5):
            return True
    except OSError:
        return False


def main():
    port = int(os.environ.get("DM_PORT", "8765"))
    if port_busy(port):
        print(f"Port {port} is busy. The app is probably already running.", flush=True)
        print(f"Open http://127.0.0.1:{port}", flush=True)
        print("Close the other window first, or set DM_PORT to another port.", flush=True)
        return
    local = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"Open http://127.0.0.1:{port}", flush=True)
    if "--local" not in sys.argv[1:]:
        address = lan_ip()
        if address != "127.0.0.1":
            try:
                shared = ThreadingHTTPServer((address, port), Handler)
            except OSError as err:
                print(f"Other players cannot join: {err}", flush=True)
            else:
                threading.Thread(target=shared.serve_forever, daemon=True).start()
                print(f"Others on this network open http://{address}:{port}", flush=True)
    try:
        local.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        local.server_close()


if __name__ == "__main__":
    main()
