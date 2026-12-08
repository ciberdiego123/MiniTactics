extends GutTest
## Spell effects: areas, push and pull, dash, status effects (poison, stun, slow, haste,
## shield) and exploding beetles.

const H = preload("res://test/helpers.gd")
const Main = preload("res://main.gd")

var m


func before_each() -> void:
	m = autofree(H.new_game())


# ---------------------------------------------------------------- areas

func test_area_shapes() -> void:
	assert_eq(m.area_tiles("Fireball", Vector2i(5, 5)).size(), 5, "cross: target + 4")
	assert_eq(m.area_tiles("Prayer", Vector2i(5, 5)).size(), 9, "square: target + 8")
	assert_eq(m.area_tiles("Slash", Vector2i(5, 5)), [Vector2i(5, 5)], "no area: just the target")
	assert_eq(m.area_tiles("Fireball", Vector2i(0, 0)).size(), 3, "clipped at the board edge")


func test_fireball_hits_everyone_in_the_cross_but_not_the_caster() -> void:
	var luma = H.add_unit(m, "Luma", 0, Vector2i(5, 2), ["Fireball"], 100)
	var a = H.add_unit(m, "A", 1, Vector2i(5, 5), ["Bite"], 100)
	var b = H.add_unit(m, "B", 1, Vector2i(5, 6), ["Bite"], 100)
	var friend = H.add_unit(m, "Friend", 0, Vector2i(4, 5), ["Slash"], 100)
	var outside = H.add_unit(m, "Out", 1, Vector2i(6, 6), ["Bite"], 100)
	m.resolve(luma, "Fireball", Vector2i(5, 5))
	assert_lt(a.hp, 100)
	assert_lt(b.hp, 100)
	assert_lt(friend.hp, 100, "friendly fire")
	assert_eq(outside.hp, 100, "diagonal is outside a cross")
	assert_eq(luma.hp, 100)


func test_area_heal_only_heals_allies() -> void:
	var ilse = H.add_unit(m, "Ilse", 0, Vector2i(5, 5), ["Prayer"], 30)
	var ally = H.add_unit(m, "Ally", 0, Vector2i(5, 6), ["Slash"], 30)
	var foe = H.add_unit(m, "Foe", 1, Vector2i(6, 6), ["Bite"], 30)
	ally.hp = 10
	foe.hp = 10
	m.resolve(ilse, "Prayer", Vector2i(5, 6))
	assert_gt(ally.hp, 10)
	assert_eq(foe.hp, 10)


# ---------------------------------------------------------------- push, pull, dash

func test_push_moves_the_target_away() -> void:
	var wren = H.add_unit(m, "Wren", 0, Vector2i(5, 5), ["Recoil Shot"])
	var foe = H.add_unit(m, "Foe", 1, Vector2i(6, 5), ["Bite"], 100)
	m.resolve(wren, "Recoil Shot", foe)
	assert_eq(foe.pos, Vector2i(8, 5))


func test_pushing_into_a_rock_hurts() -> void:
	var wren = H.add_unit(m, "Wren", 0, Vector2i(5, 5), ["Recoil Shot"])
	var foe = H.add_unit(m, "Foe", 1, Vector2i(6, 5), ["Bite"], 100)
	m.obstacles[Vector2i(7, 5)] = "rock"
	m.rng.seed = 3
	var expected_hit: int = 100 - m.rng.randi_range(4, 6)
	m.rng.seed = 3
	m.resolve(wren, "Recoil Shot", foe)
	assert_eq(foe.pos, Vector2i(6, 5), "didn't move")
	assert_eq(foe.hp, expected_hit - 6, "3 damage per tile it couldn't travel")


func test_push_stops_at_the_board_edge() -> void:
	var wren = H.add_unit(m, "Wren", 0, Vector2i(7, 5), ["Recoil Shot"])
	var foe = H.add_unit(m, "Foe", 1, Vector2i(8, 5), ["Bite"], 100)
	m.resolve(wren, "Recoil Shot", foe)
	assert_eq(foe.pos, Vector2i(9, 5))


func test_hook_pulls_the_target_next_to_the_caster() -> void:
	var thorne = H.add_unit(m, "Thorne", 0, Vector2i(2, 5), ["Hook"])
	var foe = H.add_unit(m, "Foe", 1, Vector2i(6, 5), ["Bite"], 30)
	m.resolve(thorne, "Hook", foe)
	assert_eq(foe.pos, Vector2i(3, 5))
	assert_eq(foe.hp, 30, "hook does no damage")


func test_charge_dashes_next_to_the_target() -> void:
	var bram = H.add_unit(m, "Bram", 0, Vector2i(5, 2), ["Charge"])
	var foe = H.add_unit(m, "Foe", 1, Vector2i(5, 5), ["Bite"], 100)
	m.resolve(bram, "Charge", foe)
	assert_eq(bram.pos, Vector2i(5, 4))
	assert_between(100 - foe.hp, 5, 8)


func test_slam_pushes_everyone_it_hits() -> void:
	var king = H.add_unit(m, "King", 1, Vector2i(5, 5), ["Slam"])
	var a = H.add_unit(m, "A", 0, Vector2i(5, 6), ["Slash"], 100)
	var b = H.add_unit(m, "B", 0, Vector2i(6, 6), ["Slash"], 100)
	m.resolve(king, "Slam", a)
	assert_eq(a.pos, Vector2i(5, 7))
	assert_lt(b.hp, 100)
	assert_ne(b.pos, Vector2i(6, 6), "also pushed")


# ---------------------------------------------------------------- status effects

func start_turn_of(u) -> void:
	m.turn_idx = m.units.find(u)
	m.start_turn()


func test_poison_hurts_at_the_start_of_each_turn_then_wears_off() -> void:
	var foe = H.add_unit(m, "Foe", 1, Vector2i(5, 5), ["Bite"], 100)
	m.add_status(foe, "poison", 3, 3)
	for i in 3:
		start_turn_of(foe)
	assert_eq(foe.hp, 91)
	start_turn_of(foe)
	assert_eq(foe.hp, 91, "worn off after 3 turns")
	assert_eq(foe.statuses, [])


func test_poison_arrow_poisons() -> void:
	var wren = H.add_unit(m, "Wren", 0, Vector2i(2, 5), ["Poison Arrow"])
	var foe = H.add_unit(m, "Foe", 1, Vector2i(6, 5), ["Bite"], 100)
	m.resolve(wren, "Poison Arrow", foe)
	assert_eq(m.status_total(foe, "poison"), 3)


func test_poison_can_kill_and_the_turn_moves_on() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(0, 0))
	var foe = H.add_unit(m, "Foe", 1, Vector2i(5, 5), ["Bite"], 2)
	var other = H.add_unit(m, "Other", 1, Vector2i(9, 9))
	m.add_status(foe, "poison", 3, 2)
	start_turn_of(foe)
	assert_false(m.units.has(foe))
	assert_same(m.current(), other, "the next unit plays")


func test_stun_skips_a_turn() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(0, 0))
	var foe = H.add_unit(m, "Foe", 1, Vector2i(5, 5), ["Bite"])
	m.add_status(foe, "stun", 0, 1)
	start_turn_of(foe)
	assert_same(m.current(), hero, "back to the hero")
	assert_eq(m.round_num, 2)
	assert_eq(foe.statuses, [], "stun is used up")


func test_slow_and_haste_change_mp_next_turn() -> void:
	var a = H.add_unit(m, "A", 0, Vector2i(0, 0))
	m.add_status(a, "slow", 1, 1)
	start_turn_of(a)
	assert_eq(a.mp, a.max_mp - 1)
	m.add_status(a, "haste", 2, 1)
	start_turn_of(a)
	assert_eq(a.mp, a.max_mp + 2)
	start_turn_of(a)
	assert_eq(a.mp, a.max_mp, "back to normal")


func test_shield_absorbs_damage_first() -> void:
	var foe = H.add_unit(m, "Foe", 1, Vector2i(5, 5), ["Bite"], 100)
	m.add_status(foe, "shield", 10, 2)
	var r: Array = m.take_damage(null, foe, 7, Color.WHITE)
	assert_eq(r, [0, 7])
	assert_eq(foe.hp, 100)
	assert_eq(m.status_total(foe, "shield"), 3)
	r = m.take_damage(null, foe, 7, Color.WHITE)
	assert_eq(r, [4, 3])
	assert_eq(foe.hp, 96)
	assert_eq(m.status_total(foe, "shield"), 0)


func test_poison_goes_through_shields() -> void:
	var foe = H.add_unit(m, "Foe", 1, Vector2i(5, 5), ["Bite"], 100)
	m.add_status(foe, "shield", 10, 3)
	m.add_status(foe, "poison", 3, 1)
	start_turn_of(foe)
	assert_eq(foe.hp, 97)
	assert_eq(m.status_total(foe, "shield"), 10)


func test_stun_does_not_stack() -> void:
	var foe = H.add_unit(m, "Foe", 1, Vector2i(5, 5), ["Bite"])
	m.add_status(foe, "stun", 0, 1)
	m.add_status(foe, "stun", 0, 1)
	assert_eq(foe.statuses.size(), 1)


# ---------------------------------------------------------------- spell summaries

func test_summaries_describe_the_effects() -> void:
	assert_eq(m.spell_summary("Fireball"), "5 AP, range 3-5, cross area, 5-8 damage, once every 2 turns")
	assert_eq(m.spell_summary("Hook"), "3 AP, range 2-4 in a line, pulls the target in, once every 2 turns")
	assert_eq(m.spell_summary("Poison Arrow"), "4 AP, range 2-6, 3-5 damage, poison 3 per turn for 3 turns, once every 2 turns")
	assert_eq(m.spell_summary("Detonate"), "2 AP, on itself, 3x3 area, 10-14 damage, the caster dies")


# ---------------------------------------------------------------- bomb beetles

func test_detonate_hurts_around_and_kills_the_beetle() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 6), ["Slash"], 100)
	var far = H.add_unit(m, "Far", 0, Vector2i(5, 8), ["Slash"], 100)
	var tick = H.add_unit(m, "Tick", 1, Vector2i(5, 5), ["Detonate"])
	H.add_unit(m, "Other", 1, Vector2i(0, 0))
	m.resolve(tick, "Detonate", tick)
	assert_false(m.units.has(tick))
	assert_between(100 - hero.hp, 10, 14)
	assert_eq(far.hp, 100)


func test_beetles_explode_when_killed() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 6), ["Slash"], 100)
	var tick = m.make_unit("beetle", "Tick", Vector2i(5, 5))
	m.add_unit(tick)
	H.add_unit(m, "Other", 1, Vector2i(0, 0))
	tick.hp = 1
	m.resolve(hero, "Slash", tick)
	assert_false(m.units.has(tick))
	assert_between(100 - hero.hp, 10, 14, "caught in the blast")


func test_beetle_chain_reaction() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(0, 0), ["Spark"], 100)
	var a = m.make_unit("beetle", "A", Vector2i(5, 5))
	var b = m.make_unit("beetle", "B", Vector2i(6, 5))
	m.add_unit(a)
	m.add_unit(b)
	b.hp = 5  # sure to die in the blast
	m.kill(a)
	assert_false(m.units.has(b), "the blast set off the second beetle")
	assert_true(m.game_over)
