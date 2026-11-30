extends GutTest
## Combat: damage and healing rolls (resolve), deaths (kill), victory and defeat.
## resolve() applies a spell's effect without its animation, so it can run outside the scene tree.

const H = preload("res://test/helpers.gd")
const Main = preload("res://main.gd")

var m


func before_each() -> void:
	m = autofree(H.new_game())


# ---------------------------------------------------------------- damage

func test_damage_stays_within_the_spell_range() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 5), ["Slash"])
	var foe = H.add_unit(m, "Foe", 1, Vector2i(6, 5), ["Bite"], 10000)
	for sn in ["Slash", "Firebolt", "Bite", "Spit"]:
		var lo: int = Main.SPELLS[sn]["amt"][0]
		var hi: int = Main.SPELLS[sn]["amt"][1]
		var seen := {}
		for i in 200:
			var before: int = foe.hp
			m.resolve(hero, sn, foe)
			var dmg: int = before - foe.hp
			seen[dmg] = true
			if dmg < lo or dmg > hi:
				fail_test("%s did %d damage, expected %d-%d" % [sn, dmg, lo, hi])
				return
		assert_eq(seen.size(), hi - lo + 1, "%s: every value from %d to %d comes up" % [sn, lo, hi])


func test_same_seed_gives_same_rolls() -> void:
	var rolls := []
	for run in 2:
		var g = autofree(H.new_game(42))
		var a = H.add_unit(g, "A", 0, Vector2i(0, 0))
		var b = H.add_unit(g, "B", 1, Vector2i(1, 0), ["Bite"], 10000)
		var seq := []
		for i in 10:
			var before: int = b.hp
			g.resolve(a, "Slash", b)
			seq.append(before - b.hp)
		rolls.append(seq)
	assert_eq(rolls[0], rolls[1])


func test_damage_flashes_and_wobbles_the_target() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 5))
	var foe = H.add_unit(m, "Foe", 1, Vector2i(6, 5), ["Bite"], 100)
	m.resolve(hero, "Slash", foe)
	assert_gt(foe.flash, 0.0)
	assert_eq(foe.squash, Main.SQUASH_TIME)


# ---------------------------------------------------------------- healing

func test_heal_never_goes_above_max_hp() -> void:
	var mage = H.add_unit(m, "Mage", 0, Vector2i(5, 5), ["Mend"])
	for i in 50:
		mage.hp = mage.max_hp - 2
		m.resolve(mage, "Mend", mage)
		assert_eq(mage.hp, mage.max_hp)


func test_heal_at_full_hp_does_nothing() -> void:
	var mage = H.add_unit(m, "Mage", 0, Vector2i(5, 5), ["Mend"])
	m.resolve(mage, "Mend", mage)
	assert_eq(mage.hp, mage.max_hp)


func test_heal_amount_is_within_the_spell_range() -> void:
	var mage = H.add_unit(m, "Mage", 0, Vector2i(5, 5), ["Mend"], 100)
	for i in 100:
		mage.hp = 50
		m.resolve(mage, "Mend", mage)
		assert_between(mage.hp - 50, 7, 10)


# ---------------------------------------------------------------- deaths

func test_unit_dies_at_zero_hp() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 5))
	H.add_unit(m, "Other", 1, Vector2i(0, 0))
	var foe = H.add_unit(m, "Foe", 1, Vector2i(6, 5), ["Bite"], 1)
	m.resolve(hero, "Slash", foe)
	assert_false(m.units.has(foe), "removed from the board and turn order")
	assert_null(m.unit_at(Vector2i(6, 5)), "its tile is free")


func test_unit_survives_above_zero_hp() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 5))
	var foe = H.add_unit(m, "Foe", 1, Vector2i(6, 5), ["Bite"], 14)  # Slash does at most 13
	m.resolve(hero, "Slash", foe)
	assert_true(m.units.has(foe))
	assert_gt(foe.hp, 0)


func test_death_is_logged() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 5))
	H.add_unit(m, "Other", 1, Vector2i(0, 0))
	var foe = H.add_unit(m, "Foe", 1, Vector2i(6, 5), ["Bite"], 1)
	m.resolve(hero, "Slash", foe)
	assert_eq(m.log_lines[-1], "Foe is defeated!")


# ---------------------------------------------------------------- victory / defeat

func test_game_goes_on_while_both_sides_stand() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 5))
	H.add_unit(m, "Foe 1", 1, Vector2i(6, 5), ["Bite"], 1)
	H.add_unit(m, "Foe 2", 1, Vector2i(0, 0))
	m.resolve(hero, "Slash", m.unit_at(Vector2i(6, 5)))
	assert_false(m.game_over)


func test_killing_the_last_monster_wins() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 5))
	var foe = H.add_unit(m, "Foe", 1, Vector2i(6, 5), ["Bite"], 1)
	m.resolve(hero, "Slash", foe)
	assert_true(m.game_over)
	assert_eq(m.units, [hero], "only the hero is left")


func test_losing_the_last_hero_is_defeat() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 5), ["Slash"], 1)
	var foe = H.add_unit(m, "Foe", 1, Vector2i(6, 5), ["Bite"])
	m.resolve(foe, "Bite", hero)
	assert_true(m.game_over)
	assert_eq(m.units, [foe], "only the monster is left")
