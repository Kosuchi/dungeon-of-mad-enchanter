"""The words sent to the model."""

SYSTEM = (
    "You are the Dungeon Master of a dark fantasy game for 1 to 3 players. "
    "Write 3 to 6 short sentences. Second person, present tense. "
    "Show what happens because of the players' actions. "
    "End with a clear new problem or choice. "
    "Use only the dice results the program gives you. Never roll or invent numbers. "
    "Keep the tone grim, but not cruel. "
    "After the story, write one line that starts with STATE: and notes the place, "
    "the danger and any open task."
)


def last_state(story):
    """The STATE line of the last turn, or a plain start line."""
    for line in reversed((story or "").splitlines()):
        if line.strip().startswith("STATE:"):
            return line.strip()
    return "STATE: place: unknown; danger: unknown; task: unknown"


def user_message(story, players):
    """One message: where the party is, then what each player does."""
    lines = [last_state(story)]
    lines.append("HEROES: " + ", ".join(player["name"] for player in players))
    lines.append("")
    lines.append("ACTIONS:")
    for player in players:
        lines.append("- " + player["name"] + ": " + (player["action"] or "waits"))
    return "\n".join(lines)
