"""A fake Dungeon Master. No model. Fixed words, built from the actions.

Used for the first build and for the tests. The real model replaces it later.
"""

STATE = "STATE: place: the flooded cellar; danger: one goblin; task: find the brass key"


def clean(text):
    """Trim an action. An empty action becomes 'waits'."""
    text = (text or "").strip().rstrip(".")
    return text or "waits"


def answer(heroes, actions):
    """Write one story part for 1 to 3 players."""
    beats = []
    for i, act in enumerate(actions):
        who = heroes[i].strip() if i < len(heroes) and heroes[i].strip() else f"Hero {i + 1}"
        beats.append(f"{who} tries: {clean(act)}. The old stone answers with a dull sound.")

    parts = ["The torch gutters. Cold water moves around your boots."]
    parts.extend(beats)
    parts.append("Ahead, a door hangs open on one hinge. Something breathes behind it.")
    parts.append(STATE)
    return "\n\n".join(parts)
