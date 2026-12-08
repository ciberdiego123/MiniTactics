extends GutTest
## Spell rules: range (in_range), AP + range (can_cast), spell data and descriptions.

const H = preload("res://test/helpers.gd")
const Main = preload("res://main.gd")

var m


func before_each() -> void:
	m = autofree(H.new_game())


func caster(spells: Array, pos := Vector2i(5, 5)):
	return H.add_unit(m, "Caster", 0, pos, spells)


# ---------------------------------------------------------------- spell data

func test_every_spell_has_sane_data() -> void:
	for sn in Main.SPELLS:
		var s = Main.SPELLS[sn]
		assert_true(s["min"] <= s["max"], "%s: min range <= max range" % sn)
		assert_true(s["amt"][0] <= s["amt"][1], "%s: amount low <= high" % sn)
		assert_between(s["ap"], 1, 6, "%s: AP cost fits in a 6 AP turn" % sn)
		assert_true(s.has("col"), "%s: has an effect colour" % sn)


# ---------------------------------------------------------------- in_range

func test_firebolt_range_is_2_to_5() -> void:
	var u = caster(["Firebolt"])
	assert_false(m.in_range(u, "Firebolt", Vector2i(6, 5)), "distance 1: too close")
	assert_true(m.in_range(u, "Firebolt", Vector2i(7, 5)), "distance 2")
	assert_true(m.in_range(u, "Firebolt", Vector2i(8, 7)), "distance 5")
	assert_false(m.in_range(u, "Firebolt", Vector2i(9, 7)), "distance 6: too far")


func test_slash_only_hits_adjacent_tiles() -> void:
	var u = caster(["Slash"])
	for d in Main.DIRS:
		assert_true(m.in_range(u, "Slash", Vector2i(5, 5) + d), "adjacent %s" % d)
	assert_false(m.in_range(u, "Slash", Vector2i(6, 6)), "diagonal is distance 2")
	assert_false(m.in_range(u, "Slash", Vector2i(5, 5)), "not on itself")


func test_mend_can_target_the_caster() -> void:
	var u = caster(["Mend"])
	assert_true(m.in_range(u, "Mend", Vector2i(5, 5)))
	assert_true(m.in_range(u, "Mend", Vector2i(5, 8)), "distance 3")
	assert_false(m.in_range(u, "Mend", Vector2i(5, 9)), "distance 4")


func test_range_ignores_rocks() -> void:
	# in_range only checks the distance; line of sight is checked by can_cast (see test_sight.gd).
	var u = caster(["Firebolt"])
	m.obstacles[Vector2i(6, 5)] = true
	assert_true(m.in_range(u, "Firebolt", Vector2i(7, 5)))


# ---------------------------------------------------------------- can_cast

func test_can_cast_needs_enough_ap() -> void:
	var u = caster(["Firebolt"])
	var target := Vector2i(7, 5)
	u.ap = 4
	assert_true(m.can_cast(u, "Firebolt", target), "exactly 4 AP")
	u.ap = 3
	assert_false(m.can_cast(u, "Firebolt", target), "3 AP is not enough")


func test_can_cast_needs_range_even_with_ap() -> void:
	var u = caster(["Firebolt"])
	u.ap = 6
	assert_false(m.can_cast(u, "Firebolt", Vector2i(6, 5)))


func test_two_slashes_fit_in_one_turn() -> void:
	var u = caster(["Slash"])
	u.ap = u.max_ap - Main.SPELLS["Slash"]["ap"]
	assert_true(m.can_cast(u, "Slash", Vector2i(6, 5)), "second Slash")
	u.ap -= Main.SPELLS["Slash"]["ap"]
	assert_false(m.can_cast(u, "Slash", Vector2i(6, 5)), "no third Slash")


# ---------------------------------------------------------------- spell_summary

func test_spell_summaries() -> void:
	assert_eq(m.spell_summary("Firebolt"), "4 AP, range 2-5, 6-10 damage")
	assert_eq(m.spell_summary("Slash"), "3 AP, range 1, 9-13 damage")
	assert_eq(m.spell_summary("Mend"), "3 AP, range 0-3, heals 7-10")
