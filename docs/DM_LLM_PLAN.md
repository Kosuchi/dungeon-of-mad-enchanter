# Dungeon Master AI - design plan

> **Parked on 9 December 2026.** The Gold Box game (see `docs/PLAN.md`) is the
> project now. Work on this app has stopped. The code stays in `dm/`.

A small program. A Dungeon Master (DM) made with a local language model (LLM).
One to three players type what their hero does. The DM tells the story.

Model runs on this PC through Ollama. No account and no cost per use.

## 1. What the player sees

One window, top to bottom:

1. **Lobby** - player count 1 to 3, a name and a hero line for each player.
2. **Story panel** - the text the DM wrote, newest at the bottom.
3. **Action boxes** - one text box for each player. One line each.
4. **Proceed button** - sends all actions, gets the next part of the story.

The action boxes lock while the request runs. A small line shows "The DM thinks...".
When the answer comes back, the story panel gets one new part and the boxes clear.

## 2. One turn

```
players type actions
      |
      v
program rolls the dice for each action        (program, not LLM)
      |
      v
program builds one request -> Ollama          (localhost:11434)
      |
      v
LLM writes the story part + a short state note
      |
      v
program shows the story, keeps the state note, unlocks the boxes
```

The dice rule keeps the game fair. The LLM must not invent numbers.
The program rolls, then tells the LLM the numbers it got.

## 3. Dice

Each action that can fail gets one roll.

- Roll: 1d20 + bonus. Bonus is a small number per hero, for example +3.
- 1 is always a miss. 20 is always a hit.
- Target number: 12 for an easy act, 15 for a hard act.
- The LLM names the difficulty in words ("easy" or "hard"). The program picks the target number.

For the first version, the player picks the act and the program uses the target number 15.
Later versions can read the act text and pick 12 or 15.

The roll result goes into the request as a fact:

```
ROLL: Runa - 1d20+3 = 17 vs 15 -> SUCCESS
```

## 4. The request

Use the Ollama chat endpoint: `POST http://127.0.0.1:11434/api/chat`.

Body (JSON):

```json
{
  "model": "qwen3:4b",
  "stream": false,
  "options": { "temperature": 0.8, "num_ctx": 4096 },
  "messages": [
    { "role": "system", "content": "<DM rules, see below>" },
    { "role": "user", "content": "<state note + rolls + actions>" }
  ]
}
```

Model choice: a 7-8 billion parameter model is enough for a story.
Example: `llama3.1:8b`, `qwen2.5:7b`, `gemma3:12b`.
A bigger model tells better stories but needs more memory.

### Model choice on this PC

This PC: NVIDIA RTX 5050 with 8 GB of video memory, 16 GB of system memory,
225 GB free on the C: drive.

| Model | File on disk | Memory it needs | Fits? |
| --- | --- | --- | --- |
| Qwen3 4B, 4-bit | 2.5 GB | 4 GB | Yes, fast |
| Qwen3 8B, 4-bit | 5 GB | 7 GB | Yes, fast |
| Qwen4 35B-A3B, 3-bit (UD-Q3_K_XL) | 31 GB | 19 GB | Tight. Splits between video and system memory |
| Qwen4 35B-A3B, 4-bit (UD-Q4_K_XL) | 36 GB | 25 GB | No. Needs more memory than this PC has |

Qwen4 35B-A3B is a mixed model: 35 billion parameters in total, but only
about 3 billion work on each word. That is why it is fast for its size.
It also has a large word-pair table (the "engram") of about 20 billion entries.
That table is the reason its download is large even when the active part is small.

Advice: start with `qwen3:4b` at 4-bit. It answers in a second or two and is
enough for a story. Try `qwen4-35b-a3b` at 3-bit only if the story quality
matters more than the wait. Do not expect a fast answer: part of the model
will sit in system memory.

### System prompt (draft)

```
You are the Dungeon Master of a dark fantasy game for 1 to 3 players.
Write 3 to 6 short sentences. Second person, present tense.
Show what happens because of the players' actions. End with a clear new problem or choice.
Use only the dice results the program gives you. Never roll or invent numbers.
Never decide that a hero dies without the program saying so.
Keep the tone grim, but not cruel.
After the story, write one line that starts with STATE: and notes the place, the danger and any open task.
```

### User message (draft)

```
PLACE: the flooded cellar of the alchemist
DANGER: one goblin is still awake
OPEN TASK: find the brass key
HEROES: Runa (fighter, HP 12/12), Bel (wizard, HP 7/9)

ROLLS:
- Runa - 1d20+3 = 17 vs 15 -> SUCCESS
- Bel - 1d20+1 = 4 vs 15 -> FAIL

ACTIONS:
- Runa: I push the door open and step in low.
- Bel: I whisper a light spell from the hallway.
```

## 5. Memory

The LLM only sees a short window. Keep memory small and exact.

- Keep the last 3 turns of story text in full.
- Keep the `STATE:` line from the last turn only.
- Keep the hero list (name, class, HP) as a fixed block.
- If the story gets too long, drop the oldest turn first. Never drop the state line.

This keeps each request under about 1,500 words, which fits a 4096 token window.

## 6. Files (planned)

```
dm/
  server.py        small HTTP server, serves the page, calls Ollama
  page/index.html  lobby, story panel, action boxes, Proceed button
  page/app.js      collects actions, posts to /turn, prints the answer
  page/style.css   simple dark style
  dm_rules.py      dice rolls, target numbers, hero list, request builder
  prompts.py       system prompt and user message template
docs/DM_LLM_PLAN.md
```

No build step. Python standard library only: `http.server` and `urllib`.
One command starts it: `python dm/server.py`. The page opens at `http://127.0.0.1:8765`.

## 7. Errors and limits

- **Ollama is not running** - the program says "Ollama is not running. Start it with `ollama serve`." and keeps the typed actions.
- **Model not found** - the program lists the names from `GET /api/tags` and says which one is missing.
- **Answer too long or cut** - cut at the last full sentence. Keep the state line if it is there.
- **No `STATE:` line** - reuse the old state line and add a note to the log.
- **Long wait** - show the wait time. Do not time out before 120 seconds.
- **Bad words** - the local model has no filter. This is a private game for the group. Say so in the plan, do not add a filter.

## 8. Milestones

- **M1 Lobby and page** - player count, names, story panel, action boxes, Proceed button. No LLM. A fake answer proves the flow.
  Done, in `dm/`. Start it with `python dm/server.py`, test it with `python dm/check.py`.
  The host opens a room and the other players join with a four-digit code.
  Add `--lan` to the start command so other computers on the same network can join.
- **M2 Ollama link** - real call, real story, error lines for the three cases above.
  Code done: the Runtime panel downloads the chosen file through Ollama `pull`,
  and `proceed` asks the model for the story. A failed call falls back to the fake DM.
  The Runtime panel also gets the Ollama program itself: it downloads the Windows
  zip into `dm/runtime/ollama` and runs `ollama.exe serve`. No admin rights.
  Still needed: a real download to test. The Qwen 4 files
  come in two parts, so Ollama cannot pull them; those need llama.cpp.
- **M3 Dice** - rolls in the program, rolls in the request, success and fail shown in the story.
- **M4 Memory** - 3 turn window, state line, hero block. A long game stays in character.
- **M5 Save** - write the whole story and state to one JSON file. Load it on start.

## 9. Tests

Headless, one file per milestone, run with Python:

- `dm_check`: the request builder gives the right JSON for 1, 2 and 3 players.
- `dice_check`: 1 is a miss, 20 is a hit, bonus adds, a fixed seed gives a known result.
- `memory_check`: turn 6 drops turn 1 but keeps the state line.
- `ollama_check`: needs Ollama. Skipped when it is not running.
  - Sends one fixed request. Checks that the answer has text and a `STATE:` line.

## 10. Out of scope for the first version

- Voice input or voice output.
- Pictures.
- Rules from Pathfinder 2e. This is free-form story, not the rules engine in `core/rules`.
- More than 3 players.
- Internet play. One PC, one keyboard, or players pass the keyboard.
