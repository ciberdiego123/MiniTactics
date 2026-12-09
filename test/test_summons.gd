extends GutTest
## Summons (Orrin's turret, King Gloop's slimelets) and traps (Orrin's Snare Trap).

const H = preload("res://test/helpers.gd")

var m
var orrin
var foe


func before_each() -> void:
	m = autofree(H.new_game())
	orrin = m.make_unit("summoner", "Orrin", Vector2i(5, 5))
	m.add_unit(orrin)
	foe = H.add_unit(m, "Foe", 1, Vector2i(5, 1), ["Bite"], 100)
	m.start_turn()


# ---------------------------------------------------------------- summons

func test_turret_appears_on_the_target_tile() -> void:
	assert_true(m.can_cast_on(orrin, "Turret", Vector2i(6, 5)))
	m.resolve(orrin, "Turret", Vector2i(6, 5))
	var t = m.unit_at(Vector2i(6, 5))
	assert_not_null(t)
	assert_eq(t.role, "turret")
	assert_eq(t.team, 0)
	assert_true(t.summoned)
	assert_same(t.summoner, orrin)


func test_summons_need_an_empty_tile() -> void:
	H.add_unit(m, "Ally", 0, Vector2i(6, 5))
	assert_false(m.can_cast_on(orrin, "Turret", Vector2i(6, 5)), "taken by a unit")
	m.obstacles[Vector2i(4, 5)] = "water"
	assert_false(m.can_cast_on(orrin, "Turret", Vector2i(4, 5)), "water")


func test_summon_acts_right_after_its_summoner() -> void:
	m.resolve(orrin, "Turret", Vector2i(6, 5))
	var t = m.unit_at(Vector2i(6, 5))
	assert_eq(m.units.find(t), m.units.find(orrin) + 1)
	m.end_turn()
	assert_same(m.current(), t)


func test_only_one_turret_at_a_time() -> void:
	m.resolve(orrin, "Turret", Vector2i(6, 5))
	orrin.cooldowns.clear()
	orrin.ap = 6
	assert_false(m.can_cast(orrin, "Turret", Vector2i(4, 5)))


func test_players_cannot_control_summons() -> void:
	m.resolve(orrin, "Turret", Vector2i(6, 5))
	m.end_turn()
	assert_false(m.hero_can_act(), "the turret plays on its own")


func test_summons_vanish_when_their_summoner_dies() -> void:
	H.add_unit(m, "Other hero", 0, Vector2i(0, 9))
	m.resolve(orrin, "Turret", Vector2i(6, 5))
	m.kill(orrin)
	assert_null(m.unit_at(Vector2i(6, 5)))
	assert_false(m.game_over)


func test_summons_do_not_count_for_victory_or_defeat() -> void:
	m.resolve(orrin, "Turret", Vector2i(6, 5))
	orrin.hp = 0
	m.kill(orrin)
	assert_true(m.game_over, "Orrin was the last real hero")


func test_killing_the_summoner_mid_order_keeps_the_turn_right() -> void:
	var hero2 = H.add_unit(m, "Hero2", 0, Vector2i(0, 9))
	m.resolve(orrin, "Turret", Vector2i(6, 5))  # order: Orrin, Turret, Foe, Hero2
	m.end_turn()
	m.end_turn()  # Foe's turn
	m.kill(orrin)  # Orrin and the turret go
	assert_same(m.current(), foe)
	m.end_turn()
	assert_same(m.current(), hero2)


func test_king_spawns_slimelets_with_numbered_names() -> void:
	var king = m.make_unit("king", "King Gloop", Vector2i(2, 2))
	m.add_unit(king)
	var a = m.summon(king, "slimelet", Vector2i(2, 3))
	var b = m.summon(king, "slimelet", Vector2i(3, 2))
	assert_eq(a.name, "Slimelet")
	assert_eq(b.name, "Slimelet 2")
	assert_eq(a.team, 1)


func test_king_spawns_when_he_can() -> void:
	var king = m.make_unit("king", "King Gloop", Vector2i(5, 3))
	m.add_unit(king)
	var choice: Array = m.enemy_choice(king)
	assert_eq(choice[0], "Spawn")
	assert_true(choice[1] is Vector2i, "on an empty tile")
	assert_eq(m.dist(choice[1], king.pos), 1)


# ---------------------------------------------------------------- traps

func test_traps_stop_and_hurt_the_first_enemy() -> void:
	m.resolve(orrin, "Snare Trap", Vector2i(5, 3))
	assert_eq(m.traps.size(), 1)
	foe.pos = Vector2i(5, 3)
	foe.mp = 3
	assert_true(m.trigger_trap(foe))
	assert_between(100 - foe.hp, 8, 11)
	assert_eq(foe.mp, 0, "can't move any further")
	assert_eq(m.traps.size(), 0, "used up")


func test_traps_ignore_their_own_side() -> void:
	m.resolve(orrin, "Snare Trap", Vector2i(5, 3))
	var ally = H.add_unit(m, "Ally", 0, Vector2i(5, 3))
	assert_false(m.trigger_trap(ally))
	assert_eq(m.traps.size(), 1)


func test_at_most_two_traps_the_oldest_goes() -> void:
	for g in [Vector2i(5, 3), Vector2i(4, 4), Vector2i(6, 4)]:
		m.resolve(orrin, "Snare Trap", g)
	assert_eq(m.traps.size(), 2)
	assert_null(m.trap_at(Vector2i(5, 3)), "the first trap is gone")


func test_cannot_trap_an_occupied_tile_or_an_existing_trap() -> void:
	m.resolve(orrin, "Snare Trap", Vector2i(5, 3))
	assert_false(m.target_ok(orrin, "Snare Trap", Vector2i(5, 3)))
	assert_false(m.target_ok(orrin, "Snare Trap", foe.pos))


func test_pushing_onto_a_trap_springs_it() -> void:
	m.resolve(orrin, "Snare Trap", Vector2i(5, 3))
	var wren = H.add_unit(m, "Wren", 0, Vector2i(5, 1), ["Recoil Shot"])
	foe.pos = Vector2i(5, 2)
	wren.pos = Vector2i(5, 1)
	m.resolve(wren, "Recoil Shot", foe)  # pushed from (5,2) toward (5,4), stops on the trap at (5,3)
	assert_eq(m.traps.size(), 0)


func test_pulling_across_a_trap_springs_it() -> void:
	m.resolve(orrin, "Snare Trap", Vector2i(3, 1))
	var thorne = H.add_unit(m, "Thorne", 0, Vector2i(1, 1), ["Hook"])
	assert_true(m.can_cast_on(thorne, "Hook", foe.pos))
	m.resolve(thorne, "Hook", foe)  # pulled from (5,1) toward (2,1), crosses the trap at (3,1)
	assert_eq(foe.pos, Vector2i(3, 1), "the pull stops on the trap")
	assert_eq(m.traps.size(), 0)
	assert_lt(foe.hp, 100)
	assert_eq(foe.mp, 0)


func test_dashing_across_a_trap_stops_the_charge() -> void:
	m.resolve(orrin, "Snare Trap", Vector2i(7, 5))
	var brute = H.add_unit(m, "Brute", 1, Vector2i(8, 5), ["Charge"], 50)
	assert_eq(m.dash_stop(brute, orrin.pos), Vector2i(7, 5))
	m.resolve(brute, "Charge", orrin)  # would land on (6,5), but the trap at (7,5) is in the way
	assert_eq(brute.pos, Vector2i(7, 5))
	assert_eq(m.traps.size(), 0)
	assert_lt(brute.hp, 50)
	assert_eq(orrin.hp, orrin.max_hp, "snared before reaching its target: no hit")


func test_dashing_without_a_trap_lands_next_to_the_target() -> void:
	var brute = H.add_unit(m, "Brute", 1, Vector2i(8, 5), ["Charge"], 50)
	assert_eq(m.dash_stop(brute, orrin.pos), Vector2i(6, 5))
	m.resolve(brute, "Charge", orrin)
	assert_eq(brute.pos, Vector2i(6, 5))
	assert_lt(orrin.hp, orrin.max_hp)


func test_traps_go_when_their_owner_dies() -> void:
	H.add_unit(m, "Other hero", 0, Vector2i(0, 9))
	m.resolve(orrin, "Snare Trap", Vector2i(5, 3))
	m.kill(orrin)
	assert_eq(m.traps.size(), 0)
