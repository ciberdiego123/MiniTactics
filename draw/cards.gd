extends RefCounted
## Info cards built from the data: spell blocks (icon, details and a range diagram) and unit
## cards. Used by the unit card and spell tooltips in a fight, and by the bestiary.

const Roles = preload("res://data/roles.gd")
const Info = preload("res://data/info.gd")
const UI = preload("res://draw/ui_style.gd")
const SpellIcons = preload("res://draw/spell_icons.gd")

const CARD_W := 480.0
const KEYS := ["A", "Z", "E"]
const LABEL_HEX := "8a8f9e"


## A spell icon on a small dark tile.
static func spell_icon(sn: String, sz := 40.0, dim := false) -> Control:
	var s: Dictionary = Roles.SPELLS[sn]
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var bg := UI.panel_style(Color(0.15, 0.16, 0.21), Color(s["col"], 0.45), 1, 6)
	c.draw.connect(func():
		c.draw_style_box(bg, Rect2(Vector2.ZERO, c.size))
		var col: Color = s["col"]
		if dim:
			col = col.lerp(Color(0.35, 0.35, 0.4), 0.75)
		var k := sz / 46.0  # icons are drawn for the 64 px spell buttons
		c.draw_set_transform(c.size * 0.5, 0.0, Vector2(k, k))
		SpellIcons.draw(c, s.get("icon", ""), Vector2.ZERO, col)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	)
	return c


## Top-down sketch of a spell: the caster (gold), the tiles it can target (blue) and, for
## area spells, what one cast hits (orange) when aimed as far as possible.
static func range_diagram(sn: String) -> Control:
	var s: Dictionary = Roles.SPELLS[sn]
	var self_only: bool = s.get("target", "") == "self"
	var reach: int = maxi(s["max"], 1)
	var area: String = s.get("area", "")
	var r := reach + (1 if area != "" and not self_only else 0)
	var n := 2 * r + 1
	var cell := clampf(floorf(96.0 / n), 6.0, 14.0)
	var c := Control.new()
	c.custom_minimum_size = Vector2(n * cell, n * cell)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var hit := {}
	if area != "":
		var t := Vector2i.ZERO if self_only else Vector2i(reach, 0)
		hit[t] = true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			hit[t + d] = true
		if area == "square":
			for d in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
				hit[t + d] = true
	c.draw.connect(func():
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var g := Vector2i(x, y)
				var d := absi(x) + absi(y)
				var ok: bool = d >= s["min"] and d <= s["max"] and (not s.get("line", false) or x == 0 or y == 0)
				if self_only:
					ok = false
				var col := Color(0.2, 0.21, 0.27)
				if ok:
					col = Color(0.35, 0.6, 1.0, 0.85)
				if hit.has(g):
					col = Color(1.0, 0.6, 0.25) if not ok else Color(1.0, 0.72, 0.35)
				if g == Vector2i.ZERO:
					col = Color(1.0, 0.86, 0.45)
				var p := Vector2(x + r, y + r) * cell
				c.draw_rect(Rect2(p + Vector2(0.5, 0.5), Vector2(cell - 1, cell - 1)), col)
				if g == Vector2i.ZERO:
					c.draw_circle(p + Vector2(cell, cell) * 0.5, cell * 0.22, Color(0.25, 0.18, 0.05))
	)
	return c


## Rich text with a fixed width that grows to fit its content.
static func rich(text: String, width: float, size := 13) -> RichTextLabel:
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.custom_minimum_size.x = width
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_size_override("normal_font_size", size)
	rt.add_theme_font_size_override("bold_font_size", size)
	rt.text = text
	return rt


## Icon, name, cost and every detail of a spell, with its range diagram on the right.
static func spell_block(sn: String, key := "", cd := 0, width := CARD_W - 32.0) -> Control:
	var s: Dictionary = Roles.SPELLS[sn]
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 10)
	h.add_child(spell_icon(sn, 44, cd > 0))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 6)
	top.add_child(UI.label(sn, 15, (s["col"] as Color).lerp(Color.WHITE, 0.35), true))
	if key != "":
		var kl := UI.label("[%s]" % key, 12, UI.MUTED, true)
		kl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(kl)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var apl := UI.label("%d AP" % s["ap"], 13, Color(0.5, 0.75, 1.0), true)
	apl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(apl)
	v.add_child(top)
	var diagram := range_diagram(sn)
	var lines := []
	for row in Info.spell_details(sn):
		lines.append("[color=#%s]%s[/color]  %s" % [LABEL_HEX, row[0], row[1]])
	if cd > 0:
		lines.append("[color=#e0b060]Ready again in %d turn%s[/color]" % [cd, "" if cd == 1 else "s"])
	v.add_child(rich("\n".join(lines), width - 54 - diagram.custom_minimum_size.x - 20, 12))
	h.add_child(diagram)
	return h


## Full card for a unit, live in a fight or from the bestiary.
## d: role, name, color, team, hp, max_hp, ap, max_ap, mp, max_mp, and optionally
##    status (BBCode), cooldowns {spell: turns}, keys (show A/Z/E), seen (bestiary text).
static func unit_card(d: Dictionary, on_close := Callable()) -> PanelContainer:
	var r: Dictionary = Roles.ROLES[d["role"]]
	var team: int = d.get("team", r["team"])
	var tc := UI.team_color(team)
	var p := PanelContainer.new()
	var sb := UI.panel_style(Color(0.08, 0.09, 0.12, 0.97), tc.darkened(0.25), 2, 12)
	sb.set_content_margin_all(16)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size.x = CARD_W
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)

	# Header: portrait, name, role, stats.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	var col: Color = d.get("color", r["color"])
	head.add_child(UI.portrait(r["kind"], col, 80, tc.darkened(0.2), Color(0.13, 0.14, 0.19) if team == 0 else Color(0.17, 0.12, 0.13)))
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	hv.add_child(UI.label(d.get("name", r["title"]), 24, tc, true))
	hv.add_child(UI.label("%s  ·  %s" % [r["title"], Info.role_kind(d["role"])], 13, UI.MUTED))
	var hp: int = d.get("hp", r["hp"])
	var mhp: int = d.get("max_hp", r["hp"])
	var stats := "[color=#6fdc80][b]HP[/b] %d/%d[/color]     [color=#7fb0ff][b]AP[/b] %d/%d[/color]     [color=#a8e070][b]MP[/b] %d/%d[/color]" % [
		hp, mhp, d.get("ap", r["ap"]), d.get("max_ap", r["ap"]), d.get("mp", r["mp"]), d.get("max_mp", r["mp"])]
	hv.add_child(rich(stats, 260, 14))
	if on_close.is_valid():
		var x := Button.new()
		x.text = "✕"
		x.focus_mode = Control.FOCUS_NONE
		x.custom_minimum_size = Vector2(32, 32)
		x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		x.tooltip_text = "Close (Esc)"
		x.pressed.connect(on_close)
		head.add_child(x)

	var w := CARD_W - 32.0
	var lore := UI.label(r["lore"], 13, Color(0.8, 0.82, 0.88))
	lore.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lore.custom_minimum_size.x = w
	v.add_child(lore)
	var extra := []
	if r.has("behaviour"):
		extra.append("[color=#ffd36e]How it fights[/color]  %s" % r["behaviour"])
	if d.get("status", "") != "":
		extra.append("[color=#ffd36e]Status[/color]  %s" % d["status"])
	if d.get("seen", "") != "":
		extra.append("[color=#ffd36e]Met in[/color]  %s" % d["seen"])
	if not extra.is_empty():
		v.add_child(rich("\n".join(extra), w, 13))

	v.add_child(HSeparator.new())
	v.add_child(UI.label("SPELLS", 11, UI.UI_GOLD, true))
	var cds: Dictionary = d.get("cooldowns", {})
	var spells: Array = r["spells"]
	for i in spells.size():
		var key: String = KEYS[i] if d.get("keys", false) and i < KEYS.size() else ""
		v.add_child(spell_block(spells[i], key, cds.get(spells[i], 0), w))
	return p


## Card data for a role at full strength (bestiary).
static func role_data(role: String) -> Dictionary:
	var r: Dictionary = Roles.ROLES[role]
	var names := Info.names_of(role)
	var seen := Info.levels_text(role)
	if not names.is_empty() and not r.get("summon", false):
		seen += "  ·  " + ", ".join(names)
	return {"role": role, "name": names[0] if r["team"] == 0 and names.size() == 1 else r["title"],
		"color": r["color"], "team": r["team"], "seen": seen}
