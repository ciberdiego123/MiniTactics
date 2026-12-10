extends Node2D
## Mini Tactics: a small turn-based tactics game on an isometric grid, with turn order,
## Action Points (AP) / Movement Points (MP), spells and simple AI.
## Roles, spells and levels are data (data/), characters are drawn in code (draw/).

const Roles = preload("res://data/roles.gd")
const Levels = preload("res://data/levels.gd")
const Characters = preload("res://draw/characters.gd")
const UI = preload("res://draw/ui_style.gd")
const Info = preload("res://data/info.gd")
const SpellIcons = preload("res://draw/spell_icons.gd")
const Cards = preload("res://draw/cards.gd")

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

const SPELLS = Roles.SPELLS

const DEATH_TIME := 0.5
const SQUASH_TIME := 0.35


class Unit:
	var name: String
	var team: int  # 0 = heroes (player), 1 = monsters (AI)
	var kind: String  # how it is drawn
	var role := ""  # key in Roles.ROLES
	var title := ""  # role name shown to the player, e.g. "Skeleton archer"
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
	var pose := 0.0  # 0 = idle, 1 = wound up for an attack
	var facing := 1.0  # 1 = facing right on screen, -1 = left
	var knock := Vector2.ZERO  # recoil offset after being hit
	var phase := randf() * 10.0  # desyncs idle animations
	var cooldowns := {}  # spell -> turns left before it can be cast again
	var statuses: Array = []  # {kind, amt, turns}: poison, stun, slow, haste, shield
	var exploded := false  # bomb beetles explode only once
	var summoned := false  # summons are played by the AI and don't count for victory
	var summoner = null  # the unit that summoned this one

	func _init(n: String, t: int, k: String, c: Color, h: int, s: Array, p: Vector2i) -> void:
		name = n
		team = t
		kind = k
		color = c
		hp = h
		max_hp = h
		spells = s
		pos = p


var obstacles := {}  # Vector2i -> "rock", "water", "tree" or "grave"
var traps: Array = []  # {pos, team, owner, spell}: hidden from the other team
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

# Level being played (-1 = none, as in tests that build their own board).
var level_index := -1
var level_data := {}
var biome: Dictionary = Levels.BIOMES["meadow"]
# When false, winning doesn't unlock levels in the save file (smoke test).
var save_progress := true

# Visual effects
var particles: Array = []  # {p, v, t, life, c, s, g}
var projectiles: Array = []  # {p, c, fx, dir}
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
uniform vec3 top_col = vec3(0.17, 0.21, 0.30);
uniform vec3 bottom_col = vec3(0.05, 0.06, 0.09);
uniform vec3 glow_col = vec3(0.10, 0.12, 0.09);
void fragment() {
	vec3 col = mix(top_col, bottom_col, UV.y);
	float glow = 1.0 - smoothstep(0.0, 0.6, length((UV - vec2(0.5, 0.47)) * vec2(1.0, 1.5)));
	col += glow_col * glow;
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
var turn_bar: HBoxContainer
var action_bar: HBoxContainer
var log_label: RichTextLabel
var banner: PanelContainer
var banner_title: Label
var banner_text: Label
var banner_buttons: HBoxContainer
var intro: PanelContainer
var unit_tip: PanelContainer
var unit_tip_label: RichTextLabel
var spell_tip: PanelContainer  # rich tooltip above a hovered spell button
var spell_tip_btn: Control
var preview_spell := ""  # spell button under the mouse: its range is shown on the board
var card_layer: Control  # dimmed overlay holding the unit card
var card_box: CenterContainer
var card_unit = null  # unit whose card is open
var pause_layer: Control  # pause menu: resume, restart, level select, quit
var selected_style: StyleBoxFlat
var ui_dirty := false
var roster := {}  # unit name -> team, for colouring the log
var re_dmg := RegEx.create_from_string("(-\\d+ HP)")
var re_heal := RegEx.create_from_string("(\\+\\d+ HP)")


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.11, 0.12, 0.16))
	randomize()
	rng.randomize()
	if level_index < 0:
		var c = campaign()
		level_index = c.level if c != null else 0
	load_level(level_index)
	build_board_look()
	build_backdrop()
	build_ui()
	log_msg("Defeat all monsters! Click blue tiles to move, pick a spell (A/Z/E) then click a target.")
	show_intro()
	start_turn()


func campaign():
	return get_node_or_null("/root/Campaign")


## Sets up the board and units of a level from data/levels.gd.
func load_level(i: int) -> void:
	level_index = i
	level_data = Levels.LEVELS[i]
	biome = Levels.BIOMES[level_data["biome"]]
	obstacles = Levels.terrain(level_data)
	units.clear()
	roster.clear()
	traps.clear()
	turn_idx = 0
	round_num = 1
	for e in Levels.roster(level_data):
		add_unit(make_unit(e["role"], e["name"], e["pos"], e["color"]))
	for u in units:
		var foe = nearest_foe(u)
		if foe != null:
			face_toward(u, foe.vis)


## Builds a unit from a role in data/roles.gd.
func make_unit(role_id: String, uname: String, pos: Vector2i, col = null) -> Unit:
	var r: Dictionary = Roles.ROLES[role_id]
	var u := Unit.new(uname, r["team"], r["kind"], col if col != null else r["color"], r["hp"], r["spells"].duplicate(), pos)
	u.role = role_id
	u.title = r["title"]
	u.max_ap = r["ap"]
	u.max_mp = r["mp"]
	u.ap = u.max_ap
	u.mp = u.max_mp
	return u


func add_unit(u: Unit) -> void:
	u.vis = g2s(u.pos)
	units.append(u)
	roster[u.name] = u.team


func title_of(u) -> String:
	return u.title if u.title != "" else u.kind.capitalize()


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


## Tiles a spell's area covers around its target tile (just the target if it has no area).
func area_tiles(sname: String, g: Vector2i) -> Array:
	var out := [g]
	match SPELLS[sname].get("area", ""):
		"cross":
			for d in DIRS:
				out.append(g + d)
		"square":
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					if dx != 0 or dy != 0:
						out.append(g + Vector2i(dx, dy))
	return out.filter(func(t): return in_bounds(t))


## Rocks, trees, gravestones and pillars block sight and spells; water doesn't.
func blocks_terrain(g: Vector2i) -> bool:
	return obstacles.has(g) and str(obstacles[g]) != "water"


func blocks_sight(g: Vector2i, ignore = null) -> bool:
	if blocks_terrain(g):
		return true
	var u = unit_at(g)
	return u != null and u != ignore


## Line of sight between two tiles. Terrain and units on the tiles in between block it.
## A line passing exactly through a corner is clear if either side of the corner is.
func has_los(a: Vector2i, b: Vector2i, ignore = null) -> bool:
	if dist(a, b) <= 1:
		return true
	for off in [Vector2(0.011, -0.007), Vector2(-0.011, 0.007)]:
		if los_clear(Vector2(a) + off, Vector2(b) + off, a, b, ignore):
			return true
	return false


# Walks the grid cells a segment crosses (cell centres are at whole numbers).
func los_clear(p0: Vector2, p1: Vector2, a: Vector2i, b: Vector2i, ignore) -> bool:
	var cell := a
	var d := p1 - p0
	var sx := 1 if d.x > 0 else -1
	var sy := 1 if d.y > 0 else -1
	var tdx: float = absf(1.0 / d.x) if d.x != 0 else INF
	var tdy: float = absf(1.0 / d.y) if d.y != 0 else INF
	var tmx: float = ((cell.x + 0.5 * sx) - p0.x) / d.x if d.x != 0 else INF
	var tmy: float = ((cell.y + 0.5 * sy) - p0.y) / d.y if d.y != 0 else INF
	for i in W + H + 2:
		if tmx < tmy:
			cell.x += sx
			tmx += tdx
		else:
			cell.y += sy
			tmy += tdy
		if cell == b:
			return true
		if blocks_sight(cell, ignore):
			return false
	return true


## One step from `from` toward `to`, along the longer axis.
func step_toward(from: Vector2i, to: Vector2i) -> Vector2i:
	var d := to - from
	if absi(d.x) >= absi(d.y) and d.x != 0:
		return Vector2i(signi(d.x), 0)
	return Vector2i(0, signi(d.y))


## Where a dashing caster lands: the tile next to the target, on the caster's side.
func dash_tile(from: Vector2i, to: Vector2i) -> Vector2i:
	return to - step_toward(from, to)


## Where a dash of u toward g really ends: on the first enemy trap along the way,
## else on the landing tile next to the target.
func dash_stop(u, g: Vector2i) -> Vector2i:
	var land := dash_tile(u.pos, g)
	var d := step_toward(u.pos, g)
	var p: Vector2i = u.pos
	while p != land:
		p += d
		if enemy_trap_at(p, u):
			return p
	return land


## Is there a trap at g that would catch u?
func enemy_trap_at(g: Vector2i, u) -> bool:
	var tr = trap_at(g)
	return tr != null and tr["team"] != u.team


## Can u cast the spell at tile g from where it stands? Checks AP, cooldown, range,
## straight line, line of sight and the landing tile of a dash. (What must be standing
## on g is checked by target_ok.)
func can_cast(u, sname: String, g: Vector2i) -> bool:
	var s = SPELLS[sname]
	if u.ap < s["ap"] or u.cooldowns.get(sname, 0) > 0 or not in_range(u, sname, g):
		return false
	if s.get("line", false) and g.x != u.pos.x and g.y != u.pos.y:
		return false
	if s.get("los", true) and not has_los(u.pos, g, u):
		return false
	if s.get("dash", false):
		var land := dash_tile(u.pos, g)
		if obstacles.has(land) or unit_at(land) != null:
			return false
	if s.has("summon") and summons_of(u, s["summon"]).size() >= s.get("limit", 99):
		return false
	return true


func summons_of(u, role := "") -> Array:
	return units.filter(func(x): return x.summoner == u and (role == "" or x.role == role))


func trap_at(g: Vector2i) -> Variant:
	for tr in traps:
		if tr["pos"] == g:
			return tr
	return null


## Does tile g hold a valid target for the spell?
func target_ok(u, sname: String, g: Vector2i) -> bool:
	var t = unit_at(g)
	match SPELLS[sname].get("target", "unit"):
		"self":
			return g == u.pos
		"tile":
			return in_bounds(g) and not blocks_terrain(g)
		"empty":
			return in_bounds(g) and not obstacles.has(g) and t == null and trap_at(g) == null
		"ally":
			return t != null and t.team == u.team
		"enemy":
			return t != null and t.team != u.team
		_:
			return t != null


func can_cast_on(u, sname: String, g: Vector2i) -> bool:
	return can_cast(u, sname, g) and target_ok(u, sname, g)


func status_total(u, kind: String) -> int:
	var n := 0
	for st in u.statuses:
		if st["kind"] == kind:
			n += st["amt"] if kind != "stun" else 1
	return n


# ---------------------------------------------------------------- turn flow

func start_turn() -> void:
	if game_over:
		return
	var u = current()
	u.ap = u.max_ap
	u.mp = u.max_mp
	for sn in u.cooldowns.keys():
		u.cooldowns[sn] = maxi(0, u.cooldowns[sn] - 1)
	var can_act := tick_statuses(u)
	if game_over:
		return
	if not units.has(u):  # poison finished it off
		end_turn()
		return
	selected_spell = ""
	compute_reach(u)
	refresh_ui()
	if not can_act:
		log_msg("%s is stunned and skips the turn." % u.name)
		add_floater(u, "Stunned!", Color(1, 0.9, 0.4))
		end_turn()
		return
	if (u.team == 1 or u.summoned) and auto_ai:
		enemy_turn(u)


## Status effects at the start of a unit's turn: poison hurts, slow / haste change MP,
## stun skips the turn. Every effect then loses a turn. Returns false if the unit can't act.
func tick_statuses(u) -> bool:
	var can_act := true
	var mp: int = u.max_mp
	var kept := []
	for st in u.statuses:
		match st["kind"]:
			"poison":
				if u.hp > 0:
					var dealt: int = take_damage(null, u, st["amt"], Color(0.55, 0.9, 0.3), false)[0]
					log_msg("Poison hurts %s: -%d HP" % [u.name, dealt])
			"stun":
				can_act = false
			"slow":
				mp -= st["amt"]
			"haste":
				mp += st["amt"]
		st["turns"] -= 1
		if st["turns"] > 0 and (st["kind"] != "shield" or st["amt"] > 0):
			kept.append(st)
	u.statuses = kept
	u.mp = maxi(0, mp)
	if u.hp <= 0:
		kill(u)
		return false
	return can_act


func end_turn() -> void:
	if game_over:
		return
	turn_idx += 1
	if turn_idx >= units.size():
		turn_idx = 0
		round_num += 1
	start_turn()


func hero_can_act() -> bool:
	return not busy and not game_over and not units.is_empty() and current().team == 0 and not current().summoned


func face_toward(u, target: Vector2) -> void:
	var dx: float = target.x - u.vis.x
	if absf(dx) > 1.0:
		u.facing = signf(dx)


func move_unit(u, path: Array) -> void:
	for step in path:
		var from: Vector2 = u.vis
		var to := g2s(step)
		face_toward(u, to)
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
		if trigger_trap(u):
			return


## Spends the AP and starts the cooldown of a spell.
func pay(caster, sname: String) -> void:
	var s = SPELLS[sname]
	caster.ap -= s["ap"]
	if s.get("cd", 0) > 0:
		caster.cooldowns[sname] = s["cd"]


# Plays the spell's animation, then applies its effect on impact.
# target is a unit or a tile (Vector2i).
func cast(caster, sname: String, target) -> void:
	var s = SPELLS[sname]
	var g: Vector2i = target if target is Vector2i else target.pos
	pay(caster, sname)
	refresh_ui()
	var col: Color = s["col"]
	var aim := g2s(g)
	if g != caster.pos:
		face_toward(caster, aim)
	var fx: String = s.get("fx", "ball")
	if s["heal"] or fx == "none":
		# Raise the weapon, little jump with sparkles, then the effect.
		var tw := create_tween()
		tw.tween_property(caster, "pose", 1.0, 0.12)
		tw.tween_property(caster, "hop", 14.0, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(caster, "hop", 0.0, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		burst(caster.vis + Vector2(0, -20), col, 10, 60, -60, 2.5, 0.5)
		await tw.finished
		resolve(caster, sname, target)
		if units.has(caster):
			create_tween().tween_property(caster, "pose", 0.0, 0.2)
	elif s.get("dash", false):
		# Dash along the line, then strike.
		var land := g2s(dash_stop(caster, g))
		var tw := create_tween()
		tw.tween_property(caster, "pose", 1.0, 0.1)
		tw.tween_property(caster, "vis", land, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await tw.finished
		for i in 3:
			burst(caster.vis + Vector2(0, 2), Color(0.8, 0.75, 0.6, 0.7), 4, 60, -20, 3.0, 0.4)
		caster.pose = 0.0
		resolve(caster, sname, target)
	elif s["max"] <= 1:
		# Melee: wind up while leaning back, lunge halfway to the target, hit, step back.
		var home: Vector2 = caster.vis
		var tw := create_tween()
		tw.set_parallel()
		tw.tween_property(caster, "vis", home.lerp(aim, -0.15), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(caster, "pose", 1.0, 0.14)
		tw.chain().tween_property(caster, "vis", home.lerp(aim, 0.5), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(caster, "pose", 0.0, 0.08)
		await tw.finished
		resolve(caster, sname, target)
		if units.has(caster):
			var back := create_tween()
			back.tween_property(caster, "vis", g2s(caster.pos), 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			await back.finished
	else:
		# Ranged: draw the bow / charge the spell, then fire.
		var tw := create_tween()
		tw.tween_property(caster, "pose", 1.0, 0.18)
		await tw.finished
		caster.pose = 0.0
		var top: float = Characters.info(caster.kind)["face"]
		var lift := Vector2(0, -20) if unit_at(g) != null else Vector2.ZERO
		await shoot(caster.vis + Vector2(caster.facing * 12, -top * 0.7), aim + lift, col, fx)
		resolve(caster, sname, target)


## Applies a spell's effect at once (no animation). target is a unit or a tile.
func resolve(caster, sname: String, target) -> void:
	var s = SPELLS[sname]
	var g: Vector2i = target if target is Vector2i else target.pos
	if s.has("summon"):
		summon(caster, s["summon"], g)
		return
	if s.get("trap", false):
		lay_trap(caster, sname, g)
		return
	if s.get("dash", false) and units.has(caster):
		caster.pos = dash_stop(caster, g)
		place(caster)
		if trigger_trap(caster) and (not units.has(caster) or dist(caster.pos, g) > 1):
			log_msg("%s's %s ends on the trap." % [caster.name, sname])
			return  # snared before reaching the target: no hit
	var amount := 0
	if s["amt"][1] > 0:
		amount = rng.randi_range(s["amt"][0], s["amt"][1])
	var hit := []
	if s.has("area"):
		for t in area_tiles(sname, g):
			var u = unit_at(t)
			if u == null or u == caster or (s["heal"] and u.team != caster.team):
				continue
			hit.append(u)
		area_fx(sname, g)
	else:
		var u = unit_at(g) if target is Vector2i else target
		if u != null:
			hit.append(u)
	if hit.is_empty() and s.has("area"):
		log_msg("%s uses %s: nobody is hit." % [caster.name, sname])
	for u in hit:
		if units.has(u):
			affect(caster, sname, u, amount)
	if s.get("selfdestruct", false) and units.has(caster):
		caster.exploded = true
		caster.hp = 0
		kill(caster)


## One unit takes a spell: damage or healing, then status effects, push or pull.
func affect(caster, sname: String, u, amount: int) -> void:
	var s = SPELLS[sname]
	var col: Color = s["col"]
	var parts := []
	if s["heal"]:
		var h := mini(amount, u.max_hp - u.hp)
		u.hp += h
		add_floater(u, "+%d" % h, Color(0.4, 1, 0.5))
		burst(u.vis + Vector2(0, -10), col, 20, 50, -140, 3.0, 0.9)
		parts.append("+%d HP" % h)
	elif amount > 0:
		var r := take_damage(caster, u, amount, col)
		parts.append("-%d HP" % r[0])
		if r[1] > 0:
			parts.append("%d blocked by a shield" % r[1])
	if u.hp > 0:
		var st: Dictionary = s.get("status", {})
		for k in st:
			add_status(u, k, st[k][0], st[k][1])
			parts.append(status_words(k, st[k]))
		if s.has("push"):
			var stuck := push(u, caster.pos, s["push"])
			if stuck < s["push"]:
				parts.append("pushed back")
			if stuck > 0:
				var r := take_damage(caster, u, 3 * stuck, Color(0.8, 0.75, 0.6))
				parts.append("slams into an obstacle: -%d HP" % r[0])
		if s.get("pull", false):
			pull(u, caster.pos)
			parts.append("pulled in")
	if s["heal"]:
		log_msg("%s casts %s on %s: %s" % [caster.name, sname, u.name, ", ".join(parts)])
	else:
		log_msg("%s uses %s on %s%s" % [caster.name, sname, u.name, ": " + ", ".join(parts) if not parts.is_empty() else ""])
	if u.hp <= 0:
		kill(u)
	elif s.has("push") or s.get("pull", false):
		trigger_trap(u)


## Summons a unit of the given role on tile g. It takes its turns right after its summoner.
func summon(caster, role: String, g: Vector2i):
	var n := 1
	var r: Dictionary = Roles.ROLES[role]
	var uname: String = r["title"].split(" ")[-1].capitalize()
	while roster.has(uname if n == 1 else "%s %d" % [uname, n]):
		n += 1
	if n > 1:
		uname = "%s %d" % [uname, n]
	var u := make_unit(role, uname, g)
	u.summoned = true
	u.summoner = caster
	u.facing = caster.facing
	u.vis = g2s(g)
	u.squash = SQUASH_TIME
	var i := units.find(caster)
	units.insert(i + 1, u)
	if i + 1 <= turn_idx:
		turn_idx += 1
	roster[u.name] = u.team
	log_msg("%s summons %s." % [caster.name, u.name])
	burst(u.vis + Vector2(0, -15), r["color"].lightened(0.3), 24, 120, -80, 3.0, 0.7)
	return u


## Hides a trap on tile g. Each caster keeps at most `limit` traps: the oldest one goes.
func lay_trap(caster, sname: String, g: Vector2i) -> void:
	var mine := traps.filter(func(tr): return tr["owner"] == caster)
	if mine.size() >= SPELLS[sname].get("limit", 99):
		traps.erase(mine[0])
	traps.append({"pos": g, "team": caster.team, "owner": caster, "spell": sname})
	log_msg("%s hides a %s." % [caster.name, sname])
	burst(g2s(g), SPELLS[sname]["col"], 12, 50, 0, 2.5, 0.5)


## Springs an enemy trap under u, if there is one: damage, and u can't move any further
## this turn. Returns true if a trap went off.
func trigger_trap(u) -> bool:
	if not units.has(u):
		return false
	var tr = trap_at(u.pos)
	if tr == null or tr["team"] == u.team:
		return false
	traps.erase(tr)
	var s = SPELLS[tr["spell"]]
	var amount := rng.randi_range(s["amt"][0], s["amt"][1])
	var r := take_damage(null, u, amount, s["col"])
	u.mp = 0
	add_floater(u, "Snared!", Color(1, 0.85, 0.4), Vector2(0, 18))
	burst(u.vis, s["col"], 20, 140, 200, 3.0, 0.5)
	log_msg("%s steps on a %s: -%d HP, can't move any further" % [u.name, tr["spell"], r[0]])
	if u.hp <= 0:
		kill(u)
	return true


## Deals damage. Shields absorb it first (unless shields is false, as for poison).
## Returns [damage dealt, damage blocked]. Doesn't remove dead units: the caller does.
func take_damage(src, u, amount: int, col: Color, shields := true) -> Array:
	var blocked := 0
	if shields:
		for st in u.statuses:
			if st["kind"] == "shield" and blocked < amount:
				var take := mini(st["amt"], amount - blocked)
				st["amt"] -= take
				blocked += take
		u.statuses = u.statuses.filter(func(st): return st["kind"] != "shield" or st["amt"] > 0)
	var dealt := amount - blocked
	u.hp -= dealt
	u.flash = 0.3
	u.squash = SQUASH_TIME
	if src != null:
		var away: Vector2 = u.vis - src.vis
		u.knock = away.normalized() * 7.0 if away.length() > 1.0 else Vector2.ZERO
	add_floater(u, "-%d" % dealt, Color(1, 0.35, 0.3))
	if blocked > 0:
		add_floater(u, "(%d blocked)" % blocked, Color(0.55, 0.8, 1.0), Vector2(0, 18))
	var chest: Vector2 = u.vis + Vector2(0, -20)
	burst(chest, col, 16, 160, 380, 3.0, 0.45)
	burst(chest, Color(1, 1, 1, 0.9), 6, 220, 0, 2.0, 0.2)
	shake = maxf(shake, 2.0 + dealt * 0.35)
	return [dealt, blocked]


func add_status(u, kind: String, amt: int, turns: int) -> void:
	if kind == "stun":
		for st in u.statuses:
			if st["kind"] == "stun":
				st["turns"] = maxi(st["turns"], turns)
				return
	u.statuses.append({"kind": kind, "amt": amt, "turns": turns})
	match kind:
		"shield":
			add_floater(u, "+%d shield" % amt, Color(0.55, 0.8, 1.0))
			burst(u.vis + Vector2(0, -22), Color(0.55, 0.8, 1.0), 14, 70, 0, 3.0, 0.6)
		"haste":
			add_floater(u, "+%d MP" % amt, Color(1, 0.85, 0.3), Vector2(0, 18))
			burst(u.vis + Vector2(0, -10), Color(1, 0.85, 0.3), 12, 60, -120, 2.5, 0.7)


func status_words(kind: String, v: Array) -> String:
	match kind:
		"poison":
			return "poisoned (%d per turn for %d turns)" % [v[0], v[1]]
		"stun":
			return "stunned"
		"slow":
			return "slowed (-%d MP)" % v[0]
		"haste":
			return "hasted (+%d MP)" % v[0]
		"shield":
			return "+%d shield" % v[0]
	return kind


## Pushes u up to n tiles straight away from tile `from`. Returns how many tiles it couldn't travel.
func push(u, from: Vector2i, n: int) -> int:
	var d := step_toward(from, u.pos)
	var moved := 0
	for i in n:
		var nxt: Vector2i = u.pos + d
		if not in_bounds(nxt) or obstacles.has(nxt) or unit_at(nxt) != null:
			break
		u.pos = nxt
		moved += 1
		if enemy_trap_at(nxt, u):
			place(u)
			return 0  # caught by a trap: the push ends here
	place(u)
	return n - moved


## Pulls u in a straight line until it stands next to tile `to` (or hits something).
func pull(u, to: Vector2i) -> void:
	var d := step_toward(u.pos, to)
	while dist(u.pos, to) > 1:
		var nxt: Vector2i = u.pos + d
		if obstacles.has(nxt) or unit_at(nxt) != null:
			break
		u.pos = nxt
		if enemy_trap_at(nxt, u):
			break  # caught by a trap: the pull ends here
	place(u)


## Slides a unit's drawing to its (new) tile.
func place(u) -> void:
	if is_inside_tree():
		create_tween().tween_property(u, "vis", g2s(u.pos), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		u.vis = g2s(u.pos)


func area_fx(sname: String, g: Vector2i) -> void:
	var col: Color = SPELLS[sname]["col"]
	for t in area_tiles(sname, g):
		burst(g2s(t) + Vector2(0, -6), col, 10, 90, -60, 3.5, 0.55)
	if not SPELLS[sname]["heal"]:
		burst(g2s(g) + Vector2(0, -10), Color(1, 1, 0.8), 12, 200, 0, 2.5, 0.3)
		shake = maxf(shake, 6.0)


# Fires a projectile ("ball": glowing arc, "arrow": flatter, pointed, "hook": a chain); returns when it lands.
func shoot(from: Vector2, to: Vector2, col: Color, fx := "ball") -> void:
	var pr := {"p": from, "from": from, "c": col, "fx": fx, "dir": (to - from).normalized()}
	projectiles.append(pr)
	var d := from.distance_to(to)
	var arc := d * (0.25 if fx == "ball" else (0.0 if fx == "hook" else 0.12))
	var fly := func(t: float) -> void:
		var np: Vector2 = from.lerp(to, t) + Vector2(0, -sin(t * PI) * arc)
		if np.distance_to(pr["p"]) > 0.5:
			pr["dir"] = (np - pr["p"]).normalized()
		pr["p"] = np
	var tw := create_tween()
	tw.tween_method(fly, 0.0, 1.0, clampf(d / (520.0 if fx == "ball" else 700.0), 0.15, 0.5))
	await tw.finished
	projectiles.erase(pr)


func burst(at: Vector2, col: Color, n: int, speed: float, grav := 0.0, size := 3.0, life := 0.5) -> void:
	for i in n:
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a) * 0.6) * speed * randf_range(0.4, 1.0)
		var l := life * randf_range(0.6, 1.0)
		particles.append({"p": at, "v": v, "t": l, "life": l, "c": col, "s": size * randf_range(0.6, 1.2), "g": grav})


## Takes a unit off the board and out of the turn order.
func remove_unit(t) -> void:
	var i := units.find(t)
	units.remove_at(i)
	# Keep the turn on the right unit. If the current unit itself was removed, step back
	# one so that end_turn() moves on to the unit that followed it.
	if i <= turn_idx:
		turn_idx -= 1
	dying.append({"u": t, "t": DEATH_TIME})


func kill(t) -> void:
	if not units.has(t):
		return
	log_msg("%s is defeated!" % t.name)
	remove_unit(t)
	burst(t.vis + Vector2(0, -15), t.color, 28, 170, 320, 4.0, 0.7)
	splats.append({"p": t.vis, "c": t.color, "t": 8.0})
	shake = maxf(shake, 7.0)
	traps = traps.filter(func(tr): return tr["owner"] != t)
	for s in summons_of(t):
		log_msg("%s fades away." % s.name)
		remove_unit(s)
		burst(s.vis + Vector2(0, -12), s.color.lightened(0.3), 16, 90, -120, 3.0, 0.6)
	if Roles.ROLES.get(t.role, {}).get("explodes", false) and not t.exploded:
		t.exploded = true
		log_msg("%s blows up!" % t.name)
		resolve(t, "Detonate", t.pos)
	if game_over:
		return
	var heroes := 0
	var monsters := 0
	for u in units:
		if u.summoned:
			continue
		if u.team == 0:
			heroes += 1
		else:
			monsters += 1
	if monsters == 0 or heroes == 0:
		game_over = true
		on_game_over(monsters == 0)


func on_game_over(victory: bool) -> void:
	var c = campaign() if is_inside_tree() else null
	if victory and c != null and level_index >= 0 and save_progress:
		c.complete(level_index)
	show_banner(victory)


# ---------------------------------------------------------------- monster AI

func wait(t: float) -> void:
	await get_tree().create_timer(t, false).timeout  # false: stops while paused


func alive(u) -> bool:
	return not game_over and units.has(u)


## A monster's turn: act if it can, move to a good tile for its behaviour, act again.
## Skeletons that already shot use their move to back away instead.
func enemy_turn(u) -> void:
	busy = true
	await wait(0.5)
	var ai: String = Roles.ROLES.get(u.role, {}).get("ai", "")
	var acted := await act(u)
	if alive(u) and u.mp > 0:
		compute_reach(u)
		var goal := best_move(u, ai, acted > 0)
		if goal != u.pos:
			await move_unit(u, path_to(goal))
		if alive(u):
			await act(u)
	await wait(0.4)
	busy = false
	end_turn()


## Casts spells while there is something worth doing. Returns how many were cast.
func act(u) -> int:
	var n := 0
	while alive(u):
		var choice := enemy_choice(u)
		if choice.is_empty():
			break
		await wait(0.35)
		await cast(u, choice[0], choice[1])
		n += 1
		refresh_ui()
	return n


## The first damaging spell: monsters move to get it in range.
func attack_spell(u) -> String:
	for sn in u.spells:
		if not SPELLS[sn]["heal"] and SPELLS[sn]["amt"][1] > 0:
			return sn
	return ""


## What a monster does next with its AP: [spell, target unit or tile], or [] if nothing is worth it.
## Healing a hurt ally comes first, then shielding an ally a hero is standing next to, then
## the attack that does the most damage (preferring the weakest hero and avoiding allies).
func enemy_choice(u) -> Array:
	var best := []
	var best_score := 0.0
	for sn in u.spells:
		var s = SPELLS[sn]
		if u.ap < s["ap"] or u.cooldowns.get(sn, 0) > 0:
			continue
		var tiles: Array
		match s.get("target", ""):
			"self":
				tiles = [u.pos]
			"empty":
				tiles = []
				for d in DIRS:
					tiles.append(u.pos + d)
			_:
				tiles = units.map(func(x): return x.pos)
		for g in tiles:
			if not can_cast_on(u, sn, g):
				continue
			var sc := score_cast(u, sn, g)
			if sc > best_score:
				best_score = sc
				var t = unit_at(g)
				best = [sn, t if t != null else g]
	return best


func score_cast(u, sname: String, g: Vector2i) -> float:
	var s = SPELLS[sname]
	var t = unit_at(g)
	var avg: float = (s["amt"][0] + s["amt"][1]) * 0.5
	if s.has("summon"):
		# Worth it whenever there is a fight on: put the summon as close to a foe as possible.
		var near := 99
		for h in units:
			if h.team != u.team:
				near = mini(near, dist(g, h.pos))
		return 20.0 - near * 0.1 if near < 99 else 0.0
	if s.get("trap", false):
		return 0.0  # monsters don't lay traps
	if s["heal"]:
		if t == null or t.team != u.team:
			return 0.0
		var missing: int = t.max_hp - t.hp
		return 100.0 + missing if missing >= s["amt"][0] else 0.0
	if s.get("status", {}).has("shield"):
		if t == null or t.team != u.team or status_total(t, "shield") > 0 or not threatened(t):
			return 0.0
		return 50.0 + (t.max_hp - t.hp) * 0.1
	if avg <= 0:
		return 0.0
	var foes := 0
	var friends := 0
	var weakest := 999
	for tt in area_tiles(sname, g):
		var x = unit_at(tt)
		if x == null or x == u:
			continue
		if x.team != u.team:
			foes += 1
			weakest = mini(weakest, x.hp)
		else:
			friends += 1
	var sc := avg * (foes - friends)  # never worth hitting as many friends as foes
	if foes == 0 or sc <= 0:
		return 0.0
	if s.has("status"):
		sc += 3.0
	return sc + (100 - weakest) * 0.02


## Is a hero standing right next to this unit?
func threatened(t) -> bool:
	for h in units:
		if h.team != t.team and dist(h.pos, t.pos) <= 1:
			return true
	return false


## Picks the reachable tile that suits the monster's behaviour best.
func best_move(u, ai: String, acted: bool) -> Vector2i:
	var best: Vector2i = u.pos
	var best_score := INF
	for g in reachable:
		var sc: float = move_score(u, ai, acted, g) + reachable[g] * 0.01
		if sc < best_score:
			best = g
			best_score = sc
	return best


## Lower is better.
func move_score(u, ai: String, acted: bool, g: Vector2i) -> float:
	var near := 99
	for h in units:
		if h.team != u.team:
			near = mini(near, dist(g, h.pos))
	if near == 99:
		return 0.0
	match ai:
		"kite":
			if acted:
				return -minf(near, 6.0)  # already shot: back away
			return attack_score(u, g) + maxf(0.0, 3.0 - near) * 2.0
		"bomber":
			var around := 0
			for h in units:
				if h.team != u.team and maxi(absi(h.pos.x - g.x), absi(h.pos.y - g.y)) <= 1:
					around += 1
			return near - 10.0 * around
		"support":
			var hurt = null
			for a in units:
				if a.team == u.team and a.max_hp - a.hp >= 6 and (hurt == null or a.hp < hurt.hp):
					hurt = a
			var hide := maxf(0.0, 3.0 - near) * 1.5
			if hurt != null:
				return maxf(0.0, dist(g, hurt.pos) - 4.0) + hide
			return attack_score(u, g) + hide
	return attack_score(u, g)


## How far tile g is from letting the main attack hit some hero (0 = in range with line of sight).
func attack_score(u, g: Vector2i) -> float:
	var sname := attack_spell(u)
	if sname == "":
		return 0.0
	var s = SPELLS[sname]
	var best := INF
	for h in units:
		if h.team == u.team:
			continue
		var sc := range_score(g, h.pos, s)
		if sc == 0.0 and s["max"] > 1 and not has_los(g, h.pos, u):
			sc = 1.5
		best = minf(best, sc)
	return best


func range_score(g: Vector2i, t: Vector2i, s) -> float:
	var d := dist(g, t)
	if d < s["min"]:
		return s["min"] - d + 0.5
	if d > s["max"]:
		return d - s["max"]
	return 0.0


func nearest_foe(u):
	var best = null
	for h in units:
		if h.team != u.team and (best == null or dist(u.pos, h.pos) < dist(u.pos, best.pos)):
			best = h
	return best


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if card_unit != null and event.keycode in [KEY_ESCAPE, KEY_I]:
			close_card()
			return
		if event.keycode == KEY_I:  # card of the unit under the mouse, or of the active one
			var t = unit_at(hover) if in_bounds(hover) else null
			open_card(t if t != null else current())
			return
		if game_over:
			match event.keycode:
				KEY_R:
					restart_level()
				KEY_ENTER, KEY_KP_ENTER:
					next_level()
				KEY_ESCAPE:
					go_to_menu()
			return
		if event.keycode == KEY_ESCAPE:
			if selected_spell != "":
				selected_spell = ""
				refresh_ui()
			else:
				open_pause()
			return
		if not hero_can_act():
			return
		match event.keycode:
			KEY_SPACE:
				end_turn()
			KEY_A, KEY_Z, KEY_E:
				var i: int = SPELL_KEYS.find(event.keycode)
				if i < current().spells.size():
					select_spell(current().spells[i])
	elif event is InputEventMouseButton and event.pressed:
		hide_intro()
		# Unit cards open from the portraits only, never from the board.
		if not hero_can_act():
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			on_click(s2g(get_local_mouse_position()))
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			selected_spell = ""
			refresh_ui()


func select_spell(sname: String) -> void:
	if not hero_can_act():
		return
	var u = current()
	if u.ap < SPELLS[sname]["ap"]:
		log_msg("Not enough AP for %s." % sname)
		return
	if u.cooldowns.get(sname, 0) > 0:
		log_msg("%s can be cast again in %d turn(s)." % [sname, u.cooldowns[sname]])
		return
	selected_spell = "" if selected_spell == sname else sname
	refresh_ui()


func on_click(g: Vector2i) -> void:
	var u = current()
	if selected_spell != "":
		var sname := selected_spell
		selected_spell = ""
		if can_cast_on(u, sname, g):
			busy = true
			refresh_ui()
			var t = unit_at(g)
			await cast(u, sname, g if SPELLS[sname].has("area") or t == null else t)
			busy = false
		elif in_range(u, sname, g) and not has_los(u.pos, g, u):
			log_msg("No line of sight to that tile.")
		if not game_over and units.has(u):
			compute_reach(u)
		refresh_ui()
		return
	if reachable.has(g) and g != u.pos:
		busy = true
		await move_unit(u, path_to(g))
		busy = false
		compute_reach(u)
		refresh_ui()


func restart_level() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func next_level() -> void:
	var c = campaign()
	if c == null or not game_over or not c.is_cleared(level_index) or level_index + 1 >= c.level_count():
		return
	c.level = level_index + 1
	get_tree().paused = false
	get_tree().reload_current_scene()


func go_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu.tscn")


## Pauses the fight and shows the pause menu.
func open_pause() -> void:
	if pause_layer == null or game_over:
		return
	close_card()
	hide_spell_tip()
	hide_intro()
	pause_layer.visible = true
	get_tree().paused = true


func close_pause() -> void:
	if pause_layer == null:
		return
	pause_layer.visible = false
	get_tree().paused = false


# ---------------------------------------------------------------- board look

func build_board_look() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337 + level_index  # same look every time a level is played
	var flower_cols := [Color(1, 1, 1), Color(1, 0.88, 0.35), Color(1, 0.6, 0.75), Color(0.75, 0.65, 1)]
	var decor: Dictionary = biome["decor"]
	for y in H:
		for x in W:
			var g := Vector2i(x, y)
			var c: Color = biome["a"] if (x + y) % 2 == 0 else biome["b"]
			c = c.lerp(biome["dry"], rng.randf() * 0.35)  # some drier or mossier patches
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
					var d := {"p": p, "s": rng.randf_range(0.8, 1.25), "k": pick_weighted(decor, rng.randf())}
					match d["k"]:
						"tuft", "reed":
							d["c"] = c.darkened(0.25) if rng.randf() < 0.5 else c.lightened(0.2)
						"flower":
							d["c"] = flower_cols[rng.randi() % flower_cols.size()]
						"mushroom":
							d["c"] = [Color(0.85, 0.3, 0.25), Color(0.9, 0.75, 0.5), Color(0.6, 0.45, 0.8)][rng.randi() % 3]
						_:
							d["c"] = c.darkened(0.3)
					items.append(d)
			tile_decor[g] = items


func pick_weighted(weights: Dictionary, roll: float) -> String:
	var total := 0.0
	for k in weights:
		total += weights[k]
	var acc := 0.0
	for k in weights:
		acc += weights[k] / total
		if roll < acc:
			return k
	return weights.keys()[-1]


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
		if spec[0] == -1:
			var bg: Array = biome["bg"]
			mat.set_shader_parameter("top_col", Vector3(bg[0].r, bg[0].g, bg[0].b))
			mat.set_shader_parameter("bottom_col", Vector3(bg[1].r, bg[1].g, bg[1].b))
			mat.set_shader_parameter("glow_col", Vector3(bg[2].r, bg[2].g, bg[2].b))
		rect.material = mat
		layer.add_child(rect)


# ---------------------------------------------------------------- UI

func build_ui() -> void:
	selected_style = UI.selected_style()
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UI.make_theme()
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

	# Level name and a way back to the level select, top left.
	var lvp := PanelContainer.new()
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 2)
	lvp.add_child(lv)
	lv.add_child(UI.label("LEVEL %d" % (level_index + 1), 11, UI.UI_GOLD, true))
	lv.add_child(UI.label(level_data.get("name", ""), 17, UI.TEXT, true))
	var mb := UI.button("Menu  (Esc)", open_pause, 110)
	mb.custom_minimum_size.y = 28
	mb.add_theme_font_size_override("font_size", 13)
	mb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lv.add_child(mb)
	root.add_child(lvp)
	lvp.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 16)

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
	for row in [["Click", "Move / cast"], ["A  Z  E", "Select spell"], ["Esc", "Cancel / pause"], ["Space", "End turn"], ["Portrait", "Unit details"]]:
		grid.add_child(key_badge(row[0]))
		grid.add_child(UI.label(row[1], 13, Color(0.75, 0.77, 0.85)))
	hp.add_child(grid)
	root.add_child(hp)
	hp.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)

	# Level intro card, then the victory / defeat banner, both centred.
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(mid)
	intro = PanelContainer.new()
	intro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro.visible = false
	var is_ := UI.panel_style(Color(0.08, 0.09, 0.12, 0.9), UI.UI_GOLD, 2, 14)
	is_.set_content_margin_all(22)
	intro.add_theme_stylebox_override("panel", is_)
	mid.add_child(intro)

	banner = PanelContainer.new()
	var bs := UI.panel_style(Color(0.08, 0.09, 0.12, 0.94), UI.UI_GOLD, 3, 14)
	bs.set_content_margin_all(26)
	banner.add_theme_stylebox_override("panel", bs)
	banner.visible = false
	mid.add_child(banner)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 10)
	banner.add_child(bv)
	banner_title = UI.label("", 48, UI.TEXT, true)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_title.add_theme_color_override("font_outline_color", Color.BLACK)
	banner_title.add_theme_constant_override("outline_size", 8)
	bv.add_child(banner_title)
	banner_text = UI.label("", 15, Color(0.75, 0.77, 0.85))
	banner_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(banner_text)
	banner_buttons = HBoxContainer.new()
	banner_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_buttons.add_theme_constant_override("separation", 10)
	bv.add_child(banner_buttons)

	# Tooltip that follows the mouse when hovering a unit on the board.
	unit_tip = PanelContainer.new()
	unit_tip.add_theme_stylebox_override("panel", UI.panel_style(Color(0.07, 0.08, 0.11, 0.95), UI.UI_GOLD.darkened(0.2), 1, 6))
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

	# Rich tooltip shown above a spell button while it is hovered.
	spell_tip = PanelContainer.new()
	var sts := UI.panel_style(Color(0.07, 0.08, 0.11, 0.97), UI.UI_GOLD.darkened(0.2), 1, 8)
	sts.set_content_margin_all(12)
	spell_tip.add_theme_stylebox_override("panel", sts)
	spell_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spell_tip.visible = false
	root.add_child(spell_tip)

	# Unit card: a dimmed overlay with the card in the middle. Click outside it or press
	# Esc to close it.
	card_layer = Control.new()
	card_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	card_layer.visible = false
	card_layer.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			close_card()
	)
	root.add_child(card_layer)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_layer.add_child(dim)
	card_box = CenterContainer.new()
	card_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_layer.add_child(card_box)

	build_pause_menu(root)


## The pause menu keeps working while the rest of the game is paused.
func build_pause_menu(root: Control) -> void:
	pause_layer = Control.new()
	pause_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_layer.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	pause_layer.visible = false
	root.add_child(pause_layer)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.55)
	pause_layer.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_layer.add_child(cc)
	var p := PanelContainer.new()
	var ps := UI.panel_style(Color(0.08, 0.09, 0.12, 0.97), UI.UI_GOLD, 2, 14)
	ps.set_content_margin_all(24)
	p.add_theme_stylebox_override("panel", ps)
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var t := UI.label("PAUSED", 34, UI.TEXT, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_outline_color", Color.BLACK)
	t.add_theme_constant_override("outline_size", 6)
	v.add_child(t)
	var sub_ := UI.label("Level %d  ·  %s" % [level_index + 1, level_data.get("name", "")], 14, UI.MUTED)
	sub_.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub_)
	var resume := UI.button("Resume  (Esc)", close_pause, 240)
	var sc := Shortcut.new()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	sc.events = [esc]
	resume.shortcut = sc
	resume.shortcut_in_tooltip = false
	v.add_child(resume)
	v.add_child(UI.button("Restart level", restart_level, 240))
	v.add_child(UI.button("Quit to level select", go_to_menu, 240))
	v.add_child(UI.button("Quit game", func(): get_tree().quit(), 240))
	var note := UI.label("Leaving or restarting loses this fight's progress.", 12, UI.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)


func key_badge(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UI.panel_style(Color(0.2, 0.21, 0.27), Color(0.4, 0.42, 0.5), 1, 4)
	sb.set_content_margin_all(2)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.shadow_size = 0
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UI.label(text, 12, UI.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


func clear_children(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func team_color(team: int) -> Color:
	return UI.team_color(team)


func spell_summary(sn: String) -> String:
	return Info.spell_summary(sn)


## Active status effects of a unit, as BBCode.
func status_text(un) -> String:
	var out := []
	var sh := status_total(un, "shield")
	if sh > 0:
		out.append("[color=#8cc8ff]Shield %d[/color]" % sh)
	var po := status_total(un, "poison")
	if po > 0:
		out.append("[color=#8ce64c]Poison %d/turn[/color]" % po)
	if status_total(un, "stun") > 0:
		out.append("[color=#ffe066]Stunned[/color]")
	var mp := status_total(un, "haste") - status_total(un, "slow")
	if mp != 0:
		out.append("[color=#ffd84d]%+d MP next turn[/color]" % mp)
	return "   ".join(out)


# Shows the level name, story and the characters met for the first time, then fades out.
func show_intro() -> void:
	if intro == null or level_data.is_empty():
		return
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	intro.add_child(v)
	var t := UI.label("LEVEL %d" % (level_index + 1), 13, UI.UI_GOLD, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var n := UI.label(level_data["name"], 34, UI.TEXT, true)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.add_theme_color_override("font_outline_color", Color.BLACK)
	n.add_theme_constant_override("outline_size", 6)
	v.add_child(n)
	var s := UI.label(level_data["story"], 15, Color(0.8, 0.82, 0.88))
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.custom_minimum_size.x = 460
	v.add_child(s)
	var fresh := Levels.new_roles(level_index)
	if not fresh.is_empty():
		var nl := UI.label("NEW", 12, UI.UI_GOLD, true)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nl)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		v.add_child(row)
		for rid in fresh:
			var r: Dictionary = Roles.ROLES[rid]
			var who := r["title"] as String
			for u in units:
				if u.role == rid:
					who = "%s (%s)" % [u.name, r["title"]] if u.team == 0 else r["title"]
					break
			var cell := VBoxContainer.new()
			cell.add_child(UI.portrait(r["kind"], r["color"], 52, UI.team_color(r["team"]).darkened(0.3)))
			var l := UI.label(who, 12, UI.team_color(r["team"]))
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.add_child(l)
			row.add_child(cell)
	intro.visible = true
	intro.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(intro, "modulate:a", 1.0, 0.3)
	tw.tween_interval(3.5)
	tw.tween_property(intro, "modulate:a", 0.0, 0.6)
	tw.tween_callback(hide_intro)


func hide_intro() -> void:
	if intro != null:
		intro.visible = false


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
	hide_spell_tip()
	if card_unit != null:
		if units.has(card_unit):
			build_card()
		else:
			close_card()

	clear_children(turn_bar)
	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.add_theme_constant_override("separation", -4)
	var rt := UI.label("ROUND", 11, UI.UI_GOLD)
	rt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(rt)
	var rn := UI.label(str(round_num), 26, UI.TEXT, true)
	rn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	var nh := HBoxContainer.new()
	nh.add_child(UI.label(u.name, 18, team_color(u.team), true))
	var tl := UI.label(title_of(u), 12, UI.MUTED)
	tl.size_flags_vertical = Control.SIZE_SHRINK_END
	nh.add_child(tl)
	info.add_child(nh)
	info.add_child(make_stat_row("HP", u.hp, u.max_hp, Color(0.35, 0.85, 0.45), "bar"))
	info.add_child(make_stat_row("AP", u.ap, u.max_ap, Color(0.4, 0.68, 1.0), "diamond"))
	info.add_child(make_stat_row("MP", u.mp, u.max_mp, Color(0.6, 0.9, 0.35), "circle"))
	action_bar.add_child(info)
	if game_over:
		return
	action_bar.add_child(VSeparator.new())
	if u.team == 0 and not u.summoned:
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
		var wl := UI.label("%s acts..." % u.name if u.summoned and u.team == 0 else "Monster turn...", 15, team_color(u.team))
		wl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wl.custom_minimum_size = Vector2(150, 0)
		wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		action_bar.add_child(wl)


func make_portrait(un, sz: float, active: bool) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz + 8)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.tooltip_text = "%s (%s)\nHP %d/%d\nClick for details" % [un.name, title_of(un), un.hp, un.max_hp]
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			open_card(un)
	)
	var border := Color(1, 0.85, 0.45) if active else team_color(un.team).darkened(0.35)
	var bg := Color(0.13, 0.14, 0.19) if un.team == 0 else Color(0.17, 0.12, 0.13)
	var pic := UI.portrait(un.kind, un.color, sz, border, bg)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(pic)
	c.draw.connect(func():
		var bar := Rect2(Vector2(2, sz + 3), Vector2(sz - 4, 5))
		c.draw_rect(bar, Color(0, 0, 0, 0.6))
		var ratio := clampf(float(un.hp) / un.max_hp, 0, 1)
		c.draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), Color(0.3, 0.9, 0.4) if un.team == 0 else Color(0.95, 0.3, 0.3))
	)
	return c


# A labelled row of pips (AP / MP) or a bar with numbers (HP).
func make_stat_row(label: String, cur: int, mx: int, col: Color, style: String) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(150, 16)
	c.draw.connect(func():
		var font := ThemeDB.fallback_font
		c.draw_string(UI.bold(), Vector2(0, 12), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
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
	var cd: int = u.cooldowns.get(sn, 0)
	b.disabled = u.ap < SPELLS[sn]["ap"] or cd > 0
	b.mouse_entered.connect(show_spell_tip.bind(sn, b, SPELL_KEY_NAMES[i], cd))
	b.mouse_exited.connect(hide_spell_tip.bind(b))
	if sn == selected_spell:
		b.add_theme_stylebox_override("normal", selected_style)
		b.add_theme_stylebox_override("hover", selected_style)
	b.pressed.connect(select_spell.bind(sn))
	b.draw.connect(draw_spell_button.bind(b, sn, SPELL_KEY_NAMES[i], cd))
	return b


func draw_spell_button(b: Button, sn: String, key: String, cd := 0) -> void:
	var s := b.size
	var col: Color = SPELLS[sn]["col"]
	if b.disabled:
		col = col.lerp(Color(0.35, 0.35, 0.4), 0.75)
	SpellIcons.draw(b, SPELLS[sn].get("icon", ""), s * 0.5 + Vector2(0, -1), col)
	b.draw_rect(Rect2(Vector2(5, 5), Vector2(16, 16)), Color(0, 0, 0, 0.55))
	b.draw_string(UI.bold(), Vector2(5, 18), key, HORIZONTAL_ALIGNMENT_CENTER, 16, 12, Color(1, 1, 1, 0.5 if b.disabled else 0.95))
	var badge := Vector2(s.x - 13, s.y - 13)
	b.draw_circle(badge, 9, Color(0.22, 0.42, 0.85) if not b.disabled else Color(0.25, 0.26, 0.32))
	b.draw_string(UI.bold(), badge + Vector2(-9, 4.5), str(SPELLS[sn]["ap"]), HORIZONTAL_ALIGNMENT_CENTER, 18, 12, Color.WHITE)
	if cd > 0:  # cooldown: turns left, big in the middle
		b.draw_circle(s * 0.5, 15, Color(0, 0, 0, 0.6))
		b.draw_string_outline(UI.bold(), s * 0.5 + Vector2(-15, 8), str(cd), HORIZONTAL_ALIGNMENT_CENTER, 30, 22, 4, Color.BLACK)
		b.draw_string(UI.bold(), s * 0.5 + Vector2(-15, 8), str(cd), HORIZONTAL_ALIGNMENT_CENTER, 30, 22, Color(1, 0.85, 0.45))


## Opens the detailed card of a unit (its stats, statuses, lore and every spell).
func open_card(un) -> void:
	card_unit = un
	hide_spell_tip()
	if card_layer == null:  # no UI (tests)
		return
	build_card()
	card_layer.visible = true


func close_card() -> void:
	card_unit = null
	if card_layer != null:
		card_layer.visible = false
		clear_children(card_box)


func card_data(un) -> Dictionary:
	return {"role": un.role, "name": un.name, "color": un.color, "team": un.team,
		"hp": un.hp, "max_hp": un.max_hp, "ap": un.ap, "max_ap": un.max_ap, "mp": un.mp, "max_mp": un.max_mp,
		"status": status_text(un), "cooldowns": un.cooldowns, "keys": un.team == 0 and not un.summoned}


func build_card() -> void:
	clear_children(card_box)
	card_box.add_child(Cards.unit_card(card_data(card_unit), close_card))


func show_spell_tip(sn: String, b: Control, key: String, cd: int) -> void:
	preview_spell = sn
	if spell_tip == null:
		return
	clear_children(spell_tip)
	spell_tip.add_child(Cards.spell_block(sn, key, cd, 400))
	spell_tip_btn = b
	spell_tip.visible = true
	spell_tip.reset_size()
	place_spell_tip()


func hide_spell_tip(b: Control = null) -> void:
	if b != null and b != spell_tip_btn:
		return
	preview_spell = ""
	spell_tip_btn = null
	if spell_tip != null:
		spell_tip.visible = false


## Keeps the spell tooltip just above its button, inside the screen.
func place_spell_tip() -> void:
	if spell_tip == null or not spell_tip.visible:
		return
	if not is_instance_valid(spell_tip_btn) or not spell_tip_btn.is_inside_tree():
		hide_spell_tip()
		return
	spell_tip.reset_size()
	var r := spell_tip_btn.get_global_rect()
	var vs := get_viewport().get_visible_rect().size
	var p := Vector2(r.get_center().x - spell_tip.size.x * 0.5, r.position.y - spell_tip.size.y - 12)
	spell_tip.position = p.clamp(Vector2(8, 8), vs - spell_tip.size - Vector2(8, 8))


func show_banner(victory: bool) -> void:
	if banner == null:  # no UI (tests)
		return
	hide_intro()
	var c = campaign()
	var last: bool = c == null or level_index + 1 >= c.level_count()
	clear_children(banner_buttons)
	if victory:
		banner_title.text = "CAMPAIGN COMPLETE!" if last else "VICTORY!"
		banner_title.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
		banner_text.text = "King Gloop is beaten. The gardens are safe!" if last else "Level %d cleared in %d rounds." % [level_index + 1, round_num]
		if not last:
			banner_buttons.add_child(UI.button("Next level  (Enter)", next_level, 170))
		banner_buttons.add_child(UI.button("Replay  (R)", restart_level))
	else:
		banner_title.text = "DEFEAT..."
		banner_title.add_theme_color_override("font_color", Color(0.95, 0.4, 0.35))
		banner_text.text = "Your heroes fell. Try another approach!"
		banner_buttons.add_child(UI.button("Retry  (R)", restart_level))
	banner_buttons.add_child(UI.button("Levels  (Esc)", go_to_menu))
	banner.visible = true
	refresh_ui()


func update_unit_tip() -> void:
	if unit_tip == null:
		return
	var un = unit_at(hover) if in_bounds(hover) and card_unit == null else null
	unit_tip.visible = un != null
	if un == null:
		return
	var t := "[b][color=#%s]%s[/color][/b]  [color=#8a8f9e]%s[/color]\n" % [team_color(un.team).to_html(false), un.name, title_of(un)]
	t += "[color=#6fdc80]HP %d/%d[/color]    [color=#7fb0ff]AP %d[/color]    [color=#a8e070]MP %d[/color]" % [un.hp, un.max_hp, un.ap, un.mp]
	var st := status_text(un)
	if st != "":
		t += "\n" + st
	var names := []
	for sn in un.spells:
		var cd: int = un.cooldowns.get(sn, 0)
		names.append(sn if cd == 0 else "%s [color=#e0b060](%d)[/color]" % [sn, cd])
	t += "\n[color=#c8cad4]%s[/color]" % "  ·  ".join(names)
	t += "\n[color=#8a8f9e]Click its portrait for details[/color]"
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


func add_floater(u, text: String, col: Color, offset := Vector2.ZERO) -> void:
	var top: float = Characters.info(u.kind)["top"] * Characters.info(u.kind)["scale"]
	floaters.append({"pos": u.vis + Vector2(0, -top - 12) + offset, "text": text, "color": col, "t": 1.0})


# ---------------------------------------------------------------- drawing

func _process(delta: float) -> void:
	time += delta
	hover = s2g(get_local_mouse_position())
	update_unit_tip()
	place_spell_tip()
	for u in units:
		u.flash = maxf(0.0, u.flash - delta)
		u.squash = maxf(0.0, u.squash - delta)
		u.knock = u.knock.move_toward(Vector2.ZERO, delta * 35.0)
	for f in floaters:
		f["t"] -= delta
		f["pos"].y -= 30 * delta
	floaters = floaters.filter(func(f): return f["t"] > 0)
	for pr in projectiles:
		burst(pr["p"], pr["c"], 1, 30, 0, 2.0 if pr["fx"] == "arrow" else 3.0, 0.3)  # trail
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
	Characters.ell(self, c, rx, ry, col)


func ellipse_line(c: Vector2, rx: float, ry: float, col: Color, width := 2.0) -> void:
	Characters.ell_line(self, c, rx, ry, col, width)


func depth_of(v: Vector2) -> float:
	return (v.y - ORIGIN.y) / (TH * 0.5) + 0.1


func _draw() -> void:
	if units.is_empty():
		return
	var u = current()
	var acting := hero_can_act()
	# Range shown on the board: the selected spell, else the spell button under the mouse.
	var shown := selected_spell if selected_spell != "" else preview_spell
	draw_board_base()
	for y in H:
		for x in W:
			var g := Vector2i(x, y)
			var c := g2s(g)
			if obstacles.has(g):
				if str(obstacles[g]) == "water":
					draw_water(g)
				continue
			var dm := diamond(c)
			draw_colored_polygon(dm, tile_color[g])
			# Light catches the two back edges of each tile.
			draw_polyline(PackedVector2Array([dm[3], dm[0], dm[1]]), Color(1, 1, 0.9, 0.07), 1.5)
			for d in tile_decor[g]:
				draw_decor(d)
			var tr = trap_at(g)
			if tr != null and tr["team"] == 0:
				draw_trap(c)
			if acting:
				if shown == "" and reachable.has(g) and g != u.pos:
					draw_colored_polygon(diamond(c, 0.82), Color(0.3, 0.55, 1, 0.55))
				elif shown != "" and in_range(u, shown, g):
					# Red: can be targeted. Grey: in range but blocked (line of sight, not in a line).
					var ok := can_cast(u, shown, g)
					draw_colored_polygon(diamond(c, 0.82), Color(1, 0.45, 0.3, 0.45) if ok else Color(0.1, 0.1, 0.15, 0.35))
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
		# Preview of what the selected spell would hit.
		if acting and selected_spell != "" and can_cast_on(u, selected_spell, hover):
			var pulse := 0.5 + 0.15 * sin(time * 6.0)
			for t in area_tiles(selected_spell, hover):
				if not blocks_terrain(t):
					draw_colored_polygon(diamond(g2s(t), 0.7), Color(1, 0.75, 0.3, pulse))
			if SPELLS[selected_spell].get("dash", false):
				draw_circle(g2s(dash_tile(u.pos, hover)), 6, Color(1, 1, 1, 0.8))

	# Marks left where units fell.
	for s in splats:
		var sc: Color = s["c"].darkened(0.2)
		sc.a = 0.45 * clampf(s["t"] / 2.0, 0, 1)
		ellipse(s["p"], 18, 8, sc)

	# Depth-sorted obstacles and units (including ones playing their death animation).
	var items := []
	for o in obstacles:
		if str(obstacles[o]) != "water":
			items.append([float(o.x + o.y), o, 1.0])
	for un in units:
		items.append([depth_of(un.vis), un, 1.0])
	for d in dying:
		items.append([depth_of(d["u"].vis), d["u"], d["t"] / DEATH_TIME])
	items.sort_custom(func(a, b): return a[0] < b[0])
	for it in items:
		if it[1] is Vector2i:
			draw_obstacle(it[1])
		else:
			draw_unit(it[1], it[1] == u, it[2])

	for pr in projectiles:
		var pc: Color = pr["c"]
		if pr["fx"] == "hook":
			draw_line(pr["from"], pr["p"], Color(0.35, 0.33, 0.3), 3.0)
			draw_line(pr["from"], pr["p"], Color(0.75, 0.72, 0.65), 1.5)
			draw_arc(pr["p"], 5, -PI * 0.2, PI * 1.1, 10, Color(0.85, 0.85, 0.9), 2.5)
		elif pr["fx"] == "arrow":
			var dir: Vector2 = pr["dir"]
			var tail: Vector2 = pr["p"] - dir * 18
			draw_line(tail, pr["p"], Color(0.6, 0.45, 0.25), 2.0)
			draw_colored_polygon(PackedVector2Array([pr["p"] + dir * 5, pr["p"] + dir.orthogonal() * 3, pr["p"] - dir.orthogonal() * 3]), pc)
			draw_line(tail, tail - dir * 5 + dir.orthogonal() * 3, Color(0.95, 0.95, 0.9), 1.5)
			draw_line(tail, tail - dir * 5 - dir.orthogonal() * 3, Color(0.95, 0.95, 0.9), 1.5)
		else:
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
		draw_string_outline(font, f["pos"] - Vector2(80, 0), f["text"], HORIZONTAL_ALIGNMENT_CENTER, 160, 20, 4, Color(0, 0, 0, col.a))
		draw_string(font, f["pos"] - Vector2(80, 0), f["text"], HORIZONTAL_ALIGNMENT_CENTER, 160, 20, col)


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
	var earth := Color(0.38, 0.38, 0.42) if biome.get("pillars", false) else Color(0.43, 0.31, 0.21)
	var depth := Vector2(0, 18)
	var lip := Vector2(0, 4)
	for i in W:  # front-right side (x = W-1)
		var g := Vector2i(W - 1, i)
		var c := g2s(g)
		var a := c + Vector2(hw, 0)
		var b := c + Vector2(0, hh)
		draw_colored_polygon(PackedVector2Array([a, b, b + depth, a + depth]), earth.darkened(0.25))
		draw_colored_polygon(PackedVector2Array([a, b, b + lip, a + lip]), edge_color(g).darkened(0.35))
		draw_line(a + depth * 0.6, b + depth * 0.6, earth.darkened(0.4), 1.5)
	for i in H:  # front-left side (y = H-1)
		var g := Vector2i(i, H - 1)
		var c := g2s(g)
		var a := c + Vector2(-hw, 0)
		var b := c + Vector2(0, hh)
		draw_colored_polygon(PackedVector2Array([a, b, b + depth, a + depth]), earth)
		draw_colored_polygon(PackedVector2Array([a, b, b + lip, a + lip]), edge_color(g).darkened(0.2))
		draw_line(a + depth * 0.6, b + depth * 0.6, earth.darkened(0.2), 1.5)


func edge_color(g: Vector2i) -> Color:
	return biome["water"] if str(obstacles.get(g, "")) == "water" else tile_color[g]


func draw_water(g: Vector2i) -> void:
	var c := g2s(g)
	var wc: Color = biome["water"]
	var dm := diamond(c)
	draw_colored_polygon(dm, wc.darkened(0.15))
	draw_colored_polygon(diamond(c + Vector2(0, 2), 0.86), wc)
	# Ripples drifting across the surface.
	for i in 2:
		var ph := fmod(time * 0.35 + (g.x * 0.37 + g.y * 0.61 + i * 0.5), 1.0)
		var rc := Color(1, 1, 1, 0.22 * sin(ph * PI))
		var p := c + Vector2(lerpf(-14.0, 14.0, ph), lerpf(-3.0, 4.0, fmod(ph * 1.7 + i * 0.3, 1.0)))
		draw_line(p - Vector2(5, 0), p + Vector2(5, 0), rc, 1.5)
	if biome.get("bubbles", false):  # bubbling slime
		for i in 2:
			var ph := fmod(time * 0.6 + g.x * 0.53 + g.y * 0.29 + i * 0.5, 1.0)
			var bp := c + Vector2(-8 + i * 14 + sin(g.y + i) * 3, 3 - i * 6)
			draw_arc(bp, 1.5 + ph * 3.0, 0, TAU, 10, Color(1, 1, 0.8, 0.5 * (1.0 - ph)), 1.2)
	# Darker banks on the edges that touch dry land.
	for k in 4:
		var n: Vector2i = g + [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][k]
		if in_bounds(n) and str(obstacles.get(n, "")) != "water":
			draw_line(dm[k], dm[(k + 1) % 4], Color(0, 0, 0, 0.25), 2.0)


func draw_decor(d: Dictionary) -> void:
	var p: Vector2 = d["p"]
	var s: float = d["s"]
	var c: Color = d["c"]
	match d["k"]:
		"tuft":
			var sway := sin(time * 2.0 + p.x * 0.07) * 1.2
			for tip in [Vector2(-3, -5), Vector2(0, -7), Vector2(3, -5)]:
				draw_line(p, p + tip * s + Vector2(sway, 0), c, 1.5)
		"reed":
			var sway := sin(time * 1.6 + p.x * 0.05) * 1.5
			for tip in [Vector2(-2, -11), Vector2(1, -14), Vector2(3, -9)]:
				draw_line(p, p + tip * s + Vector2(sway, 0), c.darkened(0.1), 1.5)
			draw_line(p + Vector2(1, -14) * s + Vector2(sway, 0), p + Vector2(1, -10) * s + Vector2(sway, 0), Color(0.45, 0.3, 0.18), 3.0)
		"flower":
			draw_line(p, p + Vector2(0, -4) * s, Color(0.2, 0.42, 0.2), 1.0)
			var f := p + Vector2(0, -5) * s
			for o in [Vector2(-1.6, 0), Vector2(1.6, 0), Vector2(0, -1.4), Vector2(0, 1.4)]:
				draw_circle(f + o * s, 1.5 * s, c)
			draw_circle(f, 1.0 * s, Color(1, 0.8, 0.2))
		"pebble":
			var pc := Color(0.6, 0.6, 0.62).lerp(c, 0.3)
			ellipse(p, 3.0 * s, 2.0 * s, pc)
			draw_circle(p + Vector2(-0.8, -0.6) * s, 0.9 * s, pc.lightened(0.35))
		"bone":
			var bc := Color(0.9, 0.87, 0.78)
			draw_line(p + Vector2(-4, 1) * s, p + Vector2(4, -1) * s, bc, 1.5)
			for e in [Vector2(-4, 1), Vector2(4, -1)]:
				draw_circle(p + e * s + Vector2(0, -0.8), 1.1 * s, bc)
				draw_circle(p + e * s + Vector2(0, 0.8), 1.1 * s, bc)
		"stick":
			draw_line(p + Vector2(-5, 1) * s, p + Vector2(5, -1) * s, Color(0.42, 0.28, 0.15), 1.5)
			draw_line(p + Vector2(1, 0) * s, p + Vector2(3, -3) * s, Color(0.42, 0.28, 0.15), 1.0)
		"hole":
			ellipse(p, 4.5 * s, 2.2 * s, Color(0.25, 0.17, 0.1, 0.8))
			ellipse(p + Vector2(0, 0.6), 3.0 * s, 1.2 * s, Color(0.1, 0.07, 0.05, 0.9))
		"mushroom":
			draw_line(p, p + Vector2(0, -4) * s, Color(0.92, 0.88, 0.8), 2.0)
			ellipse(p + Vector2(0, -4.5) * s, 3.5 * s, 2.2 * s, c)
			draw_circle(p + Vector2(-1, -5) * s, 0.7 * s, Color(1, 1, 1, 0.8))
		"crack":
			draw_polyline(PackedVector2Array([p + Vector2(-6, 0) * s, p + Vector2(-2, -1) * s, p + Vector2(1, 1) * s, p + Vector2(6, 0) * s]), Color(0, 0, 0, 0.25), 1.0)
		"puddle":
			ellipse(p, 6 * s, 2.6 * s, Color(biome["water"], 0.7))
			ellipse(p + Vector2(-2, -0.5), 2 * s, 0.8 * s, Color(1, 1, 1, 0.3))


func draw_obstacle(g: Vector2i) -> void:
	var c := g2s(g)
	match str(obstacles[g]):
		"tree":
			draw_tree(c)
		"grave":
			draw_grave(c)
		_:
			if biome.get("pillars", false):
				draw_pillar(c)
			else:
				draw_rock(c)


func draw_rock(c: Vector2) -> void:
	var rc: Color = biome["rock"]
	var lift := Vector2(0, -18)
	var hw := TW * 0.5
	var hh := TH * 0.5
	draw_colored_polygon(PackedVector2Array([c + Vector2(-hw, 0) + lift, c + Vector2(-hw, 0), c + Vector2(0, hh), c + Vector2(0, hh) + lift]), rc.darkened(0.3))
	draw_colored_polygon(PackedVector2Array([c + Vector2(hw, 0) + lift, c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(0, hh) + lift]), rc.darkened(0.45))
	var topf := diamond(c + lift)
	draw_colored_polygon(topf, rc)
	# Lit back edges, a crack and a patch of moss.
	draw_polyline(PackedVector2Array([topf[3], topf[0], topf[1]]), rc.lightened(0.4), 1.5)
	draw_polyline(PackedVector2Array([topf[2], topf[3], c + Vector2(-hw, 0)]), rc.darkened(0.55), 1.0)
	draw_polyline(PackedVector2Array([c + lift + Vector2(-6, -4), c + lift + Vector2(-1, 1), c + lift + Vector2(5, -1)]), rc.darkened(0.2), 1.0)
	ellipse(c + lift + Vector2(8, 4), 7, 3, Color(biome["a"].darkened(0.1), 0.85))


func draw_pillar(c: Vector2) -> void:
	var rc: Color = biome["rock"]
	var h := 42.0
	ellipse(c, 22, 10, Color(0, 0, 0, 0.25))
	# Square base, round shaft, broken top.
	draw_colored_polygon(diamond(c + Vector2(0, -4), 0.7), rc.darkened(0.2))
	draw_rect(Rect2(c + Vector2(-12, -h), Vector2(24, h - 4)), rc.darkened(0.15))
	draw_rect(Rect2(c + Vector2(-12, -h), Vector2(9, h - 4)), rc.lightened(0.1))
	draw_rect(Rect2(c + Vector2(4, -h), Vector2(8, h - 4)), rc.darkened(0.35))
	for x in [-6.0, 0.0, 6.0]:
		draw_line(c + Vector2(x, -h + 3), c + Vector2(x, -7), rc.darkened(0.4), 1.0)
	ellipse(c + Vector2(0, -h), 12, 5, rc.lightened(0.2))
	draw_colored_polygon(PackedVector2Array([c + Vector2(-12, -h), c + Vector2(-6, -h - 7), c + Vector2(1, -h - 3), c + Vector2(6, -h - 9), c + Vector2(12, -h)]), rc.lightened(0.05))
	ellipse(c + Vector2(-5, -12), 5, 2.5, Color(biome["dry"], 0.8))


func draw_tree(c: Vector2) -> void:
	ellipse(c + Vector2(4, 2), 24, 11, Color(0, 0, 0, 0.28))
	draw_rect(Rect2(c + Vector2(-4, -26), Vector2(8, 26)), Color(0.42, 0.28, 0.16))
	draw_rect(Rect2(c + Vector2(-4, -26), Vector2(3, 26)), Color(0.52, 0.36, 0.2))
	var leaf: Color = biome["a"].darkened(0.25)
	var sway := sin(time * 1.3 + c.x * 0.03) * 1.5
	for b in [[Vector2(-10, -34), 13.0, 0.1], [Vector2(10, -36), 13.0, 0.2], [Vector2(sway, -48), 15.0, 0.0], [Vector2(-3, -36), 12.0, -0.1]]:
		draw_circle(c + b[0], b[1], leaf.darkened(0.15 - b[2]))
	draw_circle(c + Vector2(-5 + sway, -53), 7, leaf.lightened(0.15))
	draw_circle(c + Vector2(-13, -38), 5, leaf.lightened(0.1))


func draw_grave(c: Vector2) -> void:
	var gc: Color = biome["rock"]
	ellipse(c + Vector2(2, 1), 16, 7, Color(0, 0, 0, 0.25))
	draw_colored_polygon(diamond(c, 0.45), biome["a"].darkened(0.3))  # mound
	var pts := PackedVector2Array()
	pts.append(c + Vector2(-10, -2))
	for i in 9:
		var a := PI + PI * i / 8.0
		pts.append(c + Vector2(cos(a) * 10, -30 + sin(a) * 9))
	pts.append(c + Vector2(10, -2))
	draw_colored_polygon(pts, gc)
	var side := PackedVector2Array([c + Vector2(10, -30), c + Vector2(14, -28), c + Vector2(14, 0), c + Vector2(10, -2)])
	draw_colored_polygon(side, gc.darkened(0.4))
	draw_line(c + Vector2(0, -32), c + Vector2(0, -18), gc.darkened(0.45), 2.0)
	draw_line(c + Vector2(-5, -27), c + Vector2(5, -27), gc.darkened(0.45), 2.0)
	draw_arc(c + Vector2(0, -30), 8.5, PI * 1.05, PI * 1.5, 8, gc.lightened(0.35), 1.5)


## A snare trap: open iron jaws around a glowing rune (only the player's own traps are shown).
func draw_trap(c: Vector2) -> void:
	var glow := 0.5 + 0.3 * sin(time * 3.0)
	ellipse(c, 15, 7, Color(0.15, 0.12, 0.1, 0.5))
	ellipse_line(c, 13, 6, Color(0.6, 0.6, 0.65), 2.0)
	for i in 8:
		var a := TAU * i / 8.0
		var p := c + Vector2(cos(a) * 13, sin(a) * 6)
		draw_line(p, p + Vector2(cos(a) * -4, sin(a) * -2 - 3), Color(0.8, 0.8, 0.85), 1.5)
	ellipse(c, 4, 2, Color(1, 0.8, 0.4, glow))


## Small icons next to the HP bar for poison, slow and haste.
func draw_status_icons(un, at: Vector2) -> void:
	var x := 0.0
	if status_total(un, "poison") > 0:
		var c := at + Vector2(x + 4, 0)
		draw_circle(c + Vector2(0, 1), 3.5, Color(0.45, 0.85, 0.25))
		draw_colored_polygon(PackedVector2Array([c + Vector2(-3, 0), c + Vector2(3, 0), c + Vector2(0, -5)]), Color(0.45, 0.85, 0.25))
		x += 9
	var mp := status_total(un, "haste") - status_total(un, "slow")
	if mp != 0:
		var c := at + Vector2(x + 4, 0)
		var up := mp > 0
		var col := Color(1, 0.85, 0.3) if up else Color(0.5, 0.7, 1.0)
		var tip := c + Vector2(0, -4 if up else 4)
		draw_colored_polygon(PackedVector2Array([tip, c + Vector2(4, 0 if up else 0), c + Vector2(-4, 0)]), col)
		draw_line(c, c + Vector2(0, 4 if up else -4), col, 2.0)


func draw_star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + PI * i / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(pts, col)


# death: 1 = alive, falls to 0 while the death animation plays.
func draw_unit(un, is_current: bool, death := 1.0) -> void:
	var inf := Characters.info(un.kind)
	var k: float = inf["scale"]
	var feet: Vector2 = un.vis + un.knock
	# Shadow shrinks while the unit is in the air.
	var sh := (1.0 - clampf(un.hop / 40.0, 0, 0.4)) * death
	ellipse(feet, inf["shadow"] * k * sh, 7 * k * sh, Color(0, 0, 0, 0.3))
	if is_current and death >= 1.0:
		var r := 1.0 + sin(time * 4.0) * 0.08
		ellipse_line(feet, (inf["shadow"] + 6) * k * r, 10 * k * r, Color(1, 0.9, 0.3, 0.7))
	# Squash & stretch around the feet: a wobble when hit, flattening when dying, breathing when idle.
	var w := 0.0
	if un.squash > 0:
		w = (un.squash / SQUASH_TIME) * 0.22 * cos((SQUASH_TIME - un.squash) * 32.0)
	var breathe := sin(time * 3.0 + un.phase) * 0.025
	var sc := Vector2(1.0 + w, 1.0 - w + breathe) * k
	if death < 1.0:
		sc *= Vector2(1.0 + (1.0 - death) * 0.7, death)
	sc.x *= un.facing
	var p := feet + Vector2(0, -un.hop)
	draw_set_transform(p, 0.0, sc)
	Characters.draw(self, un.kind, un.color, time + un.phase, un.pose)
	# Hit flash: a white glow over the body.
	if un.flash > 0:
		var a := clampf(un.flash / 0.3, 0, 1)
		var top: float = inf["top"]
		ellipse(Vector2(0, -top * 0.45), 15, top * 0.5, Color(1, 1, 1, 0.55 * a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if death < 1.0:
		return
	# HP bar + name
	var top_y: float = -inf["top"] * k
	var bar := Rect2(p + Vector2(-18, top_y), Vector2(36, 5))
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var ratio := clampf(float(un.hp) / un.max_hp, 0, 1)
	draw_rect(Rect2(bar.position, Vector2(36 * ratio, 5)), Color(0.3, 0.9, 0.4) if un.team == 0 else Color(0.95, 0.3, 0.3))
	var shield := status_total(un, "shield")
	if shield > 0:  # shield: a light blue band on top of the bar
		var sw := minf(36.0, 36.0 * shield / un.max_hp)
		draw_rect(Rect2(bar.position + Vector2(0, -3), Vector2(sw, 3)), Color(0.55, 0.8, 1.0))
	draw_status_icons(un, p + Vector2(22, top_y + 3))
	if status_total(un, "stun") > 0:  # stars circling the head
		for i in 3:
			var a := time * 3.0 + TAU * i / 3.0
			var sp := p + Vector2(cos(a) * 13, top_y + 10 + sin(a) * 4)
			draw_star(sp, 3.5, Color(1, 0.9, 0.3))
	draw_string_outline(ThemeDB.fallback_font, p + Vector2(-50, top_y - 5), un.name, HORIZONTAL_ALIGNMENT_CENTER, 100, 12, 3, Color(0, 0, 0, 0.5))
	draw_string(ThemeDB.fallback_font, p + Vector2(-50, top_y - 5), un.name, HORIZONTAL_ALIGNMENT_CENTER, 100, 12, Color(1, 1, 1, 0.9))
	if is_current:
		var my := top_y - 28 + sin(time * 5.0) * 3
		draw_colored_polygon(PackedVector2Array([p + Vector2(-6, my), p + Vector2(6, my), p + Vector2(0, my + 8)]), Color(1, 0.9, 0.3))
