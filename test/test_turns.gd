extends GutTest
## Turn flow: AP/MP reset, turn order, rounds, and keeping the turn order right when units die.

const H = preload("res://test/helpers.gd")

var m
var a
var b
var c
var d


# Turn order A (hero), B (monster), C (hero), D (monster), like the real game.
func before_each() -> void:
	m = autofree(H.new_game())
	a = H.add_unit(m, "A", 0, Vector2i(0, 0))
	b = H.add_unit(m, "B", 1, Vector2i(9, 0))
	c = H.add_unit(m, "C", 0, Vector2i(0, 9))
	d = H.add_unit(m, "D", 1, Vector2i(9, 9))
	m.start_turn()


func kill_now(u) -> void:
	u.hp = 0
	m.kill(u)


# ---------------------------------------------------------------- order and rounds

func test_game_starts_with_the_first_unit_in_round_1() -> void:
	assert_same(m.current(), a)
	assert_eq(m.round_num, 1)


func test_turns_follow_the_order() -> void:
	for expected in [b, c, d]:
		m.end_turn()
		assert_same(m.current(), expected)
	assert_eq(m.round_num, 1)


func test_round_goes_up_after_the_last_unit() -> void:
	for i in 4:
		m.end_turn()
	assert_same(m.current(), a)
	assert_eq(m.round_num, 2)


func test_start_of_turn_restores_ap_and_mp() -> void:
	m.end_turn()  # B's turn
	a.ap = 0
	a.mp = 0
	for i in 3:
		m.end_turn()  # C, D, then back to A
	assert_same(m.current(), a)
	assert_eq(a.ap, a.max_ap)
	assert_eq(a.mp, a.max_mp)


func test_start_of_turn_computes_reach_for_the_new_unit() -> void:
	m.end_turn()
	assert_true(m.reachable.has(b.pos))
	assert_true(m.reachable.has(b.pos + Vector2i(-1, 0)), "B can step left")


func test_no_more_turns_after_game_over() -> void:
	m.game_over = true
	m.end_turn()
	assert_same(m.current(), a)


# ---------------------------------------------------------------- deaths and the turn order

func test_death_earlier_in_the_order_keeps_the_current_unit() -> void:
	m.end_turn()
	m.end_turn()  # C's turn
	kill_now(b)  # B is before C
	assert_same(m.current(), c, "still C's turn")
	m.end_turn()
	assert_same(m.current(), d, "then D")


func test_death_later_in_the_order_is_skipped() -> void:
	kill_now(b)  # A's turn, B is next
	m.end_turn()
	assert_same(m.current(), c, "B's turn is skipped")


func test_death_of_the_last_unit_in_the_order_wraps_to_a_new_round() -> void:
	m.end_turn()
	m.end_turn()  # C's turn
	kill_now(d)  # D was last
	m.end_turn()
	assert_same(m.current(), a)
	assert_eq(m.round_num, 2)


func test_death_of_the_first_unit_in_the_order() -> void:
	m.end_turn()  # B's turn
	kill_now(a)
	assert_same(m.current(), b, "still B's turn")
	m.end_turn()
	m.end_turn()  # C, D
	m.end_turn()  # new round
	assert_same(m.current(), b, "B now opens the round")
	assert_eq(m.round_num, 2)


# ---------------------------------------------------------------- escape and pause

func esc_event() -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.pressed = true
	return e


func test_escape_cancels_the_selected_spell_first() -> void:
	m.selected_spell = a.spells[0]
	m._unhandled_input(esc_event())
	assert_eq(m.selected_spell, "")
	m._unhandled_input(esc_event())  # nothing selected: opens the pause menu (no UI here)
	assert_eq(m.selected_spell, "")
