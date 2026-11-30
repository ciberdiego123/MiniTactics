extends GutTest
## Movement: which tiles a unit can reach with its MP (compute_reach) and the path to them (path_to).

const H = preload("res://test/helpers.gd")
const Main = preload("res://main.gd")

var m


func before_each() -> void:
	m = autofree(H.new_game())


func reach_from(pos: Vector2i, mp: int):
	var u = H.add_unit(m, "Mover", 0, pos)
	u.mp = mp
	m.compute_reach(u)
	return u


# ---------------------------------------------------------------- compute_reach

func test_open_board_reach_is_a_diamond() -> void:
	reach_from(Vector2i(5, 5), 3)
	# 1 + 4 + 8 + 12 tiles at distance 0..3
	assert_eq(m.reachable.size(), 25)
	var wrong := []
	for g in m.reachable:
		if m.reachable[g] != m.dist(Vector2i(5, 5), g):
			wrong.append(g)
	assert_eq(wrong, [], "on an open board, the cost to each tile is its distance")


func test_zero_mp_can_only_stay_put() -> void:
	reach_from(Vector2i(5, 5), 0)
	assert_eq(m.reachable.keys(), [Vector2i(5, 5)])


func test_reach_is_clipped_by_board_edges() -> void:
	reach_from(Vector2i(0, 0), 3)
	# Tiles with x + y <= 3 inside the board: 1 + 2 + 3 + 4
	assert_eq(m.reachable.size(), 10)
	for g in m.reachable:
		assert_true(m.in_bounds(g), "%s is on the board" % g)


func test_rocks_cannot_be_entered() -> void:
	m.obstacles[Vector2i(6, 5)] = true
	reach_from(Vector2i(5, 5), 3)
	assert_false(m.reachable.has(Vector2i(6, 5)))


func test_rocks_force_a_detour() -> void:
	m.obstacles[Vector2i(6, 5)] = true
	# (7, 5) is 2 steps away in a straight line, but going around the rock takes 4.
	reach_from(Vector2i(5, 5), 3)
	assert_false(m.reachable.has(Vector2i(7, 5)), "too far with 3 MP")
	m.units.clear()
	reach_from(Vector2i(5, 5), 4)
	assert_eq(m.reachable.get(Vector2i(7, 5)), 4, "reachable with 4 MP via the detour")


func test_other_units_block_movement() -> void:
	H.add_unit(m, "Ally", 0, Vector2i(6, 5))
	H.add_unit(m, "Enemy", 1, Vector2i(4, 5))
	reach_from(Vector2i(5, 5), 3)
	assert_false(m.reachable.has(Vector2i(6, 5)), "can't stand on an ally")
	assert_false(m.reachable.has(Vector2i(4, 5)), "can't stand on an enemy")
	assert_false(m.reachable.has(Vector2i(7, 5)), "can't walk through the ally; the detour costs 4 MP")


func test_walled_in_unit_cannot_move() -> void:
	for d in Main.DIRS:
		m.obstacles[Vector2i(5, 5) + d] = true
	reach_from(Vector2i(5, 5), 3)
	assert_eq(m.reachable.keys(), [Vector2i(5, 5)])


# ---------------------------------------------------------------- path_to

func test_path_to_own_tile_is_empty() -> void:
	reach_from(Vector2i(5, 5), 3)
	assert_eq(m.path_to(Vector2i(5, 5)), [])


func test_paths_are_valid_single_steps_of_the_right_length() -> void:
	m.obstacles[Vector2i(6, 5)] = true
	m.obstacles[Vector2i(5, 4)] = true
	var start := Vector2i(5, 5)
	reach_from(start, 3)
	for g in m.reachable:
		if g == start:
			continue
		var path: Array = m.path_to(g)
		assert_eq(path.size(), m.reachable[g], "path length to %s matches its cost" % g)
		assert_eq(path[-1], g, "path to %s ends there" % g)
		var prev := start
		for step in path:
			assert_eq(m.dist(prev, step), 1, "step %s -> %s is one tile" % [prev, step])
			assert_false(m.obstacles.has(step), "path to %s avoids rocks" % g)
			prev = step


func test_path_goes_around_a_rock() -> void:
	m.obstacles[Vector2i(6, 5)] = true
	reach_from(Vector2i(5, 5), 4)
	var path: Array = m.path_to(Vector2i(7, 5))
	assert_eq(path.size(), 4)
	assert_false(path.has(Vector2i(6, 5)))
