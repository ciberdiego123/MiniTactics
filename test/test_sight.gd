extends GutTest
## Line of sight and targeting rules: what blocks a spell, straight lines, target types.

const H = preload("res://test/helpers.gd")

var m
var u


func before_each() -> void:
	m = autofree(H.new_game())
	u = H.add_unit(m, "Caster", 0, Vector2i(2, 5), ["Firebolt"])


func test_clear_line_has_sight() -> void:
	assert_true(m.has_los(Vector2i(2, 5), Vector2i(7, 5)))
	assert_true(m.has_los(Vector2i(2, 5), Vector2i(6, 8)))


func test_rock_in_between_blocks_sight() -> void:
	m.obstacles[Vector2i(4, 5)] = "rock"
	assert_false(m.has_los(Vector2i(2, 5), Vector2i(7, 5)))
	assert_false(m.can_cast(u, "Firebolt", Vector2i(6, 5)))


func test_trees_and_graves_block_but_water_does_not() -> void:
	for kind in ["tree", "grave"]:
		m.obstacles[Vector2i(4, 5)] = kind
		assert_false(m.has_los(Vector2i(2, 5), Vector2i(6, 5)), kind)
	m.obstacles[Vector2i(4, 5)] = "water"
	assert_true(m.has_los(Vector2i(2, 5), Vector2i(6, 5)), "water")


func test_units_in_between_block_sight() -> void:
	H.add_unit(m, "Wall", 1, Vector2i(4, 5))
	assert_false(m.has_los(Vector2i(2, 5), Vector2i(6, 5)))
	assert_false(m.can_cast(u, "Firebolt", Vector2i(6, 5)))


func test_the_target_itself_does_not_block() -> void:
	H.add_unit(m, "Target", 1, Vector2i(6, 5))
	assert_true(m.can_cast(u, "Firebolt", Vector2i(6, 5)))


func test_sight_is_symmetric() -> void:
	m.obstacles[Vector2i(4, 4)] = "rock"
	m.obstacles[Vector2i(6, 7)] = "rock"
	var a := Vector2i(1, 2)
	for y in 10:
		for x in 10:
			var b := Vector2i(x, y)
			if not m.obstacles.has(b):
				assert_eq(m.has_los(a, b), m.has_los(b, a), "%s <-> %s" % [a, b])


func test_corner_touch_is_allowed_when_one_side_is_open() -> void:
	# The line from (0,0) to (3,1) passes exactly through the corner shared by
	# (1,0), (2,0), (1,1) and (2,1). One blocked side is fine, both sides block it.
	m.obstacles[Vector2i(2, 0)] = "rock"
	assert_true(m.has_los(Vector2i(0, 0), Vector2i(3, 1)), "one side of the corner is open")
	m.obstacles[Vector2i(1, 1)] = "rock"
	assert_false(m.has_los(Vector2i(0, 0), Vector2i(3, 1)), "both sides blocked")


func test_spell_range_ignores_sight_but_casting_does_not() -> void:
	m.obstacles[Vector2i(4, 5)] = "rock"
	assert_true(m.in_range(u, "Firebolt", Vector2i(6, 5)))
	assert_false(m.can_cast(u, "Firebolt", Vector2i(6, 5)))


func test_line_spells_need_a_straight_line() -> void:
	var bram = H.add_unit(m, "Bram", 0, Vector2i(5, 5), ["Charge"])
	H.add_unit(m, "Foe", 1, Vector2i(7, 5))
	H.add_unit(m, "Diag", 1, Vector2i(6, 6))
	assert_true(m.can_cast_on(bram, "Charge", Vector2i(7, 5)))
	assert_false(m.can_cast_on(bram, "Charge", Vector2i(6, 6)), "not in a line")


func test_charge_needs_a_free_landing_tile() -> void:
	var bram = H.add_unit(m, "Bram", 0, Vector2i(5, 5), ["Charge"])
	H.add_unit(m, "Foe", 1, Vector2i(5, 8))
	assert_true(m.can_cast_on(bram, "Charge", Vector2i(5, 8)))
	m.obstacles[Vector2i(5, 7)] = "water"
	assert_false(m.can_cast_on(bram, "Charge", Vector2i(5, 8)), "can't land in water")


func test_target_types() -> void:
	var cleric = H.add_unit(m, "Ilse", 0, Vector2i(5, 5), ["Haste", "Prayer", "Smite"])
	var ally = H.add_unit(m, "Ally", 0, Vector2i(5, 7))
	var foe = H.add_unit(m, "Foe", 1, Vector2i(7, 5))
	assert_true(m.can_cast_on(cleric, "Haste", ally.pos), "haste on an ally")
	assert_false(m.can_cast_on(cleric, "Haste", foe.pos), "haste is for allies only")
	assert_true(m.can_cast_on(cleric, "Prayer", Vector2i(4, 5)), "area heal on an empty tile")
	assert_false(m.can_cast_on(cleric, "Smite", Vector2i(4, 5)), "single target needs a unit")


func test_self_spells_only_target_the_caster() -> void:
	var tick = H.add_unit(m, "Tick", 1, Vector2i(5, 5), ["Detonate"])
	assert_true(m.can_cast_on(tick, "Detonate", Vector2i(5, 5)))
	assert_false(m.can_cast_on(tick, "Detonate", Vector2i(5, 6)))


func test_cooldown_blocks_casting_until_it_runs_out() -> void:
	var luma = H.add_unit(m, "Luma", 0, Vector2i(0, 0), ["Fireball"])
	m.pay(luma, "Fireball")
	assert_eq(luma.cooldowns["Fireball"], 2)
	luma.ap = 6
	assert_false(m.can_cast(luma, "Fireball", Vector2i(0, 4)))
	m.turn_idx = m.units.find(luma)
	m.start_turn()
	assert_false(m.can_cast(luma, "Fireball", Vector2i(0, 4)), "1 turn left")
	m.start_turn()
	assert_true(m.can_cast(luma, "Fireball", Vector2i(0, 4)), "ready again")
