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
	"Slash":    {"ap": 3, "min": 1, "max": 1, "amt": [9, 13], "heal": false},
	"Firebolt": {"ap": 4, "min": 2, "max": 5, "amt": [6, 10], "heal": false},
	"Mend":     {"ap": 3, "min": 0, "max": 3, "amt": [7, 10], "heal": true},
	"Bite":     {"ap": 3, "min": 1, "max": 1, "amt": [5, 8],  "heal": false},
	"Spit":     {"ap": 4, "min": 2, "max": 4, "amt": [4, 7],  "heal": false},
}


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

var info_label: Label
var log_label: Label
var center_label: Label
var button_box: HBoxContainer


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.11, 0.12, 0.16))
	randomize()
	for o in [Vector2i(4, 4), Vector2i(5, 4), Vector2i(4, 5), Vector2i(2, 6), Vector2i(7, 3), Vector2i(6, 7), Vector2i(3, 2)]:
		obstacles[o] = true
	# Turn order alternates sides.
	add_unit(Unit.new("Bram", 0, "knight", Color(0.25, 0.5, 0.95), 40, ["Slash"], Vector2i(8, 8)))
	add_unit(Unit.new("Mossy", 1, "slime", Color(0.35, 0.8, 0.35), 26, ["Bite"], Vector2i(1, 1)))
	add_unit(Unit.new("Luma", 0, "mage", Color(0.65, 0.35, 0.9), 28, ["Firebolt", "Mend"], Vector2i(9, 7)))
	add_unit(Unit.new("Glob", 1, "slime", Color(0.2, 0.75, 0.7), 26, ["Bite"], Vector2i(0, 3)))
	add_unit(Unit.new("Fizz", 1, "spitter", Color(0.95, 0.55, 0.2), 20, ["Spit"], Vector2i(3, 0)))
	build_ui()
	log_msg("Defeat all slimes! Click blue tiles to move, pick a spell (A/Z) then click a target.")
	start_turn()


func add_unit(u: Unit) -> void:
	u.vis = g2s(u.pos)
	units.append(u)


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
	if u.team == 1:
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
		var tw := create_tween()
		tw.tween_property(u, "vis", g2s(step), 0.14)
		await tw.finished
		u.pos = step
		u.mp -= 1


func cast(caster, sname: String, target) -> void:
	var s = SPELLS[sname]
	caster.ap -= s["ap"]
	var amount := randi_range(s["amt"][0], s["amt"][1])
	if s["heal"]:
		amount = mini(amount, target.max_hp - target.hp)
		target.hp += amount
		add_floater(target, "+%d" % amount, Color(0.4, 1, 0.5))
		log_msg("%s casts %s on %s: +%d HP" % [caster.name, sname, target.name, amount])
	else:
		target.hp -= amount
		target.flash = 0.3
		add_floater(target, "-%d" % amount, Color(1, 0.35, 0.3))
		log_msg("%s uses %s on %s: -%d HP" % [caster.name, sname, target.name, amount])
		if target.hp <= 0:
			kill(target)


func kill(t) -> void:
	var i := units.find(t)
	log_msg("%s is defeated!" % t.name)
	units.remove_at(i)
	if i < turn_idx:
		turn_idx -= 1
	var heroes := 0
	var monsters := 0
	for u in units:
		if u.team == 0:
			heroes += 1
		else:
			monsters += 1
	if monsters == 0 or heroes == 0:
		game_over = true
		center_label.text = ("VICTORY!" if monsters == 0 else "DEFEAT...") + "\nPress R to play again"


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
			cast(u, sname, victim)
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
			on_click(s2g(get_global_mouse_position()))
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
		var t = unit_at(g)
		if t != null and can_cast(u, selected_spell, g):
			cast(u, selected_spell, t)
		selected_spell = ""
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

func build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	info_label = Label.new()
	info_label.position = Vector2(16, 12)
	info_label.add_theme_font_size_override("font_size", 16)
	layer.add_child(info_label)
	log_label = Label.new()
	log_label.position = Vector2(16, 560)
	log_label.add_theme_font_size_override("font_size", 14)
	log_label.add_theme_color_override("font_color", Color(0.8, 0.82, 0.9))
	layer.add_child(log_label)
	button_box = HBoxContainer.new()
	button_box.position = Vector2(760, 660)
	button_box.add_theme_constant_override("separation", 10)
	layer.add_child(button_box)
	center_label = Label.new()
	center_label.position = Vector2(0, 300)
	center_label.size = Vector2(1280, 120)
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_label.add_theme_font_size_override("font_size", 44)
	center_label.add_theme_color_override("font_outline_color", Color.BLACK)
	center_label.add_theme_constant_override("outline_size", 10)
	layer.add_child(center_label)
	var help := Label.new()
	help.position = Vector2(960, 12)
	help.add_theme_font_size_override("font_size", 13)
	help.add_theme_color_override("font_color", Color(0.7, 0.72, 0.8))
	help.text = "Left click: move / cast\nA, Z: select spell\nRight click / Esc: cancel\nSpace: end turn"
	layer.add_child(help)


func refresh_ui() -> void:
	if units.is_empty():
		return
	var u = current()
	var order := ""
	for i in units.size():
		var x = units[i]
		order += ("> " if i == turn_idx else "   ") + "%s  %d/%d HP%s\n" % [x.name, x.hp, x.max_hp, "" if x.team == 0 else "  (enemy)"]
	info_label.text = "Round %d - %s's turn\nAP %d/%d    MP %d/%d\n\nTurn order:\n%s" % [round_num, u.name, u.ap, u.max_ap, u.mp, u.max_mp, order]
	for c in button_box.get_children():
		c.queue_free()
	if u.team == 0 and not game_over:
		for i in u.spells.size():
			var sn: String = u.spells[i]
			var b := Button.new()
			b.text = "%s%s: %s (%d AP)" % ["* " if sn == selected_spell else "", SPELL_KEY_NAMES[i], sn, SPELLS[sn]["ap"]]
			b.focus_mode = Control.FOCUS_NONE
			b.disabled = u.ap < SPELLS[sn]["ap"]
			b.pressed.connect(select_spell.bind(sn))
			button_box.add_child(b)
		var e := Button.new()
		e.text = "End turn (Space)"
		e.focus_mode = Control.FOCUS_NONE
		e.pressed.connect(func(): if hero_can_act(): end_turn())
		button_box.add_child(e)
	log_label.text = "\n".join(log_lines)


func log_msg(t: String) -> void:
	log_lines.append(t)
	while log_lines.size() > 6:
		log_lines.pop_front()
	if log_label:
		log_label.text = "\n".join(log_lines)


func add_floater(u, text: String, col: Color) -> void:
	floaters.append({"pos": u.vis + Vector2(0, -60), "text": text, "color": col, "t": 1.0})


# ---------------------------------------------------------------- drawing

func _process(delta: float) -> void:
	time += delta
	hover = s2g(get_global_mouse_position())
	for u in units:
		u.flash = maxf(0.0, u.flash - delta)
	for f in floaters:
		f["t"] -= delta
		f["pos"].y -= 30 * delta
	floaters = floaters.filter(func(f): return f["t"] > 0)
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


func _draw() -> void:
	if units.is_empty():
		return
	var u = current()
	var acting := hero_can_act()
	for y in H:
		for x in W:
			var g := Vector2i(x, y)
			if obstacles.has(g):
				continue
			var c := g2s(g)
			draw_colored_polygon(diamond(c), Color(0.36, 0.62, 0.33) if (x + y) % 2 == 0 else Color(0.32, 0.56, 0.3))
			if acting:
				if selected_spell == "" and reachable.has(g) and g != u.pos:
					draw_colored_polygon(diamond(c, 0.82), Color(0.3, 0.55, 1, 0.55))
				elif selected_spell != "" and in_range(u, selected_spell, g):
					draw_colored_polygon(diamond(c, 0.82), Color(1, 0.45, 0.3, 0.45))
			var outline := diamond(c)
			outline.append(outline[0])
			draw_polyline(outline, Color(0, 0, 0, 0.15), 1.0)
	if in_bounds(hover) and not obstacles.has(hover):
		var hl := diamond(g2s(hover))
		hl.append(hl[0])
		draw_polyline(hl, Color(1, 0.95, 0.5), 2.0)
		if acting and selected_spell == "" and reachable.has(hover):
			for step in path_to(hover):
				draw_circle(g2s(step), 3.5, Color(1, 1, 1, 0.8))

	# Depth-sorted rocks and units.
	var items := []
	for o in obstacles:
		items.append([float(o.x + o.y), o])
	for un in units:
		items.append([(un.vis.y - ORIGIN.y) / (TH * 0.5) + 0.1, un])
	items.sort_custom(func(a, b): return a[0] < b[0])
	for it in items:
		if it[1] is Vector2i:
			draw_rock(g2s(it[1]))
		else:
			draw_unit(it[1], it[1] == u)

	var font := ThemeDB.fallback_font
	for f in floaters:
		var col: Color = f["color"]
		col.a = clampf(f["t"] * 2.0, 0, 1)
		draw_string_outline(font, f["pos"] - Vector2(30, 0), f["text"], HORIZONTAL_ALIGNMENT_CENTER, 60, 22, 4, Color(0, 0, 0, col.a))
		draw_string(font, f["pos"] - Vector2(30, 0), f["text"], HORIZONTAL_ALIGNMENT_CENTER, 60, 22, col)


func draw_rock(c: Vector2) -> void:
	var lift := Vector2(0, -18)
	var hw := TW * 0.5
	var hh := TH * 0.5
	draw_colored_polygon(PackedVector2Array([c + Vector2(-hw, 0) + lift, c + Vector2(-hw, 0), c + Vector2(0, hh), c + Vector2(0, hh) + lift]), Color(0.38, 0.38, 0.42))
	draw_colored_polygon(PackedVector2Array([c + Vector2(hw, 0) + lift, c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(0, hh) + lift]), Color(0.3, 0.3, 0.34))
	draw_colored_polygon(diamond(c + lift), Color(0.55, 0.55, 0.6))


func draw_unit(un, is_current: bool) -> void:
	var p: Vector2 = un.vis
	var bob := sin(time * 3.0 + un.pos.x) * 1.5
	ellipse(p, 16, 7, Color(0, 0, 0, 0.3))
	var col: Color = un.color.lerp(Color.WHITE, clampf(un.flash / 0.3, 0, 1) * 0.8)
	var dark := col.darkened(0.4)
	var head := p + Vector2(0, -20 + bob)
	match un.kind:
		"knight":
			draw_line(head + Vector2(13, 6), head + Vector2(22, -20), Color(0.85, 0.87, 0.92), 3.0)
			draw_line(head + Vector2(9, 0), head + Vector2(19, 2), Color(0.6, 0.45, 0.2), 3.0)
			draw_circle(head, 14, col)
			draw_rect(Rect2(head + Vector2(-12, -8), Vector2(24, 9)), Color(0.75, 0.78, 0.85))
			draw_rect(Rect2(head + Vector2(-8, -5), Vector2(16, 3)), Color(0.1, 0.1, 0.15))
		"mage":
			draw_circle(head, 13, col)
			draw_colored_polygon(PackedVector2Array([head + Vector2(-15, -7), head + Vector2(15, -7), head + Vector2(5, -36)]), dark)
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
			ellipse(base + Vector2(-7, -14 * squish), 3, 2, Color(1, 1, 1, 0.6))
			var eye := base + Vector2(0, -9 * squish)
			draw_circle(eye + Vector2(-5, 0), 3.5, Color.WHITE)
			draw_circle(eye + Vector2(5, 0), 3.5, Color.WHITE)
			draw_circle(eye + Vector2(-4, 1), 1.6, Color.BLACK)
			draw_circle(eye + Vector2(6, 1), 1.6, Color.BLACK)
			if un.kind == "spitter":
				draw_circle(base + Vector2(0, -2), 3, dark)
			head = base + Vector2(0, -8)
	# HP bar + name
	var bar := Rect2(p + Vector2(-18, -50), Vector2(36, 5))
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var ratio := clampf(float(un.hp) / un.max_hp, 0, 1)
	draw_rect(Rect2(bar.position, Vector2(36 * ratio, 5)), Color(0.3, 0.9, 0.4) if un.team == 0 else Color(0.95, 0.3, 0.3))
	draw_string(ThemeDB.fallback_font, p + Vector2(-40, -55), un.name, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color(1, 1, 1, 0.85))
	if is_current:
		var my := -78 + sin(time * 5.0) * 3
		draw_colored_polygon(PackedVector2Array([p + Vector2(-6, my), p + Vector2(6, my), p + Vector2(0, my + 8)]), Color(1, 0.9, 0.3))
