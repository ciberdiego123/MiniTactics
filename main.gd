extends Node2D
## Mini Tactics — a tiny turn-based tactics POC:
## isometric grid, turn order, Action Points (AP) / Movement Points (MP), spells, simple AI.
## Everything is drawn in code (no assets), so you can swap in sprites later.

const W := 10
const H := 10
const TW := 64.0
const TH := 32.0
const ORIGIN := Vector2(640, 190)
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
# Spell hotkeys: first letters of the top row on an AZERTY keyboard.
# Uses the layout-aware keycode, so it matches the printed key labels.
const SPELL_KEYS := [KEY_A, KEY_Z, KEY_E]
const SPELL_KEY_NAMES := ["A", "Z", "E"]

const SPELLS := {
	"Slash":    {"ap": 3, "min": 1, "max": 1, "amt": [9, 13], "heal": false, "col": Color(0.95, 0.95, 1.0)},
	"Firebolt": {"ap": 4, "min": 2, "max": 5, "amt": [6, 10], "heal": false, "col": Color(1.0, 0.55, 0.15)},
	"Mend":     {"ap": 3, "min": 0, "max": 3, "amt": [7, 10], "heal": true,  "col": Color(0.45, 1.0, 0.55)},
	"Bite":     {"ap": 3, "min": 1, "max": 1, "amt": [5, 8],  "heal": false, "col": Color(0.95, 0.3, 0.3)},
	"Spit":     {"ap": 4, "min": 2, "max": 4, "amt": [4, 7],  "heal": false, "col": Color(0.7, 0.95, 0.25)},
}
# Spells with max range 1 are melee (the caster lunges); others fire a projectile.

const DEATH_TIME := 0.5
const SQUASH_TIME := 0.35


class Unit:
	var name: String
	var team: int  # 0 = heroes (player), 1 = monsters (AI)
	var kind: String
	var color: Color
	var hp: int
	var max_hp: int
	var max_ap := 6
	var max_mp := 3
	var ap := 6
	var mp := 3
	var pos: Vector2i
	var vis: Vector2
	var spells: Array
	var flash := 0.0
	var hop := 0.0  # vertical lift in pixels (walking hops, casting)
	var squash := 0.0  # countdown for the wobble after being hit

	func _init(n: String, t: int, k: String, c: Color, h: int, s: Array, p: Vector2i) -> void:
		name = n
		team = t
		kind = k
		color = c
		hp = h
		max_hp = h
		spells = s
		pos = p


var obstacles := {}
var units: Array = []
var turn_idx := 0
var round_num := 1
var selected_spell := ""
var reachable := {}
var parents := {}
var busy := false
var game_over := false
var hover := Vector2i(-99, -99)
var floaters: Array = []
var log_lines: Array = []
var time := 0.0

# Visual effects
var particles: Array = []  # {p, v, t, life, c, s, g}
var projectiles: Array = []  # {p, c}
var dying: Array = []  # {u, t}: units playing their death animation
var splats: Array = []  # {p, c, t}: fading marks where units fell
var shake := 0.0

# Game rules use their own random generator so tests can seed it and get repeatable rolls.
# (Purely visual randomness, like particles and screen shake, uses the global one.)
var rng := RandomNumberGenerator.new()
# When false, monster turns don't play automatically (used by tests to step turns by hand).
var auto_ai := true

# Board look, generated once in build_board_look()
var tile_color := {}  # Vector2i -> Color
var tile_decor := {}  # Vector2i -> Array of {p, k, c, s}

const BG_SHADER := """
shader_type canvas_item;
void fragment() {
	vec3 col = mix(vec3(0.17, 0.21, 0.30), vec3(0.05, 0.06, 0.09), UV.y);
	float glow = 1.0 - smoothstep(0.0, 0.6, length((UV - vec2(0.5, 0.47)) * vec2(1.0, 1.5)));
	col += vec3(0.10, 0.12, 0.09) * glow;
	COLOR = vec4(col, 1.0);
}
"""

const VIGNETTE_SHADER := """
shader_type canvas_item;
void fragment() {
	float d = length((UV - 0.5) * vec2(1.0, 0.8));
	COLOR = vec4(0.0, 0.0, 0.0, smoothstep(0.38, 0.8, d) * 0.6);
}
"""

# UI
const UI_BG := Color(0.09, 0.1, 0.14, 0.9)
const UI_BORDER := Color(0.56, 0.46, 0.27)
const UI_GOLD := Color(0.86, 0.7, 0.4)
const HERO_COL := Color(0.55, 0.75, 1.0)
const ENEMY_COL := Color(1.0, 0.5, 0.45)

var turn_bar: HBoxContainer
var action_bar: HBoxContainer
var log_label: RichTextLabel
var banner: PanelContainer
var center_label: Label
var unit_tip: PanelContainer
var unit_tip_label: RichTextLabel
var ui_bold: FontVariation
var selected_style: StyleBoxFlat
var ui_dirty := false
var roster := {}  # unit name -> team, for colouring the log
var re_dmg := RegEx.create_from_string("(-\\d+ HP)")
var re_heal := RegEx.create_from_string("(\\+\\d+ HP)")


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.11, 0.12, 0.16))
	randomize()
	rng.randomize()
	for o in [Vector2i(4, 4), Vector2i(5, 4), Vector2i(4, 5), Vector2i(2, 6), Vector2i(7, 3), Vector2i(6, 7), Vector2i(3, 2)]:
		obstacles[o] = true
	# Turn order alternates sides.
	add_unit(Unit.new("Bram", 0, "knight", Color(0.25, 0.5, 0.95), 40, ["Slash"], Vector2i(8, 8)))
	add_unit(Unit.new("Mossy", 1, "slime", Color(0.35, 0.8, 0.35), 26, ["Bite"], Vector2i(1, 1)))
	add_unit(Unit.new("Luma", 0, "mage", Color(0.65, 0.35, 0.9), 28, ["Firebolt", "Mend"], Vector2i(9, 7)))
	add_unit(Unit.new("Glob", 1, "slime", Color(0.2, 0.75, 0.7), 26, ["Bite"], Vector2i(0, 3)))
	add_unit(Unit.new("Fizz", 1, "spitter", Color(0.95, 0.55, 0.2), 20, ["Spit"], Vector2i(3, 0)))
	build_board_look()
	build_backdrop()
	build_ui()
	log_msg("Defeat all slimes! Click blue tiles to move, pick a spell (A/Z) then click a target.")
	start_turn()


func add_unit(u: Unit) -> void:
	u.vis = g2s(u.pos)
	units.append(u)
	roster[u.name] = u.team


# ---------------------------------------------------------------- grid helpers

func g2s(g: Vector2i) -> Vector2:
	return ORIGIN + Vector2((g.x - g.y) * TW * 0.5, (g.x + g.y) * TH * 0.5)


func s2g(p: Vector2) -> Vector2i:
	var a := (p.x - ORIGIN.x) / (TW * 0.5)
	var b := (p.y - ORIGIN.y) / (TH * 0.5)
	return Vector2i(roundi((a + b) * 0.5), roundi((b - a) * 0.5))


func in_bounds(g: Vector2i) -> bool:
	return g.x >= 0 and g.y >= 0 and g.x < W and g.y < H


func dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func unit_at(g: Vector2i):
	for u in units:
		if u.pos == g:
			return u
	return null


func current():
	return units[turn_idx]


func compute_reach(u) -> void:
	reachable = {u.pos: 0}
	parents = {}
	var q := [u.pos]
	while not q.is_empty():
		var c = q.pop_front()
		if reachable[c] >= u.mp:
			continue
		for d in DIRS:
			var n = c + d
			if not in_bounds(n) or obstacles.has(n) or reachable.has(n) or unit_at(n) != null:
				continue
			reachable[n] = reachable[c] + 1
			parents[n] = c
			q.append(n)


func path_to(g: Vector2i) -> Array:
	var path := []
	var c = g
	while parents.has(c):
		path.push_front(c)
		c = parents[c]
	return path


func in_range(u, sname: String, g: Vector2i) -> bool:
	var s = SPELLS[sname]
	var d := dist(u.pos, g)
	return d >= s["min"] and d <= s["max"]


func can_cast(u, sname: String, g: Vector2i) -> bool:
	return u.ap >= SPELLS[sname]["ap"] and in_range(u, sname, g)


# ---------------------------------------------------------------- turn flow

func start_turn() -> void:
	if game_over:
		return
	var u = current()
	u.ap = u.max_ap
	u.mp = u.max_mp
	selected_spell = ""
	compute_reach(u)
	refresh_ui()
	if u.team == 1 and auto_ai:
		enemy_turn(u)


func end_turn() -> void:
	if game_over:
		return
	turn_idx += 1
	if turn_idx >= units.size():
		turn_idx = 0
		round_num += 1
	start_turn()


func hero_can_act() -> bool:
	return not busy and not game_over and not units.is_empty() and current().team == 0


func move_unit(u, path: Array) -> void:
	for step in path:
		var from: Vector2 = u.vis
		var to := g2s(step)
		var hop_step := func(t: float) -> void:
			u.vis = from.lerp(to, t)
			u.hop = sin(t * PI) * 9.0
		var tw := create_tween()
		tw.tween_method(hop_step, 0.0, 1.0, 0.16)
		await tw.finished
		u.hop = 0.0
		u.pos = step
		u.mp -= 1
		burst(to + Vector2(0, 4), Color(0.8, 0.75, 0.6, 0.7), 6, 45, -20, 3.5, 0.4)


# Plays the spell's animation, then applies its effect on impact.
func cast(caster, sname: String, target) -> void:
	var s = SPELLS[sname]
	caster.ap -= s["ap"]
	refresh_ui()
	var col: Color = s["col"]
	if s["heal"]:
		# Little jump with sparkles, then heal.
		var tw := create_tween()
		tw.tween_property(caster, "hop", 14.0, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(caster, "hop", 0.0, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		burst(caster.vis + Vector2(0, -20), col, 10, 60, -60, 2.5, 0.5)
		await tw.finished
		resolve(caster, sname, target)
	elif s["max"] <= 1:
		# Melee: wind up, lunge halfway to the target, hit, step back.
		var home: Vector2 = caster.vis
		var tw := create_tween()
		tw.tween_property(caster, "vis", home.lerp(target.vis, -0.15), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(caster, "vis", home.lerp(target.vis, 0.5), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await tw.finished
		resolve(caster, sname, target)
		var back := create_tween()
		back.tween_property(caster, "vis", home, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		await back.finished
	else:
		await shoot(caster.vis + Vector2(0, -22), target.vis + Vector2(0, -20), col)
		resolve(caster, sname, target)


func resolve(caster, sname: String, target) -> void:
	var s = SPELLS[sname]
	var col: Color = s["col"]
	var amount := rng.randi_range(s["amt"][0], s["amt"][1])
	if s["heal"]:
		amount = mini(amount, target.max_hp - target.hp)
		target.hp += amount
		add_floater(target, "+%d" % amount, Color(0.4, 1, 0.5))
		log_msg("%s casts %s on %s: +%d HP" % [caster.name, sname, target.name, amount])
		burst(target.vis + Vector2(0, -10), col, 20, 50, -140, 3.0, 0.9)
	else:
		target.hp -= amount
		target.flash = 0.3
		target.squash = SQUASH_TIME
		add_floater(target, "-%d" % amount, Color(1, 0.35, 0.3))
		log_msg("%s uses %s on %s: -%d HP" % [caster.name, sname, target.name, amount])
		var chest: Vector2 = target.vis + Vector2(0, -20)
		burst(chest, col, 16, 160, 380, 3.0, 0.45)
		burst(chest, Color(1, 1, 1, 0.9), 6, 220, 0, 2.0, 0.2)
		shake = maxf(shake, 2.0 + amount * 0.35)
		if target.hp <= 0:
			kill(target)


# Fires a glowing ball along an arc; returns when it lands.
func shoot(from: Vector2, to: Vector2, col: Color) -> void:
	var pr := {"p": from, "c": col}
	projectiles.append(pr)
	var d := from.distance_to(to)
	var arc := d * 0.25
	var fly := func(t: float) -> void:
		pr["p"] = from.lerp(to, t) + Vector2(0, -sin(t * PI) * arc)
	var tw := create_tween()
	tw.tween_method(fly, 0.0, 1.0, clampf(d / 520.0, 0.15, 0.5))
	await tw.finished
	projectiles.erase(pr)


func burst(at: Vector2, col: Color, n: int, speed: float, grav := 0.0, size := 3.0, life := 0.5) -> void:
	for i in n:
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a) * 0.6) * speed * randf_range(0.4, 1.0)
		var l := life * randf_range(0.6, 1.0)
		particles.append({"p": at, "v": v, "t": l, "life": l, "c": col, "s": size * randf_range(0.6, 1.2), "g": grav})


func kill(t) -> void:
	var i := units.find(t)
	log_msg("%s is defeated!" % t.name)
	units.remove_at(i)
	if i < turn_idx:
		turn_idx -= 1
	dying.append({"u": t, "t": DEATH_TIME})
	burst(t.vis + Vector2(0, -15), t.color, 28, 170, 320, 4.0, 0.7)
	splats.append({"p": t.vis, "c": t.color, "t": 8.0})
	shake = maxf(shake, 7.0)
	var heroes := 0
	var monsters := 0
	for u in units:
		if u.team == 0:
			heroes += 1
		else:
			monsters += 1
	if monsters == 0 or heroes == 0:
		game_over = true
		show_banner(monsters == 0)


func enemy_turn(u) -> void:
	busy = true
	await get_tree().create_timer(0.5).timeout
	var sname: String = u.spells[0]
	var s = SPELLS[sname]
	var target = nearest_hero(u)
	if target != null:
		# Move to the reachable tile that best puts the target in spell range.
		var best: Vector2i = u.pos
		var best_score := range_score(u.pos, target.pos, s)
		for g in reachable:
			var sc: float = range_score(g, target.pos, s) + reachable[g] * 0.01
			if sc < best_score:
				best = g
				best_score = sc
		if best != u.pos:
			await move_unit(u, path_to(best))
		# Attack the weakest hero in range while AP allows.
		while not game_over:
			var victim = null
			for h in units:
				if h.team == 0 and can_cast(u, sname, h.pos) and (victim == null or h.hp < victim.hp):
					victim = h
			if victim == null:
				break
			await get_tree().create_timer(0.35).timeout
			await cast(u, sname, victim)
			refresh_ui()
	await get_tree().create_timer(0.4).timeout
	busy = false
	end_turn()


func range_score(g: Vector2i, t: Vector2i, s) -> float:
	var d := dist(g, t)
	if d < s["min"]:
		return s["min"] - d + 0.5
	if d > s["max"]:
		return d - s["max"]
	return 0.0


func nearest_hero(u):
	var best = null
	for h in units:
		if h.team == 0 and (best == null or dist(u.pos, h.pos) < dist(u.pos, best.pos)):
			best = h
	return best


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if game_over and event.keycode == KEY_R:
			get_tree().reload_current_scene()
			return
		if not hero_can_act():
			return
		match event.keycode:
			KEY_SPACE:
				end_turn()
			KEY_ESCAPE:
				selected_spell = ""
				refresh_ui()
			KEY_A, KEY_Z, KEY_E:
				var i: int = SPELL_KEYS.find(event.keycode)
				if i < current().spells.size():
					select_spell(current().spells[i])
	elif event is InputEventMouseButton and event.pressed and hero_can_act():
		if event.button_index == MOUSE_BUTTON_LEFT:
			on_click(s2g(get_local_mouse_position()))
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			selected_spell = ""
			refresh_ui()


func select_spell(sname: String) -> void:
	if not hero_can_act():
		return
	if current().ap < SPELLS[sname]["ap"]:
		log_msg("Not enough AP for %s." % sname)
		return
	selected_spell = "" if selected_spell == sname else sname
	refresh_ui()


func on_click(g: Vector2i) -> void:
	var u = current()
	if selected_spell != "":
		var sname := selected_spell
		selected_spell = ""
		var t = unit_at(g)
		if t != null and can_cast(u, sname, g):
			busy = true
			refresh_ui()
			await cast(u, sname, t)
			busy = false
		if not game_over:
			compute_reach(u)
		refresh_ui()
		return
	if reachable.has(g) and g != u.pos:
		busy = true
		await move_unit(u, path_to(g))
		busy = false
		compute_reach(u)
		refresh_ui()


# ---------------------------------------------------------------- UI

func build_board_look() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337  # same look every game
	var flower_cols := [Color(1, 1, 1), Color(1, 0.88, 0.35), Color(1, 0.6, 0.75), Color(0.75, 0.65, 1)]
	for y in H:
		for x in W:
			var g := Vector2i(x, y)
			var c := Color(0.36, 0.62, 0.33) if (x + y) % 2 == 0 else Color(0.33, 0.58, 0.31)
			c = c.lerp(Color(0.46, 0.6, 0.28), rng.randf() * 0.35)  # some drier, yellower patches
			c = c.darkened(rng.randf() * 0.06)
			c = c.lightened(clampf(0.12 - (x + y) * 0.012, 0.0, 0.12))  # soft light from the back
			tile_color[g] = c
			var items := []
			if not obstacles.has(g):
				for i in rng.randi_range(0, 3):
					# Random point inside the diamond, kept away from its edges.
					var a := rng.randf_range(-0.33, 0.33)
					var b := rng.randf_range(-0.33, 0.33)
					var p := g2s(g) + Vector2((a - b) * TW * 0.5, (a + b) * TH * 0.5)
					var roll := rng.randf()
					var d := {"p": p, "s": rng.randf_range(0.8, 1.25)}
					if roll < 0.6:
						d["k"] = "tuft"
						d["c"] = c.darkened(0.25) if rng.randf() < 0.5 else c.lightened(0.2)
					elif roll < 0.85:
						d["k"] = "flower"
						d["c"] = flower_cols[rng.randi() % flower_cols.size()]
					else:
						d["k"] = "pebble"
						d["c"] = Color(0.6, 0.6, 0.62).darkened(rng.randf() * 0.2)
					items.append(d)
			tile_decor[g] = items


func build_backdrop() -> void:
	# Gradient background behind the board, vignette in front of it. Both stay still during screen shake.
	for spec in [[-1, BG_SHADER], [1, VIGNETTE_SHADER]]:
		var layer := CanvasLayer.new()
		layer.layer = spec[0]
		add_child(layer)
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = Shader.new()
		mat.shader.code = spec[1]
		rect.material = mat
		layer.add_child(rect)


func build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = build_theme()
	layer.add_child(root)

	# Turn order strip, top centre.
	var top := CenterContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 10
	top.offset_bottom = 100
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var tp := PanelContainer.new()
	top.add_child(tp)
	turn_bar = HBoxContainer.new()
	turn_bar.add_theme_constant_override("separation", 8)
	tp.add_child(turn_bar)

	# Action bar for the active unit, bottom centre.
	var bottom := CenterContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -122
	bottom.offset_bottom = -12
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	var ap := PanelContainer.new()
	bottom.add_child(ap)
	action_bar = HBoxContainer.new()
	action_bar.add_theme_constant_override("separation", 12)
	ap.add_child(action_bar)

	# Combat log, bottom left.
	var lp := PanelContainer.new()
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.custom_minimum_size = Vector2(300, 96)
	log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lp.add_child(log_label)
	root.add_child(lp)
	lp.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)

	# Controls help, top right.
	var hp := PanelContainer.new()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 5)
	for row in [["Click", "Move / cast"], ["A  Z", "Select spell"], ["Esc", "Cancel spell"], ["Space", "End turn"]]:
		grid.add_child(key_badge(row[0]))
		var l := Label.new()
		l.text = row[1]
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", Color(0.75, 0.77, 0.85))
		grid.add_child(l)
	hp.add_child(grid)
	root.add_child(hp)
	hp.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)

	# Victory / defeat banner.
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(mid)
	banner = PanelContainer.new()
	var bs := panel_style(Color(0.08, 0.09, 0.12, 0.94), UI_GOLD, 3, 14)
	bs.set_content_margin_all(26)
	banner.add_theme_stylebox_override("panel", bs)
	banner.visible = false
	mid.add_child(banner)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	banner.add_child(bv)
	center_label = Label.new()
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_label.add_theme_font_override("font", ui_bold)
	center_label.add_theme_font_size_override("font_size", 48)
	center_label.add_theme_color_override("font_outline_color", Color.BLACK)
	center_label.add_theme_constant_override("outline_size", 8)
	bv.add_child(center_label)
	var again := Label.new()
	again.text = "Press R to play again"
	again.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	again.add_theme_color_override("font_color", Color(0.75, 0.77, 0.85))
	bv.add_child(again)

	# Tooltip that follows the mouse when hovering a unit on the board.
	unit_tip = PanelContainer.new()
	unit_tip.add_theme_stylebox_override("panel", panel_style(Color(0.07, 0.08, 0.11, 0.95), UI_GOLD.darkened(0.2), 1, 6))
	unit_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unit_tip.visible = false
	unit_tip_label = RichTextLabel.new()
	unit_tip_label.bbcode_enabled = true
	unit_tip_label.fit_content = true
	unit_tip_label.scroll_active = false
	unit_tip_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	unit_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unit_tip.add_child(unit_tip_label)
	root.add_child(unit_tip)


func panel_style(bg := UI_BG, border := UI_BORDER, bw := 2, radius := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(10)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	return sb


func build_theme() -> Theme:
	ui_bold = FontVariation.new()
	ui_bold.base_font = ThemeDB.fallback_font
	ui_bold.variation_embolden = 0.7
	var th := Theme.new()
	th.default_font_size = 15
	th.set_stylebox("panel", "PanelContainer", panel_style())
	th.set_stylebox("panel", "TooltipPanel", panel_style(Color(0.07, 0.08, 0.11, 0.96), UI_GOLD.darkened(0.2), 1, 6))
	th.set_color("font_color", "TooltipLabel", Color(0.92, 0.92, 0.96))
	th.set_font_size("font_size", "TooltipLabel", 14)
	th.set_color("font_color", "Label", Color(0.92, 0.92, 0.96))
	th.set_color("default_color", "RichTextLabel", Color(0.8, 0.82, 0.88))
	th.set_font_size("normal_font_size", "RichTextLabel", 13)
	th.set_font_size("bold_font_size", "RichTextLabel", 13)
	th.set_font("bold_font", "RichTextLabel", ui_bold)
	var normal := panel_style(Color(0.16, 0.17, 0.23), Color(0.35, 0.37, 0.45), 2, 8)
	normal.set_content_margin_all(6)
	normal.shadow_size = 3
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(0.22, 0.23, 0.31)
	hover.border_color = UI_GOLD
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color(0.12, 0.13, 0.18)
	pressed.border_color = UI_GOLD
	var disabled: StyleBoxFlat = normal.duplicate()
	disabled.bg_color = Color(0.11, 0.11, 0.14, 0.85)
	disabled.border_color = Color(0.22, 0.22, 0.27)
	disabled.shadow_size = 0
	selected_style = normal.duplicate()
	selected_style.bg_color = Color(0.32, 0.27, 0.15)
	selected_style.border_color = Color(1, 0.85, 0.45)
	selected_style.set_border_width_all(3)
	th.set_stylebox("normal", "Button", normal)
	th.set_stylebox("hover", "Button", hover)
	th.set_stylebox("pressed", "Button", pressed)
	th.set_stylebox("disabled", "Button", disabled)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", Color(0.92, 0.92, 0.96))
	th.set_color("font_hover_color", "Button", Color(1, 0.92, 0.7))
	th.set_color("font_pressed_color", "Button", Color(1, 0.92, 0.7))
	th.set_color("font_disabled_color", "Button", Color(0.45, 0.45, 0.5))
	return th


func key_badge(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := panel_style(Color(0.2, 0.21, 0.27), Color(0.4, 0.42, 0.5), 1, 4)
	sb.set_content_margin_all(2)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.shadow_size = 0
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_font_override("font", ui_bold)
	p.add_child(l)
	return p


func clear_children(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func team_color(team: int) -> Color:
	return HERO_COL if team == 0 else ENEMY_COL


func spell_summary(sn: String) -> String:
	var s = SPELLS[sn]
	var rng := str(s["max"]) if s["min"] == s["max"] else "%d-%d" % [s["min"], s["max"]]
	var effect := ("heals %d-%d" if s["heal"] else "%d-%d damage") % [s["amt"][0], s["amt"][1]]
	return "%d AP, range %s, %s" % [s["ap"], rng, effect]


# The UI is rebuilt at most once per frame, after whatever changed the state
# (this also avoids freeing a button from inside its own pressed signal).
func refresh_ui() -> void:
	if not ui_dirty:
		ui_dirty = true
		rebuild_ui.call_deferred()


func rebuild_ui() -> void:
	ui_dirty = false
	if units.is_empty() or turn_bar == null:
		return
	var u = current()

	clear_children(turn_bar)
	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.add_theme_constant_override("separation", -4)
	var rt := Label.new()
	rt.text = "ROUND"
	rt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rt.add_theme_font_size_override("font_size", 11)
	rt.add_theme_color_override("font_color", UI_GOLD)
	rv.add_child(rt)
	var rn := Label.new()
	rn.text = str(round_num)
	rn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rn.add_theme_font_override("font", ui_bold)
	rn.add_theme_font_size_override("font_size", 26)
	rv.add_child(rn)
	turn_bar.add_child(rv)
	turn_bar.add_child(VSeparator.new())
	for i in units.size():
		turn_bar.add_child(make_portrait(units[i], 56.0 if i == turn_idx else 44.0, i == turn_idx))

	clear_children(action_bar)
	action_bar.add_child(make_portrait(u, 64.0, true))
	var info := VBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 3)
	var nl := Label.new()
	nl.text = u.name
	nl.add_theme_font_override("font", ui_bold)
	nl.add_theme_font_size_override("font_size", 18)
	nl.add_theme_color_override("font_color", team_color(u.team))
	info.add_child(nl)
	info.add_child(make_stat_row("HP", u.hp, u.max_hp, Color(0.35, 0.85, 0.45), "bar"))
	info.add_child(make_stat_row("AP", u.ap, u.max_ap, Color(0.4, 0.68, 1.0), "diamond"))
	info.add_child(make_stat_row("MP", u.mp, u.max_mp, Color(0.6, 0.9, 0.35), "circle"))
	action_bar.add_child(info)
	if game_over:
		return
	action_bar.add_child(VSeparator.new())
	if u.team == 0:
		for i in u.spells.size():
			action_bar.add_child(make_spell_button(u, i, u.spells[i]))
		var e := Button.new()
		e.text = "End turn\nSpace"
		e.custom_minimum_size = Vector2(96, 64)
		e.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		e.focus_mode = Control.FOCUS_NONE
		e.pressed.connect(func(): if hero_can_act(): end_turn())
		action_bar.add_child(e)
	else:
		var wl := Label.new()
		wl.text = "Monster turn..."
		wl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wl.custom_minimum_size = Vector2(150, 0)
		wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wl.add_theme_color_override("font_color", ENEMY_COL)
		action_bar.add_child(wl)


func make_portrait(un, sz: float, active: bool) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz + 8)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.tooltip_text = "%s (%s)\nHP %d/%d" % [un.name, un.kind.capitalize(), un.hp, un.max_hp]
	for sn in un.spells:
		c.tooltip_text += "\n%s: %s" % [sn, spell_summary(sn)]
	c.draw.connect(draw_portrait.bind(c, un, sz, active))
	return c


func draw_portrait(ci: Control, un, sz: float, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.14, 0.19) if un.team == 0 else Color(0.17, 0.12, 0.13)
	sb.border_color = Color(1, 0.85, 0.45) if active else team_color(un.team).darkened(0.35)
	sb.set_border_width_all(3 if active else 2)
	sb.set_corner_radius_all(8)
	ci.draw_style_box(sb, Rect2(Vector2.ZERO, Vector2(sz, sz)))
	draw_figure(ci, un.kind, un.color, Vector2(sz * 0.5, sz * 0.6), sz / 56.0)
	var bar := Rect2(Vector2(2, sz + 3), Vector2(sz - 4, 5))
	ci.draw_rect(bar, Color(0, 0, 0, 0.6))
	var ratio := clampf(float(un.hp) / un.max_hp, 0, 1)
	ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), Color(0.3, 0.9, 0.4) if un.team == 0 else Color(0.95, 0.3, 0.3))


# Head-and-shoulders version of a unit, for portraits.
func draw_figure(ci: CanvasItem, kind: String, col: Color, c: Vector2, k: float) -> void:
	var outline := col.darkened(0.6)
	var dark := col.darkened(0.4)
	match kind:
		"knight":
			ci.draw_line(c + Vector2(12, 4) * k, c + Vector2(20, -20) * k, Color(0.85, 0.87, 0.92), 3.0 * k)
			ci.draw_circle(c, 15 * k, col)
			ci.draw_arc(c, 15 * k, 0, TAU, 28, outline, 1.5)
			ci.draw_rect(Rect2(c + Vector2(-13, -9) * k, Vector2(26, 10) * k), Color(0.75, 0.78, 0.85))
			ci.draw_rect(Rect2(c + Vector2(-9, -6) * k, Vector2(18, 3) * k), Color(0.1, 0.1, 0.15))
		"mage":
			ci.draw_circle(c, 14 * k, col)
			ci.draw_arc(c, 14 * k, 0, TAU, 28, outline, 1.5)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-16, -7) * k, c + Vector2(16, -7) * k, c + Vector2(5, -30) * k]), dark)
			ci.draw_circle(c + Vector2(1, -15) * k, 2.5 * k, Color(1, 0.9, 0.4))
			ci.draw_circle(c + Vector2(-4, 1) * k, 2.5 * k, Color.WHITE)
			ci.draw_circle(c + Vector2(4, 1) * k, 2.5 * k, Color.WHITE)
		_:
			var base := c + Vector2(0, 10) * k
			var pts := PackedVector2Array()
			for i in 17:
				var a := PI + PI * i / 16.0
				pts.append(base + Vector2(cos(a) * 19, sin(a) * 24) * k)
			ci.draw_colored_polygon(pts, col)
			var loop := pts.duplicate()
			loop.append(pts[0])
			ci.draw_polyline(loop, outline, 1.5)
			var eye := base + Vector2(0, -12) * k
			ci.draw_circle(eye + Vector2(-5, 0) * k, 3.5 * k, Color.WHITE)
			ci.draw_circle(eye + Vector2(5, 0) * k, 3.5 * k, Color.WHITE)
			ci.draw_circle(eye + Vector2(-4, 1) * k, 1.6 * k, Color.BLACK)
			ci.draw_circle(eye + Vector2(6, 1) * k, 1.6 * k, Color.BLACK)
			if kind == "spitter":
				ci.draw_circle(base + Vector2(0, -4) * k, 3 * k, dark)


# A labelled row of pips (AP / MP) or a bar with numbers (HP).
func make_stat_row(label: String, cur: int, mx: int, col: Color, style: String) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(150, 16)
	c.draw.connect(func():
		var font := ThemeDB.fallback_font
		c.draw_string(ui_bold, Vector2(0, 12), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
		var x0 := 26.0
		if style == "bar":
			var r := Rect2(Vector2(x0, 3), Vector2(90, 9))
			c.draw_rect(r, Color(0, 0, 0, 0.55))
			c.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(float(cur) / mx, 0, 1), r.size.y)), col)
			c.draw_string(font, Vector2(x0 + 96, 12), "%d/%d" % [cur, mx], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.85, 0.87, 0.92))
			return
		for i in mx:
			var p := Vector2(x0 + 6 + i * 15, 8)
			var on := i < cur
			if style == "diamond":
				var d := PackedVector2Array([p + Vector2(0, -6), p + Vector2(5, 0), p + Vector2(0, 6), p + Vector2(-5, 0)])
				c.draw_colored_polygon(d, col if on else Color(0.2, 0.21, 0.26))
				if on:
					c.draw_colored_polygon(PackedVector2Array([d[0], d[1], p, d[3]]), col.lightened(0.3))
			else:
				c.draw_circle(p, 5, col if on else Color(0.2, 0.21, 0.26))
				if on:
					c.draw_circle(p + Vector2(-1.5, -1.5), 1.8, col.lightened(0.5))
	)
	return c


func make_spell_button(u, i: int, sn: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(64, 64)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = u.ap < SPELLS[sn]["ap"]
	b.tooltip_text = "%s  [%s]\n%s" % [sn, SPELL_KEY_NAMES[i], spell_summary(sn)]
	if sn == selected_spell:
		b.add_theme_stylebox_override("normal", selected_style)
		b.add_theme_stylebox_override("hover", selected_style)
	b.pressed.connect(select_spell.bind(sn))
	b.draw.connect(draw_spell_button.bind(b, sn, SPELL_KEY_NAMES[i]))
	return b


func draw_spell_button(b: Button, sn: String, key: String) -> void:
	var s := b.size
	var col: Color = SPELLS[sn]["col"]
	if b.disabled:
		col = col.lerp(Color(0.35, 0.35, 0.4), 0.75)
	draw_spell_icon(b, sn, s * 0.5 + Vector2(0, -1), col)
	b.draw_rect(Rect2(Vector2(5, 5), Vector2(16, 16)), Color(0, 0, 0, 0.55))
	b.draw_string(ui_bold, Vector2(5, 18), key, HORIZONTAL_ALIGNMENT_CENTER, 16, 12, Color(1, 1, 1, 0.5 if b.disabled else 0.95))
	var badge := Vector2(s.x - 13, s.y - 13)
	b.draw_circle(badge, 9, Color(0.22, 0.42, 0.85) if not b.disabled else Color(0.25, 0.26, 0.32))
	b.draw_string(ui_bold, badge + Vector2(-9, 4.5), str(SPELLS[sn]["ap"]), HORIZONTAL_ALIGNMENT_CENTER, 18, 12, Color.WHITE)


func draw_spell_icon(ci: CanvasItem, sn: String, c: Vector2, col: Color) -> void:
	match sn:
		"Slash":
			ci.draw_arc(c + Vector2(4, 4), 15, -PI * 0.95, -PI * 0.05, 14, col.darkened(0.3), 3.0)
			ci.draw_line(c + Vector2(-11, 11), c + Vector2(11, -11), col, 3.5)
			ci.draw_line(c + Vector2(-13, 5), c + Vector2(-5, 13), Color(0.65, 0.5, 0.25), 3.0)
		"Firebolt":
			for i in 4:
				var t := i / 3.0
				ci.draw_circle(c + Vector2(-11, 11) * (1.0 - t) + Vector2(3, -3) * t, 3.0 + t * 6.0, Color(col, 0.4 + 0.6 * t))
			ci.draw_circle(c + Vector2(4, -4), 4.5, Color(1, 0.9, 0.5))
		"Mend":
			ci.draw_rect(Rect2(c + Vector2(-4.5, -13), Vector2(9, 26)), col)
			ci.draw_rect(Rect2(c + Vector2(-13, -4.5), Vector2(26, 9)), col)
			ci.draw_rect(Rect2(c + Vector2(-2, -10), Vector2(4, 8)), col.lightened(0.5))
		"Bite":
			ci.draw_line(c + Vector2(-13, -8), c + Vector2(13, -8), col, 4.0)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-11, -7), c + Vector2(-3, -7), c + Vector2(-7, 9)]), Color(0.95, 0.95, 0.9))
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(3, -7), c + Vector2(11, -7), c + Vector2(7, 9)]), Color(0.95, 0.95, 0.9))
		"Spit":
			ci.draw_circle(c + Vector2(0, 4), 9, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 0), c + Vector2(8, 0), c + Vector2(0, -14)]), col)
			ci.draw_circle(c + Vector2(-3, 3), 2.5, col.lightened(0.5))
		_:
			ci.draw_circle(c, 10, col)


func show_banner(victory: bool) -> void:
	if banner == null:  # no UI (tests)
		return
	center_label.text = "VICTORY!" if victory else "DEFEAT..."
	center_label.add_theme_color_override("font_color", Color(1, 0.85, 0.4) if victory else Color(0.95, 0.4, 0.35))
	banner.visible = true
	refresh_ui()


func update_unit_tip() -> void:
	if unit_tip == null:
		return
	var un = unit_at(hover) if in_bounds(hover) else null
	unit_tip.visible = un != null
	if un == null:
		return
	var t := "[b][color=#%s]%s[/color][/b]  [color=#8a8f9e]%s[/color]\n" % [team_color(un.team).to_html(false), un.name, un.kind.capitalize()]
	t += "[color=#6fdc80]HP %d/%d[/color]    [color=#7fb0ff]AP %d[/color]    [color=#a8e070]MP %d[/color]" % [un.hp, un.max_hp, un.ap, un.mp]
	for sn in un.spells:
		t += "\n[b]%s[/b]  [color=#8a8f9e]%s[/color]" % [sn, spell_summary(sn)]
	if t != unit_tip_label.text:
		unit_tip_label.text = t
		unit_tip.reset_size()
	var mp := get_viewport().get_mouse_position()
	var vs := get_viewport().get_visible_rect().size
	unit_tip.position = (mp + Vector2(18, 18)).min(vs - unit_tip.size - Vector2(8, 8))


# Log lines get unit names and HP changes coloured.
func colorize(line: String) -> String:
	var out := line
	for n in roster:
		out = out.replace(n, "[color=#%s]%s[/color]" % [team_color(roster[n]).to_html(false), n])
	out = re_dmg.sub(out, "[color=#ff6b5e]$1[/color]", true)
	out = re_heal.sub(out, "[color=#6fdc80]$1[/color]", true)
	out = out.replace("is defeated!", "[b]is defeated![/b]")
	return out


func update_log() -> void:
	var lines := []
	for l in log_lines:
		lines.append(colorize(l))
	log_label.text = "\n".join(lines)


func log_msg(t: String) -> void:
	log_lines.append(t)
	while log_lines.size() > 30:
		log_lines.pop_front()
	if log_label:
		update_log()


func add_floater(u, text: String, col: Color) -> void:
	floaters.append({"pos": u.vis + Vector2(0, -60), "text": text, "color": col, "t": 1.0})


# ---------------------------------------------------------------- drawing

func _process(delta: float) -> void:
	time += delta
	hover = s2g(get_local_mouse_position())
	update_unit_tip()
	for u in units:
		u.flash = maxf(0.0, u.flash - delta)
		u.squash = maxf(0.0, u.squash - delta)
	for f in floaters:
		f["t"] -= delta
		f["pos"].y -= 30 * delta
	floaters = floaters.filter(func(f): return f["t"] > 0)
	for pr in projectiles:
		burst(pr["p"], pr["c"], 1, 30, 0, 3.0, 0.3)  # trail
	for pa in particles:
		pa["t"] -= delta
		pa["v"].y += pa["g"] * delta
		pa["v"] *= 1.0 - 2.0 * delta
		pa["p"] += pa["v"] * delta
	particles = particles.filter(func(pa): return pa["t"] > 0)
	for d in dying:
		d["t"] -= delta
	dying = dying.filter(func(d): return d["t"] > 0)
	for s in splats:
		s["t"] -= delta
	splats = splats.filter(func(s): return s["t"] > 0)
	# Screen shake: jiggle the whole board (the UI lives on a CanvasLayer and stays put).
	shake = move_toward(shake, 0.0, delta * 25.0)
	position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake
	queue_redraw()


func diamond(c: Vector2, k := 1.0) -> PackedVector2Array:
	var hw := TW * 0.5 * k
	var hh := TH * 0.5 * k
	return PackedVector2Array([c + Vector2(0, -hh), c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(-hw, 0)])


func ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


func ellipse_line(c: Vector2, rx: float, ry: float, col: Color, width := 2.0) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, width)


func depth_of(v: Vector2) -> float:
	return (v.y - ORIGIN.y) / (TH * 0.5) + 0.1


func _draw() -> void:
	if units.is_empty():
		return
	var u = current()
	var acting := hero_can_act()
	draw_board_base()
	for y in H:
		for x in W:
			var g := Vector2i(x, y)
			if obstacles.has(g):
				continue
			var c := g2s(g)
			var dm := diamond(c)
			draw_colored_polygon(dm, tile_color[g])
			# Light catches the two back edges of each tile.
			draw_polyline(PackedVector2Array([dm[3], dm[0], dm[1]]), Color(1, 1, 0.9, 0.07), 1.5)
			for d in tile_decor[g]:
				draw_decor(d)
			if acting:
				if selected_spell == "" and reachable.has(g) and g != u.pos:
					draw_colored_polygon(diamond(c, 0.82), Color(0.3, 0.55, 1, 0.55))
				elif selected_spell != "" and in_range(u, selected_spell, g):
					draw_colored_polygon(diamond(c, 0.82), Color(1, 0.45, 0.3, 0.45))
			var outline := diamond(c)
			outline.append(outline[0])
			draw_polyline(outline, Color(0, 0, 0, 0.1), 1.0)
	if in_bounds(hover) and not obstacles.has(hover):
		var hl := diamond(g2s(hover))
		hl.append(hl[0])
		draw_polyline(hl, Color(1, 0.95, 0.5), 2.0)
		if acting and selected_spell == "" and reachable.has(hover):
			for step in path_to(hover):
				draw_circle(g2s(step), 3.5, Color(1, 1, 1, 0.8))

	# Marks left where units fell.
	for s in splats:
		var sc: Color = s["c"].darkened(0.2)
		sc.a = 0.45 * clampf(s["t"] / 2.0, 0, 1)
		ellipse(s["p"], 18, 8, sc)

	# Depth-sorted rocks and units (including ones playing their death animation).
	var items := []
	for o in obstacles:
		items.append([float(o.x + o.y), o, 1.0])
	for un in units:
		items.append([depth_of(un.vis), un, 1.0])
	for d in dying:
		items.append([depth_of(d["u"].vis), d["u"], d["t"] / DEATH_TIME])
	items.sort_custom(func(a, b): return a[0] < b[0])
	for it in items:
		if it[1] is Vector2i:
			draw_rock(g2s(it[1]))
		else:
			draw_unit(it[1], it[1] == u, it[2])

	for pr in projectiles:
		var pc: Color = pr["c"]
		draw_circle(pr["p"], 9, Color(pc, 0.25))
		draw_circle(pr["p"], 5, pc)
		draw_circle(pr["p"], 2.5, Color(1, 1, 1, 0.9))

	for pa in particles:
		var k: float = pa["t"] / pa["life"]
		var c: Color = pa["c"]
		c.a *= clampf(k * 1.5, 0, 1)
		draw_circle(pa["p"], pa["s"] * (0.4 + 0.6 * k), c)

	var font := ThemeDB.fallback_font
	for f in floaters:
		var col: Color = f["color"]
		col.a = clampf(f["t"] * 2.0, 0, 1)
		draw_string_outline(font, f["pos"] - Vector2(30, 0), f["text"], HORIZONTAL_ALIGNMENT_CENTER, 60, 22, 4, Color(0, 0, 0, col.a))
		draw_string(font, f["pos"] - Vector2(30, 0), f["text"], HORIZONTAL_ALIGNMENT_CENTER, 60, 22, col)


# Drop shadow and earthy sides under the board, so it reads as a raised slab.
func draw_board_base() -> void:
	var hw := TW * 0.5
	var hh := TH * 0.5
	var top := g2s(Vector2i(0, 0)) + Vector2(0, -hh)
	var right := g2s(Vector2i(W - 1, 0)) + Vector2(hw, 0)
	var bottom := g2s(Vector2i(W - 1, H - 1)) + Vector2(0, hh)
	var left := g2s(Vector2i(0, H - 1)) + Vector2(-hw, 0)
	var sd := Vector2(0, 34)
	draw_colored_polygon(PackedVector2Array([top + sd, right + sd + Vector2(14, 0), bottom + sd + Vector2(0, 8), left + sd - Vector2(14, 0)]), Color(0, 0, 0, 0.25))
	var depth := Vector2(0, 18)
	var lip := Vector2(0, 4)
	for i in W:  # front-right side (x = W-1)
		var c := g2s(Vector2i(W - 1, i))
		var a := c + Vector2(hw, 0)
		var b := c + Vector2(0, hh)
		draw_colored_polygon(PackedVector2Array([a, b, b + depth, a + depth]), Color(0.33, 0.23, 0.16))
		draw_colored_polygon(PackedVector2Array([a, b, b + lip, a + lip]), tile_color[Vector2i(W - 1, i)].darkened(0.35))
		draw_line(a + depth * 0.6, b + depth * 0.6, Color(0.27, 0.19, 0.13), 1.5)
	for i in H:  # front-left side (y = H-1)
		var c := g2s(Vector2i(i, H - 1))
		var a := c + Vector2(-hw, 0)
		var b := c + Vector2(0, hh)
		draw_colored_polygon(PackedVector2Array([a, b, b + depth, a + depth]), Color(0.43, 0.31, 0.21))
		draw_colored_polygon(PackedVector2Array([a, b, b + lip, a + lip]), tile_color[Vector2i(i, H - 1)].darkened(0.2))
		draw_line(a + depth * 0.6, b + depth * 0.6, Color(0.36, 0.26, 0.18), 1.5)


func draw_decor(d: Dictionary) -> void:
	var p: Vector2 = d["p"]
	var s: float = d["s"]
	var c: Color = d["c"]
	match d["k"]:
		"tuft":
			var sway := sin(time * 2.0 + p.x * 0.07) * 1.2
			for tip in [Vector2(-3, -5), Vector2(0, -7), Vector2(3, -5)]:
				draw_line(p, p + tip * s + Vector2(sway, 0), c, 1.5)
		"flower":
			draw_line(p, p + Vector2(0, -4) * s, Color(0.2, 0.42, 0.2), 1.0)
			var f := p + Vector2(0, -5) * s
			for o in [Vector2(-1.6, 0), Vector2(1.6, 0), Vector2(0, -1.4), Vector2(0, 1.4)]:
				draw_circle(f + o * s, 1.5 * s, c)
			draw_circle(f, 1.0 * s, Color(1, 0.8, 0.2))
		"pebble":
			ellipse(p, 3.0 * s, 2.0 * s, c)
			draw_circle(p + Vector2(-0.8, -0.6) * s, 0.9 * s, c.lightened(0.35))


func draw_rock(c: Vector2) -> void:
	var lift := Vector2(0, -18)
	var hw := TW * 0.5
	var hh := TH * 0.5
	draw_colored_polygon(PackedVector2Array([c + Vector2(-hw, 0) + lift, c + Vector2(-hw, 0), c + Vector2(0, hh), c + Vector2(0, hh) + lift]), Color(0.38, 0.38, 0.42))
	draw_colored_polygon(PackedVector2Array([c + Vector2(hw, 0) + lift, c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(0, hh) + lift]), Color(0.3, 0.3, 0.34))
	var topf := diamond(c + lift)
	draw_colored_polygon(topf, Color(0.55, 0.55, 0.6))
	# Lit back edges, a crack and a patch of moss.
	draw_polyline(PackedVector2Array([topf[3], topf[0], topf[1]]), Color(0.78, 0.78, 0.82), 1.5)
	draw_polyline(PackedVector2Array([topf[2], topf[3], c + Vector2(-hw, 0)]), Color(0.25, 0.25, 0.28), 1.0)
	draw_polyline(PackedVector2Array([c + lift + Vector2(-6, -4), c + lift + Vector2(-1, 1), c + lift + Vector2(5, -1)]), Color(0.4, 0.4, 0.45), 1.0)
	ellipse(c + lift + Vector2(8, 4), 7, 3, Color(0.35, 0.55, 0.3, 0.85))


# death: 1 = alive, falls to 0 while the death animation plays.
func draw_unit(un, is_current: bool, death := 1.0) -> void:
	var feet: Vector2 = un.vis
	# Shadow shrinks while the unit is in the air.
	var sh := (1.0 - clampf(un.hop / 40.0, 0, 0.4)) * death
	ellipse(feet, 16 * sh, 7 * sh, Color(0, 0, 0, 0.3))
	if is_current and death >= 1.0:
		var r := 1.0 + sin(time * 4.0) * 0.08
		ellipse_line(feet, 22 * r, 10 * r, Color(1, 0.9, 0.3, 0.7))
	# Squash & stretch around the feet: a wobble when hit, flattening when dying.
	var w := 0.0
	if un.squash > 0:
		w = (un.squash / SQUASH_TIME) * 0.22 * cos((SQUASH_TIME - un.squash) * 32.0)
	var sc := Vector2(1.0 + w, 1.0 - w)
	if death < 1.0:
		sc *= Vector2(1.0 + (1.0 - death) * 0.7, death)
	draw_set_transform(feet - feet * sc, 0.0, sc)
	var p := feet + Vector2(0, -un.hop)
	var bob := sin(time * 3.0 + un.pos.x) * 1.5
	var col: Color = un.color.lerp(Color.WHITE, clampf(un.flash / 0.3, 0, 1) * 0.8)
	var dark := col.darkened(0.4)
	var outline_col := col.darkened(0.6)
	var rim_col := col.lightened(0.45)  # light comes from the upper left
	var head := p + Vector2(0, -20 + bob)
	match un.kind:
		"knight":
			draw_line(head + Vector2(13, 6), head + Vector2(22, -20), Color(0.85, 0.87, 0.92), 3.0)
			draw_line(head + Vector2(9, 0), head + Vector2(19, 2), Color(0.6, 0.45, 0.2), 3.0)
			draw_circle(head, 14, col)
			draw_arc(head, 14, 0, TAU, 28, outline_col, 1.5)
			draw_arc(head, 11.5, PI * 0.7, PI * 1.15, 8, rim_col, 2.5)
			draw_rect(Rect2(head + Vector2(-12, -8), Vector2(24, 9)), Color(0.75, 0.78, 0.85))
			draw_line(head + Vector2(-12, -8), head + Vector2(12, -8), Color(0.95, 0.96, 1.0), 1.5)
			draw_rect(Rect2(head + Vector2(-8, -5), Vector2(16, 3)), Color(0.1, 0.1, 0.15))
		"mage":
			draw_circle(head, 13, col)
			draw_arc(head, 13, 0, TAU, 28, outline_col, 1.5)
			draw_arc(head, 10.5, PI * 0.7, PI * 1.15, 8, rim_col, 2.5)
			var hat := PackedVector2Array([head + Vector2(-15, -7), head + Vector2(15, -7), head + Vector2(5, -36)])
			draw_colored_polygon(hat, dark)
			draw_line(hat[0], hat[2], col.lightened(0.15), 1.5)
			draw_circle(head + Vector2(1, -17), 2.5, Color(1, 0.9, 0.4))
			draw_circle(head + Vector2(-4, 0), 2.5, Color.WHITE)
			draw_circle(head + Vector2(4, 0), 2.5, Color.WHITE)
		_:
			var squish := 1.0 + sin(time * 4.0 + un.pos.y) * 0.06
			var base := p + Vector2(0, -2)
			var pts := PackedVector2Array()
			for i in 17:
				var a := PI + PI * i / 16.0
				pts.append(base + Vector2(cos(a) * 17 / squish, sin(a) * 20 * squish))
			for i in range(1, 16):
				var a := PI * i / 16.0
				pts.append(base + Vector2(cos(a) * 17 / squish, sin(a) * 4))
			draw_colored_polygon(pts, col)
			var loop := pts.duplicate()
			loop.append(pts[0])
			draw_polyline(loop, outline_col, 1.5)
			var rim := PackedVector2Array()
			for i in 7:
				var a := PI * 1.12 + PI * 0.3 * i / 6.0
				rim.append(base + Vector2(cos(a) * 13.5 / squish, sin(a) * 16 * squish))
			draw_polyline(rim, rim_col, 2.0)
			ellipse(base + Vector2(-7, -14 * squish), 3, 2, Color(1, 1, 1, 0.6))
			var eye := base + Vector2(0, -9 * squish)
			draw_circle(eye + Vector2(-5, 0), 3.5, Color.WHITE)
			draw_circle(eye + Vector2(5, 0), 3.5, Color.WHITE)
			draw_circle(eye + Vector2(-4, 1), 1.6, Color.BLACK)
			draw_circle(eye + Vector2(6, 1), 1.6, Color.BLACK)
			if un.kind == "spitter":
				draw_circle(base + Vector2(0, -2), 3, dark)
			head = base + Vector2(0, -8)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if death < 1.0:
		return
	# HP bar + name
	var bar := Rect2(p + Vector2(-18, -50), Vector2(36, 5))
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var ratio := clampf(float(un.hp) / un.max_hp, 0, 1)
	draw_rect(Rect2(bar.position, Vector2(36 * ratio, 5)), Color(0.3, 0.9, 0.4) if un.team == 0 else Color(0.95, 0.3, 0.3))
	draw_string(ThemeDB.fallback_font, p + Vector2(-40, -55), un.name, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color(1, 1, 1, 0.85))
	if is_current:
		var my := -78 + sin(time * 5.0) * 3
		draw_colored_polygon(PackedVector2Array([p + Vector2(-6, my), p + Vector2(6, my), p + Vector2(0, my + 8)]), Color(1, 0.9, 0.3))
