"""Talk to Ollama on this PC. No third-party packages.

Ollama is the program that runs the model. The app downloads a model file
through Ollama, then asks Ollama for the story text.
"""

import json
import urllib.error
import urllib.request

BASE = "http://127.0.0.1:11434"


class ModelError(Exception):
    """A runtime problem the page can show."""


def _request(path, body=None, timeout=5):
    data = None if body is None else json.dumps(body).encode("utf-8")
    req = urllib.request.Request(BASE + path, data, {"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as res:
            return json.loads(res.read() or b"{}")
    except urllib.error.HTTPError as err:
        raise ModelError("Ollama answered with HTTP %d." % err.code) from err
    except (urllib.error.URLError, OSError) as err:
        raise ModelError("Ollama is not running. Start it, then try again.") from err


def tags():
    """Names of the model files that are already on this PC."""
    data = _request("/api/tags")
    return [model.get("name", "") for model in data.get("models", [])]


def pull(tag, on_event):
    """Download a model file. on_event gets each progress message."""
    req = urllib.request.Request(
        BASE + "/api/pull",
        json.dumps({"name": tag, "stream": True}).encode("utf-8"),
        {"Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=None) as res:
            for raw in res:
                line = raw.decode("utf-8", "replace").strip()
                if not line:
                    continue
                on_event(json.loads(line))
    except urllib.error.HTTPError as err:
        raise ModelError("Ollama refused the download: HTTP %d." % err.code) from err
    except (urllib.error.URLError, OSError) as err:
        raise ModelError("The download stopped. Is Ollama still running?") from err


def chat(tag, messages, timeout=300):
    """Ask the model for a answer. Returns the text only."""
    body = {
        "model": tag,
        "stream": False,
        "messages": messages,
        "options": {"temperature": 0.8, "num_ctx": 4096},
    }
    data = _request("/api/chat", body, timeout)
    text = ((data.get("message") or {}).get("content") or "").strip()
    if not text:
        raise ModelError("The model sent an empty answer.")
    return text
