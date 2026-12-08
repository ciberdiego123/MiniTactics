extends RefCounted
## Spell icons, drawn in code around a centre point (about 32x32 pixels).
## Used by the spell buttons, the unit card, the spell tooltips and the bestiary.


static func draw(ci: CanvasItem, icon: String, c: Vector2, col: Color) -> void:
	match icon:
		"slash":
			ci.draw_arc(c + Vector2(4, 4), 15, -PI * 0.95, -PI * 0.05, 14, col.darkened(0.3), 3.0)
			ci.draw_line(c + Vector2(-11, 11), c + Vector2(11, -11), col, 3.5)
			ci.draw_line(c + Vector2(-13, 5), c + Vector2(-5, 13), Color(0.65, 0.5, 0.25), 3.0)
		"bolt":
			for i in 4:
				var t := i / 3.0
				ci.draw_circle(c + Vector2(-11, 11) * (1.0 - t) + Vector2(3, -3) * t, 3.0 + t * 6.0, Color(col, 0.4 + 0.6 * t))
			ci.draw_circle(c + Vector2(4, -4), 4.5, Color(1, 0.9, 0.5))
		"cross":
			ci.draw_rect(Rect2(c + Vector2(-4.5, -13), Vector2(9, 26)), col)
			ci.draw_rect(Rect2(c + Vector2(-13, -4.5), Vector2(26, 9)), col)
			ci.draw_rect(Rect2(c + Vector2(-2, -10), Vector2(4, 8)), col.lightened(0.5))
		"bite":
			ci.draw_line(c + Vector2(-13, -8), c + Vector2(13, -8), col, 4.0)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-11, -7), c + Vector2(-3, -7), c + Vector2(-7, 9)]), Color(0.95, 0.95, 0.9))
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(3, -7), c + Vector2(11, -7), c + Vector2(7, 9)]), Color(0.95, 0.95, 0.9))
		"spit":
			ci.draw_circle(c + Vector2(0, 4), 9, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 0), c + Vector2(8, 0), c + Vector2(0, -14)]), col)
			ci.draw_circle(c + Vector2(-3, 3), 2.5, col.lightened(0.5))
		"arrow":
			ci.draw_line(c + Vector2(-12, 12), c + Vector2(10, -10), col, 2.5)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(13, -13), c + Vector2(4, -10), c + Vector2(10, -4)]), col.lightened(0.3))
			for o in [Vector2(-12, 12), Vector2(-8, 8)]:
				ci.draw_line(c + o, c + o + Vector2(-5, -1), col.darkened(0.2), 2.0)
				ci.draw_line(c + o, c + o + Vector2(1, 5), col.darkened(0.2), 2.0)
		"shield":
			var sh := PackedVector2Array([c + Vector2(-11, -13), c + Vector2(11, -13), c + Vector2(11, 1), c + Vector2(0, 14), c + Vector2(-11, 1)])
			ci.draw_colored_polygon(sh, col.darkened(0.3))
			sh.append(sh[0])
			ci.draw_polyline(sh, col, 2.5)
			ci.draw_circle(c + Vector2(0, -2), 4, Color(1, 0.82, 0.35))
		"sun":
			for i in 8:
				var a := TAU * i / 8.0
				ci.draw_line(c + Vector2(cos(a), sin(a)) * 8, c + Vector2(cos(a), sin(a)) * 14, col, 2.5)
			ci.draw_circle(c, 7, col)
			ci.draw_circle(c + Vector2(-2, -2), 2.5, Color(1, 1, 1, 0.8))
		"spark":
			var pts := PackedVector2Array([c + Vector2(2, -15), c + Vector2(-7, 2), c + Vector2(0, 2), c + Vector2(-3, 15), c + Vector2(8, -3), c + Vector2(1, -3)])
			ci.draw_colored_polygon(pts, col)
			ci.draw_circle(c, 13, Color(col, 0.18))
		"hex":
			ci.draw_arc(c, 12, 0, TAU, 24, col, 2.0)
			for i in 5:
				var a := -PI / 2 + TAU * i / 5.0
				var b := -PI / 2 + TAU * (i + 2) / 5.0
				ci.draw_line(c + Vector2(cos(a), sin(a)) * 12, c + Vector2(cos(b), sin(b)) * 12, col.lightened(0.2), 1.5)
		"charge":
			for i in 3:
				ci.draw_line(c + Vector2(-14, -6 + i * 6), c + Vector2(-4, -6 + i * 6), Color(col, 0.5), 2.0)
			ci.draw_line(c + Vector2(-6, 8), c + Vector2(12, -10), col, 3.5)
			ci.draw_line(c + Vector2(-8, 2), c + Vector2(-2, 10), Color(0.65, 0.5, 0.25), 3.0)
		"fireball":
			ci.draw_circle(c, 11, Color(col, 0.35))
			ci.draw_circle(c, 7.5, col)
			ci.draw_circle(c + Vector2(-2, -2), 3.5, Color(1, 0.9, 0.5))
			for d in [Vector2(0, -14), Vector2(14, 0), Vector2(0, 14), Vector2(-14, 0)]:
				ci.draw_circle(c + d, 3.0, Color(col, 0.8))
		"poison":
			ci.draw_line(c + Vector2(-12, 12), c + Vector2(8, -8), Color(0.85, 0.8, 0.6), 2.5)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(12, -12), c + Vector2(3, -9), c + Vector2(9, -3)]), col)
			ci.draw_circle(c + Vector2(-4, 6), 4, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 5), c + Vector2(0, 5), c + Vector2(-4, -3)]), col)
		"recoil":
			ci.draw_line(c + Vector2(-10, 8), c + Vector2(10, -8), col, 2.5)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(13, -11), c + Vector2(4, -9), c + Vector2(10, -2)]), col.lightened(0.3))
			ci.draw_line(c + Vector2(0, 12), c + Vector2(12, 12), Color(1, 1, 1, 0.8), 2.0)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(15, 12), c + Vector2(10, 8), c + Vector2(10, 16)]), Color(1, 1, 1, 0.8))
		"hook":
			ci.draw_line(c + Vector2(-12, 12), c + Vector2(4, -4), Color(0.6, 0.58, 0.55), 2.5)
			ci.draw_arc(c + Vector2(6, -2), 7, -PI * 0.9, PI * 0.4, 12, col.lightened(0.2), 3.0)
		"bulwark":
			var sh := PackedVector2Array([c + Vector2(-11, -13), c + Vector2(0, -16), c + Vector2(11, -13), c + Vector2(9, 4), c + Vector2(0, 14), c + Vector2(-9, 4)])
			ci.draw_colored_polygon(sh, Color(col, 0.35))
			sh.append(sh[0])
			ci.draw_polyline(sh, col, 2.5)
			ci.draw_line(c + Vector2(0, -10), c + Vector2(0, 8), col, 2.0)
		"prayer":
			ci.draw_arc(c + Vector2(0, -8), 9, 0, TAU, 20, col, 2.0)
			ci.draw_rect(Rect2(c + Vector2(-3, -2), Vector2(6, 16)), col)
			ci.draw_rect(Rect2(c + Vector2(-8, 3), Vector2(16, 5)), col)
		"haste":
			for i in 2:
				var o := Vector2(0, 8 - i * 10)
				ci.draw_polyline(PackedVector2Array([c + o + Vector2(-10, 5), c + o + Vector2(0, -5), c + o + Vector2(10, 5)]), col, 3.5)
		"bomb":
			ci.draw_circle(c + Vector2(-2, 3), 10, Color(0.2, 0.2, 0.24))
			ci.draw_circle(c + Vector2(-5, 0), 3, Color(1, 1, 1, 0.3))
			ci.draw_line(c + Vector2(4, -5), c + Vector2(9, -11), Color(0.6, 0.45, 0.25), 2.0)
			ci.draw_circle(c + Vector2(10, -12), 3, col)
		"turret":
			ci.draw_rect(Rect2(c + Vector2(-5, -2), Vector2(10, 14)), Color(0.6, 0.6, 0.66))
			ci.draw_rect(Rect2(c + Vector2(-9, 10), Vector2(18, 4)), Color(0.5, 0.5, 0.56))
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -15), c + Vector2(5, -8), c + Vector2(0, -2), c + Vector2(-5, -8)]), col)
		"trap":
			ci.draw_arc(c + Vector2(0, 3), 11, PI, TAU, 12, col, 2.5)
			for i in 5:
				var x := -8.0 + i * 4.0
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(x - 2, 3), c + Vector2(x + 2, 3), c + Vector2(x, -4)]), Color(0.85, 0.85, 0.9))
			ci.draw_line(c + Vector2(-13, 6), c + Vector2(13, 6), col.darkened(0.3), 2.5)
		"spawn":
			ci.draw_circle(c + Vector2(-3, 2), 8, col)
			ci.draw_circle(c + Vector2(8, 8), 4.5, col.lightened(0.2))
			ci.draw_circle(c + Vector2(-5, 0), 1.5, Color.BLACK)
			ci.draw_circle(c + Vector2(0, 0), 1.5, Color.BLACK)
			ci.draw_line(c + Vector2(8, -10), c + Vector2(8, -4), Color(1, 1, 1, 0.8), 2.0)
			ci.draw_line(c + Vector2(5, -7), c + Vector2(11, -7), Color(1, 1, 1, 0.8), 2.0)
		"fist":
			ci.draw_circle(c + Vector2(0, -2), 11, col)
			for i in 3:
				ci.draw_line(c + Vector2(-7 + i * 7, -10), c + Vector2(-7 + i * 7, -4), col.darkened(0.45), 2.0)
			for i in 3:
				var a := PI * 0.15 + i * PI * 0.35
				ci.draw_line(c + Vector2(cos(a), sin(a)) * 12 + Vector2(0, 2), c + Vector2(cos(a), sin(a)) * 16 + Vector2(0, 2), col.lightened(0.4), 2.0)
		_:
			ci.draw_circle(c, 10, col)
