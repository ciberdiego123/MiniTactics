extends GutTest
## Grid helpers: screen <-> tile conversion, bounds, distance, unit lookup.

const H = preload("res://test/helpers.gd")
const Main = preload("res://main.gd")

var m


func before_each() -> void:
	m = autofree(H.new_game())


# ---------------------------------------------------------------- g2s / s2g

func test_tile_zero_is_drawn_at_origin() -> void:
	assert_eq(m.g2s(Vector2i(0, 0)), Main.ORIGIN)


func test_grid_axes_point_down_right_and_down_left() -> void:
	var o: Vector2 = m.g2s(Vector2i(0, 0))
	assert_eq(m.g2s(Vector2i(1, 0)) - o, Vector2(Main.TW * 0.5, Main.TH * 0.5), "+x goes down-right")
	assert_eq(m.g2s(Vector2i(0, 1)) - o, Vector2(-Main.TW * 0.5, Main.TH * 0.5), "+y goes down-left")


func test_screen_round_trip_for_every_tile() -> void:
	var wrong := []
	for y in Main.H:
		for x in Main.W:
			var g := Vector2i(x, y)
			if m.s2g(m.g2s(g)) != g:
				wrong.append(g)
	assert_eq(wrong, [], "tiles that don't map back to themselves")


func test_points_inside_a_tile_map_to_that_tile() -> void:
	var g := Vector2i(4, 7)
	var c: Vector2 = m.g2s(g)
	# Offsets well inside the 64x32 diamond, towards each corner.
	for off in [Vector2(20, 0), Vector2(-20, 0), Vector2(0, 10), Vector2(0, -10), Vector2(8, 5)]:
		assert_eq(m.s2g(c + off), g, "offset %s" % off)


func test_points_past_a_tile_corner_map_to_the_neighbour() -> void:
	var g := Vector2i(4, 7)
	var c: Vector2 = m.g2s(g)
	# (16, 8) is the midpoint of the edge shared with the +x neighbour; go 20% past each edge midpoint.
	assert_eq(m.s2g(c + Vector2(16, 8) * 1.2), g + Vector2i(1, 0), "past the lower-right edge")
	assert_eq(m.s2g(c + Vector2(-16, 8) * 1.2), g + Vector2i(0, 1), "past the lower-left edge")
	assert_eq(m.s2g(c + Vector2(16, -8) * 1.2), g + Vector2i(0, -1), "past the upper-right edge")
	assert_eq(m.s2g(c + Vector2(-16, -8) * 1.2), g + Vector2i(-1, 0), "past the upper-left edge")


# ---------------------------------------------------------------- in_bounds

func test_corners_are_in_bounds() -> void:
	for g in [Vector2i(0, 0), Vector2i(Main.W - 1, 0), Vector2i(0, Main.H - 1), Vector2i(Main.W - 1, Main.H - 1)]:
		assert_true(m.in_bounds(g), str(g))


func test_tiles_just_outside_are_out_of_bounds() -> void:
	for g in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(Main.W, 0), Vector2i(0, Main.H), Vector2i(-1, -1)]:
		assert_false(m.in_bounds(g), str(g))


# ---------------------------------------------------------------- dist

func test_dist_to_self_is_zero() -> void:
	assert_eq(m.dist(Vector2i(3, 3), Vector2i(3, 3)), 0)


func test_dist_counts_straight_steps() -> void:
	assert_eq(m.dist(Vector2i(2, 2), Vector2i(5, 2)), 3)
	assert_eq(m.dist(Vector2i(2, 2), Vector2i(2, 0)), 2)


func test_diagonal_costs_two_steps() -> void:
	assert_eq(m.dist(Vector2i(2, 2), Vector2i(3, 3)), 2)
	assert_eq(m.dist(Vector2i(0, 0), Vector2i(9, 9)), 18)


func test_dist_is_symmetric() -> void:
	var a := Vector2i(1, 8)
	var b := Vector2i(6, 3)
	assert_eq(m.dist(a, b), m.dist(b, a))


# ---------------------------------------------------------------- unit_at

func test_unit_at_finds_the_unit_on_a_tile() -> void:
	var a = H.add_unit(m, "A", 0, Vector2i(2, 3))
	var b = H.add_unit(m, "B", 1, Vector2i(7, 1))
	assert_same(m.unit_at(Vector2i(2, 3)), a)
	assert_same(m.unit_at(Vector2i(7, 1)), b)


func test_unit_at_empty_tile_is_null() -> void:
	H.add_unit(m, "A", 0, Vector2i(2, 3))
	assert_null(m.unit_at(Vector2i(3, 2)))
