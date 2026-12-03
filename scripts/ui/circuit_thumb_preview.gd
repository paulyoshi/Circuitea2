class_name CircuitThumbPreview
extends Control

const INK_COLOR := Color(0.12, 0.15, 0.22, 1.0)
const BOARD_BG := Color(0.97, 0.96, 0.93, 1.0)
const BOARD_BORDER := Color(0.75, 0.72, 0.66, 1.0)
const ACCENT_BLUE := Color(0.18, 0.52, 0.84, 1.0)
const RED_RAIL := Color(0.84, 0.24, 0.22, 0.85)
const BLUE_RAIL := Color(0.18, 0.48, 0.84, 0.85)

var mode: String = "circuit" # "circuit", "new", "import"
var circuit: CircuitData = null


func setup_circuit(cd: CircuitData) -> void:
	mode = "circuit"
	circuit = cd
	queue_redraw()


func setup_action(action_mode: String) -> void:
	mode = action_mode
	circuit = null
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 4.0 or h <= 4.0:
		return

	if mode == "new":
		_draw_new_card_icon(w, h)
		return
	if mode == "import":
		_draw_import_card_icon(w, h)
		return

	_draw_proto_miniature(w, h)


func _draw_proto_miniature(w: float, h: float) -> void:
	# Photo frame backdrop
	var frame := Rect2(2.0, 2.0, w - 4.0, h - 4.0)
	draw_rect(frame, Color(0.93, 0.95, 0.98, 1.0), true)
	draw_rect(frame, Color(0.14, 0.17, 0.24, 0.35), false, 1.6)

	var pad := 10.0
	var avail_w := maxf(20.0, w - pad * 2.0)
	var avail_h := maxf(20.0, h - pad * 2.0)

	# Compute scale to fit full protoboard cleanly inside the thumbnail frame
	var sx := avail_w / ProtoLayout.BOARD_WIDTH
	var sy := avail_h / ProtoLayout.BOARD_HEIGHT
	var sc := minf(sx, sy)
	var bw := ProtoLayout.BOARD_WIDTH * sc
	var bh := ProtoLayout.BOARD_HEIGHT * sc
	var origin := Vector2((w - bw) * 0.5, (h - bh) * 0.5)

	# Board shadow & body
	draw_rect(Rect2(origin + Vector2(2.5, 2.5), Vector2(bw, bh)), Color(0.1, 0.12, 0.16, 0.14), true)
	draw_rect(Rect2(origin, Vector2(bw, bh)), BOARD_BG, true)
	draw_rect(Rect2(origin, Vector2(bw, bh)), BOARD_BORDER, false, 1.4)

	# Power rail indicator lines (+ red, - blue)
	var r_top_pos := origin.y + (ProtoLayout.RAIL_TOP_POS_Y - 10.0) * sc
	var r_top_neg := origin.y + (ProtoLayout.RAIL_TOP_NEG_Y + 10.0) * sc
	var r_bot_pos := origin.y + (ProtoLayout.RAIL_BOT_POS_Y - 10.0) * sc
	var r_bot_neg := origin.y + (ProtoLayout.RAIL_BOT_NEG_Y + 10.0) * sc
	var x0 := origin.x + ProtoLayout.BOARD_MARGIN_X * sc
	var x1 := origin.x + (ProtoLayout.BOARD_WIDTH - ProtoLayout.BOARD_MARGIN_X) * sc
	draw_line(Vector2(x0, r_top_pos), Vector2(x1, r_top_pos), RED_RAIL, 1.4)
	draw_line(Vector2(x0, r_top_neg), Vector2(x1, r_top_neg), BLUE_RAIL, 1.4)
	draw_line(Vector2(x0, r_bot_pos), Vector2(x1, r_bot_pos), RED_RAIL, 1.4)
	draw_line(Vector2(x0, r_bot_neg), Vector2(x1, r_bot_neg), BLUE_RAIL, 1.4)

	# Center trench
	var trench_y := origin.y + ProtoLayout.TRENCH_TOP_Y * sc
	var trench_h := (ProtoLayout.TRENCH_BOT_Y - ProtoLayout.TRENCH_TOP_Y) * sc
	draw_rect(Rect2(origin.x + 6.0, trench_y, bw - 12.0, maxf(2.0, trench_h)), Color(0.84, 0.82, 0.78, 1.0), true)

	# Subtle hole grid (sampled every 2 columns for crispness at miniature size)
	var hole_col := Color(0.35, 0.37, 0.42, 0.35)
	for col in range(1, ProtoLayout.NUM_COLS + 1, 2):
		var hx := origin.x + (ProtoLayout.BOARD_MARGIN_X + float(col - 1) * ProtoLayout.HOLE_SPACING) * sc
		for y_val in ProtoLayout.STRIP_TOP_Y:
			draw_rect(Rect2(hx - 0.7, origin.y + y_val * sc - 0.7, 1.4, 1.4), hole_col, true)
		for y_val in ProtoLayout.STRIP_BOT_Y:
			draw_rect(Rect2(hx - 0.7, origin.y + y_val * sc - 0.7, 1.4, 1.4), hole_col, true)

	if circuit == null:
		return

	# Draw proto wires
	for wire in circuit.proto_wires:
		var h1: String = wire.get("from", "")
		var h2: String = wire.get("to", "")
		var p1 := ProtoLayout.get_hole_pos(h1)
		var p2 := ProtoLayout.get_hole_pos(h2)
		if p1 == Vector2.ZERO or p2 == Vector2.ZERO:
			continue
		var a := origin + p1 * sc
		var b := origin + p2 * sc
		var col: Color = wire.get("color", ACCENT_BLUE)
		if absf(a.x - b.x) > 1.5 and absf(a.y - b.y) > 1.5:
			var elbow := int(wire.get("elbow", 0))
			var mid := Vector2(b.x, a.y) if elbow == 0 else Vector2(a.x, b.y)
			draw_polyline(PackedVector2Array([a, mid, b]), col, maxf(1.5, 2.2 * sc * 4.0), true)
		else:
			draw_line(a, b, col, maxf(1.5, 2.2 * sc * 4.0), true)

	# Draw components
	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		var ctype: String = comp.get("type", "")
		var pp: Dictionary = comp.get("meta", {}).get("proto_pins", {})
		if pp.is_empty():
			continue

		var pts: Array[Vector2] = []
		for pk in pp:
			var hp := ProtoLayout.get_hole_pos(str(pp[pk]))
			if hp != Vector2.ZERO:
				pts.append(origin + hp * sc)
		if pts.is_empty():
			continue

		var min_p := pts[0]
		var max_p := pts[0]
		for p in pts:
			min_p.x = minf(min_p.x, p.x)
			min_p.y = minf(min_p.y, p.y)
			max_p.x = maxf(max_p.x, p.x)
			max_p.y = maxf(max_p.y, p.y)
		var center := (min_p + max_p) * 0.5

		match ctype:
			"lm324", "lm741":
				var rect := Rect2(min_p - Vector2(2.5, 1.5), (max_p - min_p) + Vector2(5.0, 3.0))
				draw_rect(rect, Color(0.16, 0.18, 0.22, 1.0), true)
				draw_rect(rect, Color(0.75, 0.78, 0.82, 0.8), false, 1.0)
			"seven_seg":
				var rect := Rect2(min_p - Vector2(2.0, 2.0), (max_p - min_p) + Vector2(4.0, 4.0))
				draw_rect(rect, Color(0.18, 0.20, 0.24, 1.0), true)
				draw_rect(rect.grow(-2.0), Color(0.85, 0.18, 0.18, 0.7), false, 1.2)
			"led":
				var led_col_name: String = comp.get("meta", {}).get("led_color", "red")
				var lc := Color(0.92, 0.24, 0.24, 1.0)
				if led_col_name == "green":
					lc = Color(0.20, 0.76, 0.34, 1.0)
				elif led_col_name == "blue":
					lc = Color(0.22, 0.54, 0.95, 1.0)
				elif led_col_name == "yellow":
					lc = Color(0.95, 0.78, 0.16, 1.0)
				if pts.size() >= 2:
					draw_line(pts[0], pts[1], Color(0.45, 0.48, 0.52), 1.2)
				draw_circle(center, maxf(3.2, 10.0 * sc), lc)
				draw_arc(center, maxf(3.2, 10.0 * sc), 0.0, TAU, 12, INK_COLOR, 1.0, true)
			"resistor":
				if pts.size() >= 2:
					draw_line(pts[0], pts[1], Color(0.45, 0.48, 0.52), 1.2)
					var dir := (pts[1] - pts[0])
					var dist := dir.length()
					if dist > 2.0:
						var mid_a := center - dir.normalized() * minf(dist * 0.34, 6.0)
						var mid_b := center + dir.normalized() * minf(dist * 0.34, 6.0)
						draw_line(mid_a, mid_b, Color(0.84, 0.72, 0.50, 1.0), maxf(3.0, 9.0 * sc))
						draw_line(mid_a, mid_b, Color(0.55, 0.32, 0.16, 0.8), 1.0)
			"potentiometer":
				var rect := Rect2(center - Vector2(6.0, 6.0), Vector2(12.0, 12.0))
				draw_rect(rect, Color(0.18, 0.46, 0.78, 1.0), true)
				draw_circle(center, 3.2, Color(0.92, 0.94, 0.97, 1.0))
			"battery":
				if pts.size() >= 2:
					draw_line(pts[0], pts[1], Color(0.22, 0.25, 0.30), 1.5)
				var rect := Rect2(center - Vector2(5.5, 4.5), Vector2(11.0, 9.0))
				draw_rect(rect, Color(0.20, 0.24, 0.30, 1.0), true)
				draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3.0)), Color(0.88, 0.28, 0.22, 1.0), true)
			_:
				if pts.size() >= 2:
					draw_line(pts[0], pts[1], INK_COLOR, 1.6)
				draw_circle(center, 3.0, ACCENT_BLUE)


func _draw_new_card_icon(w: float, h: float) -> void:
	var frame := Rect2(2.0, 2.0, w - 4.0, h - 4.0)
	draw_rect(frame, Color(0.95, 0.98, 1.0, 1.0), true)
	draw_dashed_rect(frame, Color(0.22, 0.52, 0.82, 0.55), 2.0)

	var c := Vector2(w * 0.5, h * 0.5)
	var r := minf(w, h) * 0.26
	draw_arc(c, r, 0.0, TAU, 36, Color(0.22, 0.52, 0.82, 0.22), 3.0, true)
	var arm := r * 0.62
	draw_line(c + Vector2(-arm, 0), c + Vector2(arm, 0), INK_COLOR, 5.0, true)
	draw_line(c + Vector2(0, -arm), c + Vector2(0, arm), INK_COLOR, 5.0, true)
	draw_line(c + Vector2(-arm, 1.2), c + Vector2(arm, 1.2), ACCENT_BLUE, 2.2, true)
	draw_line(c + Vector2(1.2, -arm), c + Vector2(1.2, arm), ACCENT_BLUE, 2.2, true)


func _draw_import_card_icon(w: float, h: float) -> void:
	var frame := Rect2(2.0, 2.0, w - 4.0, h - 4.0)
	draw_rect(frame, Color(0.96, 0.98, 0.96, 1.0), true)
	draw_dashed_rect(frame, Color(0.18, 0.56, 0.36, 0.55), 2.0)

	var c := Vector2(w * 0.5, h * 0.5)
	# Downward import arrow
	var top := c + Vector2(-10.0, -24.0)
	var tip := c + Vector2(-10.0, 12.0)
	draw_line(top, tip, INK_COLOR, 4.5, true)
	draw_polyline(PackedVector2Array([tip + Vector2(-11.0, -10.0), tip, tip + Vector2(11.0, -10.0)]), INK_COLOR, 4.5, true)

	# Tray / bracket below arrow
	var tray_y := c.y + 22.0
	draw_polyline(PackedVector2Array([
		Vector2(c.x - 32.0, tray_y - 10.0),
		Vector2(c.x - 32.0, tray_y),
		Vector2(c.x + 12.0, tray_y),
		Vector2(c.x + 12.0, tray_y - 10.0),
	]), Color(0.18, 0.56, 0.36, 1.0), 3.6, true)

	# Plus badge at top-right of the icon
	var pc := c + Vector2(24.0, -16.0)
	draw_circle(pc, 13.0, Color(0.18, 0.56, 0.36, 0.16))
	draw_arc(pc, 13.0, 0.0, TAU, 24, Color(0.18, 0.56, 0.36, 0.85), 2.2, true)
	draw_line(pc + Vector2(-6.5, 0), pc + Vector2(6.5, 0), INK_COLOR, 3.0, true)
	draw_line(pc + Vector2(0, -6.5), pc + Vector2(0, 6.5), INK_COLOR, 3.0, true)


func draw_dashed_rect(rect: Rect2, col: Color, width: float) -> void:
	var corners := [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	]
	for i in range(4):
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		draw_dashed_line(a, b, col, width, 7.0)
