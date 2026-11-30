extends RefCounted
## Shared helpers for the tests. Builds a bare game (no scene tree, no UI,
## no starting units or rocks) so each test can set up exactly the board it needs.

const Main = preload("res://main.gd")


## A bare game with a fixed random seed. Monster turns don't play by themselves,
## so tests can step through turns with start_turn() / end_turn().
static func new_game(seed := 1) -> Node2D:
	var m = Main.new()
	m.rng.seed = seed
	m.auto_ai = false
	return m


static func add_unit(m, name: String, team: int, pos: Vector2i, spells := ["Slash"], hp := 30):
	var u = Main.Unit.new(name, team, "knight", Color.WHITE, hp, spells, pos)
	m.add_unit(u)
	return u
