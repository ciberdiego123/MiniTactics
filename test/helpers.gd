extends RefCounted
## Shared helpers for the tests. Builds a bare game (no scene tree, no UI,
## no starting units or rocks) so each test can set up exactly the board it needs.

const Main = preload("res://main.gd")


static func new_game() -> Node2D:
	return Main.new()


static func add_unit(m, name: String, team: int, pos: Vector2i, spells := ["Slash"]):
	var u = Main.Unit.new(name, team, "knight", Color.WHITE, 30, spells, pos)
	m.add_unit(u)
	return u
