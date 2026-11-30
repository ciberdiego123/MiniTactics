extends SceneTree
## Smoke test: loads the real game scene and plays the heroes automatically until
## the game ends, with animations, monster AI and UI all running.
## Exits with code 0 when the game reaches victory or defeat, 1 if it errors or stalls.
##
##   godot --headless --path . --script res://ci/smoke_autoplay.gd

const TIME_LIMIT_MS := 180000

var m
var started := 0
var hero_actions := 0


func _initialize() -> void:
	Engine.time_scale = 4.0  # speed up animations and AI delays
	var scene: PackedScene = load("res://main.tscn")
	if scene == null:
		push_error("Could not load main.tscn")
		quit(1)
		return
	m = scene.instantiate()
	root.add_child(m)
	started = Time.get_ticks_msec()


func _process(_delta: float) -> bool:
	if m == null:
		return false
	if m.game_over:
		var heroes: int = m.units.filter(func(u): return u.team == 0).size()
		print("Smoke test passed: %s in round %d after %d hero actions." % ["victory" if heroes > 0 else "defeat", m.round_num, hero_actions])
		quit(0)
		return false
	if Time.get_ticks_msec() - started > TIME_LIMIT_MS:
		push_error("Smoke test timed out in round %d" % m.round_num)
		quit(1)
		return false
	if not m.hero_can_act():
		return false
	play_hero_step(m.current())
	return false


# Simple hero AI: cast whatever is in range, otherwise walk toward the nearest monster,
# otherwise end the turn. One action per frame; animations play in between.
func play_hero_step(u) -> void:
	hero_actions += 1
	for sn in u.spells:
		var heal: bool = m.SPELLS[sn]["heal"]
		for t in m.units:
			var wanted: bool = (t.team == 0 and t.hp < t.max_hp - 8) if heal else t.team == 1
			if wanted and m.can_cast(u, sn, t.pos):
				m.selected_spell = sn
				m.on_click(t.pos)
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
