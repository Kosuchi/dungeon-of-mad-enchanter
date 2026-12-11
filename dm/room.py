"""One game room, kept in memory. No model, no HTML.

The host opens the room. Players join with the code. Each player sends one
action, and only the host can press Proceed.
"""

import random

import fake_dm

MAX_PLAYERS = 3
START = "The cellar is cold. Water covers the floor. Nobody has moved yet."


class RoomError(Exception):
    """A room problem the page can show."""


class Room:
    def __init__(self, host_name, seats, model=""):
        self.code = "%04d" % random.randint(1000, 9999)
        self.seats = max(1, min(MAX_PLAYERS, int(seats)))
        self.model = model
        self.turn = 0
        self.live = False
        self.error = ""
        self.story = [START]
        self.players = [self._entry(host_name, host=True)]

    @staticmethod
    def _entry(name, host=False):
        name = (name or "").strip()[:20] or ("Host" if host else "Hero")
        return {
            "token": "%08x" % random.getrandbits(32),
            "name": name,
            "action": "",
            "host": host,
        }

    def player(self, token):
        for player in self.players:
            if player["token"] == token:
                return player
        raise RoomError("Unknown player. Join again.")

    def join(self, name):
        if len(self.players) >= self.seats:
            raise RoomError("The room is full.")
        entry = self._entry(name)
        self.players.append(entry)
        return entry["token"]

    def action(self, token, text):
        player = self.player(token)
        player["action"] = (text or "").strip()[:300]

    def proceed(self, token, narrator=None):
        """Write the next story part. narrator(players, story) may answer with a model."""
        host = self.players[0]
        if host["token"] != token:
            raise RoomError("Only the host can press Proceed.")
        heroes = [player["name"] for player in self.players]
        actions = [player["action"] for player in self.players]

        part = None
        if narrator is not None:
            try:
                part = (narrator(self.players, "\n\n".join(self.story)) or "").strip() or None
            except Exception as err:  # the game must go on
                part = None
                self.error = str(err)
        self.live = part is not None
        if part is None:
            part = fake_dm.answer(heroes, actions)
            if narrator is not None:
                part += "\n\n(The model did not answer: " + (self.error or "unknown reason") + ")"

        self.turn += 1
        self.story.append(part)
        for player in self.players:
            player["action"] = ""
        return part

    def set_model(self, token, model):
        """The host picks another model file after the room is open."""
        if self.players[0]["token"] != token:
            raise RoomError("Only the host can change the model.")
        self.model = (model or "").strip()[:40]

    def snapshot(self):
        return {
            "code": self.code,
            "seats": self.seats,
            "turn": self.turn,
            "model": self.model,
            "live": self.live,
            "story": "\n\n".join(self.story),
            "players": [
                {"name": p["name"], "ready": bool(p["action"]), "host": p["host"]}
                for p in self.players
            ],
            "full": len(self.players) >= self.seats,
        }
