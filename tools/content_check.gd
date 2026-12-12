extends SceneTree
## Headless check of the content the party screen offers (PLAN.md, M1).
##
## Run from the project folder:
##   godot --headless --script res://tools/content_check.gd
##
## It loads the listed content files the way the pickers do, and compares the list
## with the files on disk, so a new file cannot be forgotten. It also runs inside an
## exported build, which proves the content is in the pack:
##   game.exe --headless --script res://tools/content_check.gd
## Exit code 0 = pass, 1 = at least one wrong result.

var _failures := 0
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run()
	return true


func _run() -> void:
	var ancestries := PartyBuilder.ancestries()
	var backgrounds := PartyBuilder.backgrounds()
	var classes := PartyBuilder.classes()
	var weapons := PartyBuilder.weapons()
	_int(ancestries.size(), 6, "six ancestries load")
	_int(backgrounds.size(), 8, "eight backgrounds load")
	_int(classes.size(), 12, "twelve classes load")
	_int(weapons.size(), 13, "thirteen weapons load")
	_expect(ancestries[0] != null and ancestries[0].display_name != "", "an ancestry carries a name")
	_expect(backgrounds[0] != null and backgrounds[0].boosts.size() == 2, "a background carries two boosts")
	_expect(classes[0] != null and classes[0].hit_points > 0, "a class carries hit points")

	# The hand-written list must match the folder, so a new file cannot be missed.
	_listed(PartyBuilder.ANCESTRY_DIR, PartyBuilder.ANCESTRIES, "ancestries")
	_listed(PartyBuilder.BACKGROUND_DIR, PartyBuilder.BACKGROUNDS, "backgrounds")
	_listed(PartyBuilder.CLASS_DIR, PartyBuilder.CLASSES, "classes")
	_listed(PartyBuilder.ITEM_DIR, PartyBuilder.ITEMS, "items")
	_listed(PartyBuilder.FEAT_DIR, PartyBuilder.FEATS, "feats")
	_listed(Spells.SPELL_DIR, Spells.SPELLS, "spells")
	_folder_class("res://content/spells", "SpellData", "spell files")
	_int(Spells.all().size(), 29, "twenty-nine spells load")
	_int(Spells.MAX_RANK, 3, "the game has three spell ranks")
	_int(Spells.rank_level(2), 3, "the 2nd rank arrives at the 3rd level")
	_int(Spells.rank_level(3), 5, "the 3rd rank arrives at the 5th level")
	_int(Spells.slots_for(2, 2), 0, "a 2nd-level caster has no 2nd-rank slot")
	_int(Spells.slots_for(5, 3), 2, "a 5th-level caster has two 3rd-rank slots")
	var deep: Array[String] = []
	for tradition in ["arcane", "divine", "occult", "primal"]:
		var ranks := {}
		for spell in Spells.for_tradition(tradition):
			ranks[spell.rank] = true
		if not ranks.has(2) or not ranks.has(3):
			deep.append(tradition)
	_expect(deep.is_empty(), "every tradition has a spell of the 2nd and 3rd rank (%s)" % ", ".join(deep))
	# An area spell names a shape, holds its size, and never rolls an attack.
	var bad_area: Array[String] = []
	for spell in Spells.all():
		if spell.area == "":
			continue
		if not spell.area in ["cone", "burst"]:
			bad_area.append(spell.display_name)
		if spell.defense == "ac":
			bad_area.append(spell.display_name)
		if spell.area == "burst" and spell.area_cells < 1:
			bad_area.append(spell.display_name)
	_expect(bad_area.is_empty(), "every area spell has a shape (%s)" % ", ".join(bad_area))
	var burn := Spells.by_name("Burning Hands")
	_expect(burn != null and burn.area == "cone", "Burning Hands is a fan")
	var burst := Spells.by_name("Heal Burst")
	_expect(burst != null and burst.area == "burst" and burst.heals, "a heal burst heals in a circle")
	# Every caster class must be able to harm with a cantrip and with a spell of
	# the first rank, so a fight never leaves it without a spell.
	var armless: Array[String] = []
	for job in classes:
		if job.tradition == "":
			continue
		var harm_cantrip := false
		var harm_first := false
		for spell in Spells.for_tradition(job.tradition):
			if spell.damage == "" or spell.heals or spell.buffs:
				continue
			if spell.rank == 0:
				harm_cantrip = true
			elif spell.rank == 1:
				harm_first = true
		if not harm_cantrip or not harm_first:
			armless.append(job.display_name)
	_expect(armless.is_empty(), "every caster class harms with a cantrip and a first-rank spell (%s)" % ", ".join(armless))
	var harm := Spells.by_name("Harm")
	_expect(harm != null and harm.defense == "fortitude", "Harm is a Fortitude save")
	var casting: Array[String] = []
	for job in classes:
		if job.tradition != "":
			casting.append(job.display_name)
	_int(casting.size(), 5, "five classes cast spells (%s)" % ", ".join(casting))
	var thin: Array[String] = []
	for job in classes:
		if job.tradition == "":
			continue
		var cantrips := 0
		var first_rank := 0
		for spell in Spells.for_tradition(job.tradition):
			if spell.rank == 0:
				cantrips += 1
			elif spell.rank == 1:
				first_rank += 1
		if cantrips < 3 or first_rank < 2:
			thin.append("%s (%d cantrips, %d first rank)" % [job.display_name, cantrips, first_rank])
	_expect(thin.is_empty(), "every caster class has spells (%s)" % ", ".join(thin))

	# Creature, encounter and room content (PLAN.md, M4).
	_folder_class("res://content/creatures", "CreatureData", "creature files")
	_folder_class("res://content/encounters", "EncounterData", "encounter files")
	_folder_class("res://content/dungeon/level_1", "RoomData", "level 1 room files")
	_folder_class("res://content/dungeon/level_2", "RoomData", "level 2 room files")

	var goblin := load("res://content/creatures/goblin_warrior.tres") as CreatureData
	_int(goblin.hit_points, 5, "a goblin has 5 hit points")
	_int(goblin.xp_value, 30, "a goblin is worth 30 XP")

	var guard_room := load("res://content/encounters/guard_room.tres") as EncounterData
	var fighters := guard_room.fighters()
	_int(fighters.size(), guard_room.size(), "an encounter builds one fighter per creature")
	_int(guard_room.icons().size(), fighters.size(), "an encounter gives every fighter a picture")
	_expect(fighters[0].xp_value == 30, "a fighter keeps the XP")
	_expect(fighters[0].team == Combatant.TEAM_ENEMY, "an encounter builds enemies")
	_expect(fighters[2].display_name == "Goblin Warrior 3", "same-named creatures are numbered")

	# Every room file is on its level's list and points at a fight in content/encounters.
	_int(DungeonLevel.ROOM_FILES.size(), 2, "the dungeon has room files for two levels")
	var used := {}
	var orphan_files: Array[String] = []
	var bare: Array[String] = []
	var elsewhere: Array[String] = []
	for depth in DungeonLevel.ROOM_FILES.size():
		var dir_path: String = DungeonLevel.ROOM_DIRS[depth]
		var listed: Array = DungeonLevel.ROOM_FILES[depth]
		for name in _files_in(dir_path):
			if not listed.has(dir_path.path_join(name)):
				orphan_files.append(name)
		for path in listed:
			var room := load(path) as RoomData
			if room == null or room.display_name == "" or room.text == "":
				bare.append(path.get_file())
				continue
			if room.encounter == null:
				continue
			used[room.encounter.resource_path] = true
			if not room.encounter.resource_path.begins_with("res://content/encounters/"):
				elsewhere.append(room.encounter.resource_path)
		_int(
			listed.size(),
			DungeonLevel.new(depth).room_count(),
			"level %d lists a file per room" % (depth + 1),
		)
	_expect(orphan_files.is_empty(), "no room file is off its level's list (%s)" % ", ".join(orphan_files))
	_expect(bare.is_empty(), "every room file has a name and a text (%s)" % ", ".join(bare))
	_expect(elsewhere.is_empty(), "every room fight lives in content/encounters (%s)" % ", ".join(elsewhere))

	# Every creature has real numbers, and every encounter has real creatures.
	var creature_files := _files_in("res://content/creatures")
	_int(creature_files.size(), 20, "twenty creatures have their own file")
	var weak: Array[String] = []
	var unguarded: Array[String] = []
	var bad_spell: Array[String] = []
	for file in creature_files:
		var creature := load("res://content/creatures".path_join(file)) as CreatureData
		if creature == null or creature.display_name == "" or creature.hit_points <= 0:
			weak.append(file)
		elif creature.xp_value <= 0 or Strike.parse_dice(creature.damage) == Vector2i.ZERO:
			weak.append(file)
		elif creature.icon == null:
			weak.append(file)
		if creature != null and creature.fortitude == 0 and creature.reflex == 0 and creature.will == 0:
			unguarded.append(file)
		if creature != null:
			for path in creature.spells:
				if Spells.from_path(String(path)) == null:
					bad_spell.append(file)
			if not creature.spells.is_empty() and creature.spell_dc <= 0:
				bad_spell.append(file)
	_expect(unguarded.is_empty(), "every creature has saving throws (%s)" % ", ".join(unguarded))
	_expect(bad_spell.is_empty(), "every creature spell loads and has a DC (%s)" % ", ".join(bad_spell))
	_expect(
		weak.is_empty(),
		"every creature has a name, hit points, XP, damage and a picture (%s)" % ", ".join(weak),
	)

	var fight_files := _files_in("res://content/encounters")
	_int(fight_files.size(), 22, "twenty-two encounters have their own file")
	var hollow: Array[String] = []
	for file in fight_files:
		var fight := load("res://content/encounters".path_join(file)) as EncounterData
		if fight == null or fight.size() == 0 or fight.line == "":
			hollow.append(file)
		elif fight.fighters().size() != fight.size():
			hollow.append(file)
	_expect(hollow.is_empty(), "every encounter has a line and real creatures (%s)" % ", ".join(hollow))

	# Every fight has a battlefield of its own, with room for its fighters.
	var loose: Array[String] = []
	for file in fight_files:
		var fight := load("res://content/encounters".path_join(file)) as EncounterData
		if fight == null or not _board_ok(fight):
			loose.append(file)
	_expect(loose.is_empty(), "every encounter has a battlefield that fits it (%s)" % ", ".join(loose))

	# The deep rooms and the wandering patrols use these fights too, so they are
	# not orphans.
	for path in DungeonHistory.fights():
		used[path] = true
	for path in Wandering.fights():
		used[path] = true

	# No fight is left without a room.
	var orphan: Array[String] = []
	for file in fight_files:
		if not used.has("res://content/encounters".path_join(file)):
			orphan.append(file)
	_expect(orphan.is_empty(), "no encounter file is left without a room (%s)" % ", ".join(orphan))

	print("")
	if _failures == 0:
		print("CONTENT CHECK PASSED")
		quit(0)
	else:
		print("CONTENT CHECK FAILED: %d problem(s)" % _failures)
		quit(1)


## True when the battlefield of the encounter is rows of equal length that carry
## only the four tile marks, enough open floor for the party and the creatures, and
## one open area: a foe must not stand where no one can walk. A door is shut, so it
## counts as stone here, as it does in a fight.
func _board_ok(fight: EncounterData) -> bool:
	var rows := fight.battle_shape
	if rows.size() < 3:
		return false
	var width: int = String(rows[0]).length()
	var open_cells := 0
	var start := Vector2i(-1, -1)
	for y in rows.size():
		var text := String(rows[y])
		if text.length() != width:
			return false
		for x in width:
			var mark := text[x]
			if mark != "#" and mark != "." and mark != "D" and mark != "A":
				return false
			if mark == "#" or mark == "D":
				continue
			open_cells += 1
			if start.x < 0:
				start = Vector2i(x, y)
	if open_cells < fight.size() + 2:
		return false

	# Walk the whole room from the first open cell: every open cell must be reached.
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var sides := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for side in sides:
			var next: Vector2i = cell + side
			if next.x < 0 or next.y < 0 or next.x >= width or next.y >= rows.size():
				continue
			var mark := String(rows[next.y])[next.x]
			if seen.has(next) or mark == "#" or mark == "D":
				continue
			seen[next] = true
			queue.append(next)
	return seen.size() == open_cells


## The .tres files of a folder, by file name. An exported build names a file
## ".tres.remap", so that suffix comes off first.
func _files_in(dir_path: String) -> Array[String]:
	var list: Array[String] = []
	for file in DirAccess.get_files_at(dir_path):
		var name := file.trim_suffix(".remap")
		if name.ends_with(".tres"):
			list.append(name)
	return list


## Every .tres in `dir` loads with the script class `wanted`, so a half-written
## file fails here instead of in the game.
func _folder_class(dir_path: String, wanted: String, label: String) -> void:
	var names := _files_in(dir_path)
	var wrong: Array[String] = []
	for name in names:
		var loaded: Resource = load(dir_path.path_join(name))
		var script: Script = null if loaded == null else loaded.get_script()
		if script == null or script.get_global_name() != wanted:
			wrong.append(name)
	_expect(names.size() > 0 and wrong.is_empty(), "%s are all %s (%s)" % [label, wanted, ", ".join(wrong)])


## Every .tres in `dir` appears on the list, and nothing else does. An exported build
## names a file ".tres.remap", so that suffix comes off before the comparison.
func _listed(dir_path: String, listed: Array, label: String) -> void:
	var on_disk: Array[String] = []
	for name in _files_in(dir_path):
		on_disk.append(dir_path.path_join(name))
	var missing: Array[String] = []
	for path in on_disk:
		if not listed.has(path):
			missing.append(path.get_file())
	_expect(missing.is_empty(), "%s match the folder (%s)" % [label, ", ".join(missing)])
	_expect(on_disk.size() == listed.size(), "%s list has no stale path" % label)


func _int(got: int, want: int, label: String) -> void:
	if got == want:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  %s (want %d, got %d)" % [label, want, got])


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok    ", label)
	else:
		_failures += 1
		printerr("  FAIL  ", label)
