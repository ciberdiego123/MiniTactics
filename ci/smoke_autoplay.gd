extends SceneTree
## Smoke test: loads the real game scene for every level of the campaign and plays the
## heroes automatically until each fight ends, with animations, monster AI and UI running.
## Exits with code 0 when every level reaches victory or defeat, 1 if one errors or stalls.
## Winning is not required: the point is that every level loads and plays to the end.
##
##   godot --headless --path . --script res://ci/smoke_autoplay.gd

const Levels = preload("res://data/levels.gd")
const LEVEL_TIME_LIMIT_MS := 120000

var m
var level := -1
var started := 0
var hero_actions := 0
var results := []


func _initialize() -> void:
	Engine.time_scale = 8.0  # speed up animations and AI delays
	next_level()


func next_level() -> void:
	if m != null:
		m.queue_free()
		m = null
	level += 1
	if level >= Levels.LEVELS.size():
		print("Smoke test passed:")
		for r in results:
			print("  " + r)
		quit(0)
		return
	var scene: PackedScene = load("res://main.tscn")
	if scene == null:
		push_error("Could not load main.tscn")
		quit(1)
		return
	m = scene.instantiate()
	m.level_index = level
	m.save_progress = false  # don't unlock levels in the player's save
	root.add_child(m)
	started = Time.get_ticks_msec()
	hero_actions = 0


func _process(_delta: float) -> bool:
	if m == null:
		return false
	if m.game_over:
		var heroes: int = m.units.filter(func(u): return u.team == 0).size()
		results.append("Level %d (%s): %s in round %d after %d hero actions" % [level + 1, Levels.LEVELS[level]["name"], "victory" if heroes > 0 else "defeat", m.round_num, hero_actions])
		next_level()
		return false
	if Time.get_ticks_msec() - started > LEVEL_TIME_LIMIT_MS:
		push_error("Smoke test timed out on level %d in round %d" % [level + 1, m.round_num])
		quit(1)
		return false
	if not m.hero_can_act():
		return false
	play_hero_step(m.current())
	return false


# Simple hero AI: cast whatever is possible (damage on monsters, heals on hurt allies),
# otherwise walk toward the nearest monster, otherwise end the turn. One action per frame;
# animations play in between. It also raises turrets and lays traps, but ignores the other
# utility spells (shields, haste, hook).
func play_hero_step(u) -> void:
	hero_actions += 1
	for sn in u.spells:
		var s = m.SPELLS[sn]
		for t in m.units:
			var wanted: bool
			if s["heal"]:
				wanted = t.team == 0 and t.hp < t.max_hp - 8
			else:
				wanted = t.team == 1 and s["amt"][1] > 0
			if wanted and m.can_cast_on(u, sn, t.pos):
				m.selected_spell = sn
				m.on_click(t.pos)
				return
	# Summons and traps go on the free tile in range that is closest to a monster.
	for sn in u.spells:
		var s = m.SPELLS[sn]
		if not (s.has("summon") or s.get("trap", false)):
			continue
		var spot = null
		var spot_d := 999
		for y in m.H:
			for x in m.W:
				var g := Vector2i(x, y)
				if not m.can_cast_on(u, sn, g):
					continue
				for t in m.units:
					if t.team == 1 and m.dist(g, t.pos) < spot_d:
						spot_d = m.dist(g, t.pos)
						spot = g
		if spot != null and (s.has("summon") or m.traps.filter(func(tr): return tr["owner"] == u).size() < 2):
			m.selected_spell = sn
			m.on_click(spot)
			return
	if u.mp > 0:
		var best = null
		var best_d := 999
		for g in m.reachable:
			if g == u.pos:
				continue
			for t in m.units:
				if t.team == 1 and m.dist(g, t.pos) < best_d:
					best_d = m.dist(g, t.pos)
					best = g
		if best != null:
			m.on_click(best)
			return
	m.end_turn()
