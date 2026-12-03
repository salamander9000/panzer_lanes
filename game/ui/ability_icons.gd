class_name AbilityIcons
extends RefCounted
## Simple vector glyphs for the ability icons (`hud.json` `ability_ui.icons.<id>.shape`), drawn with canvas primitives so no
## art is needed. Every shape fits a circle of [param r] around [param c].


## Draws [param shape] centred at [param c] within radius [param r], colour [param col], line width [param w].
static func draw(canvas: CanvasItem, shape: String, c: Vector2, r: float, col: Color, w: float) -> void:
	match shape:
		"chevron":   # two stacked arrows pointing up: speed
			for dy: float in [-0.25, 0.3]:
				var y := c.y + r * dy
				canvas.draw_polyline(PackedVector2Array([Vector2(c.x - r * 0.6, y + r * 0.35), Vector2(c.x, y - r * 0.25),
						Vector2(c.x + r * 0.6, y + r * 0.35)]), col, w, true)
		"back":   # the same pointing down: reverse
			for dy: float in [-0.3, 0.25]:
				var y := c.y + r * dy
				canvas.draw_polyline(PackedVector2Array([Vector2(c.x - r * 0.6, y - r * 0.35), Vector2(c.x, y + r * 0.25),
						Vector2(c.x + r * 0.6, y - r * 0.35)]), col, w, true)
		"cloud":
			for off: Vector3 in [Vector3(-0.42, 0.12, 0.42), Vector3(0.0, -0.18, 0.5), Vector3(0.44, 0.1, 0.4)]:
				canvas.draw_circle(c + Vector2(off.x, off.y) * r, off.z * r, col)
		"shield":
			var pts := PackedVector2Array([c + Vector2(-0.62, -0.55) * r, c + Vector2(0.62, -0.55) * r, c + Vector2(0.62, 0.05) * r,
					c + Vector2(0.0, 0.72) * r, c + Vector2(-0.62, 0.05) * r])
			canvas.draw_colored_polygon(pts, Color(col.r, col.g, col.b, col.a * 0.35))
			pts.append(pts[0])
			canvas.draw_polyline(pts, col, w, true)
		"eye":
			var top := PackedVector2Array()
			var bottom := PackedVector2Array()
			for i in 13:
				var x := -0.8 + 1.6 * float(i) / 12.0
				var y := 0.42 * (1.0 - (x / 0.8) * (x / 0.8))
				top.append(c + Vector2(x, -y) * r)
				bottom.append(c + Vector2(x, y) * r)
			canvas.draw_polyline(top, col, w, true)
			canvas.draw_polyline(bottom, col, w, true)
			canvas.draw_circle(c, r * 0.24, col)
		"cross":
			canvas.draw_line(c + Vector2(-0.6, 0.0) * r, c + Vector2(0.6, 0.0) * r, col, w * 1.8, true)
			canvas.draw_line(c + Vector2(0.0, -0.6) * r, c + Vector2(0.0, 0.6) * r, col, w * 1.8, true)
		"target":
			canvas.draw_arc(c, r * 0.62, 0.0, TAU, 24, col, w, true)
			canvas.draw_circle(c, r * 0.14, col)
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				canvas.draw_line(c + d * r * 0.4, c + d * r * 0.85, col, w, true)
		"bullet":
			var pts := PackedVector2Array([c + Vector2(-0.28, 0.7) * r, c + Vector2(-0.28, -0.1) * r, c + Vector2(0.0, -0.72) * r,
					c + Vector2(0.28, -0.1) * r, c + Vector2(0.28, 0.7) * r])
			canvas.draw_colored_polygon(pts, col)
		"gyro":
			canvas.draw_arc(c, r * 0.6, 0.0, TAU, 24, col, w, true)
			canvas.draw_line(c + Vector2(-0.85, 0.0) * r, c + Vector2(0.85, 0.0) * r, col, w, true)
			canvas.draw_circle(c, r * 0.16, col)
		"howitzer":   # a barrel raised on its base with the shell's arc coming down: deploy (artillery mode)
			canvas.draw_line(c + Vector2(-0.8, 0.62) * r, c + Vector2(0.0, 0.62) * r, col, w * 1.6, true)
			canvas.draw_line(c + Vector2(-0.55, 0.5) * r, c + Vector2(-0.05, -0.12) * r, col, w * 2.4, true)
			var arc := PackedVector2Array()
			for i in 9:
				var u := float(i) / 8.0
				arc.append(c + Vector2(lerpf(0.0, 0.85, u), lerpf(-0.25, 0.55, u) - 0.75 * sin(u * PI)) * r)
			canvas.draw_polyline(arc, col, w, true)
			canvas.draw_circle(c + Vector2(0.85, 0.55) * r, r * 0.12, col)
		_:   # "block" and anything unknown
			canvas.draw_rect(Rect2(c - Vector2(0.5, 0.5) * r, Vector2(r, r)), col, false, w)
			canvas.draw_rect(Rect2(c - Vector2(0.22, 0.22) * r, Vector2(0.44, 0.44) * r), col)
