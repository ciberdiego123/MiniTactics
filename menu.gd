extends Control
## Title screen, level select and bestiary. Levels unlock one by one as you win them;
## the bestiary shows every hero and monster from the levels you have unlocked.

const Roles = preload("res://data/roles.gd")
const Levels = preload("res://data/levels.gd")
const Characters = preload("res://draw/characters.gd")
const UI = preload("res://draw/ui_style.gd")
const Info = preload("res://data/info.gd")
const Cards = preload("res://draw/cards.gd")

# Characters parading under the title: heroes on the left, monsters on the right.
const LINEUP := [
	["knight", -1], ["mage", -1], ["archer", -1], ["guardian", -1], ["cleric", -1], ["summoner", -1],
	["slime", 1], ["spitter", 1], ["skeleton", 1], ["shaman", 1], ["beetle", 1], ["king", 1],
]

var time := 0.0
var stage: Control
var grid: GridContainer
var bestiary: Control  # the bestiary page, over the level select
var beast_list: VBoxContainer
var beast_card: CenterContainer
var beast_count: Label
var beast_role := ""


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.07, 0.08, 0.11))
	theme = UI.make_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type canvas_item;
void fragment() {
	vec3 col = mix(vec3(0.16, 0.2, 0.3), vec3(0.04, 0.05, 0.08), UV.y);
	float glow = 1.0 - smoothstep(0.0, 0.7, length((UV - vec2(0.5, 0.25)) * vec2(1.0, 1.6)));
	col += vec3(0.12, 0.1, 0.05) * glow;
	COLOR = vec4(col, 1.0);
}
"""
	bg.material = mat
	add_child(bg)

	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 24
	v.offset_bottom = -20
	v.add_theme_constant_override("separation", 10)
	add_child(v)

	var title := UI.label("MINI TACTICS", 54, Color(1, 0.86, 0.5), true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.02))
	title.add_theme_constant_override("outline_size", 10)
	v.add_child(title)
	var sub := UI.label("A small campaign of turn-based fights on an isometric board", 15, UI.MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)

	# The parade of characters is drawn by hand, with idle animations.
	stage = Control.new()
	stage.custom_minimum_size = Vector2(0, 110)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.draw.connect(draw_stage)
	v.add_child(stage)

	var cc := CenterContainer.new()
	cc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cc)
	grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	cc.add_child(grid)
	build_cards()

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 12)
	v.add_child(foot)
	var hint := UI.label("Click a level to play. Win a level to unlock the next one.", 13, UI.MUTED)
	foot.add_child(hint)
	foot.add_child(UI.button("Bestiary", open_bestiary, 120))
	foot.add_child(UI.button("Reset progress", _on_reset, 140))
	foot.add_child(UI.button("Quit", func(): get_tree().quit(), 90))
	build_bestiary()


func campaign():
	return get_node_or_null("/root/Campaign")


func build_cards() -> void:
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	var camp = campaign()
	for i in Levels.LEVELS.size():
		var unlocked: bool = camp == null or camp.is_unlocked(i)
		var cleared: bool = camp != null and camp.is_cleared(i)
		grid.add_child(make_card(i, unlocked, cleared))


func make_card(i: int, unlocked: bool, cleared: bool) -> Button:
	var lv: Dictionary = Levels.LEVELS[i]
	var b := Button.new()
	b.custom_minimum_size = Vector2(286, 150)
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not unlocked
	b.pressed.connect(play.bind(i))
	b.tooltip_text = lv["story"]
	var biome: Dictionary = Levels.BIOMES[lv["biome"]]
	var stripe := Control.new()
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stripe.set_anchors_preset(Control.PRESET_FULL_RECT)
	stripe.draw.connect(func():
		var r := Rect2(Vector2(4, 4), Vector2(stripe.size.x - 8, 6))
		stripe.draw_rect(r, biome["a"] if unlocked else Color(0.25, 0.25, 0.3))
	)
	b.add_child(stripe)

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 12)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 10)
	b.add_child(m)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	m.add_child(v)

	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var num := UI.label("LEVEL %d" % (i + 1), 11, UI.UI_GOLD if unlocked else UI.MUTED, true)
	num.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(num)
	var status := "CLEARED" if cleared else ("PLAY" if unlocked else "LOCKED")
	var scol := Color(0.45, 0.9, 0.5) if cleared else (Color(1, 0.86, 0.5) if unlocked else UI.MUTED)
	head.add_child(UI.label(status, 11, scol, true))
	v.add_child(head)
	v.add_child(UI.label(lv["name"], 20, UI.TEXT if unlocked else UI.MUTED, true))

	# Your team, then the monsters, as small portraits.
	for side in [["heroes", 0], ["monsters", 1]]:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 3)
		v.add_child(row)
		var tag := UI.label("TEAM" if side[1] == 0 else "FOES", 10, UI.team_color(side[1]) if unlocked else UI.MUTED, true)
		tag.custom_minimum_size.x = 38
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(tag)
		for e in lv[side[0]]:
			var r: Dictionary = Roles.ROLES[e[0]]
			var col: Color = e[2] if e.size() > 2 else r["color"]
			if not unlocked:
				col = Color(0.2, 0.2, 0.24)
			var p := UI.portrait(r["kind"], col, 30, UI.team_color(side[1]).darkened(0.4) if unlocked else Color(0.3, 0.3, 0.35))
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(p)
	if not unlocked:
		b.modulate = Color(1, 1, 1, 0.6)
	return b


func play(i: int) -> void:
	var camp = campaign()
	if camp != null:
		camp.level = i
	get_tree().change_scene_to_file("res://main.tscn")


func _on_reset() -> void:
	var camp = campaign()
	if camp != null:
		camp.reset()
	build_cards()


# ---------------------------------------------------------------- bestiary

func build_bestiary() -> void:
	bestiary = PanelContainer.new()
	bestiary.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sb := UI.panel_style(Color(0.06, 0.07, 0.1), Color(0, 0, 0, 0), 0, 0)
	sb.set_content_margin_all(24)
	bestiary.add_theme_stylebox_override("panel", sb)
	bestiary.visible = false
	add_child(bestiary)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	bestiary.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	v.add_child(head)
	var t := UI.label("BESTIARY", 34, Color(1, 0.86, 0.5), true)
	t.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.02))
	t.add_theme_constant_override("outline_size", 8)
	head.add_child(t)
	beast_count = UI.label("", 14, UI.MUTED)
	beast_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	beast_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(beast_count)
	head.add_child(UI.button("Back  (Esc)", close_bestiary, 120))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 24)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	beast_list = VBoxContainer.new()
	beast_list.add_theme_constant_override("separation", 8)
	beast_list.custom_minimum_size.x = 690
	body.add_child(beast_list)
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(sc)
	beast_card = CenterContainer.new()
	beast_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(beast_card)


## A role is met once a level it appears in is unlocked.
func is_met(role: String) -> bool:
	var first := Info.first_level(role)
	var camp = campaign()
	return first >= 0 and (camp == null or camp.is_unlocked(first))


func open_bestiary() -> void:
	if beast_role == "" or not is_met(beast_role):
		beast_role = ""
		for rid in Roles.ROLES:
			if is_met(rid):
				beast_role = rid
				break
	fill_bestiary()
	bestiary.visible = true


func close_bestiary() -> void:
	bestiary.visible = false


func fill_bestiary() -> void:
	for c in beast_list.get_children():
		beast_list.remove_child(c)
		c.queue_free()
	var met := 0
	for side in [["HEROES", 0], ["MONSTERS", 1]]:
		beast_list.add_child(UI.label(side[0], 12, UI.team_color(side[1]), true))
		var g := GridContainer.new()
		g.columns = 7
		g.add_theme_constant_override("h_separation", 8)
		g.add_theme_constant_override("v_separation", 8)
		beast_list.add_child(g)
		for rid in Roles.ROLES:
			if Roles.ROLES[rid]["team"] == side[1]:
				var known := is_met(rid)
				if known:
					met += 1
				g.add_child(beast_button(rid, known))
	var hint := UI.label("Beat levels to meet more of them. Click a portrait for its card.", 13, UI.MUTED)
	beast_list.add_child(hint)
	beast_count.text = "%d / %d met" % [met, Roles.ROLES.size()]
	for c in beast_card.get_children():
		beast_card.remove_child(c)
		c.queue_free()
	if beast_role != "":
		beast_card.add_child(Cards.unit_card(Cards.role_data(beast_role)))


func beast_button(rid: String, known: bool) -> Button:
	var r: Dictionary = Roles.ROLES[rid]
	var b := Button.new()
	b.custom_minimum_size = Vector2(90, 100)
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not known
	if rid == beast_role:
		var st := UI.selected_style()
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
	if known:
		b.tooltip_text = "%s  (%s)" % [r["title"], Info.role_kind(rid)]
		b.pressed.connect(func():
			beast_role = rid
			fill_bestiary()
		)
	else:
		b.tooltip_text = "Not met yet. First seen in level %d." % (Info.first_level(rid) + 1)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	b.add_child(v)
	var col: Color = r["color"] if known else Color(0.12, 0.12, 0.15)
	var p := UI.portrait(r["kind"], col, 64, UI.team_color(r["team"]).darkened(0.35) if known else Color(0.25, 0.25, 0.3))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if not known:  # a dark silhouette
		p.modulate = Color(0.12, 0.12, 0.15)
	v.add_child(p)
	var names := Info.names_of(rid)
	var label: String = (names[0] if r["team"] == 0 and names.size() == 1 else r["title"]) if known else "???"
	var l := UI.label(label, 10 if label.length() > 11 else 11, UI.TEXT if known else UI.MUTED, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.custom_minimum_size.x = 80
	v.add_child(l)
	return b


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and bestiary.visible:
		close_bestiary()


func _process(delta: float) -> void:
	time += delta
	stage.queue_redraw()


func draw_stage() -> void:
	var w := stage.size.x
	var n := LINEUP.size()
	var gap := 64.0
	var x0 := w * 0.5 - gap * (n - 1) * 0.5
	for i in n:
		var role: String = LINEUP[i][0]
		var r: Dictionary = Roles.ROLES[role]
		var kind: String = r["kind"]
		var inf := Characters.info(kind)
		var k: float = inf["scale"] * (0.85 if kind == "king" else 1.0)
		# A gap in the middle between the two sides.
		var x := x0 + i * gap + (18.0 if i >= 6 else -18.0)
		var hop := maxf(0.0, sin(time * 2.2 + i * 0.7)) * 4.0
		var feet := Vector2(x, 96)
		Characters.ell(stage, feet, inf["shadow"] * k, 6 * k, Color(0, 0, 0, 0.35))
		var breathe := sin(time * 3.0 + i) * 0.025
		stage.draw_set_transform(feet - Vector2(0, hop), 0.0, Vector2(-LINEUP[i][1] * k, (1.0 + breathe) * k))
		Characters.draw(stage, kind, r["color"], time + i, 0.0)
		stage.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var vs := "VS"
	stage.draw_string_outline(UI.bold(), Vector2(w * 0.5 - 20, 70), vs, HORIZONTAL_ALIGNMENT_CENTER, 40, 22, 6, Color(0, 0, 0, 0.6))
	stage.draw_string(UI.bold(), Vector2(w * 0.5 - 20, 70), vs, HORIZONTAL_ALIGNMENT_CENTER, 40, 22, Color(1, 0.86, 0.5))
