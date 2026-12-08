class_name SketchyFx
extends RefCounted

## Shared sketchy visual helpers, particle bursts, copper-tip sparks,
## die-cut white selection outlines, and orthogonal staircase wire pathing.

const COPPER_CORE := Color(0.86, 0.46, 0.19, 1.0)
const COPPER_SHINE := Color(1.0, 0.82, 0.56, 1.0)
const SPARK_GOLD := Color(1.0, 0.88, 0.22, 1.0)
const SPARK_CYAN := Color(0.42, 0.93, 1.0, 1.0)
const WHITE_OUTLINE := Color(1.0, 1.0, 1.0, 0.98)
const OUTLINE_BACKING := Color(0.10, 0.18, 0.30, 0.42)


## Updates a freehand orthogonal staircase path as the cursor moves.
## - Automatically commits a 90° corner when the user changes direction.
## - Unrolls cleanly when the user backtracks over the previous segment.
## - Returns true if a new corner/step was added (good cue for subtle tick SFX).
static func update_staircase_waypoints(waypoints: Array[Vector2], cur_pt: Vector2, min_step: float = 14.0) -> bool:
	if waypoints.is_empty():
		waypoints.append(cur_pt)
		return false

	var last: Vector2 = waypoints[waypoints.size() - 1]
	var delta := cur_pt - last
	if delta.length() < 1.0:
		return false

	# If we have at least 2 points and user moves back close to previous waypoint, unroll!
	if waypoints.size() >= 2:
		var prev: Vector2 = waypoints[waypoints.size() - 2]
		if cur_pt.distance_to(prev) < min_step * 0.75:
			waypoints.pop_back()
			return true

	# If cursor moved significantly off BOTH axes from `last`, commit a corner along the dominant axis!
	if absf(delta.x) >= min_step and absf(delta.y) >= min_step:
		var corner: Vector2
		if waypoints.size() >= 2:
			var prev_dir: Vector2 = last - waypoints[waypoints.size() - 2]
			# Continue perpendicular to previous committed segment for natural staircases
			if absf(prev_dir.x) >= absf(prev_dir.y):
				corner = Vector2(last.x, cur_pt.y)
			else:
				corner = Vector2(cur_pt.x, last.y)
		else:
			if absf(delta.x) >= absf(delta.y):
				corner = Vector2(cur_pt.x, last.y)
			else:
				corner = Vector2(last.x, cur_pt.y)
		if corner.distance_to(last) >= min_step * 0.6:
			waypoints.append(corner)
			return true
	return false


## Builds the full live polyline from committed waypoints to the current target point,
## cleanly merging collinear segments.
static func build_live_wire_polyline(waypoints: Array[Vector2], target_pt: Vector2, fallback_elbow: int = 0) -> PackedVector2Array:
	if waypoints.is_empty():
		return PackedVector2Array()

	var raw: Array[Vector2] = []
	for p in waypoints:
		raw.append(p)

	var last: Vector2 = raw[raw.size() - 1]
	if target_pt.distance_to(last) > 1.5:
		if absf(target_pt.x - last.x) > 1.5 and absf(target_pt.y - last.y) > 1.5:
			var mid: Vector2
			if raw.size() >= 2:
				var prev_dir: Vector2 = last - raw[raw.size() - 2]
				if absf(prev_dir.x) >= absf(prev_dir.y):
					mid = Vector2(last.x, target_pt.y)
				else:
					mid = Vector2(target_pt.x, last.y)
			else:
				if fallback_elbow % 2 == 0:
					mid = Vector2(target_pt.x, last.y)
				else:
					mid = Vector2(last.x, target_pt.y)
			raw.append(mid)
		raw.append(target_pt)

	# Simplify collinear / duplicate points
	var clean := PackedVector2Array()
	for p in raw:
		if clean.is_empty():
			clean.append(p)
			continue
		if p.distance_to(clean[clean.size() - 1]) < 1.0:
			continue
		if clean.size() >= 2:
			var a := clean[clean.size() - 2]
			var b := clean[clean.size() - 1]
			var same_x := absf(a.x - b.x) < 1.0 and absf(b.x - p.x) < 1.0
			var same_y := absf(a.y - b.y) < 1.0 and absf(b.y - p.y) < 1.0
			if same_x or same_y:
				clean[clean.size() - 1] = p
				continue
		clean.append(p)
	return clean


## Draws a live preview wire with insulated body, exposed metallic copper tip,
## and animated zig-zag electric sparks (rayitos) crackling at the tip!
static func draw_styled_wire(
	canvas: CanvasItem,
	pts: PackedVector2Array,
	wire_col: Color,
	ink_col: Color = CircuitData.COLOR_INK,
	width_scale: float = 1.0,
	draw_ends: bool = true
) -> void:
	## Draws a consistent sketchy insulated wire with drop shadow, ink outline,
	## core color, specular highlight, and optional copper-tipped plug ends.
	if pts.size() < 2:
		return
	var sh_pts := PackedVector2Array()
	var sh_off := Vector2(1.8, 2.4) * width_scale
	for p in pts:
		sh_pts.append(p + sh_off)
	canvas.draw_polyline(sh_pts, Color(0.08, 0.12, 0.20, 0.16), 5.8 * width_scale, true)
	canvas.draw_polyline(pts, ink_col, 5.6 * width_scale, true)
	canvas.draw_polyline(pts, wire_col, 3.4 * width_scale, true)
	canvas.draw_polyline(pts, wire_col.lightened(0.38), 1.0 * width_scale, true)
	if draw_ends:
		var p1 := pts[0]
		var p2 := pts[pts.size() - 1]
		canvas.draw_circle(p1, 4.4 * width_scale, ink_col)
		canvas.draw_circle(p1, 2.7 * width_scale, COPPER_CORE)
		canvas.draw_circle(p1, 1.4 * width_scale, wire_col)
		canvas.draw_circle(p2, 4.4 * width_scale, ink_col)
		canvas.draw_circle(p2, 2.7 * width_scale, COPPER_CORE)
		canvas.draw_circle(p2, 1.4 * width_scale, wire_col)


static func draw_live_copper_wire(
	canvas: CanvasItem,
	pts: PackedVector2Array,
	wire_col: Color,
	time_s: float,
	snapped_to_target: bool = false
) -> void:
	if pts.size() < 2:
		return

	var tip := pts[pts.size() - 1]
	var prev := pts[pts.size() - 2]
	var seg_vec := tip - prev
	var seg_len := seg_vec.length()
	var dir := seg_vec / seg_len if seg_len > 0.001 else Vector2.RIGHT

	# Shorten insulated portion slightly so exposed copper pokes out at the tip
	var copper_len := minf(11.0, seg_len * 0.65)
	var copper_start := tip - dir * copper_len
	var insul_pts := pts.duplicate()
	insul_pts[insul_pts.size() - 1] = copper_start

	# Soft shadow under live wire
	var shadow_pts := PackedVector2Array()
	for p in pts:
		shadow_pts.append(p + Vector2(2.0, 2.5))
	canvas.draw_polyline(shadow_pts, Color(0.10, 0.14, 0.22, 0.18), 6.0, true)

	# Insulated wire (ink outline + colored jacket + specular highlight)
	canvas.draw_polyline(insul_pts, CircuitData.COLOR_INK, 5.8, true)
	canvas.draw_polyline(insul_pts, wire_col, 3.4, true)
	canvas.draw_polyline(insul_pts, wire_col.lightened(0.45), 1.1, true)

	# Start plug dot
	canvas.draw_circle(pts[0], 5.4, CircuitData.COLOR_INK)
	canvas.draw_circle(pts[0], 3.4, wire_col)

	# Exposed metallic copper tip!
	canvas.draw_line(copper_start, tip, CircuitData.COLOR_INK, 4.2)
	canvas.draw_line(copper_start, tip, COPPER_CORE, 2.5)
	canvas.draw_line(copper_start, tip - dir * 1.5, COPPER_SHINE, 1.0)
	canvas.draw_circle(tip, 2.1, COPPER_SHINE)

	# Animated electric sparks (rayitos!) dancing around the exposed copper tip
	var bolt_count := 5 if snapped_to_target else 3
	var spark_step: float = floorf(time_s * 16.0)
	var base_ang := dir.angle()
	for i in range(bolt_count):
		var spread := (float(i) - float(bolt_count - 1) * 0.5) * 0.85
		var wobble := sin(spark_step * 3.17 + float(i) * 2.11) * 0.42
		var ang := base_ang + spread + wobble
		var r_scale := 1.25 if snapped_to_target else 1.0
		var p1 := tip + Vector2.from_angle(ang) * (4.5 * r_scale)
		var p2 := tip + Vector2.from_angle(ang + 0.32 * (1.0 if i % 2 == 0 else -1.0)) * (8.8 * r_scale)
		var p3 := tip + Vector2.from_angle(ang - 0.14 * (1.0 if i % 2 == 0 else -1.0)) * (13.5 * r_scale)
		var bolt_col := SPARK_GOLD if (i % 2 == 0) else SPARK_CYAN
		canvas.draw_polyline(PackedVector2Array([tip, p1, p2, p3]), Color(0.10, 0.14, 0.22, 0.55), 3.0)
		canvas.draw_polyline(PackedVector2Array([tip, p1, p2, p3]), bolt_col, 1.7)
		canvas.draw_circle(p3, 1.3, Color.WHITE)

	if snapped_to_target:
		var pulse_r := 9.0 + 2.2 * sin(time_s * 14.0)
		canvas.draw_circle(tip, pulse_r + 1.5, OUTLINE_BACKING, false, 3.0)
		canvas.draw_circle(tip, pulse_r, Color.WHITE, false, 2.2)
		canvas.draw_circle(tip, pulse_r - 2.0, SPARK_GOLD, false, 1.4)


static var _outline_back_sb: StyleBoxFlat = null
static var _outline_front_sb: StyleBoxFlat = null


static func _ensure_outline_styleboxes() -> void:
	if _outline_back_sb == null:
		_outline_back_sb = StyleBoxFlat.new()
		_outline_back_sb.draw_center = false
		_outline_back_sb.anti_aliasing = true
		_outline_back_sb.anti_aliasing_size = 1.8
		_outline_back_sb.border_color = OUTLINE_BACKING
		_outline_back_sb.shadow_color = Color(0.10, 0.14, 0.22, 0.18)
		_outline_back_sb.shadow_size = 3
	if _outline_front_sb == null:
		_outline_front_sb = StyleBoxFlat.new()
		_outline_front_sb.draw_center = false
		_outline_front_sb.anti_aliasing = true
		_outline_front_sb.anti_aliasing_size = 1.6
		_outline_front_sb.border_color = WHITE_OUTLINE


## Draws a smooth, anti-aliased rounded die-cut white sticker highlight outline around a rectangle.
static func draw_white_rect_outline(canvas: CanvasItem, rect: Rect2, pad: float = 4.0) -> void:
	_ensure_outline_styleboxes()
	var mid := rect.grow(pad)
	var outer := mid.grow(1.6)
	var cr_mid := int(roundf(clampf(minf(mid.size.x, mid.size.y) * 0.28, 6.0, 14.0)))
	var cr_outer := cr_mid + 2

	_outline_back_sb.set_border_width_all(4)
	_outline_back_sb.set_corner_radius_all(cr_outer)
	canvas.draw_style_box(_outline_back_sb, outer)

	_outline_front_sb.set_border_width_all(3)
	_outline_front_sb.set_corner_radius_all(cr_mid)
	canvas.draw_style_box(_outline_front_sb, mid)


## Draws a smooth, anti-aliased die-cut white sticker highlight outline around a circle.
static func draw_white_circle_outline(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	canvas.draw_circle(center, radius + 2.0, OUTLINE_BACKING, true, -1.0, true)
	canvas.draw_circle(center, radius, WHITE_OUTLINE, true, -1.0, true)


## Draws a smooth, anti-aliased die-cut white sticker highlight outline around a closed polygon.
static func draw_white_poly_outline(canvas: CanvasItem, poly: PackedVector2Array, width: float = 7.5) -> void:
	if poly.size() < 3:
		return
	var loop := poly.duplicate()
	loop.append(poly[0])
	var back_w := width + 3.0
	for pt in poly:
		canvas.draw_circle(pt, back_w * 0.5, OUTLINE_BACKING, true, -1.0, true)
	canvas.draw_polyline(loop, OUTLINE_BACKING, back_w, true)
	for pt in poly:
		canvas.draw_circle(pt, width * 0.5, WHITE_OUTLINE, true, -1.0, true)
	canvas.draw_polyline(loop, WHITE_OUTLINE, width, true)


## Spawns a burst of sketchy particles into a caller-owned Array[Dictionary].
## kind: "spark", "pop", "dust", "ring"
static func spawn_burst(particles: Array, pos: Vector2, kind: String = "spark", count: int = 8, tint: Color = SPARK_GOLD) -> void:
	if kind == "ring":
		particles.append({
			"kind": "ring",
			"pos": pos,
			"vel": Vector2.ZERO,
			"life": 0.0,
			"max_life": 0.28,
			"size": 10.0,
			"color": tint,
			"rot": 0.0,
		})
		return

	for i in range(count):
		var ang := (TAU / float(maxi(1, count))) * float(i) + randf_range(-0.35, 0.35)
		var spd := randf_range(45.0, 125.0) if kind == "spark" else randf_range(28.0, 82.0)
		var col := tint
		if kind == "spark":
			col = SPARK_GOLD if i % 2 == 0 else SPARK_CYAN
		elif kind == "dust":
			col = Color(0.88, 0.84, 0.80, 0.9)
		particles.append({
			"kind": kind,
			"pos": pos,
			"vel": Vector2.from_angle(ang) * spd,
			"life": 0.0,
			"max_life": randf_range(0.22, 0.42),
			"size": randf_range(2.2, 4.4),
			"color": col,
			"rot": randf_range(0.0, TAU),
		})


## Advances particle lifetimes & physics. Returns true if any particles remain active.
static func step_particles(particles: Array, delta: float) -> bool:
	var i := particles.size() - 1
	while i >= 0:
		var p: Dictionary = particles[i]
		p["life"] = float(p["life"]) + delta
		if float(p["life"]) >= float(p["max_life"]):
			particles.remove_at(i)
		else:
			p["pos"] = Vector2(p["pos"]) + Vector2(p["vel"]) * delta
			p["vel"] = Vector2(p["vel"]) * maxf(0.0, 1.0 - delta * 6.5)
		i -= 1
	return not particles.is_empty()


## Draws all active sketchy particles.
static func draw_particles(canvas: CanvasItem, particles: Array) -> void:
	for p in particles:
		var t: float = clampf(float(p["life"]) / maxf(0.001, float(p["max_life"])), 0.0, 1.0)
		var alpha := 1.0 - t * t
		var pos: Vector2 = p["pos"]
		var col: Color = p["color"]
		col.a *= alpha
		var kind: String = p["kind"]

		if kind == "ring":
			var r := lerpf(6.0, 26.0, 1.0 - pow(1.0 - t, 2.0))
			canvas.draw_circle(pos, r, Color(1, 1, 1, alpha * 0.85), false, 2.6 * (1.0 - t * 0.5))
			canvas.draw_circle(pos, r + 2.0, col, false, 1.6 * (1.0 - t * 0.5))
		elif kind == "spark":
			var v: Vector2 = p["vel"]
			var d := v.normalized() if v.length() > 1.0 else Vector2.from_angle(float(p["rot"]))
			var tail := pos - d * lerpf(8.5, 2.5, t)
			canvas.draw_line(tail, pos, Color(0.10, 0.14, 0.22, alpha * 0.5), 3.0)
			canvas.draw_line(tail, pos, col, 1.8)
			canvas.draw_circle(pos, 1.4, Color(1, 1, 1, alpha))
		elif kind == "pop":
			# Little 4-point sketchy star
			var sz := float(p["size"]) * (1.2 - t * 0.6)
			canvas.draw_line(pos - Vector2(sz, 0), pos + Vector2(sz, 0), col, 2.0)
			canvas.draw_line(pos - Vector2(0, sz), pos + Vector2(0, sz), col, 2.0)
		else:
			# Eraser dust puff
			var r := float(p["size"]) * (0.7 + t * 0.9)
			canvas.draw_circle(pos, r + 1.0, Color(0.11, 0.14, 0.21, alpha * 0.35))
			canvas.draw_circle(pos, r, col)


## Draws text at native screen pixel resolution even inside a scaled draw_set_transform,
## preventing blurry upscaled font glyphs when zooming or fitting the board.
static func draw_crisp_string(
	canvas: CanvasItem,
	font: Font,
	pos: Vector2,
	text: String,
	alignment: HorizontalAlignment,
	width: float,
	font_size: int,
	modulate: Color,
	scale_s: float,
	offset: Vector2
) -> void:
	if font == null or text.is_empty():
		return
	var s := maxf(scale_s, 0.01)
	var px_size := maxi(1, roundi(float(font_size) * s))
	var px_width := width * s if width > 0.0 else -1.0
	canvas.draw_set_transform(offset + pos * s, 0.0, Vector2.ONE)
	canvas.draw_string(font, Vector2.ZERO, text, alignment, px_width, px_size, modulate)
	canvas.draw_set_transform(offset, 0.0, Vector2(s, s))


## Formats a Tinkercad-style callout title & subtitle for any circuit component.
static func format_component_callout(cid: String, comp: Dictionary) -> Dictionary:
	var t: String = str(comp.get("type", ""))
	var val: String = str(comp.get("value", "")).strip_edges()
	var meta: Dictionary = comp.get("meta", {})
	match t:
		"resistor":
			return {"title": "%s · %s" % [cid, val if not val.is_empty() else "?"], "subtitle": "Resistencia"}
		"led":
			var lc: String = str(meta.get("led_color", "red")).capitalize()
			return {"title": "%s · %s" % [cid, val if not val.is_empty() else lc], "subtitle": "Diodo LED"}
		"diode":
			return {"title": "%s · %s" % [cid, val if not val.is_empty() else "1N4148"], "subtitle": "Diodo"}
		"capacitor":
			return {"title": "%s · %s" % [cid, val if not val.is_empty() else "100 nF"], "subtitle": "Capacitor cerámico"}
		"electrolytic_cap":
			return {"title": "%s · %s" % [cid, val if not val.is_empty() else "10 µF"], "subtitle": "Capacitor electrolítico"}
		"potentiometer":
			return {"title": "%s · %s" % [cid, val if not val.is_empty() else "10 kΩ"], "subtitle": "Potenciómetro"}
		"battery":
			var is_vin: bool = bool(meta.get("is_vin", false))
			return {"title": "%s · %s" % [cid, val if not val.is_empty() else "9 V"], "subtitle": "Alimentación" if is_vin else "Fuente de voltaje"}
		"gnd":
			return {"title": "%s · GND" % cid, "subtitle": "Referencia de tierra (0V)"}
		"seven_seg":
			return {"title": "%s · 7-Seg" % cid, "subtitle": "Display 7 segmentos"}
		"lm741":
			return {"title": "%s · LM741" % cid, "subtitle": "Amplificador operacional"}
		"lm324":
			return {"title": "%s · LM324" % cid, "subtitle": "Cuádruple Op-Amp"}
		_:
			return {"title": "%s %s" % [cid, val], "subtitle": t.capitalize()}


## Builds a unified rounded-rectangle + pointer-triangle polygon for a Tinkercad-style callout.
static func _build_callout_polygon(rect: Rect2, radius: float, tip_x: float, tip_y: float, tip_half_w: float, flip_below: bool) -> PackedVector2Array:
	var r := minf(radius, minf(rect.size.x * 0.45, rect.size.y * 0.45))
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := x0 + rect.size.x
	var y1 := y0 + rect.size.y
	var tx := clampf(tip_x, x0 + r + tip_half_w + 1.0, x1 - r - tip_half_w - 1.0)
	var pts := PackedVector2Array()
	var segs := 4

	# Top-left corner
	for i in range(segs + 1):
		var a := PI + (PI * 0.5) * (float(i) / float(segs))
		pts.append(Vector2(x0 + r + cos(a) * r, y0 + r + sin(a) * r))
	if flip_below:
		pts.append(Vector2(tx - tip_half_w, y0))
		pts.append(Vector2(tx, tip_y))
		pts.append(Vector2(tx + tip_half_w, y0))
	# Top-right corner
	for i in range(segs + 1):
		var a := -PI * 0.5 + (PI * 0.5) * (float(i) / float(segs))
		pts.append(Vector2(x1 - r + cos(a) * r, y0 + r + sin(a) * r))
	# Bottom-right corner
	for i in range(segs + 1):
		var a := (PI * 0.5) * (float(i) / float(segs))
		pts.append(Vector2(x1 - r + cos(a) * r, y1 - r + sin(a) * r))
	if not flip_below:
		pts.append(Vector2(tx + tip_half_w, y1))
		pts.append(Vector2(tx, tip_y))
		pts.append(Vector2(tx - tip_half_w, y1))
	# Bottom-left corner
	for i in range(segs + 1):
		var a := PI * 0.5 + (PI * 0.5) * (float(i) / float(segs))
		pts.append(Vector2(x0 + r + cos(a) * r, y1 - r + sin(a) * r))

	return pts


## Draws a crisp Tinkercad-style floating note callout pointing to `world_anchor`.
static func draw_tinkercad_callout(
	canvas: CanvasItem,
	font: Font,
	world_anchor: Vector2,
	title: String,
	subtitle: String,
	scale_s: float,
	offset: Vector2,
	canvas_size: Vector2 = Vector2.ZERO
) -> Rect2:
	if font == null or title.is_empty():
		return Rect2()
	var s := maxf(scale_s, 0.01)
	var anchor := offset + world_anchor * s

	var title_px := 13
	var sub_px := 10
	var pad_x := 11.0
	var pad_y := 6.0
	var line_gap := 1.0

	var title_sz := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px)
	var sub_sz := font.get_string_size(subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_px) if not subtitle.is_empty() else Vector2.ZERO

	var content_w := maxf(title_sz.x, sub_sz.x)
	var content_h := title_sz.y + (sub_sz.y + line_gap if not subtitle.is_empty() else 0.0)
	var box_w := content_w + pad_x * 2.0
	var box_h := content_h + pad_y * 2.0

	var tip_h := 7.0
	var tip_half_w := 6.0
	var box_x := anchor.x - box_w * 0.5
	var box_y := anchor.y - tip_h - box_h - 4.0
	var flip_below := false

	if canvas_size != Vector2.ZERO:
		box_x = clampf(box_x, 8.0, maxf(8.0, canvas_size.x - box_w - 8.0))
		if box_y < 8.0:
			flip_below = true
			box_y = anchor.y + tip_h + 18.0

	var rect := Rect2(box_x, box_y, box_w, box_h)
	var tip_y := (box_y - tip_h) if flip_below else (box_y + box_h + tip_h)
	var poly := _build_callout_polygon(rect, 7.0, anchor.x, tip_y, tip_half_w, flip_below)

	var sh_poly := PackedVector2Array()
	for p in poly:
		sh_poly.append(p + Vector2(0.0, 2.5))
	var loop := poly.duplicate()
	loop.append(poly[0])

	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	canvas.draw_colored_polygon(sh_poly, Color(0.06, 0.10, 0.18, 0.17))
	canvas.draw_colored_polygon(poly, Color(1.0, 1.0, 1.0, 0.98))
	canvas.draw_polyline(loop, Color(0.68, 0.74, 0.84, 0.95), 1.3, true)

	var title_pos := Vector2(box_x + pad_x, box_y + pad_y + title_sz.y - 3.0)
	canvas.draw_string(font, title_pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, Color(0.12, 0.16, 0.24, 1.0))
	if not subtitle.is_empty():
		var sub_pos := Vector2(box_x + pad_x, title_pos.y + sub_sz.y + line_gap - 1.0)
		canvas.draw_string(font, sub_pos, subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_px, Color(0.42, 0.48, 0.58, 1.0))
	return rect


static func draw_floating_rotate_button(
	canvas: CanvasItem,
	callout_rect: Rect2,
	canvas_size: Vector2 = Vector2.ZERO,
	hovered: bool = false,
	pressed: bool = false
) -> Rect2:
	if callout_rect.size == Vector2.ZERO:
		return Rect2()
	var r := 18.0
	var gap := 8.0
	var btn_center := Vector2(
		callout_rect.position.x + callout_rect.size.x + gap + r,
		callout_rect.get_center().y
	)
	if canvas_size != Vector2.ZERO:
		if btn_center.x + r > canvas_size.x - 8.0:
			btn_center.x = callout_rect.position.x - gap - r
		btn_center.x = clampf(btn_center.x, r + 8.0, maxf(r + 8.0, canvas_size.x - r - 8.0))
		btn_center.y = clampf(btn_center.y, r + 8.0, maxf(r + 8.0, canvas_size.y - r - 8.0))

	var bg_col := Color(1.0, 1.0, 1.0, 0.98)
	if pressed:
		bg_col = Color(0.88, 0.94, 1.0, 0.99)
	elif hovered:
		bg_col = Color(0.95, 0.98, 1.0, 0.99)

	var border_col := Color(0.22, 0.46, 0.88, 0.98) if (hovered or pressed) else Color(0.68, 0.74, 0.84, 0.95)
	var icon_col := Color(0.16, 0.36, 0.78, 1.0) if (hovered or pressed) else Color(0.16, 0.22, 0.32, 1.0)

	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	canvas.draw_circle(btn_center + Vector2(0.0, 2.5), r, Color(0.06, 0.10, 0.18, 0.17))
	canvas.draw_circle(btn_center, r, bg_col)
	canvas.draw_arc(btn_center, r, 0.0, TAU, 32, border_col, 1.5, true)

	var ar := 8.2
	var start_ang := deg_to_rad(45.0)
	var end_ang := deg_to_rad(315.0)
	canvas.draw_arc(btn_center, ar, start_ang, end_ang, 22, icon_col, 2.3, true)

	var end_pt := btn_center + Vector2(cos(end_ang), sin(end_ang)) * ar
	var tangent := Vector2(-sin(end_ang), cos(end_ang))
	var normal := Vector2(cos(end_ang), sin(end_ang))
	var arrow_pts := PackedVector2Array([
		end_pt + tangent * 4.2,
		end_pt - tangent * 1.4 + normal * 4.0,
		end_pt - tangent * 1.4 - normal * 4.0,
	])
	canvas.draw_colored_polygon(arrow_pts, icon_col)

	var hit_r := r + 6.0
	return Rect2(btn_center - Vector2(hit_r, hit_r), Vector2(hit_r * 2.0, hit_r * 2.0))
