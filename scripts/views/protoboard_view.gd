class_name ProtoboardView
extends Control

signal hole_hovered(hole_id: String, bus_id: String, net_id: String)
signal hole_clicked(hole_id: String, bus_id: String, net_id: String)
signal component_selected(comp_id: String)
signal circuit_modified
signal guide_item_clicked(item_key: String, info_text: String)
signal guide_item_hovered(item_key: String, info_text: String)

const LOGICAL_RECT := Rect2(-104.0, -18.0, 1672.0, 502.0)
const BENCH_RECT := Rect2(0.0, 422.0, ProtoLayout.BOARD_WIDTH, 56.0)
const DEFAULT_SPAN := 4

var circuit: CircuitData = null
var eval_result: Dictionary = {}
var bus_net_map: Dictionary = {}

var active_tool: String = "select" # select, inspect, wire, resistor, led, battery, seven_seg, delete
var placement_rot: int = 0 # 0: horiz (+4 cols), 1: vert across trench/cols, 2: horiz (-4 cols)
var wire_color: Color = Color(0.22, 0.71, 1.0, 1.0)
var wire_elbow: int = 0

var hovered_hole: String = ""
var selected_hole: String = ""
var selected_bus: String = ""
var selected_comp_id: String = ""
var selected_wire_idx: int = -1
var hovered_comp_id: String = ""
var wire_start_hole: String = ""
var highlight_bus_override: String = ""
var show_internal_bars: bool = false

var guide_mode: bool = false
var guide_built_items: Dictionary = {}
var guide_focus_item: String = ""
var _current_guide_key: String = ""

var _dragging_comp_id: String = ""
var _dragging_pin_name: String = ""
var _drag_anchor_hole: String = ""
var _drag_orig_pins: Dictionary = {}
var _dragging_wire_idx: int = -1
var _dragging_wire_end: String = ""
var _drag_changed: bool = false
var _pulse_time: float = 0.0
var _static_layer: Control = null
var _pulse_layer: Control = null
var _last_size: Vector2 = Vector2.ZERO
var _last_show_bars: bool = false
var _last_zoom: float = 1.0
var _last_pan: Vector2 = Vector2.ZERO
var _bus_holes_cache: Dictionary = {}

var _zoom_level: float = 1.0
var _pan_offset: Vector2 = Vector2.ZERO
var _is_panning: bool = false
var _active_touches: Dictionary = {}
var _pinch_active: bool = false
var _suppress_mouse_until_release: bool = false
var _last_pinch_dist: float = 0.0
var _last_pinch_center: Vector2 = Vector2.ZERO
var _pending_hole_pan: bool = false
var _pending_pan_start: Vector2 = Vector2.ZERO
var _pending_hole_id: String = ""
const MIN_ZOOM: float = 0.45
const MAX_ZOOM: float = 3.5
const ZOOM_STEP: float = 1.15

@onready var click_sfx: AudioStreamPlayer = $ClickSfx
@onready var snap_sfx: AudioStreamPlayer = $SnapSfx


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	clip_contents = true

	for hid in ProtoLayout.get_all_hole_ids():
		var bid := ProtoLayout.get_bus_id(hid)
		if not _bus_holes_cache.has(bid):
			_bus_holes_cache[bid] = []
		_bus_holes_cache[bid].append(hid)

	_static_layer = Control.new()
	_static_layer.name = "StaticBoardLayer"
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
	var has_pulse: bool = (
		not eval_result.get("lit_leds", []).is_empty()
		or not highlight_bus_override.is_empty()
		or not selected_bus.is_empty()
		or not hovered_hole.is_empty()
		or selected_wire_idx != -1
	)
	if has_pulse:
		_pulse_time += delta
		_pulse_layer.self_modulate.a = 0.68 + 0.32 * sin(_pulse_time * 6.5)


func set_circuit(data: CircuitData) -> void:
	circuit = data
	refresh_evaluation()


func refresh_evaluation() -> void:
	if circuit == null:
		eval_result = {}
		bus_net_map = {}
	else:
		eval_result = circuit.evaluate_topology()
		bus_net_map = circuit.get_bus_net_map()
	queue_redraw()


func set_tool(tool_name: String) -> void:
	active_tool = tool_name
	wire_start_hole = ""
	_dragging_comp_id = ""
	_dragging_pin_name = ""
	_dragging_wire_idx = -1
	_dragging_wire_end = ""
	queue_redraw()


func rotate_placement() -> void:
	if not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id) and (active_tool == "select" or active_tool == "inspect"):
		var comp: Dictionary = circuit.components[selected_comp_id]
		var pp: Dictionary = comp["meta"].get("proto_pins", {})
		if comp["type"] in ["resistor", "led"] and comp["pins"].size() >= 2:
			var p1_name: String = comp["pins"][0]
			var p2_name: String = comp["pins"][1]
			var h1: String = pp.get(p1_name, "")
			var h2: String = pp.get(p2_name, "")
			if not h1.is_empty() and not h2.is_empty():
				var info1 := ProtoLayout.parse_hole(h1)
				var info2 := ProtoLayout.parse_hole(h2)
				if info1.get("kind", "") == "strip" and info2.get("kind", "") == "strip":
					var c1: int = info1["col"]
					var r1: String = info1["row"]
					var c2: int = info2["col"]
					var r2: String = info2["row"]
					var span := absi(c2 - c1)
					if span == 0:
						span = DEFAULT_SPAN if comp["type"] == "resistor" else 3
					if r1 == r2 and c2 > c1: # horizontal + -> vertical across trench
						var new_r2 := "F" if r1 in ProtoLayout.STRIP_TOP_ROWS else "D"
						pp[p2_name] = ProtoLayout.make_strip_hole(c1, new_r2)
					elif r1 != r2: # vertical -> horizontal -
						var new_c2 := clampi(c1 - span, 1, ProtoLayout.NUM_COLS)
						pp[p2_name] = ProtoLayout.make_strip_hole(new_c2, r1)
					else: # horizontal - -> horizontal +
						var new_c2 := clampi(c1 + span, 1, ProtoLayout.NUM_COLS)
						pp[p2_name] = ProtoLayout.make_strip_hole(new_c2, r1)
				else:
					pp[p1_name] = h2
					pp[p2_name] = h1
				circuit.rebuild_nets_from_proto()
				refresh_evaluation()
				circuit_modified.emit()
				queue_redraw()
				return
	elif selected_wire_idx != -1 and circuit != null and selected_wire_idx < circuit.proto_wires.size():
		var w: Dictionary = circuit.proto_wires[selected_wire_idx]
		w["elbow"] = (int(w.get("elbow", 0)) + 1) % 3
		circuit.rebuild_nets_from_proto()
		refresh_evaluation()
		circuit_modified.emit()
		queue_redraw()
		return
	placement_rot = (placement_rot + 1) % 3
	wire_elbow = (wire_elbow + 1) % 3
	queue_redraw()


func set_highlight_bus(bus_id: String) -> void:
	if highlight_bus_override == bus_id:
		return
	highlight_bus_override = bus_id
	queue_redraw()


func set_guide_mode(enabled: bool) -> void:
	guide_mode = enabled
	guide_focus_item = ""
	if enabled:
		focus_next_guide_item()
	else:
		queue_redraw()


func reset_guide() -> void:
	guide_built_items.clear()
	guide_focus_item = ""
	if guide_mode:
		focus_next_guide_item()
	else:
		queue_redraw()


func mark_all_guide() -> void:
	if circuit == null:
		return
	for cid in circuit.components:
		guide_built_items["comp:%s" % cid] = true
	for i in range(circuit.proto_wires.size()):
		guide_built_items["wire:%d" % i] = true
	guide_focus_item = ""
	queue_redraw()


func get_guide_order() -> Array[String]:
	var order: Array[String] = []
	if circuit == null:
		return order
	# Orden lógico para armar en protoboard física: 1) Batería, 2) ICs y Pots, 3) Resistencias y Caps, 4) LEDs, 5) Cables
	var type_prio := {"battery": 0, "lm324": 1, "lm741": 1, "potentiometer": 2, "resistor": 3, "capacitor": 4, "led": 5, "seven_seg": 6}
	var cids := circuit.components.keys()
	cids.sort_custom(func(a, b):
		var pa: int = type_prio.get(circuit.components[a]["type"], 9)
		var pb: int = type_prio.get(circuit.components[b]["type"], 9)
		if pa != pb:
			return pa < pb
		return str(a) < str(b)
	)
	for cid in cids:
		order.append("comp:%s" % cid)
	# Cables: primero alimentación/puentes (final del array) o en orden inverso a los verdes
	for i in range(circuit.proto_wires.size() - 1, -1, -1):
		order.append("wire:%d" % i)
	return order


func get_guide_progress() -> Vector2i:
	var order := get_guide_order()
	var done := 0
	for k in order:
		if guide_built_items.get(k, false):
			done += 1
	return Vector2i(done, order.size())


func focus_next_guide_item() -> Dictionary:
	var order := get_guide_order()
	for k in order:
		if not guide_built_items.get(k, false):
			guide_focus_item = k
			queue_redraw()
			return {"key": k, "info": describe_guide_item(k)}
	guide_focus_item = ""
	queue_redraw()
	return {"key": "", "info": "¡Completaste todos los elementos del circuito!"}


func advance_and_mark_current_guide_item() -> Dictionary:
	if guide_focus_item.is_empty():
		return focus_next_guide_item()
	if not guide_built_items.get(guide_focus_item, false):
		guide_built_items[guide_focus_item] = true
		_play_snap()
	return focus_next_guide_item()


func describe_guide_item(key: String) -> String:
	if circuit == null or key.is_empty():
		return ""
	if key.begins_with("comp:"):
		var cid := key.substr(5)
		if not circuit.components.has(cid):
			return ""
		var comp: Dictionary = circuit.components[cid]
		var pp: Dictionary = comp["meta"].get("proto_pins", {})
		var t: String = comp["type"]
		if t == "lm324":
			return "Integrado [b]%s (LM324)[/b]: Pin 1 en %s hasta Pin 7 en %s (arriba Pin 8–14)." % [cid, ProtoLayout.format_hole_label(pp.get("p1", "")), ProtoLayout.format_hole_label(pp.get("p7", ""))]
		elif t == "lm741":
			return "Integrado [b]%s (LM741)[/b]: Pin 1 en %s hasta Pin 4 en %s (arriba Pin 5–8)." % [cid, ProtoLayout.format_hole_label(pp.get("p1", "")), ProtoLayout.format_hole_label(pp.get("p4", ""))]
		elif t == "potentiometer":
			return "Potenciómetro [b]%s (%s)[/b]: Izq %s | Centro %s | Der %s." % [cid, comp.get("value", ""), ProtoLayout.format_hole_label(pp.get("left", "")), ProtoLayout.format_hole_label(pp.get("wiper", "")), ProtoLayout.format_hole_label(pp.get("right", ""))]
		elif t == "led":
			return "LED [b]%s (%s)[/b]: Ánodo (+) en %s ➔ Cátodo (-) en %s." % [cid, comp.get("value", ""), ProtoLayout.format_hole_label(pp.get("anode", "")), ProtoLayout.format_hole_label(pp.get("cathode", ""))]
		elif t == "battery":
			return "Fuente [b]%s (%s)[/b]: + en %s | - en %s." % [cid, comp.get("value", ""), ProtoLayout.format_hole_label(pp.get("pos", "")), ProtoLayout.format_hole_label(pp.get("neg", ""))]
		else:
			return "%s [b]%s (%s)[/b]: %s ➔ %s." % [t.capitalize(), cid, comp.get("value", ""), ProtoLayout.format_hole_label(pp.get("a", "")), ProtoLayout.format_hole_label(pp.get("b", ""))]
	elif key.begins_with("wire:"):
		var idx := int(key.substr(5))
		if idx >= 0 and idx < circuit.proto_wires.size():
			var w: Dictionary = circuit.proto_wires[idx]
			var c_name := "Cable rojo" if w.get("color", Color.RED).r > 0.5 else "Cable negro"
			return "[b]%s #%d[/b]: de [b]%s[/b] ➔ [b]%s[/b]." % [c_name, idx + 1, ProtoLayout.format_hole_label(w["from"]), ProtoLayout.format_hole_label(w["to"])]
	return ""


func _is_guide_visible(key: String) -> bool:
	if not guide_mode:
		return true
	if guide_built_items.get(key, false):
		return true
	if guide_focus_item.is_empty():
		return true
	return guide_focus_item == key


func _gcol(c: Color) -> Color:
	if not guide_mode or _current_guide_key.is_empty():
		return c
	if guide_built_items.get(_current_guide_key, false):
		return c
	if guide_focus_item == _current_guide_key:
		return c.lerp(Color(0.20, 0.82, 1.0, 1.0), 0.45)
	return Color(0.22, 0.71, 1.0, 0.25)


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


func _redraw_all() -> void:
	if _static_layer != null:
		_static_layer.queue_redraw()
	if _pulse_layer != null:
		_pulse_layer.queue_redraw()
	queue_redraw()


func reset_view_transform() -> void:
	_zoom_level = 1.0
	_pan_offset = Vector2.ZERO
	_redraw_all()


func _zoom_at_point(local_pt: Vector2, factor: float) -> void:
	var new_zoom := clampf(_zoom_level * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(new_zoom, _zoom_level):
		return
	var ratio := new_zoom / _zoom_level
	_pan_offset = local_pt * (1.0 - ratio) + _pan_offset * ratio
	_zoom_level = new_zoom
	_redraw_all()


func _board_to_local(p: Vector2) -> Vector2:
	var tp := _get_transform_params()
	return p * float(tp["scale"]) + Vector2(tp["offset"])


func _local_to_board(p: Vector2) -> Vector2:
	var tp := _get_transform_params()
	return (p - Vector2(tp["offset"])) / float(tp["scale"])


func _get_active_highlight_buses() -> Dictionary:
	var result: Dictionary = {}
	var target_buses: Array[String] = []

	if not hovered_hole.is_empty():
		target_buses.append(ProtoLayout.get_bus_id(hovered_hole))
	if not selected_bus.is_empty():
		target_buses.append(selected_bus)
	if not highlight_bus_override.is_empty():
		target_buses.append(highlight_bus_override)
	if not wire_start_hole.is_empty():
		target_buses.append(ProtoLayout.get_bus_id(wire_start_hole))

	for b in target_buses:
		if b.is_empty():
			continue
		result[b] = true
		var nid: String = bus_net_map.get(b, "")
		if not nid.is_empty():
			for other_bus in bus_net_map:
				if bus_net_map[other_bus] == nid:
					result[other_bus] = true
	return result


func _draw_static_layer() -> void:
	var tp := _get_transform_params()
	var s: float = tp["scale"]
	var off: Vector2 = tp["offset"]

	# Background dot paper
	_static_layer.draw_rect(Rect2(Vector2.ZERO, size), CircuitData.COLOR_BG)
	var dot_step := 24.0 * s
	if dot_step >= 10.0:
		var start_x := fposmod(off.x, dot_step)
		var start_y := fposmod(off.y, dot_step)
		var r := maxf(1.0, 1.1 * s)
		var d := r * 2.0
		var dot_col := Color(0.84, 0.86, 0.90, 0.8)
		var y := start_y
		while y < size.y:
			var x := start_x
			while x < size.x:
				_static_layer.draw_rect(Rect2(x - r, y - r, d, d), dot_col)
				x += dot_step
			y += dot_step

	_static_layer.draw_set_transform(off, 0.0, Vector2(s, s))

	var board_rect := Rect2(0, 0, ProtoLayout.BOARD_WIDTH, ProtoLayout.BOARD_HEIGHT)
	_static_layer.draw_rect(Rect2(Vector2(6, 7), board_rect.size), Color(0.12, 0.16, 0.24, 0.12))
	_static_layer.draw_rect(board_rect, Color(0.99, 0.99, 0.98, 1.0))
	_static_layer.draw_rect(board_rect, CircuitData.COLOR_INK, false, 2.5)

	# External Workbench Tray below the protoboard for floating/unconnected components
	_static_layer.draw_rect(BENCH_RECT, Color(0.93, 0.95, 0.98, 0.85))
	_static_layer.draw_rect(BENCH_RECT, Color(0.58, 0.64, 0.74, 0.85), false, 1.6)
	var font := ThemeDB.fallback_font
	_static_layer.draw_string(font, BENCH_RECT.position + Vector2(12, 16), "MESA DE TRABAJO (Componentes fuera de la proto / sin conectar)", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.42, 0.48, 0.58))

	_static_layer.draw_line(Vector2(16, 72), Vector2(ProtoLayout.BOARD_WIDTH - 16, 72), Color(0.82, 0.84, 0.88), 1.5)
	_static_layer.draw_line(Vector2(16, 342), Vector2(ProtoLayout.BOARD_WIDTH - 16, 342), Color(0.82, 0.84, 0.88), 1.5)

	_static_layer.draw_line(Vector2(36, 20), Vector2(ProtoLayout.BOARD_WIDTH - 24, 20), Color(0.88, 0.25, 0.25, 0.85), 2.2)
	_static_layer.draw_line(Vector2(36, 67), Vector2(ProtoLayout.BOARD_WIDTH - 24, 67), Color(0.18, 0.44, 0.88, 0.85), 2.2)
	_static_layer.draw_line(Vector2(36, 348), Vector2(ProtoLayout.BOARD_WIDTH - 24, 348), Color(0.88, 0.25, 0.25, 0.85), 2.2)
	_static_layer.draw_line(Vector2(36, 396), Vector2(ProtoLayout.BOARD_WIDTH - 24, 396), Color(0.18, 0.44, 0.88, 0.85), 2.2)

	_static_layer.draw_string(font, Vector2(14, 37), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.86, 0.2, 0.2))
	_static_layer.draw_string(font, Vector2(15, 61), "-", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.16, 0.42, 0.86))
	_static_layer.draw_string(font, Vector2(14, 365), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.86, 0.2, 0.2))
	_static_layer.draw_string(font, Vector2(15, 389), "-", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.16, 0.42, 0.86))

	var trench := Rect2(24, ProtoLayout.TRENCH_TOP_Y, ProtoLayout.BOARD_WIDTH - 48, ProtoLayout.TRENCH_BOT_Y - ProtoLayout.TRENCH_TOP_Y)
	_static_layer.draw_rect(trench, Color(0.90, 0.91, 0.93, 1.0))
	_static_layer.draw_rect(trench, Color(0.70, 0.73, 0.78, 1.0), false, 1.2)

	for i in range(5):
		_static_layer.draw_string(font, Vector2(16, ProtoLayout.STRIP_TOP_Y[i] + 5), ProtoLayout.STRIP_TOP_ROWS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.38, 0.42, 0.50))
		_static_layer.draw_string(font, Vector2(16, ProtoLayout.STRIP_BOT_Y[i] + 5), ProtoLayout.STRIP_BOT_ROWS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.38, 0.42, 0.50))

	for col in range(1, ProtoLayout.NUM_COLS + 1):
		if col == 1 or col % 5 == 0:
			var x := ProtoLayout.BOARD_MARGIN_X + float(col - 1) * ProtoLayout.HOLE_SPACING
			_static_layer.draw_string(font, Vector2(x - 6, 82), str(col), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.40, 0.44, 0.52))
			_static_layer.draw_string(font, Vector2(x - 6, 338), str(col), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.40, 0.44, 0.52))

	if show_internal_bars:
		for bus_id in ProtoLayout.get_all_bus_ids():
			var r := ProtoLayout.get_bus_rect(bus_id)
			_static_layer.draw_rect(r, Color(0.22, 0.71, 1.0, 0.11))
			_static_layer.draw_rect(r, Color(0.22, 0.71, 1.0, 0.28), false, 1.0)

	var outer_col := Color(0.16, 0.19, 0.25, 1.0)
	var inner_col := Color(0.06, 0.08, 0.12, 1.0)
	for hid in ProtoLayout.get_all_hole_ids():
		var pos := ProtoLayout.get_hole_pos(hid)
		_static_layer.draw_rect(Rect2(pos - Vector2(4.5, 4.5), Vector2(9, 9)), outer_col)
		_static_layer.draw_rect(Rect2(pos - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), inner_col)

	_static_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_pulse_layer() -> void:
	var tp := _get_transform_params()
	var s: float = tp["scale"]
	var off: Vector2 = tp["offset"]
	_pulse_layer.draw_set_transform(off, 0.0, Vector2(s, s))

	var hl_buses := _get_active_highlight_buses()
	for bus_id in hl_buses:
		var r := ProtoLayout.get_bus_rect(bus_id)
		if r.size != Vector2.ZERO:
			_pulse_layer.draw_rect(r, Color(0.22, 0.71, 1.0, 0.28))

	if circuit != null:
		if selected_wire_idx >= 0 and selected_wire_idx < circuit.proto_wires.size():
			var w: Dictionary = circuit.proto_wires[selected_wire_idx]
			var h1: String = w["from"]
			var h2: String = w["to"]
			if ProtoLayout.has_hole(h1) and ProtoLayout.has_hole(h2):
				var p1 := ProtoLayout.get_hole_pos(h1)
				var p2 := ProtoLayout.get_hole_pos(h2)
				var elbow: int = int(w.get("elbow", 0))
				var offset := float((selected_wire_idx % 3) - 1) * 5.0
				if absf(p1.x - p2.x) < 1.0 or absf(p1.y - p2.y) < 1.0:
					offset = 0.0
				var pts := ProtoLayout.compute_manhattan_path(p1, p2, elbow, offset)
				_pulse_layer.draw_polyline(pts, Color(0.22, 0.71, 1.0, 0.95), 9.5, true)

		var lit_leds: Array = eval_result.get("lit_leds", [])
		for cid in lit_leds:
			if not circuit.components.has(cid):
				continue
			var comp: Dictionary = circuit.components[cid]
			var pts := _get_component_endpoints(comp)
			if pts.size() < 2:
				continue
			var mid := (pts[0] + pts[1]) * 0.5
			var lc_name: String = comp["meta"].get("led_color", "red")
			var base_col: Color = CircuitData.LED_COLORS.get(lc_name, CircuitData.LED_COLORS["red"])
			_pulse_layer.draw_circle(mid, 24.0, Color(base_col.r, base_col.g, base_col.b, 0.28))
			_pulse_layer.draw_circle(mid, 16.0, Color(base_col.r, base_col.g, base_col.b, 0.48))

	_pulse_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw() -> void:
	if _static_layer != null and (_last_size != size or _last_show_bars != show_internal_bars or _last_zoom != _zoom_level or _last_pan != _pan_offset):
		_last_size = size
		_last_show_bars = show_internal_bars
		_last_zoom = _zoom_level
		_last_pan = _pan_offset
		_static_layer.queue_redraw()
	if _pulse_layer != null:
		_pulse_layer.queue_redraw()

	var tp := _get_transform_params()
	var s: float = tp["scale"]
	var off: Vector2 = tp["offset"]

	draw_set_transform(off, 0.0, Vector2(s, s))

	var hl_buses := _get_active_highlight_buses()
	_draw_internal_buses(hl_buses)
	_draw_holes(hl_buses)

	if circuit != null:
		_draw_proto_wires(hl_buses)
		_draw_components()

	_draw_tool_preview()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_internal_buses(hl_buses: Dictionary) -> void:
	for bus_id in hl_buses:
		var r := ProtoLayout.get_bus_rect(bus_id)
		if r.size == Vector2.ZERO:
			continue
		var border := Color(0.22, 0.71, 1.0, 0.95)
		draw_rect(r, border, false, 2.4)


func _draw_holes(hl_buses: Dictionary) -> void:
	var outer_col := Color(0.16, 0.19, 0.25, 1.0)
	var inner_col := Color(0.06, 0.08, 0.12, 1.0)

	for bus_id in hl_buses:
		var holes: Array = _bus_holes_cache.get(bus_id, [])
		for hid in holes:
			var pos := ProtoLayout.get_hole_pos(hid)
			draw_rect(Rect2(pos - Vector2(6.5, 6.5), Vector2(13, 13)), CircuitData.COLOR_FIECHAN)
			draw_rect(Rect2(pos - Vector2(4.5, 4.5), Vector2(9, 9)), outer_col)
			draw_rect(Rect2(pos - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), inner_col)

	for hid in [hovered_hole, wire_start_hole]:
		if not hid.is_empty() and ProtoLayout.has_hole(hid):
			var pos := ProtoLayout.get_hole_pos(hid)
			draw_rect(Rect2(pos - Vector2(8.0, 8.0), Vector2(16, 16)), CircuitData.COLOR_FIECHAN, false, 2.2)


func _draw_proto_wires(hl_buses: Dictionary) -> void:
	for i in range(circuit.proto_wires.size()):
		var wkey := "wire:%d" % i
		if not _is_guide_visible(wkey):
			continue
		_current_guide_key = wkey
		var w: Dictionary = circuit.proto_wires[i]
		var h1: String = w["from"]
		var h2: String = w["to"]
		if not ProtoLayout.has_hole(h1) or not ProtoLayout.has_hole(h2):
			continue
		var p1 := ProtoLayout.get_hole_pos(h1)
		var p2 := ProtoLayout.get_hole_pos(h2)
		var col: Color = _gcol(w.get("color", CircuitData.COLOR_FIECHAN))
		var ink_col: Color = _gcol(CircuitData.COLOR_INK)
		var elbow: int = int(w.get("elbow", 0))
		var offset := 0.0
		if w.has("lane"):
			offset = float(w["lane"])
		elif absf(p1.x - p2.x) < 1.0:
			offset = 9.0 if (i % 2 == 0) else -9.0
		elif absf(p1.y - p2.y) < 1.0:
			offset = -9.0 if (i % 2 == 0) else 9.0
		else:
			offset = float((i % 3) - 1) * 6.0
		var pts := ProtoLayout.compute_manhattan_path(p1, p2, elbow, offset)

		var b1 := ProtoLayout.get_bus_id(h1)
		var b2 := ProtoLayout.get_bus_id(h2)
		var highlighted := hl_buses.has(b1) or hl_buses.has(b2) or (guide_mode and guide_focus_item == wkey)
		var is_sel: bool = (i == selected_wire_idx)

		if highlighted and not is_sel:
			draw_polyline(pts, CircuitData.COLOR_FIECHAN, 7.5, true)
		draw_polyline(pts, ink_col, 5.4, true)
		draw_polyline(pts, col, 3.2, true)
		draw_circle(p1, 4.2, ink_col)
		draw_circle(p1, 2.5, col)
		draw_circle(p2, 4.2, ink_col)
		draw_circle(p2, 2.5, col)

		if is_sel:
			draw_circle(p1, 8.5, CircuitData.COLOR_FIECHAN, false, 2.2)
			draw_circle(p2, 8.5, CircuitData.COLOR_FIECHAN, false, 2.2)
			draw_circle(p1, 3.2, Color.WHITE)
			draw_circle(p2, 3.2, Color.WHITE)
	_current_guide_key = ""


func _get_component_endpoints(comp: Dictionary) -> Array[Vector2]:
	var pp: Dictionary = comp["meta"].get("proto_pins", {})
	var pnames: Array = comp["pins"]
	if pnames.size() >= 2:
		var h1: String = pp.get(pnames[0], "")
		var h2: String = pp.get(pnames[1], "")
		if ProtoLayout.has_hole(h1) and ProtoLayout.has_hole(h2):
			return [ProtoLayout.get_hole_pos(h1), ProtoLayout.get_hole_pos(h2)]
	if comp["meta"].has("proto_bench_pos"):
		var bpos: Vector2 = comp["meta"]["proto_bench_pos"]
		var half_span := 36.0 if comp["type"] == "resistor" else 28.0
		return [bpos - Vector2(half_span, 0), bpos + Vector2(half_span, 0)]
	return []


func _draw_components() -> void:
	var lit_leds: Array = eval_result.get("lit_leds", [])
	var over_leds: Array = eval_result.get("overcurrent_leds", [])
	var rev_leds: Array = eval_result.get("reversed_leds", [])
	var lit_segs_map: Dictionary = eval_result.get("lit_segments", {})

	var sorted_cids := circuit.components.keys()
	sorted_cids.sort()
	for cid in sorted_cids:
		var ckey := "comp:%s" % cid
		if not _is_guide_visible(ckey):
			continue
		_current_guide_key = ckey
		var comp: Dictionary = circuit.components[cid]
		var t: String = comp["type"]
		var pp: Dictionary = comp["meta"].get("proto_pins", {})
		var is_sel: bool = (cid == selected_comp_id) or (guide_mode and guide_focus_item == ckey)

		match t:
			"battery":
				_draw_proto_battery(cid, comp, pp, is_sel)
			"resistor":
				_draw_proto_resistor(cid, comp, pp, is_sel)
			"led":
				_draw_proto_led(cid, comp, pp, is_sel, cid in lit_leds, cid in over_leds, cid in rev_leds)
			"seven_seg":
				_draw_proto_seven_seg(cid, comp, pp, is_sel, lit_segs_map.get(cid, []))
			"lm324":
				_draw_proto_lm324(cid, comp, pp, is_sel)
			"lm741":
				_draw_proto_lm741(cid, comp, pp, is_sel)
			"potentiometer":
				_draw_proto_potentiometer(cid, comp, pp, is_sel)
			"capacitor":
				_draw_proto_capacitor(cid, comp, pp, is_sel)
	_current_guide_key = ""


func _draw_proto_battery(cid: String, comp: Dictionary, pp: Dictionary, is_sel: bool) -> void:
	if comp.get("meta", {}).get("is_vin", false):
		var vin_rect := Rect2(-94, 132, 78, 82)
		if is_sel:
			draw_rect(vin_rect.grow(4), CircuitData.COLOR_FIECHAN, false, 2.8)
		var is_neg12: bool = (str(comp.get("value", "")) == "-12V")
		draw_rect(vin_rect, Color(0.20, 0.16, 0.22, 1.0) if is_neg12 else Color(0.14, 0.28, 0.42, 1.0))
		draw_rect(vin_rect, CircuitData.COLOR_INK, false, 2.0)
		var f_vin := ThemeDB.fallback_font
		draw_string(f_vin, vin_rect.position + Vector2(10, 26), "VEE (-12V)" if is_neg12 else "Vin", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
		draw_string(f_vin, vin_rect.position + Vector2(10, 50), "-12.0 V" if is_neg12 else "%.1f V" % circuit.sim_vin, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.55, 0.55) if is_neg12 else Color(0.45, 0.92, 1.0))
		var vp_pos := ProtoLayout.get_hole_pos(pp.get("pos", ""))
		var vn_pos := ProtoLayout.get_hole_pos(pp.get("neg", ""))
		if vp_pos != Vector2.ZERO:
			draw_line(vin_rect.position + Vector2(78, 22), vp_pos, Color(0.20, 0.65, 0.98), 2.5)
		if vn_pos != Vector2.ZERO:
			draw_line(vin_rect.position + Vector2(78, 60), vn_pos, CircuitData.COLOR_GND, 2.5)
		return
	var bat_rect := Rect2(-94, 16, 78, 96)
	if is_sel:
		draw_rect(bat_rect.grow(4), CircuitData.COLOR_FIECHAN, false, 2.8)
	draw_rect(bat_rect, Color(0.18, 0.22, 0.30, 1.0))
	draw_rect(Rect2(bat_rect.position, Vector2(bat_rect.size.x, 26)), Color(0.86, 0.56, 0.16, 1.0))
	draw_rect(bat_rect, CircuitData.COLOR_INK, false, 2.2)

	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(-84, 34), "FUENTE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	draw_string(font, Vector2(-78, 66), "%s (%s)" % [cid, comp["value"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	draw_string(font, Vector2(-86, 92), "+ VCC", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.55, 0.55))
	draw_string(font, Vector2(-86, 106), "- GND", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.65, 0.80, 1.0))

	var h_pos: String = pp.get("pos", "")
	var h_neg: String = pp.get("neg", "")
	if ProtoLayout.has_hole(h_pos):
		var p := ProtoLayout.get_hole_pos(h_pos)
		var pts := PackedVector2Array([Vector2(-16, 32), Vector2(p.x, 32), p])
		if absf(p.y - 32.0) > 1.0:
			pts = PackedVector2Array([Vector2(-16, 32), Vector2(-6, 32), Vector2(-6, p.y), p])
		draw_polyline(pts, CircuitData.COLOR_INK, 4.8, true)
		draw_polyline(pts, CircuitData.COLOR_VCC, 2.6, true)
		draw_circle(p, 3.8, CircuitData.COLOR_VCC)
	if ProtoLayout.has_hole(h_neg):
		var p := ProtoLayout.get_hole_pos(h_neg)
		var pts := PackedVector2Array([Vector2(-16, 56), Vector2(-10, 56), Vector2(-10, p.y), p])
		draw_polyline(pts, CircuitData.COLOR_INK, 4.8, true)
		draw_polyline(pts, CircuitData.COLOR_GND, 2.6, true)
		draw_circle(p, 3.8, CircuitData.COLOR_GND)


func _draw_proto_resistor(cid: String, comp: Dictionary, _pp: Dictionary, is_sel: bool) -> void:
	var pts := _get_component_endpoints(comp)
	if pts.size() < 2:
		return
	var p1 := pts[0]
	var p2 := pts[1]
	var mid := (p1 + p2) * 0.5
	var dir := (p2 - p1).normalized()
	var angle := dir.angle()

	# Metallic leads
	draw_line(p1, p2, Color(0.55, 0.58, 0.64), 3.6)
	draw_circle(p1, 4.0, CircuitData.COLOR_INK)
	draw_circle(p2, 4.0, CircuitData.COLOR_INK)

	# Body transform
	var body_len := minf(42.0, p1.distance_to(p2) * 0.65)
	var body_w := 14.0
	var perp := Vector2(-dir.y, dir.x)
	var c0 := mid - dir * (body_len * 0.5)
	var c1 := mid + dir * (body_len * 0.5)
	var poly := PackedVector2Array([
		c0 - perp * (body_w * 0.5),
		c1 - perp * (body_w * 0.5),
		c1 + perp * (body_w * 0.5),
		c0 + perp * (body_w * 0.5),
	])
	if is_sel:
		draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), CircuitData.COLOR_FIECHAN, 5.0)
	draw_colored_polygon(poly, _gcol(Color(0.91, 0.80, 0.60, 1.0)))
	draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), _gcol(CircuitData.COLOR_INK), 1.8)

	# IEC Color Bands by resistor value
	var bands := _get_resistor_bands(comp["value"])
	for idx in range(bands.size()):
		var t_pos := -0.30 + float(idx) * 0.19
		var bx := mid + dir * (body_len * t_pos)
		draw_line(bx - perp * (body_w * 0.45), bx + perp * (body_w * 0.45), _gcol(bands[idx]), 3.2)

	var font := ThemeDB.fallback_font
	draw_string(font, mid + Vector2(-18, -12 if absf(sin(angle)) < 0.5 else 0), "%s %s" % [cid, comp["value"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CircuitData.COLOR_INK)


func _get_resistor_bands(val: String) -> Array[Color]:
	if "330" in val:
		return [Color(0.95, 0.48, 0.1), Color(0.95, 0.48, 0.1), Color(0.48, 0.24, 0.1), Color(0.84, 0.68, 0.16)]
	if "1 k" in val or "1k" in val:
		return [Color(0.48, 0.24, 0.1), Color(0.1, 0.1, 0.12), Color(0.88, 0.16, 0.16), Color(0.84, 0.68, 0.16)]
	if "10 k" in val or "10k" in val:
		return [Color(0.48, 0.24, 0.1), Color(0.1, 0.1, 0.12), Color(0.95, 0.48, 0.1), Color(0.84, 0.68, 0.16)]
	# Default 220 ohm: Red Red Brown Gold
	return [Color(0.88, 0.16, 0.16), Color(0.88, 0.16, 0.16), Color(0.48, 0.24, 0.1), Color(0.84, 0.68, 0.16)]


func _draw_proto_led(cid: String, comp: Dictionary, _pp: Dictionary, is_sel: bool, is_lit: bool, is_over: bool, is_rev: bool) -> void:
	var pts := _get_component_endpoints(comp)
	if pts.size() < 2:
		return
	var p_a := pts[0]
	var p_c := pts[1]
	var mid := (p_a + p_c) * 0.5

	# Anode (+) and Cathode (-) leads
	draw_line(p_a, mid, Color(0.76, 0.78, 0.82), 3.0)
	draw_line(p_c, mid, Color(0.50, 0.54, 0.60), 3.0)
	draw_circle(p_a, 4.0, Color(0.85, 0.2, 0.2))
	draw_circle(p_c, 4.0, CircuitData.COLOR_INK)

	var lc_name: String = comp["meta"].get("led_color", "red")
	var base_col: Color = CircuitData.LED_COLORS.get(lc_name, CircuitData.LED_COLORS["red"])

	if is_sel:
		draw_circle(mid, 14.5, CircuitData.COLOR_FIECHAN)

	draw_circle(mid, 11.5, _gcol(CircuitData.COLOR_INK))
	draw_circle(mid, 9.5, _gcol(base_col.lightened(0.28) if is_lit else base_col.darkened(0.25)))
	draw_circle(mid + Vector2(-3, -3), 2.5, _gcol(Color(1, 1, 1, 0.75)))

	var font := ThemeDB.fallback_font
	draw_string(font, p_a + Vector2(-4, -8), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.82, 0.16, 0.16))
	draw_string(font, p_c + Vector2(-3, -8), "-", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, CircuitData.COLOR_INK)
	draw_string(font, mid + Vector2(-10, -14), cid, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CircuitData.COLOR_INK)

	if is_over:
		draw_string(font, mid + Vector2(12, 4), "⚠ Sin R!", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.85, 0.42, 0.0))
	elif is_rev:
		draw_string(font, mid + Vector2(12, 4), "↺ Al revés", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.2, 0.2))


func _draw_proto_seven_seg(cid: String, comp: Dictionary, pp: Dictionary, is_sel: bool, lit_segs: Array) -> void:
	var h_tl: String = pp.get("g", "")
	var h_br: String = pp.get("dp", "")
	var p_tl := Vector2.ZERO
	var p_br := Vector2.ZERO
	if ProtoLayout.has_hole(h_tl) and ProtoLayout.has_hole(h_br):
		p_tl = ProtoLayout.get_hole_pos(h_tl)
		p_br = ProtoLayout.get_hole_pos(h_br)
		# Pins protruding into E and F
		for pin_id in pp:
			var h: String = pp[pin_id]
			if ProtoLayout.has_hole(h):
				var hp := ProtoLayout.get_hole_pos(h)
				draw_circle(hp, 4.0, Color(0.72, 0.75, 0.80))
				draw_circle(hp, 2.2, CircuitData.COLOR_INK)
	elif comp["meta"].has("proto_bench_pos"):
		var bpos: Vector2 = comp["meta"]["proto_bench_pos"]
		p_tl = bpos - Vector2(48, 18)
		p_br = bpos + Vector2(48, 18)
	else:
		return

	var box := Rect2(p_tl.x - 10.0, p_tl.y - 4.0, (p_br.x - p_tl.x) + 20.0, (p_br.y - p_tl.y) + 8.0)
	if is_sel:
		draw_rect(box.grow(4), CircuitData.COLOR_FIECHAN, false, 3.0)
	draw_rect(box, Color(0.14, 0.16, 0.20, 1.0))
	draw_rect(box, CircuitData.COLOR_INK, false, 2.2)

	# Draw 7 segments inside package
	var cx := box.position.x + box.size.x * 0.5
	var cy := box.position.y + box.size.y * 0.5
	var sw := 20.0
	var sh := 16.0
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
		var col := Color(1.0, 0.28, 0.28, 1.0) if on else Color(0.28, 0.30, 0.35, 1.0)
		draw_line(pts[0], pts[1], col, 3.6 if on else 2.6)
	var dp_on: bool = "dp" in lit_segs
	draw_circle(Vector2(cx + sw * 0.85, cy + sh), 2.5, Color(1.0, 0.28, 0.28) if dp_on else Color(0.28, 0.30, 0.35))

	var font := ThemeDB.fallback_font
	draw_string(font, box.position + Vector2(4, -5), "%s (7-Seg)" % cid, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CircuitData.COLOR_INK)


func _draw_proto_lm324(cid: String, _comp: Dictionary, pp: Dictionary, is_sel: bool) -> void:
	var p1_pos := ProtoLayout.get_hole_pos(pp.get("p1", ""))
	var p7_pos := ProtoLayout.get_hole_pos(pp.get("p7", ""))
	var p14_pos := ProtoLayout.get_hole_pos(pp.get("p14", ""))
	if p1_pos == Vector2.ZERO or p7_pos == Vector2.ZERO or p14_pos == Vector2.ZERO:
		return

	# Silver IC legs into the E and F holes
	for i in range(1, 15):
		var pin_pos := ProtoLayout.get_hole_pos(pp.get("p%d" % i, ""))
		if pin_pos != Vector2.ZERO:
			var leg_dir := -8.0 if i <= 7 else 8.0
			draw_line(pin_pos, pin_pos + Vector2(0, leg_dir), Color(0.78, 0.81, 0.86), 3.0)

	var body_rect := Rect2(p14_pos.x - 9.0, p14_pos.y + 4.0, (p7_pos.x - p1_pos.x) + 18.0, (p1_pos.y - p14_pos.y) - 8.0)
	if is_sel:
		draw_rect(body_rect.grow(3.5), CircuitData.COLOR_FIECHAN, false, 2.6)
	draw_rect(body_rect, _gcol(Color(0.14, 0.16, 0.20, 1.0)))
	draw_rect(body_rect, _gcol(CircuitData.COLOR_INK), false, 1.8)

	# Semicircular notch on left & Pin 1 dot at bottom-left
	var notch_center := Vector2(body_rect.position.x, body_rect.position.y + body_rect.size.y * 0.5)
	draw_circle(notch_center, 5.5, Color(0.28, 0.31, 0.36))
	draw_circle(Vector2(body_rect.position.x + 8.0, body_rect.end.y - 6.0), 2.5, Color(0.88, 0.90, 0.94))

	var f := ThemeDB.fallback_font
	var label := "%s\nLM324" % cid
	draw_string(f, Vector2(body_rect.position.x + 22, body_rect.position.y + 18), "%s (LM324)" % cid, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.92, 0.94, 0.98))


func _draw_proto_lm741(cid: String, _comp: Dictionary, pp: Dictionary, is_sel: bool) -> void:
	var p1_pos := ProtoLayout.get_hole_pos(pp.get("p1", ""))
	var p4_pos := ProtoLayout.get_hole_pos(pp.get("p4", ""))
	var p8_pos := ProtoLayout.get_hole_pos(pp.get("p8", ""))
	if p1_pos == Vector2.ZERO or p4_pos == Vector2.ZERO or p8_pos == Vector2.ZERO:
		return

	# Silver IC legs into the E and F holes (DIP-8)
	for i in range(1, 9):
		var pin_pos := ProtoLayout.get_hole_pos(pp.get("p%d" % i, ""))
		if pin_pos != Vector2.ZERO:
			var leg_dir := -8.0 if i <= 4 else 8.0
			draw_line(pin_pos, pin_pos + Vector2(0, leg_dir), Color(0.78, 0.81, 0.86), 3.0)

	var body_rect := Rect2(p8_pos.x - 9.0, p8_pos.y + 4.0, (p4_pos.x - p1_pos.x) + 18.0, (p1_pos.y - p8_pos.y) - 8.0)
	if is_sel:
		draw_rect(body_rect.grow(3.5), CircuitData.COLOR_FIECHAN, false, 2.6)
	draw_rect(body_rect, _gcol(Color(0.14, 0.16, 0.20, 1.0)))
	draw_rect(body_rect, _gcol(CircuitData.COLOR_INK), false, 1.8)

	# Semicircular notch on left & Pin 1 dot at bottom-left
	var notch_center := Vector2(body_rect.position.x, body_rect.position.y + body_rect.size.y * 0.5)
	draw_circle(notch_center, 5.0, Color(0.28, 0.31, 0.36))
	draw_circle(Vector2(body_rect.position.x + 8.0, body_rect.end.y - 6.0), 2.5, Color(0.96, 0.68, 0.22))

	var f := ThemeDB.fallback_font
	draw_string(f, Vector2(body_rect.position.x + 14, body_rect.position.y + 18), "%s 741" % cid, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.96, 0.98))


func _draw_proto_potentiometer(cid: String, comp: Dictionary, pp: Dictionary, is_sel: bool) -> void:
	var pl := ProtoLayout.get_hole_pos(pp.get("left", ""))
	var pw := ProtoLayout.get_hole_pos(pp.get("wiper", ""))
	var pr := ProtoLayout.get_hole_pos(pp.get("right", ""))
	if pl == Vector2.ZERO or pw == Vector2.ZERO or pr == Vector2.ZERO:
		return

	for p in [pl, pw, pr]:
		draw_line(p, p + Vector2(0, -10), Color(0.78, 0.80, 0.84), 2.8)
	var min_x := minf(pl.x, minf(pw.x, pr.x)) - 6.0
	var max_x := maxf(pl.x, maxf(pw.x, pr.x)) + 6.0
	var min_y := minf(pl.y, minf(pw.y, pr.y)) - 22.0
	var body := Rect2(min_x, min_y, max_x - min_x, 20.0)
	if is_sel:
		draw_rect(body.grow(3.0), CircuitData.COLOR_FIECHAN, false, 2.4)
	draw_rect(body, _gcol(Color(0.16, 0.44, 0.78, 1.0)))
	draw_rect(body, _gcol(CircuitData.COLOR_INK), false, 1.8)
	var f := ThemeDB.fallback_font
	draw_string(f, body.position + Vector2(4, 14), "%s (%s)" % [cid, comp.get("value", "10 kΩ")], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)


func _draw_proto_capacitor(cid: String, comp: Dictionary, pp: Dictionary, is_sel: bool) -> void:
	var pa := ProtoLayout.get_hole_pos(pp.get("a", ""))
	var pb := ProtoLayout.get_hole_pos(pp.get("b", ""))
	if pa == Vector2.ZERO or pb == Vector2.ZERO:
		return
	draw_line(pa, pb, Color(0.76, 0.78, 0.82), 2.8)
	var mid := (pa + pb) * 0.5
	if is_sel:
		draw_circle(mid, 13.0, CircuitData.COLOR_FIECHAN, false, 2.4)
	draw_circle(mid, 9.5, _gcol(Color(0.92, 0.58, 0.16, 1.0)))
	draw_circle(mid, 9.5, _gcol(CircuitData.COLOR_INK), false, 1.8)
	var f := ThemeDB.fallback_font
	draw_string(f, mid + Vector2(-18, -13), "%s %s" % [cid, comp.get("value", "")], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CircuitData.COLOR_INK)


func _draw_tool_preview() -> void:
	if hovered_hole.is_empty():
		return
	var p1 := ProtoLayout.get_hole_pos(hovered_hole)
	if active_tool == "wire" and not wire_start_hole.is_empty():
		var p_start := ProtoLayout.get_hole_pos(wire_start_hole)
		var pts := ProtoLayout.compute_manhattan_path(p_start, p1, wire_elbow, 0.0)
		draw_polyline(pts, Color(0.22, 0.71, 1.0, 0.8), 4.0, true)
		draw_circle(p_start, 5.0, CircuitData.COLOR_FIECHAN)
		draw_circle(p1, 5.0, CircuitData.COLOR_FIECHAN)
	elif active_tool in ["resistor", "led", "seven_seg", "lm324", "lm741", "potentiometer"]:
		var pair := _compute_component_holes_from_anchor(active_tool, hovered_hole)
		if pair.has("preview_holes"):
			for h in pair["preview_holes"]:
				var hp := ProtoLayout.get_hole_pos(h)
				draw_circle(hp, 6.5, Color(0.22, 0.71, 1.0, 0.65))
				draw_circle(hp, 8.0, CircuitData.COLOR_FIECHAN, false, 1.8)


func _compute_component_holes_from_anchor(comp_type: String, anchor_hole: String) -> Dictionary:
	var info := ProtoLayout.parse_hole(anchor_hole)
	if info.is_empty():
		return {}
	if comp_type == "battery":
		return {"pos": "rail_top_pos_02", "neg": "rail_top_neg_02", "preview_holes": ["rail_top_pos_02", "rail_top_neg_02"]}

	if info["kind"] != "strip":
		return {}
	var c: int = info["col"]
	var row: String = info["row"]

	if comp_type == "seven_seg":
		var base_c := clampi(c, 1, ProtoLayout.NUM_COLS - 4)
		var pp: Dictionary = {}
		var ph: Array[String] = []
		var top_order := ["g", "f", "com_top", "a", "b"]
		var bot_order := ["e", "d", "com_bot", "c", "dp"]
		for idx in range(5):
			var ht := ProtoLayout.make_strip_hole(base_c + idx, "E")
			var hb := ProtoLayout.make_strip_hole(base_c + idx, "F")
			pp[top_order[idx]] = ht
			pp[bot_order[idx]] = hb
			ph.append(ht)
			ph.append(hb)
		return {"pins": pp, "preview_holes": ph}

	if comp_type == "lm324":
		var base_c := clampi(c, 1, ProtoLayout.NUM_COLS - 6)
		var pp: Dictionary = {}
		var ph: Array[String] = []
		for idx in range(7):
			var hb := ProtoLayout.make_strip_hole(base_c + idx, "F")
			var ht := ProtoLayout.make_strip_hole(base_c + idx, "E")
			pp["p%d" % (idx + 1)] = hb
			pp["p%d" % (14 - idx)] = ht
			ph.append(hb)
			ph.append(ht)
		return {"pins": pp, "preview_holes": ph}

	if comp_type == "lm741":
		var base_c := clampi(c, 1, ProtoLayout.NUM_COLS - 3)
		var pp: Dictionary = {}
		var ph: Array[String] = []
		for idx in range(4):
			var hb := ProtoLayout.make_strip_hole(base_c + idx, "F")
			var ht := ProtoLayout.make_strip_hole(base_c + idx, "E")
			pp["p%d" % (idx + 1)] = hb
			pp["p%d" % (8 - idx)] = ht
			ph.append(hb)
			ph.append(ht)
		return {"pins": pp, "preview_holes": ph}

	if comp_type == "potentiometer":
		var base_c := clampi(c, 1, ProtoLayout.NUM_COLS - 4)
		var hl := ProtoLayout.make_strip_hole(base_c, row)
		var hw := ProtoLayout.make_strip_hole(base_c + 2, row)
		var hr := ProtoLayout.make_strip_hole(base_c + 4, row)
		return {"pins": {"left": hl, "wiper": hw, "right": hr}, "preview_holes": [hl, hw, hr]}

	# 2-pin resistor or LED
	var span := DEFAULT_SPAN if comp_type == "resistor" else 3
	var h2 := ""
	if placement_rot == 0:
		var c2 := c + span if c + span <= ProtoLayout.NUM_COLS else c - span
		h2 = ProtoLayout.make_strip_hole(c2, row)
	elif placement_rot == 1:
		# Bridge across central trench or vertical row jump
		if row in ProtoLayout.STRIP_TOP_ROWS:
			h2 = ProtoLayout.make_strip_hole(c, "F" if row == "E" else "G")
		else:
			h2 = ProtoLayout.make_strip_hole(c, "D")
	else:
		var c2 := c - span if c - span >= 1 else c + span
		h2 = ProtoLayout.make_strip_hole(c2, row)

	if comp_type == "resistor":
		return {"pins": {"a": anchor_hole, "b": h2}, "preview_holes": [anchor_hole, h2]}
	else:
		return {"pins": {"anode": anchor_hole, "cathode": h2}, "preview_holes": [anchor_hole, h2]}


func _find_component_at(board_pos: Vector2) -> String:
	if circuit == null:
		return ""
	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		var pp: Dictionary = comp["meta"].get("proto_pins", {})
		if comp["type"] == "battery":
			if Rect2(-94, 16, 78, 96).has_point(board_pos):
				return cid
		elif comp["type"] == "lm324":
			var p1_pos := ProtoLayout.get_hole_pos(pp.get("p1", ""))
			var p7_pos := ProtoLayout.get_hole_pos(pp.get("p7", ""))
			var p14_pos := ProtoLayout.get_hole_pos(pp.get("p14", ""))
			if p1_pos != Vector2.ZERO and p7_pos != Vector2.ZERO and p14_pos != Vector2.ZERO:
				if Rect2(p14_pos.x - 10.0, p14_pos.y, (p7_pos.x - p1_pos.x) + 20.0, (p1_pos.y - p14_pos.y)).has_point(board_pos):
					return cid
		elif comp["type"] == "lm741":
			var p1_pos := ProtoLayout.get_hole_pos(pp.get("p1", ""))
			var p4_pos := ProtoLayout.get_hole_pos(pp.get("p4", ""))
			var p8_pos := ProtoLayout.get_hole_pos(pp.get("p8", ""))
			if p1_pos != Vector2.ZERO and p4_pos != Vector2.ZERO and p8_pos != Vector2.ZERO:
				if Rect2(p8_pos.x - 10.0, p8_pos.y, (p4_pos.x - p1_pos.x) + 20.0, (p1_pos.y - p8_pos.y)).has_point(board_pos):
					return cid
		elif comp["type"] == "potentiometer":
			var pl := ProtoLayout.get_hole_pos(pp.get("left", ""))
			var pr := ProtoLayout.get_hole_pos(pp.get("right", ""))
			if pl != Vector2.ZERO and pr != Vector2.ZERO:
				if Rect2(minf(pl.x, pr.x) - 8.0, pl.y - 24.0, absf(pr.x - pl.x) + 16.0, 32.0).has_point(board_pos):
					return cid
		elif comp["type"] == "seven_seg":
			var h_tl: String = pp.get("g", "")
			var h_br: String = pp.get("dp", "")
			if ProtoLayout.has_hole(h_tl) and ProtoLayout.has_hole(h_br):
				var p1 := ProtoLayout.get_hole_pos(h_tl)
				var p2 := ProtoLayout.get_hole_pos(h_br)
				if Rect2(p1 - Vector2(10, 8), (p2 - p1) + Vector2(20, 16)).has_point(board_pos):
					return cid
			elif comp["meta"].has("proto_bench_pos"):
				var bpos: Vector2 = comp["meta"]["proto_bench_pos"]
				if Rect2(bpos - Vector2(58, 22), Vector2(116, 44)).has_point(board_pos):
					return cid
		else:
			var pts := _get_component_endpoints(comp)
			if pts.size() >= 2:
				var mid := (pts[0] + pts[1]) * 0.5
				if board_pos.distance_to(mid) <= 20.0:
					return cid
	return ""


func _find_component_pin_at(board_pos: Vector2) -> Dictionary:
	if circuit == null:
		return {}
	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		var pp: Dictionary = comp["meta"].get("proto_pins", {})
		for pname in pp:
			var hid: String = pp[pname]
			if ProtoLayout.has_hole(hid):
				var hp := ProtoLayout.get_hole_pos(hid)
				if board_pos.distance_to(hp) <= 13.0:
					return {"comp_id": cid, "pin_name": pname, "hole_id": hid}
	return {}


func _find_wire_endpoint_at(board_pos: Vector2) -> Dictionary:
	if circuit == null:
		return {}
	for i in range(circuit.proto_wires.size()):
		var w: Dictionary = circuit.proto_wires[i]
		var h1: String = w.get("from", "")
		var h2: String = w.get("to", "")
		if ProtoLayout.has_hole(h1):
			if board_pos.distance_to(ProtoLayout.get_hole_pos(h1)) <= 13.0:
				return {"wire_idx": i, "endpoint": "from", "hole_id": h1}
		if ProtoLayout.has_hole(h2):
			if board_pos.distance_to(ProtoLayout.get_hole_pos(h2)) <= 13.0:
				return {"wire_idx": i, "endpoint": "to", "hole_id": h2}
	return {}


func _find_wire_near(board_pos: Vector2) -> int:
	if circuit == null:
		return -1
	for i in range(circuit.proto_wires.size()):
		var w: Dictionary = circuit.proto_wires[i]
		var p1 := ProtoLayout.get_hole_pos(w["from"])
		var p2 := ProtoLayout.get_hole_pos(w["to"])
		var offset := float((i % 3) - 1) * 5.0
		if absf(p1.x - p2.x) < 1.0 or absf(p1.y - p2.y) < 1.0:
			offset = 0.0
		var pts := ProtoLayout.compute_manhattan_path(p1, p2, int(w.get("elbow", 0)), offset)
		for j in range(pts.size() - 1):
			if CircuitData._point_on_segment(board_pos, pts[j], pts[j + 1], 7.0):
				return i
	return -1


func _cancel_active_drags() -> void:
	_is_panning = false
	_pending_hole_pan = false
	_pending_hole_id = ""
	_dragging_comp_id = ""
	_dragging_pin_name = ""
	_drag_anchor_hole = ""
	_drag_orig_pins = {}
	_dragging_wire_idx = -1
	_dragging_wire_end = ""
	_drag_changed = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_active_touches[event.index] = event.position
			if _active_touches.size() >= 2:
				_pinch_active = true
				_suppress_mouse_until_release = true
				_cancel_active_drags()
				var keys := _active_touches.keys()
				var p0: Vector2 = _active_touches[keys[0]]
				var p1: Vector2 = _active_touches[keys[1]]
				_last_pinch_dist = p0.distance_to(p1)
				_last_pinch_center = (p0 + p1) * 0.5
				accept_event()
				return
		else:
			var was_pinching := _pinch_active or _suppress_mouse_until_release
			_active_touches.erase(event.index)
			if _active_touches.size() < 2:
				_pinch_active = false
				_last_pinch_dist = 0.0
			if _active_touches.is_empty():
				_suppress_mouse_until_release = false
				_is_panning = false
				_pending_hole_pan = false
			if was_pinching:
				accept_event()
				return

	elif event is InputEventScreenDrag:
		_active_touches[event.index] = event.position
		if _active_touches.size() >= 2:
			_pinch_active = true
			_suppress_mouse_until_release = true
			_cancel_active_drags()
			var keys := _active_touches.keys()
			var p0: Vector2 = _active_touches[keys[0]]
			var p1: Vector2 = _active_touches[keys[1]]
			var new_dist := p0.distance_to(p1)
			var new_center := (p0 + p1) * 0.5
			if _last_pinch_dist > 10.0 and new_dist > 10.0:
				var factor := new_dist / _last_pinch_dist
				_pan_offset += (new_center - _last_pinch_center)
				_zoom_at_point(new_center, factor)
			_last_pinch_dist = new_dist
			_last_pinch_center = new_center
			accept_event()
			return

	if (event is InputEventMouseButton or event is InputEventMouseMotion) and (_pinch_active or _suppress_mouse_until_release or _active_touches.size() >= 2):
		accept_event()
		return

	if event is InputEventMagnifyGesture:
		_zoom_at_point(event.position, event.factor)
		accept_event()
		return
	elif event is InputEventPanGesture:
		_pan_offset -= event.delta * 16.0
		_redraw_all()
		accept_event()
		return

	if event is InputEventMouseMotion:
		if _pending_hole_pan:
			if event.position.distance_to(_pending_pan_start) > 6.0:
				_pending_hole_pan = false
				_is_panning = true
				mouse_default_cursor_shape = Control.CURSOR_DRAG
		if _is_panning:
			_pan_offset += event.relative
			mouse_default_cursor_shape = Control.CURSOR_DRAG
			_redraw_all()
			return

		var bpos := _local_to_board(event.position)
		var nh := ProtoLayout.find_nearest_hole(bpos, 13.0)
		if nh != hovered_hole:
			hovered_hole = nh
			var bus_id := ProtoLayout.get_bus_id(nh) if not nh.is_empty() else ""
			var net_id: String = bus_net_map.get(bus_id, "")
			hole_hovered.emit(nh, bus_id, net_id)

		if guide_mode:
			return

		if _dragging_wire_idx != -1 and circuit != null and _dragging_wire_idx < circuit.proto_wires.size():
			if not nh.is_empty():
				var w: Dictionary = circuit.proto_wires[_dragging_wire_idx]
				if _dragging_wire_end == "from" and w["from"] != nh and nh != w["to"]:
					w["from"] = nh
					_drag_changed = true
					queue_redraw()
				elif _dragging_wire_end == "to" and w["to"] != nh and nh != w["from"]:
					w["to"] = nh
					_drag_changed = true
					queue_redraw()
			return

		if not _dragging_comp_id.is_empty() and circuit != null and circuit.components.has(_dragging_comp_id):
			var comp: Dictionary = circuit.components[_dragging_comp_id]
			var pp: Dictionary = comp["meta"].get("proto_pins", {})
			if not _dragging_pin_name.is_empty():
				if not nh.is_empty() and pp.get(_dragging_pin_name, "") != nh:
					pp[_dragging_pin_name] = nh
					_drag_changed = true
					queue_redraw()
			elif not nh.is_empty():
				if not _drag_anchor_hole.is_empty() and not _drag_orig_pins.is_empty():
					var info_orig := ProtoLayout.parse_hole(_drag_anchor_hole)
					var info_new := ProtoLayout.parse_hole(nh)
					if not info_orig.is_empty() and not info_new.is_empty() and info_orig.get("kind", "") == "strip" and info_new.get("kind", "") == "strip":
						var d_col: int = info_new["col"] - info_orig["col"]
						var r_orig_idx := ProtoLayout.STRIP_TOP_ROWS.find(info_orig["row"])
						var r_new_idx := ProtoLayout.STRIP_TOP_ROWS.find(info_new["row"])
						var d_row := 0
						var same_half := true
						if r_orig_idx != -1 and r_new_idx != -1:
							d_row = r_new_idx - r_orig_idx
						else:
							var b_orig := ProtoLayout.STRIP_BOT_ROWS.find(info_orig["row"])
							var b_new := ProtoLayout.STRIP_BOT_ROWS.find(info_new["row"])
							if b_orig != -1 and b_new != -1:
								d_row = b_new - b_orig
							else:
								same_half = false
						var can_shift := true
						var new_pins: Dictionary = {}
						for pn in _drag_orig_pins:
							var ph: String = _drag_orig_pins[pn]
							var pinfo := ProtoLayout.parse_hole(ph)
							if pinfo.get("kind", "") == "strip":
								var nc: int = pinfo["col"] + d_col
								if nc < 1 or nc > ProtoLayout.NUM_COLS:
									can_shift = false
									break
								var target_row: String = info_new["row"] if not same_half else pinfo["row"]
								if same_half:
									var top_i := ProtoLayout.STRIP_TOP_ROWS.find(pinfo["row"])
									if top_i != -1:
										target_row = ProtoLayout.STRIP_TOP_ROWS[clampi(top_i + d_row, 0, 4)]
									else:
										var bot_i := ProtoLayout.STRIP_BOT_ROWS.find(pinfo["row"])
										if bot_i != -1:
											target_row = ProtoLayout.STRIP_BOT_ROWS[clampi(bot_i + d_row, 0, 4)]
								new_pins[pn] = ProtoLayout.make_strip_hole(nc, target_row)
							else:
								new_pins[pn] = ph
						if can_shift and comp["meta"].get("proto_pins", {}) != new_pins:
							comp["meta"]["proto_pins"] = new_pins
							comp["meta"].erase("proto_bench_pos")
							_drag_changed = true
							queue_redraw()
				else:
					# Dragging from bench onto a protoboard strip hole!
					var placement := _compute_component_holes_from_anchor(comp["type"], nh)
					if placement.has("pins"):
						comp["meta"]["proto_pins"] = placement["pins"]
						comp["meta"].erase("proto_bench_pos")
						_drag_changed = true
						queue_redraw()
			elif bpos.y > ProtoLayout.BOARD_HEIGHT + 8.0 and comp["type"] != "battery":
				# Dragged outside below the protoboard onto the workbench!
				comp["meta"]["proto_pins"] = {}
				comp["meta"]["proto_bench_pos"] = Vector2(clampf(bpos.x, 48.0, ProtoLayout.BOARD_WIDTH - 48.0), clampf(bpos.y, 434.0, 470.0))
				_drag_changed = true
				queue_redraw()
			return

		if active_tool == "wire" and not wire_start_hole.is_empty():
			queue_redraw()
		elif nh != "":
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

		var bpos := _local_to_board(event.position)
		var hole := ProtoLayout.find_nearest_hole(bpos, 13.0)

		if not event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if _is_panning:
					_is_panning = false
					mouse_default_cursor_shape = Control.CURSOR_ARROW
					accept_event()
					return
				if _pending_hole_pan:
					_pending_hole_pan = false
					if not _pending_hole_id.is_empty():
						selected_hole = _pending_hole_id
						selected_bus = ProtoLayout.get_bus_id(_pending_hole_id)
						var net_id: String = bus_net_map.get(selected_bus, "")
						_play_click()
						hole_clicked.emit(_pending_hole_id, selected_bus, net_id)
						queue_redraw()
					_pending_hole_id = ""
					return
			if _dragging_wire_idx != -1 or not _dragging_comp_id.is_empty():
				var changed := _drag_changed
				_dragging_wire_idx = -1
				_dragging_wire_end = ""
				_dragging_comp_id = ""
				_dragging_pin_name = ""
				_drag_anchor_hole = ""
				_drag_orig_pins = {}
				_drag_changed = false
				if changed:
					circuit.rebuild_nets_from_proto()
					_play_snap()
					refresh_evaluation()
					circuit_modified.emit()
				queue_redraw()
			return

		grab_focus()

		if event.button_index == MOUSE_BUTTON_RIGHT:
			if not wire_start_hole.is_empty():
				wire_start_hole = ""
				queue_redraw()
				return
			_delete_at(bpos)
			return

		if event.button_index != MOUSE_BUTTON_LEFT:
			return

		if guide_mode:
			var hit_key := ""
			var c_hit := _find_component_at(bpos)
			if not c_hit.is_empty():
				hit_key = "comp:%s" % c_hit
			else:
				var w_hit := _find_wire_near(bpos)
				if w_hit != -1:
					hit_key = "wire:%d" % w_hit
			if hit_key.is_empty():
				_is_panning = true
				mouse_default_cursor_shape = Control.CURSOR_DRAG
				accept_event()
				return
			if guide_focus_item.is_empty():
				focus_next_guide_item()
			if hit_key == guide_focus_item:
				guide_built_items[hit_key] = true
				_play_snap()
				var next_info := focus_next_guide_item()
				guide_item_clicked.emit(hit_key, next_info.get("info", ""))
				queue_redraw()
			accept_event()
			return

		if active_tool == "delete":
			_delete_at(bpos)
			return

		if active_tool in ["select", "inspect"]:
			# Priority 1: Did we click on a wire endpoint? (Drag endpoint to new hole/node)
			var w_end := _find_wire_endpoint_at(bpos)
			if not w_end.is_empty():
				selected_wire_idx = w_end["wire_idx"]
				selected_comp_id = ""
				_dragging_wire_idx = w_end["wire_idx"]
				_dragging_wire_end = w_end["endpoint"]
				_play_click()
				queue_redraw()
				return

			# Priority 2: Did we click on an individual pin of a component? (Drag pin to new hole/node)
			var c_pin := _find_component_pin_at(bpos)
			if not c_pin.is_empty():
				selected_comp_id = c_pin["comp_id"]
				selected_wire_idx = -1
				_dragging_comp_id = c_pin["comp_id"]
				_dragging_pin_name = c_pin["pin_name"]
				_drag_anchor_hole = c_pin["hole_id"]
				component_selected.emit(selected_comp_id)
				_play_click()
				queue_redraw()
				return

			# Priority 3: Did we click on the body of a component? (Drag entire component)
			var hit_cid := _find_component_at(bpos)
			if not hit_cid.is_empty():
				selected_comp_id = hit_cid
				selected_wire_idx = -1
				_dragging_comp_id = hit_cid
				_dragging_pin_name = ""
				var comp: Dictionary = circuit.components[hit_cid]
				var pp: Dictionary = comp["meta"].get("proto_pins", {})
				_drag_orig_pins = pp.duplicate(true)
				if comp["pins"].size() > 0 and pp.has(comp["pins"][0]):
					_drag_anchor_hole = pp.get(comp["pins"][0], hole)
				else:
					_drag_anchor_hole = ""
				component_selected.emit(selected_comp_id)
				_play_click()
				queue_redraw()
				return

			# Priority 4: Did we click on a wire body?
			var hit_widx := _find_wire_near(bpos)
			if hit_widx != -1:
				selected_wire_idx = hit_widx
				selected_comp_id = ""
				_play_click()
				queue_redraw()
				return

			# Priority 5: Clicked an empty hole -> allow tap to select bus/hole or drag to pan
			if not hole.is_empty():
				_pending_hole_pan = true
				_pending_pan_start = event.position
				_pending_hole_id = hole
			else:
				selected_bus = ""
				selected_comp_id = ""
				selected_wire_idx = -1
				_is_panning = true
				mouse_default_cursor_shape = Control.CURSOR_DRAG
				queue_redraw()
			return

		if active_tool == "wire":
			if hole.is_empty():
				_is_panning = true
				mouse_default_cursor_shape = Control.CURSOR_DRAG
				return
			if wire_start_hole.is_empty():
				wire_start_hole = hole
				_play_click()
				queue_redraw()
			elif hole != wire_start_hole:
				circuit.add_proto_wire(wire_start_hole, hole, wire_color, wire_elbow)
				circuit.rebuild_nets_from_proto()
				wire_start_hole = ""
				_play_snap()
				refresh_evaluation()
				circuit_modified.emit()
			return

		if active_tool in ["resistor", "led", "battery", "seven_seg", "lm324", "lm741", "potentiometer"]:
			if active_tool == "battery":
				var cid := circuit.add_component("battery", "5V", "", {
					"proto_pins": {"pos": "rail_top_pos_02", "neg": "rail_top_neg_02"},
					"sch_pos": Vector2(140, 260),
				})
				circuit.rebuild_nets_from_proto()
				selected_comp_id = cid
				_play_snap()
				refresh_evaluation()
				circuit_modified.emit()
				return
			if hole.is_empty():
				return
			var placement := _compute_component_holes_from_anchor(active_tool, hole)
			if placement.has("pins"):
				var cid := circuit.add_component(active_tool, "", "", {"proto_pins": placement["pins"]})
				circuit.rebuild_nets_from_proto()
				selected_comp_id = cid
				_play_snap()
				refresh_evaluation()
				circuit_modified.emit()


func _delete_at(bpos: Vector2) -> void:
	if circuit == null:
		return
	var cid := _find_component_at(bpos)
	if not cid.is_empty():
		circuit.remove_component(cid)
		if selected_comp_id == cid:
			selected_comp_id = ""
		circuit.rebuild_nets_from_proto()
		_play_click()
		refresh_evaluation()
		circuit_modified.emit()
		return
	var widx := _find_wire_near(bpos)
	if widx != -1:
		circuit.proto_wires.remove_at(widx)
		if selected_wire_idx == widx:
			selected_wire_idx = -1
		elif selected_wire_idx > widx:
			selected_wire_idx -= 1
		circuit.rebuild_nets_from_proto()
		_play_click()
		refresh_evaluation()
		circuit_modified.emit()


func delete_selected() -> void:
	if not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id):
		circuit.remove_component(selected_comp_id)
		selected_comp_id = ""
		component_selected.emit("")
		circuit.rebuild_nets_from_proto()
		_play_click()
		refresh_evaluation()
		circuit_modified.emit()
	elif selected_wire_idx != -1 and circuit != null and selected_wire_idx < circuit.proto_wires.size():
		circuit.proto_wires.remove_at(selected_wire_idx)
		selected_wire_idx = -1
		circuit.rebuild_nets_from_proto()
		_play_click()
		refresh_evaluation()
		circuit_modified.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_HOME, KEY_0, KEY_KP_0]:
			reset_view_transform()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_SPACE and active_tool == "wire" and not wire_start_hole.is_empty():
			wire_elbow = (wire_elbow + 1) % 3
			queue_redraw()
			get_viewport().set_input_as_handled()


func _play_click() -> void:
	if click_sfx and click_sfx.stream:
		click_sfx.play()


func _play_snap() -> void:
	if snap_sfx and snap_sfx.stream:
		snap_sfx.play()
