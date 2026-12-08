extends GutTest
## Level and role data: every level is well formed and loads into a playable board.

const H = preload("res://test/helpers.gd")
const Main = preload("res://main.gd")
const Levels = preload("res://data/levels.gd")
const Roles = preload("res://data/roles.gd")
const Characters = preload("res://draw/characters.gd")


func test_campaign_has_5_to_7_levels() -> void:
	assert_between(Levels.LEVELS.size(), 5, 7)


func test_every_role_is_well_formed() -> void:
	for id in Roles.ROLES:
		var r: Dictionary = Roles.ROLES[id]
		for key in ["title", "team", "kind", "hp", "ap", "mp", "spells", "color", "lore"]:
			assert_true(r.has(key), "%s has %s" % [id, key])
		assert_true(Characters.INFO.has(r["kind"]), "%s: kind %s has a drawing" % [id, r["kind"]])
		assert_between(r["spells"].size(), 1, 3, "%s: 1-3 spells (A, Z, E)" % id)
		for sn in r["spells"]:
			assert_true(Main.SPELLS.has(sn), "%s: spell %s exists" % [id, sn])
			assert_true(Main.SPELLS[sn]["ap"] <= r["ap"], "%s can afford %s" % [id, sn])


func test_every_spell_is_used_by_a_role() -> void:
	var used := {}
	for id in Roles.ROLES:
		for sn in Roles.ROLES[id]["spells"]:
			used[sn] = true
	for sn in Main.SPELLS:
		assert_true(used.has(sn), "%s is used" % sn)


func test_every_level_is_well_formed() -> void:
	for i in Levels.LEVELS.size():
		var lv: Dictionary = Levels.LEVELS[i]
		var tag := "level %d (%s)" % [i + 1, lv["name"]]
		assert_true(Levels.BIOMES.has(lv["biome"]), "%s: biome exists" % tag)
		assert_eq(lv["map"].size(), Main.H, "%s: %d rows" % [tag, Main.H])
		for row in lv["map"]:
			assert_eq(row.length(), Main.W, "%s: row '%s' has %d columns" % [tag, row, Main.W])
			for ch in row:
				assert_true(ch in ".#~^+123456abcdef", "%s: known map character '%s'" % [tag, ch])
		assert_between(lv["heroes"].size(), 1, 4, "%s: 1-4 heroes" % tag)
		assert_between(lv["monsters"].size(), 1, 6, "%s: 1-6 monsters" % tag)
		for e in lv["heroes"]:
			assert_eq(Roles.ROLES[e[0]]["team"], 0, "%s: %s is a hero role" % [tag, e[0]])
		for e in lv["monsters"]:
			assert_eq(Roles.ROLES[e[0]]["team"], 1, "%s: %s is a monster role" % [tag, e[0]])


func test_every_unit_has_exactly_one_start_tile() -> void:
	for i in Levels.LEVELS.size():
		var lv: Dictionary = Levels.LEVELS[i]
		var expected: int = lv["heroes"].size() + lv["monsters"].size()
		var markers := 0
		for row in lv["map"]:
			for ch in row:
				if ch in "123456abcdef":
					markers += 1
		assert_eq(markers, expected, "level %d: one marker per unit" % (i + 1))
		for e in Levels.roster(lv):
			assert_not_null(e["pos"], "level %d: %s has a start tile" % [i + 1, e["name"]])


func test_unit_names_are_unique_within_a_level() -> void:
	for i in Levels.LEVELS.size():
		var seen := {}
		for e in Levels.roster(Levels.LEVELS[i]):
			assert_false(seen.has(e["name"]), "level %d: %s appears once" % [i + 1, e["name"]])
			seen[e["name"]] = true


func test_every_level_loads_and_units_can_reach_each_other() -> void:
	for i in Levels.LEVELS.size():
		var m = autofree(H.new_game())
		m.load_level(i)
		assert_eq(m.units.size(), Levels.LEVELS[i]["heroes"].size() + Levels.LEVELS[i]["monsters"].size())
		# Flood fill over open ground (ignoring units) from the first hero.
		var seen := {m.units[0].pos: true}
		var q := [m.units[0].pos]
		while not q.is_empty():
			var c = q.pop_front()
			for d in Main.DIRS:
				var n = c + d
				if m.in_bounds(n) and not m.obstacles.has(n) and not seen.has(n):
					seen[n] = true
					q.append(n)
		for u in m.units:
			assert_true(seen.has(u.pos), "level %d: %s is reachable" % [i + 1, u.name])


func test_turn_order_alternates_starting_with_a_hero() -> void:
	var m = autofree(H.new_game())
	m.load_level(0)
	var names: Array = m.units.map(func(u): return u.name)
	assert_eq(names, ["Bram", "Mossy", "Luma", "Glob", "Fizz"])


func test_extra_monsters_go_at_the_end_of_the_order() -> void:
	var lv := {"heroes": [["knight", "H1"]], "monsters": [["slime", "M1"], ["slime", "M2"]],
		"map": ["1ab......."]}
	var names: Array = Levels.roster(lv).map(func(e): return e["name"])
	assert_eq(names, ["H1", "M1", "M2"])


func test_load_level_reads_terrain() -> void:
	var m = autofree(H.new_game())
	m.load_level(1)  # Old Graveyard: gravestones, rocks and water
	var kinds := {}
	for g in m.obstacles:
		kinds[m.obstacles[g]] = true
	assert_true(kinds.has("grave"))
	assert_true(kinds.has("rock"))
	assert_true(kinds.has("water"))
	assert_eq(m.obstacles.get(Vector2i(6, 0)), "grave")


func test_units_get_their_role_stats() -> void:
	var m = autofree(H.new_game())
	m.load_level(6)  # Gloop's Pool
	var king = m.units.filter(func(u): return u.role == "king")[0]
	assert_eq(king.name, "King Gloop")
	assert_eq(king.max_hp, Roles.ROLES["king"]["hp"])
	assert_eq(king.hp, king.max_hp)
	assert_eq(king.max_ap, 8)
	assert_eq(king.max_mp, 2)
	assert_eq(king.title, "Slime king")
	assert_eq(king.team, 1)


func test_colour_override() -> void:
	var m = autofree(H.new_game())
	m.load_level(0)
	var glob = m.units.filter(func(u): return u.name == "Glob")[0]
	var mossy = m.units.filter(func(u): return u.name == "Mossy")[0]
	assert_ne(glob.color, mossy.color)
	assert_eq(mossy.color, Roles.ROLES["slime"]["color"])


func test_new_roles_per_level() -> void:
	assert_eq(Levels.new_roles(0), ["knight", "mage", "slime", "spitter"])
	assert_eq(Levels.new_roles(1), ["archer", "skeleton"])
	assert_eq(Levels.new_roles(4), [], "Foggy Marsh brings no new characters")


func test_every_role_appears_in_the_campaign() -> void:
	var seen := {}
	for lv in Levels.LEVELS:
		for e in lv["heroes"] + lv["monsters"]:
			seen[e[0]] = true
	for id in Roles.ROLES:
		if Roles.ROLES[id].get("summon", false):
			assert_false(seen.has(id), "%s is only summoned" % id)
		else:
			assert_true(seen.has(id), "%s appears in a level" % id)
