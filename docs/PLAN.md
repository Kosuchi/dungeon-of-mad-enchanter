# Dungeon of the Mad Enchanter — Game Plan

A Gold Box style RPG (Pool of Radiance) built in Godot 4.7, with Pathfinder 2e rules,
set in the adventure "Dungeon of the Mad Enchanter". The villain is the Mad
Enchanter; the Alchemist class and the alchemist's shop keep their names.

Status: M0, M1, M2 and M3 are done in code. M3 is not yet played through by a
person in the game window. The game code is in `core/` and `scenes/`. The LLM Dungeon Master app in
`dm/` is parked (see `docs/DM_LLM_PLAN.md`).

---

## 1. What the project has now

| Item | State |
| --- | --- |
| Engine | Godot 4.7, GL Compatibility renderer |
| Scenes | none |
| Scripts | none |
| Main scene | not set |
| Addons | `addons/funplay_mcp` (editor tool, keep it) |
| C# | `project.godot` has a `[dotnet]` name, but no `.csproj` file exists |

Consequence: we start from zero. The first job is not code. It is a playable
vertical slice with a firm data model.

Note: the `[dotnet]` block is harmless. We use GDScript. If you want C#, say so
before we write the rules core, because that choice is hard to change later.

---

## 2. The goal

One game, one adventure, finished. Not an engine, not a toolkit, not a sandbox.

The player:

1. Builds a party of adventurers.
2. Buys gear in a small town.
3. Walks a first-person dungeon, one square at a time.
4. Fights turn-based tactical battles on a grid.
5. Reads a lot of well-written text.
6. Wins by stopping the alchemist.

Success test: a person who never saw the game can start it, make a party, clear the
first dungeon level, and want to see level two.

---

## 3. The Gold Box formula we copy

These are the parts that make a Gold Box game, and the parts we keep.

**Screen layout (keep this, it is the identity)**

```
+---------------------------+------------------+
|                           |                  |
|   first person view       |  party roster    |
|   (or combat grid)        |  name HP AC      |
|                           |                  |
+---------------------------+------------------+
|                                             |
|   message log / dialogue / narration        |
|                                             |
+---------------------------------------------+
|  command line:  MOVE  LOOK  CAST  REST ...  |
+---------------------------------------------+
```

**Exploration**

- The party moves as one group, one square at a time, with 90° turns.
- The view is a first-person picture of the corridor or room ahead.
- Text tells the player what happens. The picture shows where.
- Keyboard first: arrows to move and turn, letters for commands.
- Auto-map that fills in as the player walks. This is a comfort feature, not a cheat.
- Time passes per step. Time costs matter: torches, spell durations, rest, wandering monsters.

**Combat**

- The view switches to a top-down isometric grid of the same area.
- Every combatant acts in initiative order on their own turn.
- The player moves, attacks, casts, uses items, then ends the turn.
- Terrain matters: doors, corners, choke points, wells, rubble.
- Enemies use simple but sane AI: close, attack, retreat when hurt, casters stay back.

**Progression**

- Experience, levels, better gear.
- A town hub with shops, a tavern, a temple, and jobs (commissions) from a council.
- A journal that records quests, clues and maps.
- Save and load anywhere outside combat.

**What we do not copy**

- THAC0, AC descending, saving throw tables, level drain.
- Six classes with races locked to them.
- Manual mapping on graph paper (we give the automap).
- Copy protection, and the "read the manual to know the spell" style of unfairness.

---

## 4. Pathfinder 2e instead of AD&D

Pathfinder 2e fits this game very well. It already has a tactical grid, a three-action
turn, and clear numbers. The main change is that the rules are bigger, so we must
choose a small, closed subset.

### 4.1 Core numbers we implement

| Rule | Formula we use |
| --- | --- |
| Check | `d20 + ability mod + proficiency + item + status` vs DC |
| Proficiency | `level + rank`, rank = 0 (untrained), 2 (trained), 4 (expert), 6 (master), 8 (legendary) |
| Degrees of success | beat DC = success, beat DC by 10+ = crit success, miss by 10+ = crit fail; nat 20 moves one step up, nat 1 one step down |
| Armor Class | `10 + Dex mod (up to the armor cap) + armor proficiency + armor item bonus + shield` |
| Hit points | `ancestry HP + class HP + Con mod`, plus class HP per level after 1st |
| Saves | Fortitude, Reflex, Will, each `level + rank + ability mod` |
| Bulk | total Bulk vs `5 + Str mod`; over the limit = clumsy and slowed |
| Dying | 0 HP = dying 1 (+ wounded); death at dying 4; recovery checks each turn |
| Hero points | 1 at start, reroll one d20, or avoid death |

### 4.2 Turn structure

- Three actions, one reaction, per turn.
- Stride = 1 action per 5 ft square. Base speed 25 ft = 5 squares.
- Strike, Cast a Spell (often 2 actions), Raise a Shield, Step, Interact, Recall Knowledge.
- Multiple Attack Penalty: 0 / -5 / -10 on repeat Strikes. Keep this. It makes combat
  feel like Pathfinder and not like a generic RPG.
- Conditions in the game now: flat-footed, prone, frightened. Still to come: grabbed,
slowed, quickened, stunned, off-guard, persistent damage, blinded, concealed.
Anything else is out of scope until it appears in the adventure.

### 4.3 What we cut, and why

| Cut | Reason |
| --- | --- |
| Most ancestries and heritages | 4 ancestries is enough for one adventure |
| 12+ classes | Fighter, Wizard, Cleric, Rogue in v1. Rogue can become Ranger or Barbarian later |
| Archetypes, multiclassing | Large rule surface, small payoff for one module |
| Downtime, crafting, retraining | Only if the adventure needs them |
| Full bestiary | Build about 25 creatures, tuned for levels 1 to 5 |
| Skills | Keep 8: Athletics, Acrobatics, Arcana, Religion, Nature, Medicine, Stealth, Thievery, Perception |

### 4.4 The Pathfinder parts we must not skip

These make PF2 feel like PF2, and they cost little:

- **Three-action economy.** It is the heart of the game.
- **Degrees of success.** Every check, including saves and hazards.
- **Proficiency by level.** It keeps low-level monsters a threat for a long time.
- **Recall Knowledge.** It gives the player something useful to do with an action.
- **Exploration activities.** Pick one while walking: Search, Scout, Detect Magic,
  Avoid Notice, Treat Wounds. This gives the dungeon walk real decisions.
- **Rest and daily preparation.** Prepared casters pick spells at rest. This is the
  direct descendant of Gold Box "memorize spells", so it fits the genre perfectly.
- **Encounter budget.** Party of 4: moderate = 80 XP. Party of 6: 80 x 1.5 = 120 XP.
  This is our difficulty dial, and the only one we need.

**Party size.** Gold Box used 6. PF2 assumes 4. We support **4 to 6**, and scale the
encounter budget by 20 XP per extra hero. Default is 4 in the tutorial, 6 for veterans.

**Dungeon turn.** One exploration turn = 10 minutes. Wandering monster check per turn,
spell durations in minutes, torches in hours. This gives the dungeon a clock.

---

## 5. Scope

### We build

- Character creation for 4 classes, 4 ancestries, level 1 to 5.
- One town hub: 6 buildings, 8 NPCs, 2 shops, a temple, a council job board.
- One dungeon with 4 levels, about 40 rooms total.
- About 25 creature types, 20 spells, 30 items.
- Combat on a grid, with terrain, AoE, conditions, and a working AI.
- Automap, journal, message log, save and load, options (speed, text size, keybinds).
- Mouse and keyboard. Mouse optional for movement, required for nothing.

### We skip in v1

- Multiplayer, co-op, modding support, level editor.
- Full 3D movement, real-time anything, voice, cutscenes, animated portraits.
- Localisation (but keep all text in one place so it can be added).
- Mobile and console.

### Story skeleton (draft, for you to replace)

Acts, in the Gold Box shape:

1. **Town.** The council hires the party. Flesh-hybrids ruin the fields. Find the entrance.
2. **The upper dungeon.** Servants, guards, a failed experiment. Learn the steel door exists.
3. **The lower dungeon.** Alchemy labs, hazards, the alchemist's rival. Find the key.
4. **The laboratory.** The alchemist, and the thing in the tank.

Keep the tone: grimy, practical, a little cruel. Gold Box games were never cute.

---

## 6. Architecture in Godot 4.7

### 6.1 The rule that keeps this project sane

```
rules core (pure GDScript, no Node, no scene, no rendering)
    ^                    ^
    |                    |
combat view        exploration view
    |                    |
            save/load, journal, UI
```

The rules core must not know about Godot nodes or pixels. It takes data in, returns
results out. Then we can test it, and we can change the art without touching the math.

### 6.2 File layout

```
res://
  project.godot
  scenes/main.tscn           # root scene, switches between modes
  core/
    rules/
      dice.gd                # rng wrapper, seeded, for replays and tests
      check.gd               # d20 + mods vs DC, degrees of success
      actor.gd               # combat actor state (HP, actions, conditions)
      combat.gd              # turn order, action resolution, encounter state
      combat_action.gd       # data for one action (stride, strike, cast)
      conditions.gd
      progression.gd         # XP, levels, proficiency
      inventory.gd           # bulk, equip, containers
    data/
      ancestry_data.gd
      class_data.gd
      creature_data.gd
      spell_data.gd
      item_data.gd
      encounter_data.gd
      room_data.gd
    save/
      save_game.gd           # JSON in, JSON out
  content/
    ancestries/*.tres
    classes/*.tres
    creatures/*.tres
    spells/*.tres
    items/*.tres
    encounters/*.tres
    dungeon/level_1/*.tres   # rooms, doors, spawn points
  scenes/
    exploration/
      explore_view.tscn      # first person viewport + grid movement
      automap.tscn
    combat/
      combat_view.tscn
      grid.tscn
      token.tscn
    ui/
      party_roster.tscn
      message_log.tscn
      command_bar.tscn
      character_sheet.tscn
      inventory_screen.tscn
      journal.tscn
      town_menu.tscn
    menus/
      main_menu.tscn
      char_create.tscn
      options.tscn
  art/
  audio/
  tests/
    run_tests.gd
```

Notes:

- Content is data files (`.tres` Resources), not hardcoded scenes. A creature is a
  resource. A room is a resource. This is what lets one writer produce 40 rooms
  without fighting the editor.
- Autoloads, kept small: `Game` (state and mode switching), `Bus` (signals),
  `RngService` (seedable), `Settings`, `Sfx`.

### 6.3 The first-person view

Two ways to do it. Pick one now, because the art pipeline depends on it.

**Option A (recommended): a real 3D grid, rendered small.**
Build the dungeon from grid cells with flat, textured walls. Put a `Camera3D` in a
low-resolution `SubViewport` (e.g. 320x200 or 480x300) and show it in a `TextureRect`.
Movement snaps one cell per step with a short tween. 90° turns only.
Why: depth is free, every cell and direction is automatic, and modding a room means
moving boxes. Pixelated low-res output keeps the retro look, and the GL Compatibility
renderer handles it easily.

**Option B: layered 2D pictures.**
One image per (cell, facing, distance). Why not: art cost explodes. 40 rooms x 4
directions x 4 depths is thousands of images. Only pick this if you want a strict
"slideshow" look and you plan to draw it yourself.

### 6.4 Combat view

- A separate scene with an isometric `TileMapLayer` (or a 3D plane with a fixed
  orthographic camera if we choose A above; keep it 2D to stay simple).
- Grid cells are 5 ft squares, matching PF2 ranges exactly.
- Tokens are `Sprite2D`s with a health bar and a condition strip.
- Hover shows range in squares and feet, plus line of sight, before you commit an action.
- Action UI: three action pips, then a list of legal actions. Grey out what is illegal.
  This teaches the rules without a manual.
- The message log is always visible. It narrates every roll: "Rogue strikes goblin (17 vs
  AC 15, hit) for 7 damage."

### 6.5 Save format

One JSON file per save. Contains: party (all rules state), dungeon progress (explored
cells, dead creatures, taken items, opened doors), journal, clock, RNG seed, version.
Version the format from day one and refuse to load a newer version.

---

## 7. How the rules core looks

Small, boring, testable. Example of the check function:

```gdscript
# core/rules/check.gd
class_name Check

enum Degree { CRIT_FAIL, FAIL, SUCCESS, CRIT_SUCCESS }

static func roll(rng: RandomNumberGenerator, modifier: int, dc: int) -> Dictionary:
    var die := rng.randi_range(1, 20)
    var total := die + modifier
    var degree := _degree(total, dc)
    if die == 20:
        degree = mini(degree + 1, Degree.CRIT_SUCCESS)
    elif die == 1:
        degree = maxi(degree - 1, Degree.CRIT_FAIL)
    return {"die": die, "total": total, "degree": degree}

static func _degree(total: int, dc: int) -> Degree:
    if total >= dc + 10: return Degree.CRIT_SUCCESS
    if total >= dc:      return Degree.SUCCESS
    if total <= dc - 10: return Degree.CRIT_FAIL
    return Degree.FAIL
```

The combat engine calls this. The UI only displays the result. No UI code does math.

---

## 8. Milestones

Each milestone ends with something you can run and play.

**M0 — Skeleton (small).**
Main scene, mode switching (menu / town / explore / combat), message log, input map,
debug overlay, `RngService`, save file that writes and reads a stub party.
Done when: the game launches, shows a log line, saves and loads.

Status: partly done. Main scene, mode switching and the message log are in
(`scenes/main.tscn`, `scenes/main.gd`, `scenes/ui/message_log.tscn`, smoke check in
`tools/smoke_check.gd`). Input map, `RngService` and the stub save are still open.

**M1 — Characters and the rules core.**
Data resources for ancestry, class, item, creature. Character creation screen for
4 classes. Derived stats computed by the core. Character sheet UI.
Unit tests for checks, AC, HP, bulk, XP.
Done when: make a party of 4 and see correct numbers on the sheet.

Status: done. `core/rules/dice.gd` (seedable dice), `core/rules/check.gd`
(d20 check with degrees of success), `core/rules/stats.gd` (ability modifiers,
proficiency, AC, HP), `core/rules/character.gd` (a character built from data) and
the data resources `ancestry_data.gd`, `class_data.gd`, `item_data.gd`, all tested
by `tools/rules_check.gd`.
Content .tres files: `content/ancestries/` (6: dwarf, elf, gnome, goblin,
halfling, human), `content/backgrounds/` (8: acolyte, criminal, entertainer,
farmhand, guard, hunter, scholar, soldier), `content/classes/` (12: alchemist,
barbarian, bard, champion, cleric, druid, fighter, monk, ranger, rogue, sorcerer,
wizard) and `content/items/` (18: ten weapons, six suits of armour, two shields).
The tests load them from disk.
`core/rules/ability_build.gd` makes the ability scores the Pathfinder 2e way:
every score starts at 10, a boost adds 2 and a flaw takes 2 away, and a score
never passes 18 at 1st level. The ancestry boosts two, lowers one and grants one
free boost (a human has two free boosts and no fixed ones), the background boosts
two, the class boosts its key ability, and the player spends four free boosts.
Boosts gained at one step must go to different scores, so the screen keeps the
ancestry's pickers off the ancestry's own scores and the four free pickers off
each other; a clash puts the picker back and says why. With an ancestry, a
background, a class and the free boosts a hero reaches 18/14/14/12/10/10. The
ancestry, background and class files carry those boosts, flaws and the key
ability, so new content is data, not code.
`PartyBuilder` lists those files by path instead of scanning the folder: an exported
build names a text resource "human.tres.remap" in a folder listing, so a scan finds
nothing and the pickers come up empty. `tools/content_check.gd` loads the list in the
editor and in the exported game, and fails when a file in a folder is not listed.
`core/rules/progression.gd` adds XP and levels (1,000 XP per level, level 20 cap).
`Character` now takes XP and works out its own level, and stores damage taken so a
level up raises the maximum and the current HP by the same amount.
`core/rules/bulk.gd` adds Bulk in tenths: totals, the 5 + Strength limit, and
encumbered or not. Items carry their Bulk in their .tres file.
`core/rules/strike.gd` adds Strike damage: the weapon's damage dice plus the
Strength modifier, never below 0. `Character` holds a weapon and rolls it.
`PartyBuilder` and `scenes/menus/char_create.tscn` build a party of four from the
content files. The screen picks a name, an ancestry, a background, a class, a
weapon, armour and a shield, the ancestry's free boosts and the four free boosts;
the scores follow the picks and are shown before the hero is added. `tools/create_picture.gd` saves a picture of the screen
with a hero filled in (`screenshots/character_creation.png`). The Party mode shows each hero's
level, XP, AC, HP and Strike, and those numbers follow the scores and the XP. The
list is read from the party file again each time the screen comes back, so XP a
fight paid shows up here too. `tools/create_check.gd`
drives the screen headless: it presses Add hero and Take back and reads the rows.
`core/save/save_game.gd` writes the party to `user://party.json` and reads it back;
`tools/save_check.gd` covers a full round trip.
XP can be awarded from the Party screen: `PartyBuilder.award_xp()` gives the whole
party XP, reports who levelled up, and the screen logs and saves it.

**M2 — Exploration.**
Status: started. `core/dungeon/dungeon_level.gd` holds the test dungeon: two levels
of rooms and corridors (rock, floor, doors, stairs, a name for each room),
`dungeon_walker.gd` steps and turns, opens a closed door instead of walking into
it, and the Dungeon mode shows a first-person 3D viewport built from that grid,
with a room name line and an automap on the right. The automap draws an explored
cell at 8 pixels and follows the party, so a 30 x 30 deep level keeps the same cell
size and the party never walks off the panel. Down or S takes the stairs in the
last room to level 2, and U climbs back up from the Cellar Landing. The walls, floor and doors are drawn by small shaders, so no
picture files are needed. `core/dungeon/dungeon_talk.gd` gives the message log one
line per new room, one per closed door the party sees and one for the stairs;
`talk_check` covers it. The Great Hall holds a well that stops the party; L
looks at the cell ahead and writes the text to the log. `dungeon_check` covers the
level, the walker, the room names, the doors, the stairs and the automap;
`prop_check` covers the well. M2 is done.
Dungeon grid data, first-person viewport, step and turn movement with collision.
Automap. Room descriptions in the log. Doors, stairs, one interactive object.
Done when: walk 20 rooms of a test dungeon and get lost, then find the way back.

**M3 — Combat.**
Status: done in code. One fight was never played through in the window. `core/combat/combatant.gd` is one fighter (a hero wraps its
Character, a monster is numbers); `core/combat/encounter.gd` rolls initiative,
orders the turns, gives three actions a turn and ends the fight when one team is
down. `combat_check` covers it. `core/combat/battle.gd` holds the grid: strides,
who stands where, and the goblin step toward the nearest hero. `scenes/combat/`
shows the board and takes the keys; `battle_check` covers both. A strike costs one
action: d20 + attack bonus against the armour class, the weapon dice on a hit, and
double on a critical hit. The second strike of a turn takes -5 and the third -10:
the Pathfinder 2e multiple attack penalty, and the log names the strike.
Dying follows Pathfinder 2e too: a hero at 0 hit points is dying 1, death comes at
dying 4, and the turn order gives it one recovery check each time it passes it (a
flat d20 against 10 plus the dying value; a success lowers the value by 1, a
critical success by 2, a failure raises it by 1, a critical failure is death). A
monster at 0 hit points is only down, not dying. The roster says "dying 2" or
"dead", and the log says each check and each death. A dying hero cannot be struck
again, so the rule that damage while dying raises the value is not in yet.
Healing is the way back from 0: `Battle.heal()` and `Combatant.heal()` give a d8
for two actions to an ally in reach, and H heals the ally in reach who needs it
most. A healed hero stops dying and stands again at 1 hit point or more, and a
hero made from a Character has its damage taken lowered, so the party screen
agrees. A dead hero, an enemy and a full hero are refused. A hero heals once a
fight, and the hint says "H: heal used." when the heal is spent. A heal never
raises a fallen hero in a cell a fighter on its feet holds, so two fighters never
stand in one cell. A fighter at 0 hit points takes no turn: `Battle.can_act()`
refuses it. A hero's damage counter takes only the hit points its fighter lost, so
overkill leaves the two in step. When nobody is on their feet the fight is over and
the party has lost it.
Conditions: flat-footed takes 2 off the armour class; prone takes 2 off the attack
roll, leaves the fighter flat-footed and stops it striding until it stands up for
one action; frightened N takes N off the attack roll and drops by 1 at the end of
that fighter's turn. `Combatant.attack_penalty()` and `armor_class_now()` hold the
numbers, the strike log names them, and the roster shows "prone" and "frightened
1". Nothing in the content applies them yet: `knock_prone()`, `frighten()` and
`flat_footed` are the hooks for that.
F strikes the foe beside the acting hero. A foe uses all three of its actions:
it strides towards the nearest hero until it is beside one, then strikes, and keeps
striking while it has actions. The multiple attack penalty counts as it does for a
hero, and the log names each strike. A stride goes in any of the eight directions, diagonals
included, for one action, for every fighter. A foe walks to the nearest hero it can
actually reach: a hero boxed in by its allies is nearer but has no open way, and the
foe would stand still for the rest of the fight if it aimed there. `battle_check`
covers that choice. A fighter who is down does not block its cell, so anyone can stride
over a body. Initiative is 1d20 + Dexterity until the rules core has
Perception. A fighter who is down is skipped in the turn order, and the fight ends
when one side is down: the log says "Victory. Every goblin is down." or "Defeat.
Every hero is down." A win pays XP (30 for a goblin, the Pathfinder 2e rate), each
hero gets the full amount, the log says how much, and the party file keeps it.
A fight happens on the ground the party crossed: `DungeonLevel.room_shape()` turns
the room the party walked into into the board, one level cell to a 2 x 2 block of
board cells (`SHAPE_SCALE`), so a deep 6 x 6 room gives a 12 x 12 board with 64
floor cells: ground to cross, and room for the vault's court. Each cell becomes a
2 x 2 block. An earlier version repeated the whole row instead, so a generated
room came out as two copies side by side, with its own wall between them. The
party and the vault's court then spawned in different copies, cut off by a shut
door, and `tools/party_runs.gd` found the fight standing still. An open door in
the level now reads as open floor on the board. The hand-written
`EncounterData.battle_shape` is the fallback: it is used when the room has no free
cell for every fighter, and for a wandering patrol, which has no room. A shape is one string per row, `#` for stone, `D` for a
door and `A` for an archway, any other mark for floor. `Battle.load_shape()` reads the rows, stone and a shut door stop a stride
and an archway does not, so the rooms differ in size and shape and the way round a
pillar is a real way. A door on the board is shut, as it is in the dungeon, so it
stops a fighter, stops a shot and gives cover like stone; only the archway is open. `Battle.spawn()` puts the party on random floor cells of the
left half and the foes on random cells of the right half, five strides apart when
the room has the space, so a fight never opens the same way twice. Both sides go on
one open ground (`_largest_ground()`), so a room split by a pillar or a wall never
leaves a fight with no way to close; `board_check` covers a split board. The stone, the
closed door and the open archway are three 32 x 32 tiles from crawl/tiles in
`art/battle/dungeon/`, laid flat in the diamonds of `scenes/combat/combat_view.gd`.
The cells grow or shrink with the board (`_fit()`), so a small room fills the panel
and reads at about the same size as a great hall.
The enemy step follows the shortest open way (`Battle.first_step()`), so a pillar
does not stop the chase. The stone changes a fight as well as the way: a fighter
gets one point of armour class for each wall or shut door at its side, two at most
("cover"), and an archway is a gap, so a fighter in one has no cover and stands in
the open, one point off. `Battle.cover_of()` holds the rule, a strike adds it to
the armour class of its target, and the log says "cover +1" or "in an archway,
-1". `board_check` covers the numbers and a strike with and without cover.

The stone matters at a distance too: `Battle.shoot()` is the one ranged Strike.
Only a weapon with `ItemData.ranged` set can make it, and the longbow is the one
such weapon in `content/items/`, so a sword cannot hit a foe across a room. A
shot costs an action and hits an enemy within six cells when the straight line
between the two crosses no wall and no shut door; an archway is open, so a shot
goes through it. The walk, the shot and the cover all say the same thing about a
door: it is shut. The log names what keeps a shot back: "A shut door stops the shot
at ..." or "Stone stops the shot at ...", or the distance when the foe is too far.
Distance comes first, so a foe seven cells away reads as out of reach even when stone
stands in the line too: the log never blames a door or stone for a range miss. When a
shut door or stone stops a shot in range, `combat_view` keeps the line in `_shot_mark`
and draws it: a red dashed line from the hero to that cell and a red ring on it, so
the rule reads on the board too. The next key press takes the mark off.
The Cellar board has a door inside its stone wall, so a hero and a foe can stand in
line with the shut door between them, and `tools/door_picture.gd` takes one picture
of that. `tools/board_shots.gd` saves one picture of every fight board in
`screenshots/boards/`, and `tools/board_sheet.gd` puts them in one file,
`screenshots/boards.png`. Run the second one after the boards change:
`godot --headless --path . --script res://tools/board_sheet.gd`. It cuts each
picture to its title and its board, scales it, and lays the pictures out three to a
row. Exit code 0 means the sheet is saved. The screen fires it with F when no enemy stands next to the
hero, and the log says "shoots at". `board_check` covers the line, the range and
the action cost, and `battle_check` covers the log line. `content_check` checks every shape (equal rows, the four
marks only, one open area with room for its fighters), and `board_check` checks the
strides, the split of the sides and the different opening set-ups.
Combat is not a mode and has no key: the board waits out of sight, and a fight takes
the screen until it is decided, then gives it back to the dungeon. The board has no
idle state: it is built when a fight starts and never shown without one. `DungeonLevel.encounter_at()` gives the Guard Room
the three goblins of its content file, `scenes/exploration/explore_view.gd` says
`fight_found` the first time the party walks in, `scenes/main.gd` starts the fight
and comes back after it, and the room holds no goblins again. `tools/fight_check.gd` walks in, wins the
fight, and checks the XP and the way back.
Initiative, turn order, three actions, stride with pathfinding, strike with MAP,
damage, dying, conditions, a dumb-but-working AI, and the action UI.
Done when: one real fight (4 heroes vs 4 goblins) plays to the end and reads well.

**M4 — Content pass one.**
The 4 dungeon levels, 25 creatures, 20 spells, 30 items, the town, the council jobs.
The town is a system now: a walkable street plan, fourteen counters, a purse and
hoards in the dungeon (see the town section above).
Done when: the whole adventure is walkable from the town to the last room.

Status: started. The data classes are in: `core/data/creature_data.gd`,
`encounter_data.gd` and `room_data.gd`. The Guard Room is the first room in a
content file. `content/dungeon/level_1/guard_room.tres` holds the room name, its
text and its fight; the fight is `content/encounters/guard_room.tres`, which lists
`content/creatures/goblin_warrior.tres` three times. The combat screen no longer
holds goblin numbers: `start_encounter()` builds its fighters from the encounter,
and `Combatant.from_creature()` maps one creature file to a fighter.
Every room of both levels comes from a file now: `DungeonLevel.ROOM_FILES` lists
level one (10 rooms) and level two (4 rooms) in the order of their grids, and the
name and text lists are gone from `dungeon_level.gd`. The grids there only say where
the walls are. Each file sits under `content/dungeon/level_1` or `level_2`.
Fights fill the dungeon now. Eleven creatures have their own file in
`content/creatures`: Goblin Warrior (30 XP), Goblin Scout (20), Goblin Brute (40),
Giant Rat (20), Skeleton Servant (30), Enchanter's Homunculus (60), Alchemical
Zombie (40), Giant Centipede (20), Giant Bat (30), Alchemical Ooze (40) and Guardian
Statue (50). The numbers start from the Pathfinder 2e bestiary for the low levels
and are scaled down for a small party: the balance guard plays a fighter and a
cleric in leather, and no fight may be lost more than one time in four, or take
more than 7 rounds on average. Each creature carries its own 32 x 32 picture
from the Crawl Stone Soup tiles (CC0), so a fight shows what the log names. Eleven
encounters sit in `content/encounters`, one for each room that has a fight: the
Guard Room, East Vault, Antechamber, Great Hall, Library, Cellar, Old Kitchen and
Enchanter's Workroom on level one, and the Barrel Room, The Well and Hidden Store on
level two. The Entry Hall, the Stair Down and the Cellar Landing are quiet, so the
party can walk in and out of the dungeon without a fight.
The deep added eight more creatures, each with its own Crawl Stone Soup tile:
Giant Spider, Ghoul, Kobold Warrior, Hobgoblin Soldier, Ogre Warrior, Wraith,
Gelatinous Jelly and Gnoll Hunter. Their fights (`deep_kobolds`, `deep_goblins`,
`deep_spiders`, `deep_ghouls`, `deep_gnolls`, `deep_jellies`, `deep_ogre`,
`deep_wraiths`) fill the deep rooms and the wandering patrols.
`content_check` loads every file in the content folders, checks its class, checks that
every creature has real numbers and every fight has a line and real creatures, and
fails when a file has no list entry, when a room fight lives outside
`content/encounters`, or when a fight belongs to no room. `dungeon_check` checks, for
both levels, that every room has a file with a name and a text, that each room is
named at its centre, and that every room can be walked to from the start.
`fight_check` walks into the Guard Room and fights the three goblins that the file
lists. `walk_check` walks both levels with the real keys, starts every fight, and
saves a picture of each kind of fight; it runs headless too and then skips the
pictures. `balance_check` plays the whole trip 200 times with real dice: both levels
in room order, the wounds carried from fight to fight, and a rest after every won
fight. It prints the trips won, the fights cleared, and the wins and rounds of each
fight, and plays the same trip with no rest at all for comparison. It fails a trip
won less than 3 times in 4, or a fight that takes more than 7 rounds on average.

**Mixed party runs.** `tools/party_runs.gd` plays the game twelve times with twelve
different parties: two to four heroes, every ancestry, every class and a mix of
backgrounds and gear. Each run buys at the smith, sells at the pawn shop, mends at
the temple, beds at the inn, takes a job and builds the frontier, works the forge,
etches a rune and drinks a potion. Then it walks every room of both hand-made
levels and the deep with the real keys, takes the hoards, searches the rooms, rests,
fights what waits, and goes one level deeper. It writes `docs/party_runs.md` with
the fights, wins, hit points lost, hoards, searches, depth and coin of every run.
Run it with `godot --headless --path . --script res://tools/party_runs.gd`.

**Poking party runs.** `tools/poke_runs.gd` plays thirty-six slow runs: the same
Twelve parties, each with three careful plans — hold the ground and wait, strike
then step back, or keep the range open and shoot. Every run walks both hand-made
levels and the deep, rests in every cleared room and records the fights, wins,
losses, hit points, rounds and shots of the plan. It writes `docs/poke_runs.md`.
The run found that every weapon could shoot; `Battle.can_shoot()` now needs
`ItemData.ranged`, which only the longbow sets, so a melee party closes instead.
In the last run the parties won 667 of 700 fights: `hold` and `shoot` won 96% and
`poke` 93%. Poking loses most, because a step back gives a foe room to close. The
lone 1st-level Fighter now loses on level 1. One `hold` fight once stalled for 600
turns: a waiting party can box a hero in, and every foe aimed at that unreachable
hero. A foe now goes for the nearest hero it can reach, and two full runs after the
fix had no stall. Run it with
`godot --headless --path . --script res://tools/poke_runs.gd`.

**The deep (wave function collapse).**
The adventure does not stop at the two hand-made levels. The Hidden Store on level
two holds a second stair down, and every step below that is a generated level:
`DungeonGen` (`core/dungeon/dungeon_gen.gd`) rolls it from a seed, so a level is
the same on every visit. The generator is pure data: no node, no scene, no
picture. It lays a lattice of 6 x 6 cell blocks, and every block starts as a
superposition of module shapes (a room with one door to four, a straight passage,
a corner, a junction, solid rock). Two blocks may stand side by side only when
both agree about the side between them, and no two rooms touch without a passage
between them. The block with the fewest shapes left collapses first and pushes
onto its neighbours, as in WFC; a roll that comes out in more than one piece, or
with fewer than five rooms (the gate, the vault, the hoard, a trap and a shrine),
is thrown away and rolled again from a new sub-seed.
The plan carries a terrain code per cell (0 solid, 1 floor, 2 door, 3 secret door,
4 stairs up, 5 stairs down), a region id per cell, and rooms with a role
(entrance, boss, treasure, guardroom, shrine, hall), their connections and their
event. The entrance is the first room in reading order, the boss is the room
furthest from it, the treasure is the dead end, and the rooms near the entrance
are guarded. The stairs up stand in the entrance, the stairs down in the boss
room. The treasure room is shut behind secret doors: it looks like rock until the
party looks at the wall (L), and then it opens. `DungeonLevel` turns a plan into
the same grid the hand-made levels use, so the walker, the automap, the fights
and the rest all work below without a change. Depths alternate 30 x 30 and 24 x
24 cells, and the seed takes the depth. A room takes a 4 x 4 hall in its block
and a passage a 2-wide corridor, so a fight on a room has ground to cross.
`tools/gen_check.gd` rolls forty dungeons at each size and checks each one (one
piece, every room reachable, one stairs up, one stairs down, the treasure behind
its secret doors), then builds the two levels below and walks them:
`godot --headless --path . --script res://tools/gen_check.gd`.
`tools/deep_picture.gd` takes the stairs down from the Hidden Store, saves
`screenshots/deep_level.png` and climbs back:
`godot --path . --resolution 1280x720 --script res://tools/deep_picture.gd`.

**The history of the deep.**
A deep level is not new. `DungeonHistory` (`core/dungeon/dungeon_history.gd`)
rolls who held it before the party came: the Simulacrum, a copy of the alchemist
that woke in the flooded laboratory, and two peoples out of five (the Ash Goblin
clan, the Drowned Choir, the Salt Folk, the Glass Wardens, the Ooze Colony). The
alchemist himself is not down there. The deep holds only his copy, and the copy
has had a long time to work. The history gives each room a holder and a deed: a
trap gallery, a shrine, a warren, a workshop, a market or a watch. The history
shapes the map, not only the labels: the trap goes to a chokepoint (a room with
two ways in, so every party that passes must cross it), the shrine to a dead end
(one way in), and two homes to the rooms nearest the gate. The dungeon generator
passes the number of ways in each room and its distance from the entrance
(`ways`, `near`); the other deeds are shuffled, so the level is a mix of hands. The
chronicle is five dated lines, and the party hears them one piece at a time, in
the room where each one belongs: the founding at the gate, each people's year at
its shrine, the servants and the rising water at the hoard, the trade or the feud
at the market (or the trap gallery), and the seal at the vault. A piece is said
once, when the party first walks into its room, and Dungeon mode keeps the last
piece in a small panel under the room name (`%Lore`), so it can be read again
after the message log has scrolled on. One people builds the trap and the other
raises the shrine, so both always hold a room and the chronicle has a place for
each year. The rooms say the rest: "Ash
Goblin Trap Gallery. The Ash Goblin clan set needles in the floor here. Their marks are still fresh." A trap room hurts every
hero for 2 damage the first time the party walks in, and never takes a hero below
1 hit point. A shrine room blesses the party the first time it walks in, right
after it hears the shrine's year, and the blessing fits the people that raised
it (`DungeonHistory.BLESSINGS`, by the people's kind): the Drowned Choir heals 8
hit points, the Salt Folk 6, the Ash Goblin clan 4 and the Ooze Colony 2, and the
Glass Wardens heal nothing but set a guard of 2 armour class that holds until the
next fight (`Character.guard`, spent when a fight starts). The blessing comes once
per shrine. The boss room is the Vault of the Simulacrum, and the fight there
scales with depth (`DungeonHistory.boss_fight_data`): depth 2 and 3 hold the
Simulacrum with two skeleton servants (`content/creatures/alchemist_simulacrum.tres`,
`content/encounters/simulacrum.tres`), depth 4 and 5 add a ghoul and more
servants (`simulacrum_guard.tres`), and depth 6 and deeper hold the whole court,
a wraith, an ogre, a ghoul and a servant (`simulacrum_court.tres`). The same three
foes do not wait at every vault, and the growth has no ceiling: the master gains
4 hit points for every depth past 2 and a point of armour class every 4, and each
two depths past 6 add a servant to its court (up to six). The added servants grow
tougher too (`DungeonHistory.court_servant`): 2 hit points for every depth past 6,
a point of armour class every 4 and a point of attack every 6. So a depth 12 vault
is harder than a depth 6 one in count and in quality. A watch room
holds the fight of the people that built it. `tools/vault_check.gd` fights the vault at depth 2, 6 and 12 with a normal party
of four at the level of the depth, thirty times each, and prints who wins, in how
many rounds and with how many hit points left, so a deep court can be judged
survivable or impossible:
`godot --headless --path . --script res://tools/vault_check.gd`.
`tools/deep_check.gd` writes a
party, hears the founding at the gate, the shrine's year at the shrine and the
seal at the vault, springs a trap, wakes a patrol and fights the Simulacrum:
`godot --headless --path . --script res://tools/deep_check.gd`.

**Wandering monsters.**
A deep level is not safe to cross. Every step has a 1 in 25 chance to wake a
patrol (`explore_view.wander_chance`), and the landing on the stairs up is safe,
so a party is never ambushed the moment it arrives. `core/dungeon/wandering.gd`
holds the table: kobolds, goblins and spiders from depth 3, ghouls, gnolls and
jellies from depth 5, an ogre or a wraith from depth 7. A patrol is a fight with
no room, so it pays XP and leaves the room list alone. The dice are seeded from
the level, so the same level and the same steps give the same patrols.

**The town.**
The party comes ashore at the docks: the town start is Harbour Walk beside the
water, under the Long Quay, and the party screen has a **Start the game** button
that opens the town. The harbour is the open side of town; the rest of the edge is
the town wall, and two gates stand in it. The Shadow Woods Gate (north-west) leads
to the woods where a party makes its own ground, and the Mad Enchanter's Gate
(east) leads to the mountains and the dungeon. Walking onto the Mad Enchanter's
Gate takes the party into the dungeon, so the party leaves town on foot instead of
pressing a mode key. The party arrives on the entry stairs in the first level's
Entry Hall, and walking back onto those stairs puts it in town at the same gate, so
the trip is a loop and the same both ways. A party that comes up from the level
below lands on those stairs and stays in the dungeon. The Shadow Woods Gate leads to a small outdoor ground (`ShadowWoods`, a
`TownMap` of its own): a path from the gate, a clearing, a pond and a ring of
trees, drawn with grass and dark trees. The party walks back onto the return cell
to come home.

**The frontier.** The first bounty paid at the city hall, or a deep level cleared at
its boss room, grants the party the clearing in the woods and four settlers to work
it (`Frontier.grant`, `core/town/frontier.gd`). The gift comes once. While the
ground stands unbuilt, `Frontier.pointer` says "The clearing beyond the Shadow Woods
Gate is yours. The settlers wait there." — the city hall shows that line, and so
does the log when the party comes back up the entry stairs. The woods then open a build panel: Palisade, Lodgings,
Woodcutter's hut, Hunter's lodge, Farm and Quarry. Every building has a price in
copper pieces, an upkeep in copper a day, and needs settlers to work it. The
palisade comes first, the lodgings bring two more settlers and 1 gp 2 sp of rent a
day, every woodcutter's hut takes 10 gp off the next building, and the hunter's
lodge heals the party as it walks in. Most buildings bring a material: 4 timber
from the woodcutter's hut, 2 meat from the hunter's lodge, 4 grain from the farm
and 2 stone from the quarry (`Frontier.MATERIALS`). A day passes each time the
party comes back from the dungeon: `Frontier.work` puts the material in the store,
adds the rent and pays the upkeep from the purse, never below zero, and the log
says what came in and what it cost. The day itself turns in `TownClock.turn`, never
in the work, so the clock moves on every trip below whether a building stands or
not. The woods panel shows the store and the cart,
and Load fills the cart with one load of 20 units (`Frontier.load_cart`). The Open
Market buys the load at the material prices — timber 3 sp, meat 5 sp, grain 2 sp,
stone 4 sp a unit — so a trip below turns into a cart of goods and then into coin.
The day, the store and the cart live in the town file with the deed and the
buildings. A building that stands also
shows in the woods: the palisade is a line of stakes on the north side of the
clearing, and every other building is a hut with its name over the door on a fixed
spot of the clearing. The hut cells are walled off, so the party walks round them. The deed, the settlers and
the buildings live in the town file, so they come back with the party, and the
panel stays open while the party walks the woods.

`TownMap` (`core/town/town_map.gd`) lays a 31 x 23 grid of cobbles: the Market
Square, ten named streets, a harbour and fourteen buildings, each with one door on
a street. It is plain data with the same five calls the dungeon has, so the same
`DungeonWalker` walks it. The Town mode draws the street in first person from the
CC0 textures in `art/town/` (plaster wall, wooden door, cobbles, roof tiles; see
`art/town/CREDITS.md`), with a tint and a name sign on every house. Every building
also hangs a trade sign beside its door: a dark board with the trade's own mark, so
the smith shows an anvil, the tavern a mug, the temple a lantern and the inn a key.
The marks are small pixel pictures drawn from plain data (`scenes/town/trade_signs.gd`)
and turned into a texture with a nearest filter, so they need no picture file and
carry no licence. The party steps
on a doorstep and the line says "Press E to go in"; walking past a shop never
stops the party. E (or walking into the door) opens the keeper's counter: the goods,
the price in coin and a Buy button for each, and the party's own bag with a Sell
button that pays half.
`core/town/town_shops.gd` decides what each counter keeps (the smith weapons, the
armoury steel, the alchemist potions, the wizard scrolls and the enchanter runes),
with a small markup on the dear counters and a lower buy-back at the pawn shop.
Every counter sells more than it did: the catalogue is 73 items, so the general
store keeps ale, stew, a bedroll, a tinderbox, a whetstone and iron spikes, the
smith keeps a handaxe, a warhammer and a halberd, the wizard keeps three more
scrolls, the alchemist a lesser and a greater draught, and the market and the pawn
shop keep a silver cup, a brass candlestick and an old kingdom coin.

**A share of a trade.** The party can put coin into a business and take a small
part of its takings. Each counter that trades shows its share above its goods: a
tenth costs 20 days of what the whole business takes in a day, and the party may
own half of it at most. A smith takes 1 gp 6 sp a day, so a tenth of the forge
costs 32 gp and pays 1 sp 6 cp a day. `core/town/enterprise.gd` holds the numbers
and the rule, the shares live in the town file, and `TownClock.turn` pays them: it
is the one place a day changes, so the shares gather on the same clock as the day,
whether the day comes from a shift at the docks or a trip below. The temple and the
city hall take no coin for their work, so they are no trade.

**What a counter does besides sell.** Three counters carry a second action, and its
button names the money:

- The docks: **Work a shift**, which pays 1 sp 1 cp to 2 sp. A shift is a day of
work, so the town clock turns and the trades pay the party its share of the day's
takings. One shift a day, and the way home from the dungeon starts a new day. The
counter names the day and the rule: "Day 3. A shift is a day of work: the clock
turns and the shops pay your shares. A new shift comes after a trip to the dungeon."
- The armoury: **Train the party**, 2 gp a hero. Every hero gets +1 armour class that
holds until the next fight, as a shrine's guard does.
- The tavern: **Lay a wager**, 1 gp a throw. 15 or better pays 3 gp, 10 or better
pays the stake back, and anything lower loses it, so the house keeps the edge.

The rules are pure in `TownService` (`action2`, `cost2`, `work`, `wager`) and
`tools/town_actions_check.gd` covers them, the coin, the guard and the new day.

`core/town/town_service.gd` adds the one action a counter has: the temple mends and
the inn beds the party for a coin a hero (two silver a bed), and the tavern, the
quay and the stable give a line of news. The city hall keeps one bounty on the
board: taking it writes the party's name in the ledger, and the next visit pays
the reward into the purse and puts up the next notice. The coin and the looted items
live in `user://town.json` (`core/save/town_save.gd`), so the town and the dungeon
agree on the purse. The item catalogue is Pathfinder 2e: 54 `.tres` files with a
copper price, a kind, a description and, for a potion, its healing.

A 1st-level hero takes one ancestry feat and one skill feat, as Pathfinder 2e
gives. `core/data/feat_data.gd` holds the name, the kind (ancestry or skill), the
ancestry that may take it and the rules sentence, and `content/feats/` carries one
feat an ancestry plus eight 1st-level skill feats (Assurance, Cat Fall, Charming
Liar, Forager, Hobnobber, Multilingual, Quick Identification, Streetwise). The
creation screen offers the ancestry feat of the ancestry picked and the skill
feats, the hero keeps them (`Character.feats`), the save file stores them by path
and the roster shows them. The feats are records: no rule in the game reads them
yet, so they change nothing in a fight.

A finesse weapon strikes with the better of Strength and Dexterity, for the attack
roll and for the damage (`Character.strike_modifier`). A dagger, a rapier and a
shortsword are finesse (`ItemData.finesse`); a longsword is not. A weapon with
`ItemData.ranged` set shoots instead: the longbow is the one such weapon, and it
hits with the same damage dice at six cells as it does in a hand. A class with
`finesse_strikes` — the monk — does the same with its unarmed strike, so a monk
with empty hands adds the better of Strength and Dexterity.

A fist deals 1d4, but a class feature can raise it: the monk's Lethal Fist
(Powerful Fist in the rulebook) makes the fist 1d6 (`ClassData.fist_dice`). A
knee, an elbow or a head butt stay at 1d4 for every class (`Character.body_dice`),
and a weapon in hand always uses the weapon's dice.


### Skills

Every hero has the 17 Pathfinder 2e skills and Perception (`core/rules/skills.gd`).
A skill check is d20 + the ability modifier of the skill + proficiency. The
background trains two skills and the class trains two more (`trained_skills` in
`content/backgrounds/` and `content/classes/`), and Perception is trained for
every hero. Every other skill is untrained, so it adds the ability modifier only.
The roster ends with the trained skills.

Two skills have an action of their own:

- **Perception** searches a room. Press F in the dungeon and the best Perception
  in the party rolls against the room's DC (`Search.dc` = 14 plus the depth). A
  success finds a hidden cache of coin, a critical success finds twice as much,
  and a failure finds dust. One search a room, and the coin goes into the purse.
- **Stealth** opens a fight. When a battle starts, the best Stealth in the party
  rolls against the foes' Perception DC (`Stealth.dc_of` = 10 plus the best
  Perception among the foes). A creature's Perception is in its content file
  (`CreatureData.perception`), so a watchful foe is harder to sneak past than a
  blind one. A success
  puts every hero before every foe in round 1, so the party gets the first turn.
  The log says which way the check went.

### The character sheet and what the fallen drop

C opens the character sheet (`scenes/ui/sheet_view.tscn`) over the town or the
dungeon. It reads the party file and the town file, so it shows what the party has
now: the numbers (`core/rules/sheet.gd` turns a hero into lines), the six scores,
the 17 skills with their ranks, the talents with their rules sentences, the spells
with the slots left today, and the gear in hand with its runes. Keys 1 to 4 choose
a hero, and C or Escape closes the sheet. A fight takes C for a diagonal move, so
the sheet waits until the fight is over, and the creation screen has no sheet yet.

The bag under the gear block is the party's `stash` (`user://town.json`). Every
item a hero can wear — a weapon, body armour or a shield — has an Equip button: the
hero puts it on, the piece it replaces goes back into the bag in the same place,
and the party file and the town file are written as one pair, so a failed write
loses nothing. A class with no training in the armour's category still wears it,
and the note under the bag says so.

A worn piece also comes off: every piece the shown hero wears has a Take off button,
and the piece goes back in the bag, so the party passes gear from hero to hero. Every
bag row has a Drop button, and the party leaves that item behind. Both buttons write
the party file and the town file as one pair, as the Equip button does. The game is
played with keys, so the sheet is too: the focus lands on the first button, the arrow
keys move between the buttons, and Enter or Space presses one. The page scrolls, so a
long bag or a small window never pushes the note or the hint off the panel.

After a won fight that leaves goods, the sheet opens as the loot sheet: the title
says Loot and a gold line names what the fallen left, so the party hands each new
thing to a hero at once. The tail of that line fits the drop: it offers Equip only
when the drop holds a weapon, armour or shield, says Drop alone for a torch or a
potion, and sends coin alone to the purse. It opens only when the drop holds something worth handing
out: an item priced at `Loot.HAND_OUT_VALUE` (1 gp) or more. A fight that leaves only
scraps, or coin alone, writes the log line and no sheet. C or Escape closes it as
usual. `tools/sheet_check.gd` covers the three buttons and the loot sheet,
`tools/loot_sheet_check.gd` wins a real fight on a seed that leaves scraps only and
reads the shut sheet, the log line, the bag and the purse, and
`tools/sheet_picture.gd` takes the two pictures.

A won fight pays what the fallen leave (`core/dungeon/loot.gd`). The worth of a
fight is the experience of its creatures, and a band of the table says what a fight
of that worth pays, climbing from 15 cp for a skirmish to 50 gp in the deep. The
coin goes into the purse. A fight has a 45% chance of a hoard of one thing, and
every creature has a 30% chance of carrying a small thing of its own; the goods
come from the same catalogue the chests use (`Treasure.items_under`). The seed is
the fight, so a check can play a fight twice and read the same drop.
`tools/drop_check.gd` covers the rule and `tools/sheet_check.gd` the screen.

### The stairs show which way they go

A stair cell holds a Quaternius stair (CC0, `art/dungeon/stairs.glb` and
`stairs_open.glb`). The model hangs under a pivot on the cell centre, and
`explore_view.STAIRS_BOX` or `STAIRS_DOWN_BOX` sets its size. The floor is drawn
cell by cell (`_add_floor`), so the cell of a stair down is a hole with a dark
bottom (`PIT_DEPTH`). The rail stair stands on the floor for a stair up. The open
stair has no rail, so its steps show when it sinks into the hole of a stair down.
The flight turns with the party: a stair down puts its top tread at the floor line
and falls away, so the party looks down the steps; a stair up turns round, so the
steps climb away. When the party stands on the stair cell, the flight keeps the
turn it had. `tools/stairs_check.gd` reads the turn and the high end of each flight
from all four sides of the stair, on both hand-made levels; `tools/stairs_picture.gd`
takes the two pictures.

The automap marks a stair cell in bold once the party has seen it: a green tile for
a stair up, and an orange tile with a dark bar across its middle for a stair down,
the mouth of the hole its steps fall into. The bright tile stands out from the brown
floor tiles, so a stair is easy to spot on the map.


### The forge

A smith's counter shows the recipes first (`core/town/crafting.gd`). A recipe
names the item and the Crafting DC, and the materials cost half the item's price.
The party's best crafter pays the materials and rolls Crafting: a success makes
the item and puts it in the bag, a critical success gives half the materials
back, and a failure ruins them. The list runs from a dagger at DC 14 to a greater
striking rune at DC 26.

A toolkit in the bag is enough to work the forge from the party screen. The bag
shows the same recipe list and the same Crafting check, and one picker says which
hero works it. Both screens build the rows with `ForgeList.build`
(`scenes/ui/forge_list.gd`) and say the result with `Crafting.say`, so the list
and the words live in one place. A repair kit, a healer's toolkit and a thieves' toolkit all count
(`ItemData.toolkit`). Without a toolkit the forge does not show, and a craft
refuses.

### Runes

A rune is an item with `rune_kind` and `rune_value`: a potency rune adds to the
attack roll, a striking rune adds a damage die, and an armour potency rune adds to
armour class. The party screen etches a rune from the bag on a hero (Etch). The
rune is kept on the hero (`weapon_potency`, `weapon_striking`, `armor_potency`),
not on the item file, so one hero's enchantment never changes the item for the
next hero. A rune never goes down: a weaker rune of the same kind does nothing.
The roster shows the runes on the gear ("Longsword +1 striking") and the runed
strike ("2d8+4"), and a fight rolls the same dice and the same attack bonus.


The bag stands under the roster on the party screen, so what the party buys or
loots changes the game. `core/rules/equipment.gd` gives an item one slot: Equip
puts a weapon in the hand, armour on the back or a shield on the arm, and hands the
replaced piece back so it returns to the bag; Drink heals a hurt hero by the
potion's value, and a potion is not drunk when nothing ails the party. Armour that
the hero's class does not train is still worn, but the log warns that the class
adds no armour training to it. Both the party file and the town file are written
at once, so the roster, the counter and the fight all see the same gear.

**The hoards.**
A chest is rare: most rooms hold nothing. `Treasure.has_loot()` (`core/dungeon/
treasure.gd`) gives the vault and the master's room a chest every time, a guard
room or a trader one now and then, and a hall or a trap one rarely. `Treasure.hoard()`
rolls the coin and the items from the depth, the level seed and the room, so a room
pays the same on every visit. A chest pays half again the coin of its depth and
holds at least one item, taken from the dearest quarter of what the depth allows,
and up to three items deeper down. Value climbs with depth from a few silver at the
top to hundreds of gold at the bottom, and the vault and the master's room pay
double. The dungeon view draws a chest on the middle of a room that still holds a
hoard — the gold chest in the vault and the master's room — and a barrel, a crate,
a skull, a bucket, a chair, a table or a banner in a corner or against a wall of
some rooms that hold none. A torch hangs on a wall of every room, with a soft warm
glow at its flame, since the dungeon has no light of its own. The log says what it holds, and T takes it into the
purse and the bag. All these models come from the Quaternius Modular Dungeons Pack
(CC0); see `art/dungeon/CREDITS.md`.

**M5 — Rules depth and pressure.**
Recall Knowledge, exploration activities, hazards and traps, AoE templates,
persistent damage, rest and daily preparation, wandering monsters, encounter budget dial.
Done when: a fight forces a real decision about positioning or resource use.

Status: started. Rest is in. In the Dungeon, R rests and heals every hero to full in
a room with no foe left; a passage, a room with a fight still waiting and a running
fight all refuse it, and the refusal says why. `rest_check` presses the real keys,
reads the party file, and proves each of those cases. `balance_check` now measures
the whole trip: with a rest after every won fight the stand-in pair wins about 81%
of trips, and with no rest at all about 24%, so a rest is needed. The check fails
when a rested trip wins less than 3 times in 4, when a trip with no rest reaches 3
in 4, or when a rested fight takes more than 7 rounds on average. The deep rooms
hit harder than the first ones, so a wound that is never healed is carried into
more danger.

**M6 — Finish.**
Journal, save/load everywhere, options, death and party wipe handling, balance pass,
audio, title screen, one tutorial, builds for Windows (and Linux if you want).
Done when: a stranger plays for 30 minutes without asking a question.

Rough weight: M1 and M3 are about half the total work. M4 is bulk but low risk.
Do not start M4 before M3 is good.

---

## 9. Risks, with the answer

| Risk | Answer |
| --- | --- |
| PF2 rules are too big to finish | Closed subset in section 4.3. Every new rule must be needed by a room in the adventure |
| Combat AI is boring | Give it three behaviours only: close and attack, hold at range, protect the caster. Add targeting priorities after that |
| Art takes longer than code | One tileset, one wall texture set, tokens as coloured silhouettes first. Art last |
| Text writing is a real job | Budget 40 rooms x 120 words. Write in one file format, one place |
| Gold Box clunkiness | Keep the layout, remove the friction: automap, hover info, tooltips on every number, no hidden rules |
| Rules bugs eat a week | Core is pure functions plus a small test runner. Test the math, not the UI |

---

## 10. Licensing — read this before writing content

- Pathfinder 2e **rules text** is released under the **ORC license** (the remastered
  books; older books used the OGL). If we use that text or those mechanics, the game
  must follow the ORC: include the license, list the Licensed Material we use, and do
  not use Reserved Material.
- **Reserved Material** includes Paizo trademarks and non-rules content: the names
  "Pathfinder" and "Paizo", the Lost Omens setting, gods, characters, locations, and
  their art. We cannot advertise the game as "Pathfinder" without the Paizo
  Compatibility License. Safer: say "built on the Pathfinder 2e rules" only if licensed,
  otherwise say "a d20 fantasy RPG" and keep our own names everywhere.
- **"Dungeon of the Mad Alchemist"** is also the name of a free 5e one-shot by SaC Maps,
  so the game is called **"Dungeon of the Mad Enchanter"** instead. Do not copy that
  adventure's maps or text, and do not use its name.
- Do not use D&D or Gold Box trademarks either. "Inspired by the Gold Box games" is
  fine as a description of style. "Pool of Radiance 2" is not.

If this is a private hobby project that is never published, none of this matters much.
It matters the day you put a build online. Decide that now, not later.

---

## 11. Decisions I made for you (change them if you disagree)

1. GDScript, not C#. The `[dotnet]` name in `project.godot` stays unused.
2. Option A for the view: real 3D grid in a low-res viewport, pixelated.
3. Party of 4 by default, up to 6, with the encounter budget scaled.
4. Levels 1 to 5 only.
5. Four classes: Fighter, Wizard, Cleric, Rogue.
6. One dungeon, four levels, one town. No overworld travel map.
7. 2D top-down combat grid, not isometric 3D.
8. English text only, kept in one place for later localisation.

## 12. Open questions

1. Do you already have the adventure written? If yes, I plan the dungeon around it.
   If no, I write the four-level outline next.
2. Is this a hobby build or something you want to publish? It changes the licensing work.
3. Art: do you draw, do you use an asset pack, or should we plan for placeholder shapes?
4. Do you want mouse control in combat, or keyboard only?
5. Should the game teach rules with tooltips, or assume the player knows PF2?

## 13. Next three tasks

1. Set a main scene and a mode switcher, so the project runs (M0).
2. Write the rules core: dice, check with degrees, actor, AC, HP, bulk. Add a test runner.
3. Build a 10-room test dungeon and the first-person view, to prove the art pipeline
   before any content is written.
