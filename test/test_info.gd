extends GutTest
## Info screens: spell details, where roles appear (bestiary), unit cards and spell blocks.

const H = preload("res://test/helpers.gd")
const Roles = preload("res://data/roles.gd")
const Info = preload("res://data/info.gd")
const Cards = preload("res://draw/cards.gd")


func details(sn: String) -> Dictionary:
	var out := {}
	for row in Info.spell_details(sn):
		out[row[0]] = row[1]
	return out


# ---------------------------------------------------------------- spell details

func test_details_explain_range_target_and_effect() -> void:
	var d := details("Firebolt")
	assert_eq(d["Range"], "2-5, needs line of sight")
	assert_eq(d["Target"], "any unit, friend or foe")
	assert_eq(d["Effect"], "6-10 damage")
	assert_false(d.has("Area"))
	assert_false(d.has("Cooldown"))


func test_details_of_an_area_spell_with_a_cooldown() -> void:
	var d := details("Fireball")
	assert_string_contains(d["Area"], "cross")
	assert_string_contains(d["Area"], "hits friends too")
	assert_eq(d["Target"], "any open tile")
	assert_eq(d["Cooldown"], "once every 2 turns")


func test_details_of_special_spells() -> void:
	assert_string_contains(details("Charge")["Range"], "in a straight line")
	assert_string_contains(details("Charge")["Effect"], "dashes next to the target")
	assert_eq(details("Slash")["Range"], "1 (next to the caster)")
	assert_eq(details("Mend")["Range"], "0-3, the caster included, needs line of sight")
	assert_string_contains(details("Prayer")["Area"], "heals allies only")
	var det := details("Detonate")
	assert_eq(det["Range"], "on itself")
	assert_false(det.has("Target"))
	assert_string_contains(det["Area"], "around the caster")
	assert_string_contains(det["Effect"], "the caster dies")
	assert_string_contains(details("Poison Arrow")["Effect"], "poison: 3 damage at the start of each turn for 3 turns")
	assert_string_contains(details("Turret")["Effect"], "Summons a rune turret (15 HP)")
	assert_string_contains(details("Snare Trap")["Effect"], "8-11 damage and can't move any further")


func test_every_spell_has_an_effect() -> void:
	for sn in Roles.SPELLS:
		var d := details(sn)
		assert_true(d.has("Range"), sn)
		assert_ne(d["Effect"], "-", sn)


func test_main_uses_the_shared_summary() -> void:
	var m = autofree(H.new_game())
	for sn in Roles.SPELLS:
		assert_eq(m.spell_summary(sn), Info.spell_summary(sn), sn)


# ---------------------------------------------------------------- roles in the campaign

func test_appearances_follow_the_levels() -> void:
	assert_eq(Info.first_level("knight"), 0)
	assert_eq(Info.first_level("skeleton"), 1)
	assert_eq(Info.first_level("king"), 6)
	assert_eq(Info.names_of("slime"), ["Mossy", "Glob"])


func test_summons_appear_with_their_summoner() -> void:
	assert_eq(Info.summoners_of("turret"), ["summoner"])
	assert_eq(Info.summoners_of("slimelet"), ["king"])
	assert_eq(Info.summoners_of("knight"), [])
	assert_eq(Info.first_level("turret"), Info.first_level("summoner"))
	assert_eq(Info.first_level("slimelet"), 6)


func test_every_role_appears_somewhere() -> void:
	for rid in Roles.ROLES:
		assert_gt(Info.first_level(rid), -1, rid)


func test_levels_text() -> void:
	assert_eq(Info.levels_text("king"), "Level 7")
	assert_eq(Info.levels_text("summoner"), "Levels 6 and 7")
	assert_string_starts_with(Info.levels_text("slime"), "Levels 1, 2")


func test_role_kinds() -> void:
	assert_eq(Info.role_kind("knight"), "Hero")
	assert_eq(Info.role_kind("slime"), "Monster")
	assert_eq(Info.role_kind("king"), "Boss")
	assert_eq(Info.role_kind("turret"), "Hero summon")
	assert_eq(Info.role_kind("slimelet"), "Monster summon")


func test_every_ai_unit_explains_how_it_fights() -> void:
	for rid in Roles.ROLES:
		var r: Dictionary = Roles.ROLES[rid]
		if r["team"] == 1 or r.get("summon", false):
			assert_ne(r.get("behaviour", ""), "", rid)


# ---------------------------------------------------------------- cards

func test_a_card_can_be_built_for_every_role() -> void:
	for rid in Roles.ROLES:
		var card = autofree(Cards.unit_card(Cards.role_data(rid)))
		assert_not_null(card, rid)


func test_a_spell_block_can_be_built_for_every_spell() -> void:
	for sn in Roles.SPELLS:
		assert_not_null(autofree(Cards.spell_block(sn, "A", 1)), sn)


func test_bestiary_card_data() -> void:
	var d := Cards.role_data("knight")
	assert_eq(d["name"], "Bram")
	assert_string_contains(d["seen"], "Level")
	assert_eq(Cards.role_data("slime")["name"], "Slime")


# ---------------------------------------------------------------- unit card in a fight

func test_card_opens_and_closes_with_escape() -> void:
	var m = autofree(H.new_game())
	var a = H.add_unit(m, "A", 0, Vector2i(1, 1))
	H.add_unit(m, "B", 1, Vector2i(5, 5))
	m.start_turn()
	m.open_card(a)
	assert_same(m.card_unit, a)
	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.pressed = true
	m._unhandled_input(e)
	assert_null(m.card_unit)


func test_card_data_reflects_the_live_unit() -> void:
	var m = autofree(H.new_game())
	var a = m.make_unit("archer", "Wren", Vector2i(1, 1))
	m.add_unit(a)
	H.add_unit(m, "B", 1, Vector2i(5, 5))
	a.hp = 10
	a.cooldowns["Poison Arrow"] = 1
	m.add_status(a, "poison", 3, 2)
	var d: Dictionary = m.card_data(a)
	assert_eq(d["hp"], 10)
	assert_eq(d["cooldowns"]["Poison Arrow"], 1)
	assert_string_contains(d["status"], "Poison 3/turn")
	assert_true(d["keys"])
