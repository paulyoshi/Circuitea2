class_name SchematicView
extends Control

signal pin_hovered(comp_id: String, pin_id: String, net_id: String)
signal component_selected(comp_id: String)
signal circuit_modified

const LOGICAL_RECT := Rect2(20.0, 40.0, 740.0, 420.0)
const GRID_STEP: float = 20.0

var circuit: CircuitData = null
var eval_result: Dictionary = {}

var active_tool: String = "select" # select, inspect, wire, battery, resistor, led, seven_seg, delete
var placement_rot: int = 0
var wire_elbow: int = 0
var wire_color: Color = CircuitData.COLOR_INK

var hovered_pin: Dictionary = {} # {comp_id, pin_id, pos, net_id}
var hovered_grid: Vector2 = Vector2.ZERO
var hovered_net_id: String = ""
var selected_comp_id: String = ""
var wire_start_pt: Vector2 = Vector2(-9999, -9999)

var _dragging_comp_id: String = ""
var _drag_offset: Vector2 = Vector2.ZERO
var _drag_changed: bool = false
var _pulse_time: float = 0.0
var _static_layer: Control = null
var _pulse_layer: Control = null
var _last_size: Vector2 = Vector2.ZERO
var _last_zoom: float = 1.0
var _last_pan: Vector2 = Vector2.ZERO

var _zoom_level: float = 1.0
var _pan_offset: Vector2 = Vector2.ZERO
var _is_panning: bool = false
const MIN_ZOOM: float = 0.45
const MAX_ZOOM: float = 3.5
const ZOOM_STEP: float = 1.15

@onready var click_sfx: AudioStreamPlayer = $ClickSfx
@onready var snap_sfx: AudioStreamPlayer = $SnapSfx


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	clip_contents = true

	_static_layer = Control.new()
	_static_layer.name = "StaticGridLayer"
	_static_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_static_layer.show_behind_parent = true
	_static_layer.clip_contents = true
	_static_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_static_layer.draw.connect(_draw_static_layer)
	add_child(_static_layer)
	move_child(_static_layer, 0)

	_pulse_layer = Control.new()
	_pulse_layer.name = "PulseGlowLayer"
	_pulse_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pulse_layer.show_behind_parent = true
	_pulse_layer.clip_contents = true
	_pulse_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pulse_layer.draw.connect(_draw_pulse_layer)
	add_child(_pulse_layer)
	move_child(_pulse_layer, 1)

	resized.connect(func():
		if _static_layer != null:
			_static_layer.queue_redraw()
		if _pulse_layer != null:
			_pulse_layer.queue_redraw()
	)
	set_process(true)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _pulse_layer == null:
		return
	if not eval_result.get("lit_leds", []).is_empty():
		_pulse_time += delta
		_pulse_layer.self_modulate.a = 0.70 + 0.30 * sin(_pulse_time * 6.5)


func set_circuit(data: CircuitData) -> void:
	circuit = data
	refresh_evaluation()


func refresh_evaluation() -> void:
	if circuit == null:
		eval_result = {}
	else:
		eval_result = circuit.evaluate_topology()
	queue_redraw()


func set_tool(tool_name: String) -> void:
	if tool_name == "inspect":
		tool_name = "select"
	active_tool = tool_name
	wire_start_pt = Vector2(-9999, -9999)
	_dragging_comp_id = ""
	queue_redraw()


func rotate_placement() -> void:
	if not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id) and active_tool in ["select", "inspect"]:
		var meta: Dictionary = circuit.components[selected_comp_id]["meta"]
		meta["sch_rot"] = (int(meta.get("sch_rot", 0)) + 90) % 360
		circuit.rebuild_nets_from_schematic()
		refresh_evaluation()
		circuit_modified.emit()
	else:
		placement_rot = (placement_rot + 90) % 360
		wire_elbow = (wire_elbow + 1) % 2
		queue_redraw()


func _get_base_transform() -> Dictionary:
	var sx := maxf(0.1, size.x / LOGICAL_RECT.size.x)
	var sy := maxf(0.1, size.y / LOGICAL_RECT.size.y)
	var base_s := minf(sx, sy)
	var draw_w := LOGICAL_RECT.size.x * base_s
	var draw_h := LOGICAL_RECT.size.y * base_s
	var ox := (size.x - draw_w) * 0.5 - LOGICAL_RECT.position.x * base_s
	var oy := (size.y - draw_h) * 0.5 - LOGICAL_RECT.position.y * base_s
	return {"scale": base_s, "offset": Vector2(ox, oy)}


func _get_transform_params() -> Dictionary:
	var base := _get_base_transform()
	var base_s: float = base["scale"]
	var base_off: Vector2 = base["offset"]
	var s := base_s * _zoom_level
	var off := base_off * _zoom_level + _pan_offset
	return {"scale": s, "offset": off}


func reset_view_transform() -> void:
	_zoom_level = 1.0
	_pan_offset = Vector2.ZERO
	if _static_layer != null:
		_static_layer.queue_redraw()
	if _pulse_layer != null:
		_pulse_layer.queue_redraw()
	queue_redraw()


func _zoom_at_point(local_pt: Vector2, factor: float) -> void:
	var new_zoom := clampf(_zoom_level * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(new_zoom, _zoom_level):
		return
	var ratio := new_zoom / _zoom_level
	_pan_offset = local_pt * (1.0 - ratio) + _pan_offset * ratio
	_zoom_level = new_zoom
	if _static_layer != null:
		_static_layer.queue_redraw()
	if _pulse_layer != null:
		_pulse_layer.queue_redraw()
	queue_redraw()


func _local_to_sch(p: Vector2) -> Vector2:
	var tp := _get_transform_params()
	return (p - Vector2(tp["offset"])) / float(tp["scale"])


func _snap(p: Vector2) -> Vector2:
	return Vector2(roundf(p.x / GRID_STEP) * GRID_STEP, roundf(p.y / GRID_STEP) * GRID_STEP)


func _draw_static_layer() -> void:
	var tp := _get_transform_params()
	var s: float = tp["scale"]
	var off: Vector2 = tp["offset"]

	# Engineering notebook light canvas + grid
	_static_layer.draw_rect(Rect2(Vector2.ZERO, size), CircuitData.COLOR_BG)
	var step := GRID_STEP * s
	if step >= 8.0:
		var x0 := fposmod(off.x, step)
		var y0 := fposmod(off.y, step)
		var r := maxf(0.9, 1.1 * s)
		var d := r * 2.0
		var dot_col := Color(0.82, 0.85, 0.90, 0.85)
		var y := y0
		while y < size.y:
			var x := x0
			while x < size.x:
				_static_layer.draw_rect(Rect2(x - r, y - r, d, d), dot_col)
				x += step
			y += step

	_static_layer.draw_set_transform(off, 0.0, Vector2(s, s))
	_static_layer.draw_rect(LOGICAL_RECT, Color(0.86, 0.88, 0.92, 0.6), false, 1.5)
	_static_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_pulse_layer() -> void:
	if circuit == null:
		return
	var tp := _get_transform_params()
	var s: float = tp["scale"]
	var off: Vector2 = tp["offset"]
	_pulse_layer.draw_set_transform(off, 0.0, Vector2(s, s))

	var lit_leds: Array = eval_result.get("lit_leds", [])
	for cid in lit_leds:
		if not circuit.components.has(cid):
			continue
		var comp: Dictionary = circuit.components[cid]
		var pos: Vector2 = comp["meta"].get("sch_pos", Vector2(300, 240))
		var lc_name: String = comp["meta"].get("led_color", "red")
		var base_col: Color = CircuitData.LED_COLORS.get(lc_name, CircuitData.LED_COLORS["red"])
		_pulse_layer.draw_circle(pos, 26.0, Color(base_col.r, base_col.g, base_col.b, 0.30))
		_pulse_layer.draw_circle(pos, 17.0, Color(base_col.r, base_col.g, base_col.b, 0.42))

	_pulse_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw() -> void:
	if _static_layer != null and (_last_size != size or _last_zoom != _zoom_level or _last_pan != _pan_offset):
		_last_size = size
		_last_zoom = _zoom_level
		_last_pan = _pan_offset
		_static_layer.queue_redraw()
	if _pulse_layer != null:
		_pulse_layer.queue_redraw()

	var tp := _get_transform_params()
	var s: float = tp["scale"]
	var off: Vector2 = tp["offset"]

	draw_set_transform(off, 0.0, Vector2(s, s))

	if circuit != null:
		_draw_wires()
		_draw_junctions()
		_draw_components()
		_draw_nodes()

	_draw_tool_preview()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_wires() -> void:
	for w in circuit.sch_wires:
		var pts_raw: Array = w.get("points", [])
		if pts_raw.size() < 2:
			continue
		var pts := PackedVector2Array()
		for p in pts_raw:
			pts.append(Vector2(p))
		var col: Color = w.get("color", CircuitData.COLOR_INK)
		var is_hl := false
		if not hovered_net_id.is_empty():
			is_hl = _wire_belongs_to_net(pts, hovered_net_id)
		if is_hl:
			draw_polyline(pts, CircuitData.COLOR_FIECHAN, 6.5, true)
		draw_polyline(pts, col, 2.8, true)


func _wire_belongs_to_net(pts: PackedVector2Array, net_id: String) -> bool:
	if not circuit.nets.has(net_id):
		return false
	for r in circuit.nets[net_id]:
		var ppos := circuit.get_schematic_pin_pos(r["comp_id"], r["pin_id"])
		for j in range(pts.size() - 1):
			if CircuitData._point_on_segment(ppos, pts[j], pts[j + 1], 4.0):
				return true
	return false


func _draw_junctions() -> void:
	for jpt in circuit.sch_junctions:
		draw_circle(jpt, 4.4, CircuitData.COLOR_INK)


func _draw_nodes() -> void:
	if circuit == null:
		return
	var font := ThemeDB.fallback_font
	var pulse := 0.75 + 0.25 * sin(_pulse_time * 6.0)

	for net_id in circuit.nets:
		var refs: Array = circuit.nets[net_id]
		if refs.is_empty():
			continue

		var badge_pos := Vector2.ZERO
		var found_pos := false

		# Preference 1: Junction belonging to net
		for jpt in circuit.sch_junctions:
			for r in refs:
				var ppos := circuit.get_schematic_pin_pos(r["comp_id"], r["pin_id"])
				if jpt.distance_to(ppos) <= 60.0:
					badge_pos = jpt + Vector2(10, -12)
					found_pos = true
					break
			if found_pos:
				break

		# Preference 2: Wire segment belonging to net
		if not found_pos:
			for w in circuit.sch_wires:
				var pts_raw: Array = w.get("points", [])
				if pts_raw.size() >= 2:
					var pts := PackedVector2Array()
					for p in pts_raw:
						pts.append(Vector2(p))
					if _wire_belongs_to_net(pts, net_id):
						var mid_idx := int((pts.size() - 1) / 2)
						var p_mid := (pts[mid_idx] + pts[mid_idx + 1]) * 0.5
						badge_pos = p_mid + Vector2(0, -14)
						found_pos = true
						break

		# Preference 3: Average of connected pin positions
		if not found_pos:
			var avg := Vector2.ZERO
			for r in refs:
				avg += circuit.get_schematic_pin_pos(r["comp_id"], r["pin_id"])
			badge_pos = (avg / float(refs.size())) + Vector2(0, -22)

		var label := ""
		var bg_col := Color(1, 1, 1, 0.95)
		var border_col := CircuitData.COLOR_INK
		var text_col := CircuitData.COLOR_INK

		if net_id == "VCC":
			label = "+5V [VCC]"
			bg_col = Color(1.0, 0.93, 0.93, 0.95)
			border_col = CircuitData.COLOR_VCC
			text_col = CircuitData.COLOR_VCC
		elif net_id == "GND":
			label = "0V [GND]"
			bg_col = Color(0.91, 0.94, 1.0, 0.95)
			border_col = CircuitData.COLOR_GND
			text_col = CircuitData.COLOR_GND
		else:
			var n_short: String = net_id.replace("net_", "N").to_upper()
			label = "Nodo %s" % n_short
			bg_col = Color(0.95, 0.98, 1.0, 0.95)
			border_col = CircuitData.COLOR_FIECHAN
			text_col = Color(0.10, 0.14, 0.22)

		var is_hl: bool = (net_id == hovered_net_id)
		if is_hl:
			border_col = CircuitData.COLOR_FIECHAN
			bg_col = Color(0.85, 0.94, 1.0, 1.0)

		var str_sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		var pad := Vector2(8, 4)
		var box_rect := Rect2(badge_pos - Vector2(str_sz.x * 0.5 + pad.x * 0.5, 12), str_sz + pad)

		# Soft shadow
		draw_rect(Rect2(box_rect.position + Vector2(1.5, 1.5), box_rect.size), Color(0.1, 0.15, 0.2, 0.15))
		# Main badge
		draw_rect(box_rect, bg_col)
		draw_rect(box_rect, border_col, false, 2.2 if is_hl else 1.2)
		draw_string(font, Vector2(box_rect.position.x + pad.x * 0.5, box_rect.position.y + str_sz.y + 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, text_col)

		if is_hl:
			draw_circle(badge_pos + Vector2(0, -2), 3.0 * pulse, CircuitData.COLOR_FIECHAN)


func _draw_components() -> void:
	var lit_leds: Array = eval_result.get("lit_leds", [])
	var over_leds: Array = eval_result.get("overcurrent_leds", [])
	var rev_leds: Array = eval_result.get("reversed_leds", [])
	var lit_segs_map: Dictionary = eval_result.get("lit_segments", {})

	var sorted_cids := circuit.components.keys()
	sorted_cids.sort()
	for cid in sorted_cids:
		var comp: Dictionary = circuit.components[cid]
		var pos: Vector2 = comp["meta"].get("sch_pos", Vector2(300, 240))
		var rot_deg: float = float(comp["meta"].get("sch_rot", 0))
		var is_sel: bool = (cid == selected_comp_id)

		match comp["type"]:
			"battery":
				_draw_sch_battery(cid, comp, pos, rot_deg, is_sel)
			"resistor":
				_draw_sch_resistor(cid, comp, pos, rot_deg, is_sel)
			"led":
				_draw_sch_led(cid, comp, pos, rot_deg, is_sel, cid in lit_leds, cid in over_leds, cid in rev_leds)
			"seven_seg":
				_draw_sch_seven_seg(cid, comp, pos, is_sel, lit_segs_map.get(cid, []))
			"potentiometer":
				_draw_sch_potentiometer(cid, comp, pos, rot_deg, is_sel)
			"lm741":
				_draw_sch_lm741(cid, comp, pos, is_sel)
			"lm324":
				_draw_sch_lm324(cid, comp, pos, is_sel)

		# Pin terminals
		for pin_id in comp["pins"]:
			var ppos := circuit.get_schematic_pin_pos(cid, pin_id)
			var nid := circuit.get_pin_net(cid, pin_id)
			var hl: bool = (not hovered_net_id.is_empty() and nid == hovered_net_id) or (
				not hovered_pin.is_empty() and hovered_pin.get("comp_id", "") == cid and hovered_pin.get("pin_id", "") == pin_id
			)
			if hl:
				draw_circle(ppos, 6.5, CircuitData.COLOR_FIECHAN)
			draw_circle(ppos, 3.2, Color.WHITE)
			draw_circle(ppos, 3.2, CircuitData.COLOR_INK, false, 1.5)


func _rot_pt(local: Vector2, origin: Vector2, rot_deg: float) -> Vector2:
	return origin + local.rotated(deg_to_rad(rot_deg))


func _draw_sch_battery(cid: String, comp: Dictionary, pos: Vector2, rot_deg: float, is_sel: bool) -> void:
	if is_sel:
		var sel_sz := Vector2(88, 60) if int(rot_deg) % 180 != 0 else Vector2(60, 88)
		draw_rect(Rect2(pos - sel_sz * 0.5, sel_sz), CircuitData.COLOR_FIECHAN, false, 2.2)
	var p_top := _rot_pt(Vector2(0, -40), pos, rot_deg)
	var p_bot := _rot_pt(Vector2(0, 40), pos, rot_deg)
	var plate_pos_mid := _rot_pt(Vector2(0, -8), pos, rot_deg)
	var plate_neg_mid := _rot_pt(Vector2(0, 8), pos, rot_deg)

	draw_line(p_top, plate_pos_mid, CircuitData.COLOR_INK, 2.4)
	draw_line(p_bot, plate_neg_mid, CircuitData.COLOR_INK, 2.4)
	# Long thin + plate, short thick - plate
	draw_line(_rot_pt(Vector2(-22, -8), pos, rot_deg), _rot_pt(Vector2(22, -8), pos, rot_deg), CircuitData.COLOR_INK, 2.6)
	draw_line(_rot_pt(Vector2(-11, 8), pos, rot_deg), _rot_pt(Vector2(11, 8), pos, rot_deg), CircuitData.COLOR_INK, 4.8)

	var font := ThemeDB.fallback_font
	draw_string(font, _rot_pt(Vector2(-28, -16), pos, rot_deg), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, CircuitData.COLOR_VCC)
	draw_string(font, _rot_pt(Vector2(-26, 24), pos, rot_deg), "-", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CircuitData.COLOR_GND)
	draw_string(font, pos + Vector2(-46, 4), "%s\n%s" % [cid, comp["value"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CircuitData.COLOR_INK)


func _draw_sch_resistor(cid: String, comp: Dictionary, pos: Vector2, rot_deg: float, is_sel: bool) -> void:
	if is_sel:
		var sel_sz := Vector2(40, 88) if int(rot_deg) % 180 != 0 else Vector2(88, 40)
		draw_rect(Rect2(pos - sel_sz * 0.5, sel_sz), CircuitData.COLOR_FIECHAN, false, 2.2)
	var local_pts := [
		Vector2(-40, 0), Vector2(-24, 0),
		Vector2(-20, -10), Vector2(-12, 10),
		Vector2(-4, -10), Vector2(4, 10),
		Vector2(12, -10), Vector2(20, 10),
		Vector2(24, 0), Vector2(40, 0)
	]
	var pts := PackedVector2Array()
	for lp in local_pts:
		pts.append(_rot_pt(lp, pos, rot_deg))
	draw_polyline(pts, CircuitData.COLOR_INK, 2.5, true)

	var font := ThemeDB.fallback_font
	var lbl_off := Vector2(-20, -16) if int(rot_deg) % 180 == 0 else Vector2(18, 4)
	draw_string(font, pos + lbl_off, "%s %s" % [cid, comp["value"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CircuitData.COLOR_INK)


func _draw_sch_led(cid: String, comp: Dictionary, pos: Vector2, rot_deg: float, is_sel: bool, is_lit: bool, is_over: bool, is_rev: bool) -> void:
	if is_sel:
		var sel_sz := Vector2(48, 88) if int(rot_deg) % 180 != 0 else Vector2(88, 48)
		draw_rect(Rect2(pos - sel_sz * 0.5, sel_sz), CircuitData.COLOR_FIECHAN, false, 2.2)

	var lc_name: String = comp["meta"].get("led_color", "red")
	var base_col: Color = CircuitData.LED_COLORS.get(lc_name, CircuitData.LED_COLORS["red"])

	draw_line(_rot_pt(Vector2(-40, 0), pos, rot_deg), _rot_pt(Vector2(-12, 0), pos, rot_deg), CircuitData.COLOR_INK, 2.4)
	draw_line(_rot_pt(Vector2(12, 0), pos, rot_deg), _rot_pt(Vector2(40, 0), pos, rot_deg), CircuitData.COLOR_INK, 2.4)

	var tri := PackedVector2Array([
		_rot_pt(Vector2(-12, -13), pos, rot_deg),
		_rot_pt(Vector2(-12, 13), pos, rot_deg),
		_rot_pt(Vector2(12, 0), pos, rot_deg),
	])
	draw_colored_polygon(tri, base_col if is_lit else Color(base_col.r, base_col.g, base_col.b, 0.30))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), CircuitData.COLOR_INK, 2.4)
	# Cathode bar
	draw_line(_rot_pt(Vector2(12, -13), pos, rot_deg), _rot_pt(Vector2(12, 13), pos, rot_deg), CircuitData.COLOR_INK, 2.8)

	# Outward light arrows
	var arrow_col := base_col if is_lit else CircuitData.COLOR_INK
	for dy in [-6.0, 2.0]:
		var a0 := _rot_pt(Vector2(-2, -18 + dy), pos, rot_deg)
		var a1 := _rot_pt(Vector2(8, -28 + dy), pos, rot_deg)
		draw_line(a0, a1, arrow_col, 2.0)
		draw_circle(a1, 2.0, arrow_col)

	var font := ThemeDB.fallback_font
	var lbl_off := Vector2(-12, 28) if int(rot_deg) % 180 == 0 else Vector2(20, 4)
	draw_string(font, pos + lbl_off, cid, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CircuitData.COLOR_INK)
	if is_over:
		draw_string(font, pos + lbl_off + Vector2(0, 14), "⚠ Sin R!", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.85, 0.42, 0.0))
	elif is_rev:
		draw_string(font, pos + lbl_off + Vector2(0, 14), "↺ Al revés", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.2, 0.2))


func _draw_sch_seven_seg(cid: String, _comp: Dictionary, pos: Vector2, is_sel: bool, lit_segs: Array) -> void:
	var box := Rect2(pos - Vector2(60, 74), Vector2(120, 148))
	if is_sel:
		draw_rect(box.grow(4), CircuitData.COLOR_FIECHAN, false, 2.6)
	draw_rect(box, Color(0.98, 0.99, 1.0, 1.0))
	draw_rect(box, CircuitData.COLOR_INK, false, 2.4)

	var font := ThemeDB.fallback_font
	draw_string(font, box.position + Vector2(24, -8), "%s (7-Seg)" % cid, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CircuitData.COLOR_INK)

	var offsets := circuit.get_schematic_pin_offsets("seven_seg")
	for pin_id in offsets:
		var off: Vector2 = offsets[pin_id]
		var lbl: String = "COM" if str(pin_id).begins_with("com") else str(pin_id)
		var lx := pos.x + off.x + (8 if off.x < 0 else -32)
		draw_string(font, Vector2(lx, pos.y + off.y + 4), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CircuitData.COLOR_INK)

	# Mini 7-seg indicator inside block
	var cx := pos.x + 8.0
	var cy := pos.y - 6.0
	var sw := 24.0
	var sh := 22.0
	var seg_lines := {
		"a": [Vector2(cx - sw * 0.45, cy - sh), Vector2(cx + sw * 0.45, cy - sh)],
		"b": [Vector2(cx + sw * 0.5, cy - sh * 0.9), Vector2(cx + sw * 0.5, cy - 1.5)],
		"c": [Vector2(cx + sw * 0.5, cy + 1.5), Vector2(cx + sw * 0.5, cy + sh * 0.9)],
		"d": [Vector2(cx - sw * 0.45, cy + sh), Vector2(cx + sw * 0.45, cy + sh)],
		"e": [Vector2(cx - sw * 0.5, cy + 1.5), Vector2(cx - sw * 0.5, cy + sh * 0.9)],
		"f": [Vector2(cx - sw * 0.5, cy - sh * 0.9), Vector2(cx - sw * 0.5, cy - 1.5)],
		"g": [Vector2(cx - sw * 0.45, cy), Vector2(cx + sw * 0.45, cy)],
	}
	for s_name in seg_lines:
		var pts: Array = seg_lines[s_name]
		var on: bool = s_name in lit_segs
		draw_line(pts[0], pts[1], Color(0.95, 0.2, 0.2) if on else Color(0.84, 0.86, 0.90), 4.0 if on else 2.5)


func _draw_sch_potentiometer(cid: String, comp: Dictionary, pos: Vector2, rot_deg: float, is_sel: bool) -> void:
	if is_sel:
		draw_rect(Rect2(pos - Vector2(46, 46), Vector2(92, 72)), CircuitData.COLOR_FIECHAN, false, 2.2)
	var local_pts := [
		Vector2(-40, 0), Vector2(-24, 0),
		Vector2(-20, -10), Vector2(-12, 10),
		Vector2(-4, -10), Vector2(4, 10),
		Vector2(12, -10), Vector2(20, 10),
		Vector2(24, 0), Vector2(40, 0)
	]
	var pts := PackedVector2Array()
	for lp in local_pts:
		pts.append(_rot_pt(lp, pos, rot_deg))
	draw_polyline(pts, CircuitData.COLOR_INK, 2.5, true)
	var w_top := _rot_pt(Vector2(0, -40), pos, rot_deg)
	var w_tip := _rot_pt(Vector2(0, -10), pos, rot_deg)
	draw_line(w_top, w_tip, Color(0.16, 0.46, 0.82), 2.4)
	var arrow := PackedVector2Array([
		w_tip,
		_rot_pt(Vector2(-6, -18), pos, rot_deg),
		_rot_pt(Vector2(6, -18), pos, rot_deg),
	])
	draw_colored_polygon(arrow, Color(0.16, 0.46, 0.82))
	var font := ThemeDB.fallback_font
	draw_string(font, pos + Vector2(-22, 24), "%s %s" % [cid, comp.get("value", "10 kΩ")], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CircuitData.COLOR_INK)


func _draw_sch_lm741(cid: String, _comp: Dictionary, pos: Vector2, is_sel: bool) -> void:
	var box := Rect2(pos - Vector2(60, 52), Vector2(120, 90))
	if is_sel:
		draw_rect(box.grow(4), CircuitData.COLOR_FIECHAN, false, 2.6)
	draw_rect(box, Color(0.98, 0.99, 1.0, 1.0))
	draw_rect(box, CircuitData.COLOR_INK, false, 2.4)

	var font := ThemeDB.fallback_font
	draw_string(font, box.position + Vector2(18, -7), "%s (LM741)" % cid, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CircuitData.COLOR_INK)

	var pin_labels := {
		"p1": "1 N1", "p2": "2 -IN", "p3": "3 +IN", "p4": "4 V-",
		"p8": "NC 8", "p7": "V+ 7", "p6": "OUT 6", "p5": "N2 5",
	}
	var offsets := circuit.get_schematic_pin_offsets("lm741")
	for pin_id in offsets:
		var off: Vector2 = offsets[pin_id]
		var lbl: String = pin_labels.get(pin_id, pin_id)
		var lx := pos.x + off.x + (6 if off.x < 0 else -34)
		draw_string(font, Vector2(lx, pos.y + off.y + 4), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, CircuitData.COLOR_INK)

	var tri := PackedVector2Array([
		pos + Vector2(-14, -22),
		pos + Vector2(-14, 14),
		pos + Vector2(18, -4),
	])
	draw_colored_polygon(tri, Color(0.98, 0.92, 0.80, 0.8))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), CircuitData.COLOR_INK, 1.8)


func _draw_sch_lm324(cid: String, _comp: Dictionary, pos: Vector2, is_sel: bool) -> void:
	var box := Rect2(pos - Vector2(60, 74), Vector2(120, 148))
	if is_sel:
		draw_rect(box.grow(4), CircuitData.COLOR_FIECHAN, false, 2.6)
	draw_rect(box, Color(0.98, 0.99, 1.0, 1.0))
	draw_rect(box, CircuitData.COLOR_INK, false, 2.4)

	var font := ThemeDB.fallback_font
	draw_string(font, box.position + Vector2(18, -7), "%s (LM324)" % cid, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CircuitData.COLOR_INK)

	var pin_labels := {
		"p1": "1 O1", "p2": "2 -1", "p3": "3 +1", "p4": "4 V+", "p5": "5 +2", "p6": "6 -2", "p7": "7 O2",
		"p14": "O4 14", "p13": "-4 13", "p12": "+4 12", "p11": "V- 11", "p10": "+3 10", "p9": "-3 9", "p8": "O3 8",
	}
	var offsets := circuit.get_schematic_pin_offsets("lm324")
	for pin_id in offsets:
		var off: Vector2 = offsets[pin_id]
		var lbl: String = pin_labels.get(pin_id, pin_id)
		var lx := pos.x + off.x + (6 if off.x < 0 else -34)
		draw_string(font, Vector2(lx, pos.y + off.y + 4), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, CircuitData.COLOR_INK)

	draw_string(font, pos + Vector2(-18, 4), "4x OpAmp", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.20, 0.45, 0.72))


func _draw_tool_preview() -> void:
	if active_tool == "wire" and wire_start_pt.x > -1000.0:
		var target: Vector2 = hovered_pin.get("pos", hovered_grid) if not hovered_pin.is_empty() else hovered_grid
		var pts := ProtoLayout.compute_manhattan_path(wire_start_pt, target, wire_elbow, 0.0)
		draw_polyline(pts, Color(0.22, 0.71, 1.0, 0.85), 3.4, true)
		draw_circle(wire_start_pt, 5.0, CircuitData.COLOR_FIECHAN)
		draw_circle(target, 5.0, CircuitData.COLOR_FIECHAN)
	elif active_tool in ["battery", "resistor", "led", "seven_seg", "potentiometer", "lm741", "lm324"]:
		draw_rect(Rect2(hovered_grid - Vector2(28, 18), Vector2(56, 36)), Color(0.22, 0.71, 1.0, 0.35), false, 2.0)
		draw_circle(hovered_grid, 4.0, CircuitData.COLOR_FIECHAN)


func _find_pin_near(spos: Vector2, max_dist: float = 13.0) -> Dictionary:
	if circuit == null:
		return {}
	var best := {}
	var best_d2 := max_dist * max_dist
	for cid in circuit.components:
		for pin_id in circuit.components[cid]["pins"]:
			var ppos := circuit.get_schematic_pin_pos(cid, pin_id)
			var d2 := spos.distance_squared_to(ppos)
			if d2 <= best_d2:
				best_d2 = d2
				best = {
					"comp_id": cid,
					"pin_id": pin_id,
					"pos": ppos,
					"net_id": circuit.get_pin_net(cid, pin_id),
				}
	return best


func _find_component_at(spos: Vector2) -> String:
	if circuit == null:
		return ""
	# Check pin terminals first so clicking right on a pin selects its component
	var hp := _find_pin_near(spos, 16.0)
	if not hp.is_empty():
		return hp.get("comp_id", "")

	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		var pos: Vector2 = comp["meta"].get("sch_pos", Vector2.ZERO)
		if comp["type"] in ["seven_seg", "lm324"]:
			var box := Rect2(pos - Vector2(65, 80), Vector2(130, 160))
			if box.has_point(spos):
				return cid
		elif comp["type"] == "lm741":
			var box := Rect2(pos - Vector2(65, 56), Vector2(130, 100))
			if box.has_point(spos):
				return cid
		elif spos.distance_to(pos) <= 46.0:
			return cid
	return ""


func _find_wire_near(spos: Vector2) -> int:
	if circuit == null:
		return -1
	for i in range(circuit.sch_wires.size()):
		var pts: Array = circuit.sch_wires[i].get("points", [])
		for j in range(pts.size() - 1):
			if CircuitData._point_on_segment(spos, Vector2(pts[j]), Vector2(pts[j + 1]), 7.0):
				return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMagnifyGesture:
		_zoom_at_point(event.position, event.factor)
		accept_event()
		return
	elif event is InputEventPanGesture:
		_pan_offset -= event.delta * 16.0
		queue_redraw()
		accept_event()
		return

	if event is InputEventMouseMotion:
		if _is_panning:
			_pan_offset += event.relative
			mouse_default_cursor_shape = Control.CURSOR_DRAG
			queue_redraw()
			return

		var spos := _local_to_sch(event.position)
		hovered_grid = _snap(spos)
		if not _dragging_comp_id.is_empty() and circuit != null and circuit.components.has(_dragging_comp_id):
			var new_pos := _snap(spos - _drag_offset)
			new_pos.x = clampf(new_pos.x, LOGICAL_RECT.position.x + 30.0, LOGICAL_RECT.end.x - 30.0)
			new_pos.y = clampf(new_pos.y, LOGICAL_RECT.position.y + 30.0, LOGICAL_RECT.end.y - 30.0)
			var old_pos: Vector2 = circuit.components[_dragging_comp_id]["meta"].get("sch_pos", Vector2.ZERO)
			if new_pos != old_pos:
				circuit.components[_dragging_comp_id]["meta"]["sch_pos"] = new_pos
				_drag_changed = true
				circuit.rebuild_nets_from_schematic()
				refresh_evaluation()
				queue_redraw()
			return

		if active_tool in ["select", "inspect"]:
			var hit_cid := _find_component_at(spos)
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not hit_cid.is_empty() else Control.CURSOR_ARROW
		else:
			mouse_default_cursor_shape = Control.CURSOR_CROSS if active_tool == "wire" else Control.CURSOR_ARROW

		var hp := _find_pin_near(spos)
		var new_net := ""
		if not hp.is_empty():
			new_net = hp.get("net_id", "")
			pin_hovered.emit(hp["comp_id"], hp["pin_id"], new_net)
		else:
			var wi := _find_wire_near(spos)
			if wi != -1 and circuit != null:
				var pts: Array = circuit.sch_wires[wi].get("points", [])
				for nid in circuit.nets:
					if _wire_belongs_to_net(PackedVector2Array(pts), nid):
						new_net = nid
						break
		hovered_pin = hp
		hovered_net_id = new_net
		queue_redraw()

	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			if event.pressed:
				grab_focus()
				if event.double_click:
					reset_view_transform()
					_is_panning = false
				else:
					_is_panning = true
					mouse_default_cursor_shape = Control.CURSOR_DRAG
			else:
				_is_panning = false
				mouse_default_cursor_shape = Control.CURSOR_ARROW
			accept_event()
			return

		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			var step := pow(ZOOM_STEP, event.factor if event.factor > 0.0 else 1.0)
			_zoom_at_point(event.position, step)
			accept_event()
			return
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var step := pow(ZOOM_STEP, event.factor if event.factor > 0.0 else 1.0)
			_zoom_at_point(event.position, 1.0 / step)
			accept_event()
			return

		var spos := _local_to_sch(event.position)
		if not event.pressed:
			if not _dragging_comp_id.is_empty():
				var changed := _drag_changed
				_dragging_comp_id = ""
				_drag_changed = false
				if changed:
					circuit_modified.emit()
			return

		grab_focus()
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if wire_start_pt.x > -1000.0:
				wire_start_pt = Vector2(-9999, -9999)
				queue_redraw()
				return
			_delete_at(spos)
			return

		if event.button_index != MOUSE_BUTTON_LEFT:
			return

		if active_tool == "delete":
			_delete_at(spos)
			return

		if active_tool in ["select", "inspect"]:
			var cid := _find_component_at(spos)
			selected_comp_id = cid
			component_selected.emit(cid)
			if not cid.is_empty():
				_dragging_comp_id = cid
				_drag_offset = spos - Vector2(circuit.components[cid]["meta"].get("sch_pos", spos))
				_play_click()
			queue_redraw()
			return

		if active_tool == "wire":
			var pt: Vector2 = hovered_pin.get("pos", _snap(spos)) if not hovered_pin.is_empty() else _snap(spos)
			if wire_start_pt.x < -1000.0:
				wire_start_pt = pt
				_play_click()
				queue_redraw()
			elif pt.distance_to(wire_start_pt) > 2.0:
				var pts := ProtoLayout.compute_manhattan_path(wire_start_pt, pt, wire_elbow, 0.0)
				circuit.add_sch_wire(Array(pts), wire_color)
				circuit.rebuild_nets_from_schematic()
				wire_start_pt = Vector2(-9999, -9999)
				_play_snap()
				refresh_evaluation()
				circuit_modified.emit()
			return

		if active_tool in ["battery", "resistor", "led", "seven_seg", "potentiometer", "lm741", "lm324"]:
			var snap_pos := _snap(spos)
			var cid := circuit.add_component(active_tool, "", "", {"sch_pos": snap_pos, "sch_rot": placement_rot})
			circuit.rebuild_nets_from_schematic()
			selected_comp_id = cid
			component_selected.emit(cid)
			_play_snap()
			refresh_evaluation()
			circuit_modified.emit()


func _delete_at(spos: Vector2) -> void:
	if circuit == null:
		return
	var cid := _find_component_at(spos)
	if not cid.is_empty():
		circuit.remove_component(cid)
		if selected_comp_id == cid:
			selected_comp_id = ""
			component_selected.emit("")
		circuit.rebuild_nets_from_schematic()
		_play_click()
		refresh_evaluation()
		circuit_modified.emit()
		return
	var wi := _find_wire_near(spos)
	if wi != -1:
		circuit.sch_wires.remove_at(wi)
		circuit.rebuild_nets_from_schematic()
		_play_click()
		refresh_evaluation()
		circuit_modified.emit()


func delete_selected() -> void:
	if not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id):
		circuit.remove_component(selected_comp_id)
		selected_comp_id = ""
		component_selected.emit("")
		circuit.rebuild_nets_from_schematic()
		_play_click()
		refresh_evaluation()
		circuit_modified.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE and active_tool == "wire" and wire_start_pt.x > -1000.0:
			wire_elbow = (wire_elbow + 1) % 2
			queue_redraw()
			get_viewport().set_input_as_handled()


func _play_click() -> void:
	if click_sfx and click_sfx.stream:
		click_sfx.play()


func _play_snap() -> void:
	if snap_sfx and snap_sfx.stream:
		snap_sfx.play()
