extends RefCounted
## Draws every kind of unit in code. Coordinates are relative to the unit's feet at (0, 0),
## with the unit facing right. The caller sets the canvas transform for position, scale,
## facing (a negative x scale) and squash & stretch, then calls draw().
##
##   t      time in seconds (drives idle animations)
##   pose   0 = idle, 1 = fully wound up for an attack or a spell

const SKIN := Color(0.96, 0.8, 0.66)
const STEEL := Color(0.74, 0.77, 0.84)
const WOOD := Color(0.55, 0.38, 0.2)
const GOLD := Color(1.0, 0.82, 0.35)
const BONE := Color(0.93, 0.9, 0.8)
const LEATHER := Color(0.45, 0.3, 0.18)

# top: height of the HP bar above the feet · face: height of the face (portraits centre on it)
# scale: drawing size · shadow: shadow radius
const INFO := {
	"knight":   {"top": 52.0, "face": 31.0, "scale": 1.0, "shadow": 15.0},
	"mage":     {"top": 64.0, "face": 31.0, "scale": 1.0, "shadow": 15.0},
	"archer":   {"top": 50.0, "face": 31.0, "scale": 1.0, "shadow": 15.0},
	"guardian": {"top": 56.0, "face": 32.0, "scale": 1.05, "shadow": 17.0},
	"cleric":   {"top": 56.0, "face": 31.0, "scale": 1.0, "shadow": 15.0},
	"summoner": {"top": 54.0, "face": 31.0, "scale": 1.0, "shadow": 15.0},
	"slime":    {"top": 34.0, "face": 13.0, "scale": 1.0, "shadow": 16.0},
	"spitter":  {"top": 34.0, "face": 13.0, "scale": 1.0, "shadow": 16.0},
	"skeleton": {"top": 50.0, "face": 31.0, "scale": 1.0, "shadow": 13.0},
	"goblin":   {"top": 54.0, "face": 25.0, "scale": 1.0, "shadow": 14.0},
	"beetle":   {"top": 36.0, "face": 12.0, "scale": 1.0, "shadow": 18.0},
	"king":     {"top": 62.0, "face": 15.0, "scale": 1.6, "shadow": 18.0},
	"slimelet": {"top": 34.0, "face": 13.0, "scale": 0.6, "shadow": 16.0},
	"turret":   {"top": 50.0, "face": 30.0, "scale": 1.0, "shadow": 14.0},
}


static func info(kind: String) -> Dictionary:
	return INFO.get(kind, INFO["slime"])


static func draw(ci: CanvasItem, kind: String, col: Color, t: float, pose := 0.0) -> void:
	match kind:
		"knight":
			knight(ci, col, t, pose)
		"mage":
			mage(ci, col, t, pose)
		"archer":
			archer(ci, col, t, pose)
		"guardian":
			guardian(ci, col, t, pose)
		"cleric":
			cleric(ci, col, t, pose)
		"summoner":
			summoner(ci, col, t, pose)
		"skeleton":
			skeleton(ci, col, t, pose)
		"goblin":
			goblin(ci, col, t, pose)
		"beetle":
			beetle(ci, col, t, pose)
		"king":
			slime(ci, col, t, pose, "king")
		"turret":
			turret(ci, col, t, pose)
		"spitter":
			slime(ci, col, t, pose, "spitter")
		"slimelet":
			slime(ci, col, t, pose, "slime")
		_:
			slime(ci, col, t, pose, "slime")


# ---------------------------------------------------------------- shapes

static func ell(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	if rx < 0.2 or ry < 0.2:
		return  # too small to draw (and would fail to triangulate)
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, col)


static func ell_line(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, w := 1.5) -> void:
	var pts := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_polyline(pts, col, w)


## Filled polygon with an outline.
static func shape(ci: CanvasItem, pts: Array, col: Color, outline := Color(0, 0, 0, 0), w := 1.5) -> void:
	var p := PackedVector2Array(pts)
	ci.draw_colored_polygon(p, col)
	if outline.a > 0:
		var loop := p.duplicate()
		loop.append(p[0])
		ci.draw_polyline(loop, outline, w)


static func ball(ci: CanvasItem, c: Vector2, r: float, col: Color, outline: Color) -> void:
	ci.draw_circle(c, r, col)
	ci.draw_arc(c, r, 0, TAU, 24, outline, 1.5)
	ci.draw_arc(c, r - 2.5, PI * 0.75, PI * 1.2, 8, col.lightened(0.4), 2.0)  # light from the upper left


static func glow(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(c, r * 2.2, Color(col, 0.12))
	ci.draw_circle(c, r * 1.5, Color(col, 0.25))
	ci.draw_circle(c, r, col)
	ci.draw_circle(c, r * 0.45, Color(1, 1, 1, 0.9))


static func rot(v: Vector2, a: float) -> Vector2:
	return v.rotated(a)


# ---------------------------------------------------------------- body parts

static func legs(ci: CanvasItem, col: Color, boot: Color) -> void:
	for sx in [-1.0, 1.0]:
		ci.draw_rect(Rect2(Vector2(sx * 4.5 - 2.5, -10), Vector2(5, 9)), col)
		ell(ci, Vector2(sx * 4.5 + 1.5, -1.5), 4.2, 2.3, boot)


## Trapezoid body from the hips (y0) to the shoulders (y1).
static func torso(ci: CanvasItem, col: Color, wb := 9.0, wt := 7.0, y0 := -9.0, y1 := -24.0) -> void:
	shape(ci, [Vector2(-wb, y0), Vector2(wb, y0), Vector2(wt, y1), Vector2(-wt, y1)], col, col.darkened(0.55))
	ci.draw_line(Vector2(-wt + 1.5, y1 + 1.5), Vector2(-wb + 1.5, y0 - 1), col.lightened(0.3), 1.5)


static func robe(ci: CanvasItem, col: Color, trim: Color, wb := 12.0, wt := 7.0) -> void:
	shape(ci, [Vector2(-wb, 0), Vector2(wb, 0), Vector2(wt, -24), Vector2(-wt, -24)], col, col.darkened(0.55))
	ci.draw_line(Vector2(-wb + 1, -1.5), Vector2(wb - 1, -1.5), trim, 2.5)
	ci.draw_line(Vector2(-wt + 1.5, -22.5), Vector2(-wb + 2, -3), col.lightened(0.3), 1.5)


static func head(ci: CanvasItem, skin := SKIN, c := Vector2(1, -32), r := 9.5) -> void:
	ball(ci, c, r, skin, skin.darkened(0.55))


static func eyes(ci: CanvasItem, c := Vector2(1, -32), col := Color(0.12, 0.1, 0.12)) -> void:
	for x in [2.5, 7.0]:
		ci.draw_circle(c + Vector2(x, 0), 1.6, col)
		ci.draw_circle(c + Vector2(x - 0.5, -0.6), 0.6, Color(1, 1, 1, 0.9))


static func hand(ci: CanvasItem, p: Vector2, skin := SKIN) -> void:
	ci.draw_circle(p, 2.8, skin)
	ci.draw_arc(p, 2.8, 0, TAU, 12, skin.darkened(0.5), 1.0)


static func bow(ci: CanvasItem, grip: Vector2, pose: float, wood := WOOD) -> void:
	var r := 13.0
	var top := grip + Vector2(-3, -r)
	var bot := grip + Vector2(-3, r)
	ci.draw_arc(grip + Vector2(-8, 0), r, -PI * 0.42, PI * 0.42, 14, wood, 2.5)
	var pull := grip + Vector2(-6 - pose * 9, 0)
	ci.draw_polyline(PackedVector2Array([top + Vector2(1, 1), pull, bot + Vector2(1, -1)]), Color(0.95, 0.95, 0.9, 0.8), 1.0)
	if pose > 0.05:
		ci.draw_line(pull, grip + Vector2(8, 0), Color(0.85, 0.75, 0.55), 1.5)
		ci.draw_colored_polygon(PackedVector2Array([grip + Vector2(8, -2.5), grip + Vector2(13, 0), grip + Vector2(8, 2.5)]), STEEL)
	hand(ci, grip)


# ---------------------------------------------------------------- heroes

static func knight(ci: CanvasItem, col: Color, t: float, pose: float) -> void:
	# Sword behind the body when raised for a swing.
	var sh := Vector2(6, -20)
	var ang := lerpf(-1.1, -2.5, pose)
	var hp := sh + rot(Vector2(6, 0), ang + 0.9)
	var tip := hp + rot(Vector2(24, 0), ang)
	legs(ci, Color(0.4, 0.42, 0.5), Color(0.25, 0.25, 0.3))
	torso(ci, STEEL, 9.5, 8)
	shape(ci, [Vector2(-5, -10), Vector2(5, -10), Vector2(4.5, -23), Vector2(-4.5, -23)], col)  # tabard
	ci.draw_line(Vector2(-8.5, -11), Vector2(8.5, -11), LEATHER, 2.5)  # belt
	ci.draw_circle(Vector2(0, -11), 1.5, GOLD)
	# Helmet with a visor slit and a plume.
	shape(ci, [Vector2(-1, -41), Vector2(-7, -46), Vector2(-14, -42), Vector2(-11, -36), Vector2(-5, -39)], col.lightened(0.1), col.darkened(0.5))
	ball(ci, Vector2(1, -32), 10, STEEL, STEEL.darkened(0.6))
	ci.draw_rect(Rect2(Vector2(1, -34), Vector2(9.5, 3)), Color(0.08, 0.08, 0.12))
	ci.draw_line(Vector2(-8, -27), Vector2(10, -27), STEEL.darkened(0.25), 1.5)
	# Round shield on the near arm.
	ball(ci, Vector2(-6, -16), 7.5, col.darkened(0.1), STEEL.darkened(0.5))
	ci.draw_arc(Vector2(-6, -16), 7.5, 0, TAU, 20, STEEL, 2.0)
	ci.draw_circle(Vector2(-6, -16), 2.2, GOLD)
	# Sword.
	ci.draw_line(hp, tip, Color(0.9, 0.92, 0.97), 3.0)
	ci.draw_line(hp + rot(Vector2(5, 0), ang), tip, Color(1, 1, 1, 0.6), 1.0)
	ci.draw_line(hp + rot(Vector2(4, -4), ang), hp + rot(Vector2(4, 4), ang), GOLD, 2.5)
	hand(ci, hp, STEEL.darkened(0.2))


static func mage(ci: CanvasItem, col: Color, t: float, pose: float) -> void:
	# Staff in the far hand, leaning forward when casting.
	var base := Vector2(9, -1)
	var top := Vector2(11 + pose * 6, -46)
	ci.draw_line(base, top, WOOD, 2.5)
	robe(ci, col, GOLD)
	ci.draw_line(Vector2(0, -24), Vector2(0, -2), col.darkened(0.25), 1.5)
	head(ci)
	eyes(ci)
	# Hat: brim and a floppy cone.
	ell(ci, Vector2(1, -38), 14, 3.5, col.darkened(0.45))
	shape(ci, [Vector2(-9, -38), Vector2(11, -38), Vector2(4, -52), Vector2(-6, -60), Vector2(-3, -50)], col.darkened(0.4), col.darkened(0.7))
	ci.draw_line(Vector2(-8, -40), Vector2(10, -40), GOLD, 2.0)
	ci.draw_circle(Vector2(1, -47), 2.0, GOLD)
	hand(ci, Vector2(10, -20))
	var pulse := 0.8 + sin(t * 4.0) * 0.2 + pose * 0.8
	glow(ci, top + Vector2(0, -3), 3.5 * pulse, Color(1.0, 0.6, 0.2))


static func archer(ci: CanvasItem, col: Color, t: float, pose: float) -> void:
	# Quiver on the back.
	ci.draw_line(Vector2(-9, -12), Vector2(-5, -32), LEATHER, 6.0)
	for i in 3:
		ci.draw_line(Vector2(-6.5 + i * 2.0, -31), Vector2(-7.5 + i * 2.5, -37), Color(0.95, 0.95, 0.9), 2.0)
	# Short cape.
	shape(ci, [Vector2(-7, -24), Vector2(3, -24), Vector2(-4, -6), Vector2(-12, -8)], col.darkened(0.3))
	legs(ci, Color(0.35, 0.3, 0.22), LEATHER.darkened(0.3))
	torso(ci, col, 8, 6.5)
	ci.draw_line(Vector2(-6, -24), Vector2(7, -10), LEATHER, 2.0)  # strap
	head(ci)
	eyes(ci)
	# Hood with a point at the back.
	shape(ci, [Vector2(-10, -30), Vector2(-9, -38), Vector2(-3, -42.5), Vector2(5, -42.5), Vector2(10, -37), Vector2(4, -38.5), Vector2(-3, -36), Vector2(-6, -28), Vector2(-15, -26)], col.darkened(0.15), col.darkened(0.6))
	bow(ci, Vector2(13, -20), pose)


static func guardian(ci: CanvasItem, col: Color, t: float, pose: float) -> void:
	legs(ci, Color(0.38, 0.38, 0.44), Color(0.22, 0.22, 0.26))
	torso(ci, STEEL.darkened(0.1), 11.5, 10, -9, -25)
	ci.draw_line(Vector2(-10, -12), Vector2(10, -12), LEATHER, 3.0)
	# Pauldrons.
	ball(ci, Vector2(-9, -24), 5, STEEL, STEEL.darkened(0.6))
	# Horned helmet.
	shape(ci, [Vector2(-7, -38), Vector2(-14, -42), Vector2(-15, -50), Vector2(-10, -44), Vector2(-4, -42)], BONE, BONE.darkened(0.5), 1.0)
	shape(ci, [Vector2(7, -38), Vector2(13, -42), Vector2(15, -50), Vector2(10, -44), Vector2(5, -42)], BONE, BONE.darkened(0.5), 1.0)
	ball(ci, Vector2(1, -33), 10.5, STEEL, STEEL.darkened(0.6))
	ci.draw_rect(Rect2(Vector2(2, -35), Vector2(9, 3)), Color(0.08, 0.08, 0.12))
	ci.draw_rect(Rect2(Vector2(5, -35), Vector2(3, 8)), Color(0.08, 0.08, 0.12))
	# Tower shield held in front, pushed out when bashing.
	var o := Vector2(4 + pose * 7, 0)
	var sh := [Vector2(4, -34), Vector2(17, -32), Vector2(17, -6), Vector2(10.5, 0), Vector2(4, -6)]
	for i in sh.size():
		sh[i] += o
	shape(ci, sh, col, STEEL.darkened(0.4), 2.5)
	ci.draw_line(sh[0] + Vector2(1.5, 2), sh[4] + Vector2(1.5, 0), col.lightened(0.35), 1.5)
	ci.draw_circle(Vector2(10.5, -19) + o, 4.0, GOLD)
	ci.draw_arc(Vector2(10.5, -19) + o, 4.0, 0, TAU, 14, GOLD.darkened(0.4), 1.0)


static func cleric(ci: CanvasItem, col: Color, t: float, pose: float) -> void:
	var white := Color(0.96, 0.94, 0.88)
	robe(ci, white, GOLD, 11, 7)
	shape(ci, [Vector2(-7, -24), Vector2(-3, -24), Vector2(8, -6), Vector2(4, -4)], col)  # sash
	head(ci)
	eyes(ci)
	# Hair and a halo.
	shape(ci, [Vector2(-9, -30), Vector2(-8, -38), Vector2(0, -42.5), Vector2(8, -40), Vector2(10, -35), Vector2(3, -37), Vector2(-4, -34), Vector2(-6, -24), Vector2(-11, -24)], Color(0.92, 0.75, 0.4), Color(0.6, 0.45, 0.2), 1.0)
	var hy := -48.0 + sin(t * 2.5) * 1.2
	ell_line(ci, Vector2(1, hy), 9, 3, Color(GOLD, 0.35), 4.0)
	ell_line(ci, Vector2(1, hy), 9, 3, GOLD, 1.5)
	# Holy symbol on a short staff, raised when casting.
	var hp := Vector2(11, -18 - pose * 8)
	ci.draw_line(hp + Vector2(0, 14), hp + Vector2(0, -10), WOOD, 2.0)
	var sun := hp + Vector2(0, -13)
	for i in 8:
		var a := TAU * i / 8.0 + t * 0.6
		ci.draw_line(sun + Vector2(cos(a), sin(a)) * 4.5, sun + Vector2(cos(a), sin(a)) * (7.0 + pose * 2.0), GOLD, 1.5)
	ball(ci, sun, 4, GOLD, GOLD.darkened(0.5))
	hand(ci, hp)


static func summoner(ci: CanvasItem, col: Color, t: float, pose: float) -> void:
	var dark := col.darkened(0.35)
	robe(ci, dark, col.lightened(0.3), 12, 7.5)
	for i in 3:  # rune stitches on the robe
		ci.draw_rect(Rect2(Vector2(-3 + i * 3.5, -10 - i * 3), Vector2(2, 2)), col.lightened(0.5))
	# Deep hood: the face stays in shadow, only the eyes glow.
	shape(ci, [Vector2(-10, -25), Vector2(-11, -35), Vector2(-4, -43), Vector2(5, -43), Vector2(11, -36), Vector2(11, -26)], dark.darkened(0.2), dark.darkened(0.7))
	ell(ci, Vector2(4, -32), 6, 6.5, Color(0.08, 0.06, 0.12))
	for x in [3.0, 7.0]:
		ci.draw_circle(Vector2(x, -32), 1.4, col.lightened(0.6))
	# Floating orb over the hand, and runes circling the body.
	var orb := Vector2(14, -30 + sin(t * 3.0) * 2.5 - pose * 6)
	hand(ci, Vector2(11, -19 - pose * 4))
	glow(ci, orb, 3.5 + pose * 2.0, col.lightened(0.45))
	for i in 3:
		var a := t * 1.6 + TAU * i / 3.0
		var rp := Vector2(cos(a) * 17, -20 + sin(a) * 5)
		var rc := Color(col.lightened(0.55), 0.55 + 0.4 * sin(a))
		ci.draw_colored_polygon(PackedVector2Array([rp + Vector2(0, -3), rp + Vector2(2, 0), rp + Vector2(0, 3), rp + Vector2(-2, 0)]), rc)


static func turret(ci: CanvasItem, col: Color, t: float, pose: float) -> void:
	var stone := Color(0.55, 0.55, 0.6)
	# Stone base and a tapering post.
	ell(ci, Vector2(0, -3), 13, 6, stone.darkened(0.35))
	shape(ci, [Vector2(-12, -3), Vector2(12, -3), Vector2(12, -9), Vector2(-12, -9)], stone.darkened(0.2))
	ell(ci, Vector2(0, -9), 12, 5, stone)
	shape(ci, [Vector2(-7, -9), Vector2(7, -9), Vector2(5, -30), Vector2(-5, -30)], stone, stone.darkened(0.5))
	ci.draw_line(Vector2(-6, -11), Vector2(-4.5, -28), stone.lightened(0.3), 1.5)
	for i in 3:  # glowing runes carved in the post
		ci.draw_rect(Rect2(Vector2(-1.5, -14 - i * 5), Vector2(3, 2)), Color(col.lightened(0.5), 0.6 + 0.4 * sin(t * 3.0 + i)))
	# Crystal floating on top, brighter when it fires.
	var cy := -40.0 + sin(t * 2.5) * 2.0
	var c := Vector2(0, cy)
	shape(ci, [c + Vector2(0, -9), c + Vector2(5, 0), c + Vector2(0, 9), c + Vector2(-5, 0)], col.lightened(0.25), col.darkened(0.4), 1.0)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(-5, 0), c]), col.lightened(0.6))
	ci.draw_circle(c, 9 + pose * 5, Color(col.lightened(0.4), 0.15 + pose * 0.25))


# ---------------------------------------------------------------- monsters

static func slime(ci: CanvasItem, col: Color, t: float, pose: float, variant: String) -> void:
	var squish := 1.0 + sin(t * 4.0) * 0.06 + pose * 0.12
	var outline := col.darkened(0.6)
	var base := Vector2(0, -2)
	var pts := PackedVector2Array()
	for i in 17:
		var a := PI + PI * i / 16.0
		pts.append(base + Vector2(cos(a) * 17 / squish, sin(a) * 20 * squish))
	for i in range(1, 16):
		var a := PI * i / 16.0
		pts.append(base + Vector2(cos(a) * 17 / squish, sin(a) * 4))
	ci.draw_colored_polygon(pts, col)
	var loop := pts.duplicate()
	loop.append(pts[0])
	ci.draw_polyline(loop, outline, 1.5)
	var rim := PackedVector2Array()
	for i in 7:
		var a := PI * 1.12 + PI * 0.3 * i / 6.0
		rim.append(base + Vector2(cos(a) * 13.5 / squish, sin(a) * 16 * squish))
	ci.draw_polyline(rim, col.lightened(0.45), 2.0)
	ell(ci, base + Vector2(-7, -14 * squish), 3, 2, Color(1, 1, 1, 0.6))
	var eye := base + Vector2(2, -9 * squish)
	for x in [-4.0, 5.0]:
		ci.draw_circle(eye + Vector2(x, 0), 3.5, Color.WHITE)
		ci.draw_circle(eye + Vector2(x + 1.2, 1), 1.6, Color.BLACK)
	match variant:
		"spitter":
			ell(ci, base + Vector2(4, -2), 3.5, 2.5 + pose * 1.5, col.darkened(0.5))
			ci.draw_circle(base + Vector2(9, -1 - sin(t * 3.0)), 1.5, Color(0.75, 1, 0.3, 0.8))
		"king":
			# Angry brows, a grin and a crown.
			ci.draw_line(eye + Vector2(-7, -5), eye + Vector2(-1, -3), outline, 1.5)
			ci.draw_line(eye + Vector2(3, -3), eye + Vector2(9, -5), outline, 1.5)
			ci.draw_arc(base + Vector2(2, -4), 5, 0.2, PI - 0.2, 8, outline, 1.5)
			var cy := base.y - 19 * squish
			var crown := [Vector2(-9, cy + 1), Vector2(-10, cy - 7), Vector2(-5, cy - 3), Vector2(0, cy - 9), Vector2(5, cy - 3), Vector2(10, cy - 7), Vector2(9, cy + 1)]
			shape(ci, crown, GOLD, GOLD.darkened(0.5), 1.0)
			ci.draw_circle(Vector2(0, cy - 2), 1.6, Color(0.9, 0.2, 0.3))
			ci.draw_circle(Vector2(-6, cy - 1), 1.2, Color(0.3, 0.5, 1.0))
			ci.draw_circle(Vector2(6, cy - 1), 1.2, Color(0.3, 0.5, 1.0))


static func skeleton(ci: CanvasItem, col: Color, t: float, pose: float) -> void:
	var line := BONE.darkened(0.45)
	# Legs and pelvis.
	for sx in [-1.0, 1.0]:
		ci.draw_line(Vector2(sx * 3.5, -11), Vector2(sx * 4.5, -1), BONE, 2.5)
		ell(ci, Vector2(sx * 4.5 + 1.5, -1), 3.2, 1.6, BONE.darkened(0.15))
	ell(ci, Vector2(0, -11), 6, 2.5, BONE)
	# Spine and ribs.
	ci.draw_line(Vector2(0, -11), Vector2(0, -24), BONE, 2.5)
	for i in 3:
		var y := -15.0 - i * 3.2
		ci.draw_arc(Vector2(0, y), 6.5 - i * 0.3, PI * 0.05, PI * 0.95, 8, BONE, 2.0)
		ci.draw_arc(Vector2(0, y), 6.5 - i * 0.3, PI * 0.05, PI * 0.95, 8, Color(line, 0.4), 0.8)
	# Tattered scarf in the unit colour.
	shape(ci, [Vector2(-6, -25), Vector2(6, -25), Vector2(5, -22), Vector2(-3, -21), Vector2(-9, -14), Vector2(-10, -18)], col, col.darkened(0.5), 1.0)
	# Skull with glowing eyes.
	ball(ci, Vector2(1, -32), 8.5, BONE, line)
	ci.draw_rect(Rect2(Vector2(-1, -26), Vector2(8, 4)), BONE)
	for x in [0.0, 2.0, 4.0, 6.0]:
		ci.draw_line(Vector2(x, -26), Vector2(x, -23), line, 0.8)
	var g := 0.7 + sin(t * 5.0) * 0.3
	for x in [2.0, 7.0]:
		ci.draw_circle(Vector2(x, -33), 2.6, Color(0.1, 0.05, 0.05))
		ci.draw_circle(Vector2(x, -33), 1.3, Color(1, 0.35, 0.2, g))
	bow(ci, Vector2(12, -19), pose, Color(0.5, 0.45, 0.38))


static func goblin(ci: CanvasItem, col: Color, t: float, pose: float) -> void:
	var skin := Color(0.47, 0.7, 0.3)
	# Totem staff with a skull and feathers, raised when casting.
	var st := Vector2(-10, -1)
	var top := Vector2(-11 + pose * 8, -46 - pose * 4)
	ci.draw_line(st, top, WOOD, 2.5)
	ball(ci, top, 3.5, BONE, BONE.darkened(0.5))
	for i in 3:
		var a := 0.6 + i * 0.45 + sin(t * 3.0 + i) * 0.1
		ci.draw_line(top + Vector2(-1, 2), top + Vector2(-cos(a), sin(a)) * 9, [Color(0.9, 0.3, 0.2), Color(0.3, 0.6, 0.9), GOLD][i], 2.0)
	legs(ci, skin.darkened(0.15), LEATHER.darkened(0.2))
	torso(ci, skin, 7.5, 6.0, -9, -20)
	shape(ci, [Vector2(-8, -12), Vector2(8, -12), Vector2(6, -5), Vector2(-6, -5)], col)  # loincloth
	for i in 3:  # bead necklace
		ci.draw_circle(Vector2(-3 + i * 3, -19), 1.3, [Color(0.9, 0.3, 0.2), BONE, GOLD][i])
	# Big head with long ears.
	shape(ci, [Vector2(-6, -27), Vector2(-19, -34), Vector2(-7, -31)], skin, skin.darkened(0.5), 1.0)
	shape(ci, [Vector2(7, -27), Vector2(19, -33), Vector2(8, -31)], skin, skin.darkened(0.5), 1.0)
	ball(ci, Vector2(1, -27), 9, skin, skin.darkened(0.55))
	# Painted wooden mask over the face.
	shape(ci, [Vector2(0, -33), Vector2(10, -33), Vector2(10, -24), Vector2(5, -20), Vector2(0, -24)], Color(0.7, 0.5, 0.3), Color(0.35, 0.22, 0.12), 1.0)
	ci.draw_line(Vector2(1, -29), Vector2(9, -29), col, 1.5)
	for x in [3.0, 7.5]:
		ci.draw_circle(Vector2(x, -31), 1.4, Color(1, 0.85, 0.2))
	hand(ci, Vector2(-10, -18), skin)


static func beetle(ci: CanvasItem, col: Color, t: float, pose: float) -> void:
	var dark := col.darkened(0.6)
	# Six scuttling legs.
	for i in 3:
		var x := -9.0 + i * 8.0
		var w := sin(t * 9.0 + i * 2.0) * 1.5
		ci.draw_polyline(PackedVector2Array([Vector2(x, -7), Vector2(x - 4 + w, -3), Vector2(x - 2 + w, 0)]), dark, 2.0)
		ci.draw_polyline(PackedVector2Array([Vector2(x + 2, -6), Vector2(x + 6 - w, -2), Vector2(x + 5 - w, 1)]), dark.darkened(0.2), 2.0)
	# Head and mandibles.
	ball(ci, Vector2(15, -8), 5.5, Color(0.2, 0.18, 0.2), Color(0.05, 0.05, 0.05))
	var m := 0.3 + pose * 0.5 + sin(t * 6.0) * 0.1
	ci.draw_line(Vector2(18, -6), Vector2(22, -6) + Vector2(0, -m * 5), Color(0.1, 0.1, 0.1), 2.0)
	ci.draw_line(Vector2(18, -6), Vector2(22, -6) + Vector2(0, m * 5), Color(0.1, 0.1, 0.1), 2.0)
	ci.draw_circle(Vector2(17, -10), 1.3, Color(1, 0.9, 0.3))
	# Shell with warning spots.
	ell(ci, Vector2(0, -11), 16, 10, dark)
	ell(ci, Vector2(0, -12), 15, 9, col)
	ci.draw_line(Vector2(-14, -12), Vector2(14, -12), dark, 1.5)
	for p in [Vector2(-6, -16), Vector2(5, -16), Vector2(-1, -8), Vector2(9, -9)]:
		ci.draw_circle(p, 2.2, Color(1, 0.85, 0.2))
	ell(ci, Vector2(-6, -17), 5, 2, Color(1, 1, 1, 0.35))
	# Lit fuse on its back.
	var tip := Vector2(-8 + sin(t * 2.0), -29)
	ci.draw_polyline(PackedVector2Array([Vector2(-3, -20), Vector2(-7, -24), Vector2(-6, -27), tip]), Color(0.3, 0.25, 0.2), 2.0)
	var f := 0.6 + 0.4 * sin(t * 25.0)
	ci.draw_circle(tip, 4.0 * f, Color(1, 0.5, 0.1, 0.5))
	ci.draw_circle(tip, 2.0, Color(1, 0.95, 0.5))
	for i in 4:
		var a := t * 11.0 + i * 1.7
		ci.draw_line(tip, tip + Vector2(cos(a), sin(a)) * (4.0 + 2.0 * f), Color(1, 0.8, 0.3, 0.8), 1.0)
