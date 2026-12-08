class_name ProtoboardView
extends Control

signal hole_hovered(hole_id: String, bus_id: String, net_id: String)
signal hole_clicked(hole_id: String, bus_id: String, net_id: String)
signal component_selected(comp_id: String)
signal wire_selected(wire_idx: int)
signal circuit_modified
signal guide_item_clicked(item_key: String, info_text: String)
signal guide_item_hovered(item_key: String, info_text: String)

const LOGICAL_RECT := Rect2(-104.0, -18.0, 1672.0, 502.0)
const BENCH_RECT := Rect2(0.0, 422.0, ProtoLayout.BOARD_WIDTH, 56.0)
const DEFAULT_SPAN := 4
const SKETCH_FONT: Font = preload("res://assets/fonts/PatrickHand-Regular.ttf")

var circuit: CircuitData = null
var eval_result: Dictionary = {}
var bus_net_map: Dictionary = {}

var active_tool: String = "select" # select, inspect, wire, resistor, led, battery, seven_seg, delete
var placement_rot: int = 0 # 0: horiz (+4 cols), 1: vert across trench/cols, 2: horiz (-4 cols)
var wire_color: Color = Color(0.22, 0.71, 1.0, 1.0)
var wire_elbow: int = 0
var default_battery_voltage: String = "5V"
var default_resistor_value: String = "220 Ω"
var default_resistor_bands: Array = []
var default_led_color: String = "red"
var default_led_label: String = "Rojo"
var default_comp_values: Dictionary = {
	"capacitor": "100 nF",
	"electrolytic_cap": "10 µF",
	"potentiometer": "10 kΩ",
	"diode": "1N4148",
}

var hovered_hole: String = ""
var selected_hole: String = ""
var selected_bus: String = ""
var selected_comp_id: String = ""
var selected_wire_idx: int = -1
var hovered_comp_id: String = ""
var wire_start_hole: String = ""
var _wire_waypoints: Array[Vector2] = []
var _wire_cursor_board: Vector2 = Vector2.ZERO
var _wire_drag_started: bool = false
var _wire_follow_cursor: bool = false
var _wire_press_pos: Vector2 = Vector2.ZERO
var highlight_bus_override: String = ""
var show_internal_bars: bool = false

var _comp_anim: Dictionary = {}
var _particles: Array = []
var _anim_time: float = 0.0

var guide_mode: bool = false
var guide_built_items: Dictionary = {}
var guide_focus_item: String = ""
var _current_guide_key: String = ""
var _rotate_btn_rect: Rect2 = Rect2()
var _rotate_btn_hovered: bool = false
var _rotate_btn_pressed: bool = false

var _dragging_comp_id: String = ""
var _dragging_pin_name: String = ""
var _drag_anchor_hole: String = ""
var _drag_orig_pins: Dictionary = {}
var _drag_offset: Vector2 = Vector2.ZERO
var _dragging_wire_idx: int = -1
var _dragging_wire_end: String = ""
var _dragging_wire_wp_idx: int = -1
var _dragging_wire_seg_idx: int = -1
var _placing_comp_hole: String = ""
var _placing_comp_type: String = ""
var _placing_comp_dragged: bool = false
var _placing_comp_press_pos: Vector2 = Vector2.ZERO
var _drag_changed: bool = false
var _pulse_time: float = 0.0
var _hover_fade: float = 0.0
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

	if click_sfx:
		click_sfx.bus = &"Efectos"
	if snap_sfx:
		snap_sfx.bus = &"Efectos"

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

	mouse_entered.connect(func():
		if has_node("/root/SketchyCursor"):
			get_node("/root/SketchyCursor").set_canvas_hover(true, false)
	)
	mouse_exited.connect(func():
		if has_node("/root/SketchyCursor"):
			get_node("/root/SketchyCursor").set_canvas_hover(false, false)
	)

	resized.connect(func():
		if _static_layer != null:
			_static_layer.queue_redraw()
		if _pulse_layer != null:
			_pulse_layer.queue_redraw()
	)
	set_process(true)


func _font() -> Font:
	return SKETCH_FONT if SKETCH_FONT != null else ThemeDB.fallback_font


func _get_comp_anim(cid: String) -> Dictionary:
	if not _comp_anim.has(cid):
		_comp_anim[cid] = {
			"scale": 1.0,
			"scale_vel": 0.0,
			"rot_offset": 0.0,
			"rot_vel": 0.0,
			"lift": 0.0,
		}
	return _comp_anim[cid]


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _pulse_layer == null:
		return
	var dt := minf(delta, 0.05)
	_anim_time += dt
	var need_redraw := false

	var has_pulse: bool = (
		not eval_result.get("lit_leds", []).is_empty()
		or selected_wire_idx != -1
	)
	if has_pulse:
		_pulse_time += dt
		_pulse_layer.self_modulate.a = 0.82 + 0.18 * sin(_pulse_time * 3.2)
	else:
		_pulse_layer.self_modulate.a = 1.0

	var has_hl: bool = (
		not hovered_hole.is_empty()
		or not selected_bus.is_empty()
		or not highlight_bus_override.is_empty()
		or not wire_start_hole.is_empty()
	)
	var target_fade := 1.0 if has_hl else 0.0
	if not is_equal_approx(_hover_fade, target_fade):
		var speed := 10.0 if target_fade > _hover_fade else 14.0
		_hover_fade = move_toward(_hover_fade, target_fade, dt * speed)
		need_redraw = true

	if active_tool == "wire" and not wire_start_hole.is_empty():
		need_redraw = true

	var dead_keys: Array[String] = []
	for cid in _comp_anim:
		if circuit == null or not circuit.components.has(cid):
			dead_keys.append(cid)
			continue
		var a: Dictionary = _comp_anim[cid]
		var is_grabbed: bool = (cid == _dragging_comp_id)
		var is_hovered: bool = (cid == hovered_comp_id and active_tool in ["select", "inspect"])
		var target_scale := 1.16 if is_grabbed else (1.04 if is_hovered else 1.0)
		var target_lift := 6.5 if is_grabbed else (1.8 if is_hovered else 0.0)

		var s_cur: float = a["scale"]
		var s_vel: float = a["scale_vel"]
		var s_force := (target_scale - s_cur) * 280.0 - s_vel * 16.0
		s_vel += s_force * dt
		s_cur += s_vel * dt
		a["scale"] = s_cur
		a["scale_vel"] = s_vel

		var r_cur: float = a["rot_offset"]
		var r_vel: float = a["rot_vel"]
		var r_force := (0.0 - r_cur) * 235.0 - r_vel * 10.5
		r_vel += r_force * dt
		r_cur += r_vel * dt
		if absf(r_cur) < 0.08 and absf(r_vel) < 0.4:
			r_cur = 0.0
			r_vel = 0.0
		a["rot_offset"] = r_cur
		a["rot_vel"] = r_vel

		var l_cur: float = a["lift"]
		a["lift"] = lerpf(l_cur, target_lift, minf(1.0, dt * 16.0))

		if absf(s_cur - target_scale) > 0.002 or absf(s_vel) > 0.01 or absf(r_cur) > 0.05 or absf(l_cur - target_lift) > 0.05:
			need_redraw = true

	for dk in dead_keys:
		_comp_anim.erase(dk)

	if SketchyFx.step_particles(_particles, dt):
		need_redraw = true

	if need_redraw:
		queue_redraw()


func set_circuit(data: CircuitData) -> void:
	circuit = data
	_comp_anim.clear()
	refresh_evaluation()


func refresh_evaluation() -> void:
	_wire_polyline_cache.clear()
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
	_wire_waypoints.clear()
	_wire_drag_started = false
	_wire_follow_cursor = false
	_dragging_comp_id = ""
	_dragging_pin_name = ""
	_dragging_wire_idx = -1
	_dragging_wire_end = ""
	_dragging_wire_wp_idx = -1
	_dragging_wire_seg_idx = -1
	if has_node("/root/SketchyCursor"):
		get_node("/root/SketchyCursor").set_grabbing(false)
	queue_redraw()


func rotate_placement() -> void:
	if not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id):
		var comp: Dictionary = circuit.components[selected_comp_id]
		var pp: Dictionary = comp["meta"].get("proto_pins", {})
		if comp["type"] in ["resistor", "led", "diode", "capacitor", "electrolytic_cap"] and comp["pins"].size() >= 2:
			var old_pts := _get_component_endpoints(comp)
			var old_ang := (old_pts[1] - old_pts[0]).angle() if old_pts.size() >= 2 else 0.0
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
					var cur_rot: int = 0
					if r1 == r2 and c2 > c1:
						cur_rot = 0
					elif r1 != r2 and r1 in ProtoLayout.STRIP_TOP_ROWS:
						cur_rot = 1
					elif r1 == r2 and c2 < c1:
						cur_rot = 2
					else:
						cur_rot = 3

					var span: int = int(comp["meta"].get("proto_span", DEFAULT_SPAN if comp["type"] == "resistor" else 3))
					if r1 == r2 and c1 != c2:
						span = absi(c2 - c1)
						comp["meta"]["proto_span"] = span
						comp["meta"]["proto_row"] = r1
					span = maxi(1, span)
					var horiz_row: String = str(comp["meta"].get("proto_row", r1))
					var next_rot: int = (cur_rot + 1) % 4

					if next_rot == 1: # Vertical down (top -> bottom)
						var top_r := r1 if r1 in ProtoLayout.STRIP_TOP_ROWS else "E"
						pp[p1_name] = ProtoLayout.make_strip_hole(c1, top_r)
						pp[p2_name] = ProtoLayout.make_strip_hole(c1, "F" if top_r == "E" else "G")
					elif next_rot == 2: # Horizontal left
						var anchor_c := clampi(c1, 1 + span, ProtoLayout.NUM_COLS)
						pp[p1_name] = ProtoLayout.make_strip_hole(anchor_c, horiz_row)
						pp[p2_name] = ProtoLayout.make_strip_hole(anchor_c - span, horiz_row)
					elif next_rot == 3: # Vertical up (bottom -> top)
						var bot_r := r1 if r1 in ProtoLayout.STRIP_BOT_ROWS else "F"
						pp[p1_name] = ProtoLayout.make_strip_hole(c1, bot_r)
						pp[p2_name] = ProtoLayout.make_strip_hole(c1, "E" if bot_r == "F" else "D")
					else: # Horizontal right
						var anchor_c := clampi(c1, 1, ProtoLayout.NUM_COLS - span)
						pp[p1_name] = ProtoLayout.make_strip_hole(anchor_c, horiz_row)
						pp[p2_name] = ProtoLayout.make_strip_hole(anchor_c + span, horiz_row)
					comp["meta"]["proto_rot"] = next_rot
				else:
					pp[p1_name] = h2
					pp[p2_name] = h1
				var new_pts := _get_component_endpoints(comp)
				var new_ang := (new_pts[1] - new_pts[0]).angle() if new_pts.size() >= 2 else 0.0
				var diff_deg := rad_to_deg(angle_difference(new_ang, old_ang))
				if absf(diff_deg) < 5.0:
					diff_deg = -90.0
				var a := _get_comp_anim(selected_comp_id)
				a["rot_offset"] = clampf(diff_deg, -135.0, 135.0)
				a["rot_vel"] = -signf(diff_deg) * 145.0
				a["scale_vel"] = float(a["scale_vel"]) + 2.3
				if new_pts.size() >= 2:
					SketchyFx.spawn_burst(_particles, (new_pts[0] + new_pts[1]) * 0.5, "pop", 6, CircuitData.COLOR_FIECHAN)
				_play_rotate()
				circuit.rebuild_nets_from_proto()
				refresh_evaluation()
				circuit_modified.emit()
				queue_redraw()
				return
		elif comp["type"] == "potentiometer" and pp.has("left") and pp.has("right"):
			var tmp_l: String = pp["left"]
			pp["left"] = pp["right"]
			pp["right"] = tmp_l
			comp["meta"]["proto_rot"] = (int(comp["meta"].get("proto_rot", 0)) + 2) % 4
			var a := _get_comp_anim(selected_comp_id)
			a["scale_vel"] = float(a["scale_vel"]) + 2.3
			var wpos := ProtoLayout.get_hole_pos(pp.get("wiper", ""))
			if wpos != Vector2.ZERO:
				SketchyFx.spawn_burst(_particles, wpos, "pop", 6, CircuitData.COLOR_FIECHAN)
			_play_rotate()
			circuit.rebuild_nets_from_proto()
			refresh_evaluation()
			circuit_modified.emit()
			queue_redraw()
			return
		elif comp["type"] in ["lm324", "lm741"]:
			var total_pins := 14 if comp["type"] == "lm324" else 8
			var half_pins := total_pins / 2
			var new_pp: Dictionary = {}
			for i in range(1, total_pins + 1):
				var src_idx := ((i - 1 + half_pins) % total_pins) + 1
				var src_key := "p%d" % src_idx
				if pp.has(src_key):
					new_pp["p%d" % i] = pp[src_key]
			comp["meta"]["proto_pins"] = new_pp
			comp["meta"]["proto_rot"] = (int(comp["meta"].get("proto_rot", 0)) + 2) % 4
			var a := _get_comp_anim(selected_comp_id)
			a["rot_offset"] = -180.0
			a["rot_vel"] = 220.0
			a["scale_vel"] = float(a["scale_vel"]) + 2.4
			var p1_pos := ProtoLayout.get_hole_pos(new_pp.get("p1", ""))
			var p_opp := ProtoLayout.get_hole_pos(new_pp.get("p%d" % (half_pins + 1), ""))
			if p1_pos != Vector2.ZERO and p_opp != Vector2.ZERO:
				SketchyFx.spawn_burst(_particles, (p1_pos + p_opp) * 0.5, "pop", 6, CircuitData.COLOR_FIECHAN)
			_play_rotate()
			circuit.rebuild_nets_from_proto()
			refresh_evaluation()
			circuit_modified.emit()
			queue_redraw()
			return
	elif selected_wire_idx != -1 and circuit != null and selected_wire_idx < circuit.proto_wires.size():
		var w: Dictionary = circuit.proto_wires[selected_wire_idx]
		w.erase("waypoints")
		w["elbow"] = (int(w.get("elbow", 0)) + 1) % 3
		_play_rotate()
		circuit.rebuild_nets_from_proto()
		refresh_evaluation()
		circuit_modified.emit()
		queue_redraw()
		return
	placement_rot = (placement_rot + 1) % 4
	wire_elbow = (wire_elbow + 1) % 3
	_play_rotate()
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
	var type_prio := {"battery": 0, "lm324": 1, "lm741": 1, "potentiometer": 2, "resistor": 3, "capacitor": 4, "electrolytic_cap": 4, "diode": 5, "led": 5, "seven_seg": 6}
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
		var first := focus_next_guide_item()
		if guide_focus_item.is_empty():
			first["marked"] = false
			return first
	var completed_key := guide_focus_item
	if not guide_built_items.get(completed_key, false):
		guide_built_items[completed_key] = true
		_play_snap()
	var next_info := focus_next_guide_item()
	guide_item_clicked.emit(completed_key, next_info.get("info", ""))
	queue_redraw()
	next_info["marked"] = true
	return next_info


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
		elif t == "diode":
			return "Diodo [b]%s (%s)[/b]: Ánodo (+) en %s ➔ Cátodo (-) en %s." % [cid, comp.get("value", ""), ProtoLayout.format_hole_label(pp.get("anode", "")), ProtoLayout.format_hole_label(pp.get("cathode", ""))]
		elif t == "capacitor":
			return "Capacitor cerámico [b]%s (%s)[/b]: %s ↔ %s." % [cid, comp.get("value", ""), ProtoLayout.format_hole_label(pp.get("a", "")), ProtoLayout.format_hole_label(pp.get("b", ""))]
		elif t == "electrolytic_cap":
			return "Capacitor electrolítico [b]%s (%s)[/b]: (+) en %s | (-) en %s." % [cid, comp.get("value", ""), ProtoLayout.format_hole_label(pp.get("pos", "")), ProtoLayout.format_hole_label(pp.get("neg", ""))]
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
	# Maps bus_id -> "primary" (directly hovered/selected) or "net" (electrically connected via net)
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
		result[b] = "primary"
		var nid: String = bus_net_map.get(b, "")
		if not nid.is_empty():
			for other_bus in bus_net_map:
				if bus_net_map[other_bus] == nid and not result.has(other_bus):
					result[other_bus] = "net"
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
	SketchyFx.draw_crisp_string(_static_layer, font, BENCH_RECT.position + Vector2(12, 16), "MESA DE TRABAJO (Componentes fuera de la proto / sin conectar)", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(0.42, 0.48, 0.58), s, off)

	_static_layer.draw_line(Vector2(16, 72), Vector2(ProtoLayout.BOARD_WIDTH - 16, 72), Color(0.82, 0.84, 0.88), 1.5)
	_static_layer.draw_line(Vector2(16, 342), Vector2(ProtoLayout.BOARD_WIDTH - 16, 342), Color(0.82, 0.84, 0.88), 1.5)

	_static_layer.draw_line(Vector2(36, 20), Vector2(ProtoLayout.BOARD_WIDTH - 24, 20), Color(0.88, 0.25, 0.25, 0.85), 2.2)
	_static_layer.draw_line(Vector2(36, 67), Vector2(ProtoLayout.BOARD_WIDTH - 24, 67), Color(0.18, 0.44, 0.88, 0.85), 2.2)
	_static_layer.draw_line(Vector2(36, 348), Vector2(ProtoLayout.BOARD_WIDTH - 24, 348), Color(0.88, 0.25, 0.25, 0.85), 2.2)
	_static_layer.draw_line(Vector2(36, 396), Vector2(ProtoLayout.BOARD_WIDTH - 24, 396), Color(0.18, 0.44, 0.88, 0.85), 2.2)

	SketchyFx.draw_crisp_string(_static_layer, font, Vector2(14, 37), "+", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(0.86, 0.2, 0.2), s, off)
	SketchyFx.draw_crisp_string(_static_layer, font, Vector2(15, 61), "-", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color(0.16, 0.42, 0.86), s, off)
	SketchyFx.draw_crisp_string(_static_layer, font, Vector2(14, 365), "+", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(0.86, 0.2, 0.2), s, off)
	SketchyFx.draw_crisp_string(_static_layer, font, Vector2(15, 389), "-", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color(0.16, 0.42, 0.86), s, off)

	var trench := Rect2(24, ProtoLayout.TRENCH_TOP_Y, ProtoLayout.BOARD_WIDTH - 48, ProtoLayout.TRENCH_BOT_Y - ProtoLayout.TRENCH_TOP_Y)
	_static_layer.draw_rect(trench, Color(0.90, 0.91, 0.93, 1.0))
	_static_layer.draw_rect(trench, Color(0.70, 0.73, 0.78, 1.0), false, 1.2)

	for i in range(5):
		SketchyFx.draw_crisp_string(_static_layer, font, Vector2(16, ProtoLayout.STRIP_TOP_Y[i] + 5), ProtoLayout.STRIP_TOP_ROWS[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(0.38, 0.42, 0.50), s, off)
		SketchyFx.draw_crisp_string(_static_layer, font, Vector2(16, ProtoLayout.STRIP_BOT_Y[i] + 5), ProtoLayout.STRIP_BOT_ROWS[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(0.38, 0.42, 0.50), s, off)

	for col in range(1, ProtoLayout.NUM_COLS + 1):
		if col == 1 or col % 5 == 0:
			var x := ProtoLayout.BOARD_MARGIN_X + float(col - 1) * ProtoLayout.HOLE_SPACING
			SketchyFx.draw_crisp_string(_static_layer, font, Vector2(x - 6, 82), str(col), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(0.40, 0.44, 0.52), s, off)
			SketchyFx.draw_crisp_string(_static_layer, font, Vector2(x - 6, 338), str(col), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(0.40, 0.44, 0.52), s, off)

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

	if circuit != null:
		if selected_wire_idx >= 0 and selected_wire_idx < circuit.proto_wires.size():
			var w: Dictionary = circuit.proto_wires[selected_wire_idx]
			var h1: String = w["from"]
			var h2: String = w["to"]
			if ProtoLayout.has_hole(h1) and ProtoLayout.has_hole(h2):
				var pts := _get_wire_polyline(w, selected_wire_idx)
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


var _draw_scale: float = 1.0
var _draw_offset: Vector2 = Vector2.ZERO
var _wire_polyline_cache: Dictionary = {} # wire_idx -> PackedVector2Array


func _draw_text(font: Font, pos: Vector2, text: String, font_size: int, col: Color) -> void:
	SketchyFx.draw_crisp_string(self, font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, col, _draw_scale, _draw_offset)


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
	_draw_scale = s
	_draw_offset = off

	draw_set_transform(off, 0.0, Vector2(s, s))

	var hl_buses := _get_active_highlight_buses()
	_draw_internal_buses(hl_buses)
	_draw_holes(hl_buses)

	if circuit != null:
		_draw_proto_wires(hl_buses)
		_draw_components()

	draw_set_transform(off, 0.0, Vector2(s, s))
	_draw_tool_preview()
	SketchyFx.draw_particles(self, _particles)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_internal_buses(hl_buses: Dictionary) -> void:
	if hl_buses.is_empty() or _hover_fade <= 0.01:
		return
	var accent := CircuitData.COLOR_FIECHAN
	for bus_id in hl_buses:
		var r := ProtoLayout.get_bus_rect(bus_id)
		if r.size == Vector2.ZERO:
			continue
		var is_primary: bool = (hl_buses[bus_id] == "primary")
		var fill_a: float = (0.14 if is_primary else 0.07) * _hover_fade
		var border_a: float = (0.52 if is_primary else 0.26) * _hover_fade
		var border_w: float = 1.35 if is_primary else 1.0
		draw_rect(r, Color(accent.r, accent.g, accent.b, fill_a))
		draw_rect(r, Color(accent.r, accent.g, accent.b, border_a), false, border_w)


func _draw_holes(hl_buses: Dictionary) -> void:
	var accent := CircuitData.COLOR_FIECHAN
	if _hover_fade > 0.01:
		for bus_id in hl_buses:
			var is_primary: bool = (hl_buses[bus_id] == "primary")
			var rim_col := Color(accent.r, accent.g, accent.b, (0.46 if is_primary else 0.22) * _hover_fade)
			var core_col := Color(0.55, 0.88, 1.0, (0.60 if is_primary else 0.34) * _hover_fade)
			var holes: Array = _bus_holes_cache.get(bus_id, [])
			for hid in holes:
				var pos := ProtoLayout.get_hole_pos(hid)
				draw_rect(Rect2(pos - Vector2(5.4, 5.4), Vector2(10.8, 10.8)), rim_col, false, 1.0)
				draw_rect(Rect2(pos - Vector2(1.7, 1.7), Vector2(3.4, 3.4)), core_col)

	for hid in [hovered_hole, wire_start_hole]:
		if not hid.is_empty() and ProtoLayout.has_hole(hid):
			var pos := ProtoLayout.get_hole_pos(hid)
			draw_rect(Rect2(pos - Vector2(6.8, 6.8), Vector2(13.6, 13.6)), Color(accent.r, accent.g, accent.b, 0.14))
			draw_rect(Rect2(pos - Vector2(6.8, 6.8), Vector2(13.6, 13.6)), Color(accent.r, accent.g, accent.b, 0.88), false, 1.8)


func _get_wire_polyline(w: Dictionary, wire_idx: int) -> PackedVector2Array:
	if wire_idx != _dragging_wire_idx and _wire_polyline_cache.has(wire_idx):
		return _wire_polyline_cache[wire_idx]
	var h1: String = w["from"]
	var h2: String = w["to"]
	var p1 := ProtoLayout.get_hole_pos(h1)
	var p2 := ProtoLayout.get_hole_pos(h2)
	var pts: PackedVector2Array
	if w.has("waypoints") and w["waypoints"] is Array and w["waypoints"].size() >= 2:
		pts = PackedVector2Array()
		for pt in w["waypoints"]:
			pts.append(Vector2(pt))
		pts[0] = p1
		pts[pts.size() - 1] = p2
	else:
		var elbow: int = int(w.get("elbow", 0))
		var occupied_segments: Array = []
		if circuit != null:
			var limit := mini(wire_idx, circuit.proto_wires.size())
			for j in range(limit):
				var pw: Dictionary = circuit.proto_wires[j]
				if ProtoLayout.has_hole(pw["from"]) and ProtoLayout.has_hole(pw["to"]):
					ProtoLayout.append_polyline_segments(_get_wire_polyline(pw, j), occupied_segments)
		pts = ProtoLayout.compute_smart_proto_path(h1, h2, wire_idx, elbow, occupied_segments)
	if wire_idx != _dragging_wire_idx:
		_wire_polyline_cache[wire_idx] = pts
	return pts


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
		var pts := _get_wire_polyline(w, i)

		var b1 := ProtoLayout.get_bus_id(h1)
		var b2 := ProtoLayout.get_bus_id(h2)
		var is_guide_focus: bool = (guide_mode and guide_focus_item == wkey)
		var is_net_hl: bool = hl_buses.has(b1) or hl_buses.has(b2)
		var is_sel: bool = (i == selected_wire_idx)

		if is_sel:
			draw_polyline(pts, SketchyFx.OUTLINE_BACKING, 12.2, true)
			draw_polyline(pts, SketchyFx.WHITE_OUTLINE, 9.6, true)
		elif is_guide_focus:
			draw_polyline(pts, Color(CircuitData.COLOR_FIECHAN.r, CircuitData.COLOR_FIECHAN.g, CircuitData.COLOR_FIECHAN.b, 0.78), 7.2, true)
		elif is_net_hl and _hover_fade > 0.01:
			var halo_col := Color(CircuitData.COLOR_FIECHAN.r, CircuitData.COLOR_FIECHAN.g, CircuitData.COLOR_FIECHAN.b, 0.30 * _hover_fade)
			draw_polyline(pts, halo_col, 6.4, true)

		SketchyFx.draw_styled_wire(self, pts, col, ink_col, 1.0, true)

		if is_sel:
			SketchyFx.draw_white_circle_outline(self, p1, 8.2)
			SketchyFx.draw_white_circle_outline(self, p2, 8.2)
			draw_circle(p1, 5.2, CircuitData.COLOR_FIECHAN)
			draw_circle(p2, 5.2, CircuitData.COLOR_FIECHAN)
			draw_circle(p1, 2.5, Color.WHITE)
			draw_circle(p2, 2.5, Color.WHITE)
			# Tinkercad-style corner bend handles
			for k in range(1, pts.size() - 1):
				var cp := pts[k]
				SketchyFx.draw_white_circle_outline(self, cp, 7.6)
				draw_circle(cp, 5.2, Color(0.18, 0.72, 0.98, 1.0))
				draw_circle(cp, 2.2, Color.WHITE)
			# Segment midpoint handles (to adjust height/width or insert bend)
			for k in range(pts.size() - 1):
				if pts[k].distance_to(pts[k + 1]) >= 20.0:
					var mp := (pts[k] + pts[k + 1]) * 0.5
					draw_circle(mp, 4.8, Color(0.15, 0.18, 0.25, 0.85))
					draw_circle(mp, 3.2, Color(0.98, 0.82, 0.28, 1.0))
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
	# Draw selected/dragged component on top so white outline & zoom pop cleanly
	if not selected_comp_id.is_empty() and selected_comp_id in sorted_cids:
		sorted_cids.erase(selected_comp_id)
		sorted_cids.append(selected_comp_id)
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
			"gnd":
				_draw_proto_gnd(cid, comp, pp, is_sel)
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
			"electrolytic_cap":
				_draw_proto_electrolytic_cap(cid, comp, pp, is_sel)
			"diode":
				_draw_proto_diode(cid, comp, pp, is_sel)
		if cid == selected_comp_id and not guide_mode:
			var handle_r := 8.5 if t in ["resistor", "led", "diode", "capacitor", "electrolytic_cap", "potentiometer", "battery"] else 5.5
			for pname in pp:
				var hid: String = pp[pname]
				if ProtoLayout.has_hole(hid):
					var ppos := ProtoLayout.get_hole_pos(hid)
					SketchyFx.draw_white_circle_outline(self, ppos, handle_r)
					draw_circle(ppos, handle_r - 1.2, CircuitData.COLOR_FIECHAN, false, 1.8)
					draw_circle(ppos, 2.8, Color.WHITE)
	_current_guide_key = ""
	_rotate_btn_rect = Rect2()
	if not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id) and not guide_mode:
		var sel_comp: Dictionary = circuit.components[selected_comp_id]
		var info := SketchyFx.format_component_callout(selected_comp_id, sel_comp)
		var anchor := _get_proto_callout_anchor(selected_comp_id, sel_comp)
		var callout_rect := SketchyFx.draw_tinkercad_callout(self, _font(), anchor, info["title"], info["subtitle"], _draw_scale, _draw_offset, size)
		if str(sel_comp.get("type", "")) in ["resistor", "led", "diode", "capacitor", "electrolytic_cap", "potentiometer", "lm324", "lm741"]:
			_rotate_btn_rect = SketchyFx.draw_floating_rotate_button(self, callout_rect, size, _rotate_btn_hovered, _rotate_btn_pressed)


func _get_proto_callout_anchor(cid: String, comp: Dictionary) -> Vector2:
	var anim := _get_comp_anim(cid)
	var lift: float = anim["lift"]
	var t: String = str(comp.get("type", ""))
	if t == "battery":
		var r := _get_battery_rect(comp)
		return Vector2(r.get_center().x, r.position.y - 4.0 - lift * 0.45)
	var pp: Dictionary = comp.get("meta", {}).get("proto_pins", {})
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	for pname in pp:
		var hid: String = pp[pname]
		if ProtoLayout.has_hole(hid):
			var p := ProtoLayout.get_hole_pos(hid)
			min_x = minf(min_x, p.x)
			max_x = maxf(max_x, p.x)
			min_y = minf(min_y, p.y)
	if min_x < INF:
		var pad_top := 14.0
		if t in ["lm324", "lm741", "seven_seg"]:
			pad_top = 18.0
		elif t == "potentiometer":
			pad_top = 24.0
		return Vector2((min_x + max_x) * 0.5, min_y - pad_top - lift * 0.45)
	return Vector2(200, 120)


func _scale_rect_about_center(r: Rect2, sc: float, lift: float) -> Rect2:
	var c := r.get_center() + Vector2(0.0, -lift * 0.45)
	var ns := r.size * sc
	return Rect2(c - ns * 0.5, ns)


func _get_battery_rect(comp: Dictionary) -> Rect2:
	var meta: Dictionary = comp.get("meta", {})
	var is_vin: bool = bool(meta.get("is_vin", false))
	var default_pos := Vector2(-94, 132) if is_vin else Vector2(-94, 16)
	var sz := Vector2(78, 82) if is_vin else Vector2(78, 96)
	var pos: Vector2 = Vector2(meta.get("proto_bench_pos", default_pos)) if meta.has("proto_bench_pos") else default_pos
	return Rect2(pos, sz)


func _draw_proto_battery(cid: String, comp: Dictionary, pp: Dictionary, is_sel: bool) -> void:
	var anim := _get_comp_anim(cid)
	var sc: float = anim["scale"]
	var lift: float = anim["lift"]
	var base_rect := _get_battery_rect(comp)
	if comp.get("meta", {}).get("is_vin", false):
		var vin_rect := _scale_rect_about_center(base_rect, sc, lift)
		draw_rect(Rect2(vin_rect.position + Vector2(3.0 + lift * 0.4, 4.0 + lift * 0.7), vin_rect.size), Color(0.08, 0.12, 0.20, 0.22))
		if is_sel:
			SketchyFx.draw_white_rect_outline(self, vin_rect, 4.5)
		var is_neg12: bool = (str(comp.get("value", "")) == "-12V")
		draw_rect(vin_rect, Color(0.20, 0.16, 0.22, 1.0) if is_neg12 else Color(0.14, 0.28, 0.42, 1.0))
		draw_rect(vin_rect, CircuitData.COLOR_INK, false, 2.2)
		var f_vin := _font()
		_draw_text(f_vin, vin_rect.position + Vector2(10, 26), "VEE (-12V)" if is_neg12 else "Vin", 13, Color.WHITE)
		_draw_text(f_vin, vin_rect.position + Vector2(10, 50), "-12.0 V" if is_neg12 else "%.1f V" % circuit.sim_vin, 14, Color(0.95, 0.55, 0.55) if is_neg12 else Color(0.45, 0.92, 1.0))
		var vp_pos := ProtoLayout.get_hole_pos(pp.get("pos", ""))
		var vn_pos := ProtoLayout.get_hole_pos(pp.get("neg", ""))
		if vp_pos != Vector2.ZERO:
			var vp_origin_x := vin_rect.position.x if vp_pos.x < vin_rect.position.x else vin_rect.position.x + vin_rect.size.x
			var vp_start := Vector2(vp_origin_x, vin_rect.position.y + 22)
			var vp_elbow_x := vp_origin_x + (-10.0 if vp_pos.x < vin_rect.position.x else 10.0)
			var vp_pts := PackedVector2Array([vp_start, Vector2(vp_elbow_x, vp_start.y), Vector2(vp_elbow_x, vp_pos.y), vp_pos])
			SketchyFx.draw_styled_wire(self, vp_pts, Color(0.20, 0.65, 0.98), CircuitData.COLOR_INK, 1.0, true)
		if vn_pos != Vector2.ZERO:
			var vn_origin_x := vin_rect.position.x if vn_pos.x < vin_rect.position.x else vin_rect.position.x + vin_rect.size.x
			var vn_start := Vector2(vn_origin_x, vin_rect.position.y + 60)
			var vn_elbow_x := vn_origin_x + (-6.0 if vn_pos.x < vin_rect.position.x else 6.0)
			var vn_pts := PackedVector2Array([vn_start, Vector2(vn_elbow_x, vn_start.y), Vector2(vn_elbow_x, vn_pos.y), vn_pos])
			SketchyFx.draw_styled_wire(self, vn_pts, CircuitData.COLOR_GND, CircuitData.COLOR_INK, 1.0, true)
		return
	var bat_rect := _scale_rect_about_center(base_rect, sc, lift)
	draw_rect(Rect2(bat_rect.position + Vector2(3.5 + lift * 0.4, 4.5 + lift * 0.7), bat_rect.size), Color(0.08, 0.12, 0.20, 0.22))
	if is_sel:
		SketchyFx.draw_white_rect_outline(self, bat_rect, 4.5)
	var bv := CircuitData.parse_voltage(str(comp.get("value", "5V")), 5.0)
	var hdr_col := Color(0.88, 0.58, 0.16, 1.0)
	var wire_pos_col := CircuitData.COLOR_VCC
	var lbl_pos_txt := "+ VCC"
	var lbl_pos_col := Color(1.0, 0.55, 0.55)
	var lbl_neg_txt := "- GND"
	var lbl_neg_col := Color(0.65, 0.80, 1.0)
	if bv < 0.0:
		hdr_col = Color(0.56, 0.20, 0.44, 1.0)
		wire_pos_col = Color(0.72, 0.32, 0.88, 1.0)
		lbl_pos_txt = "- VEE"
		lbl_pos_col = Color(0.95, 0.65, 1.0)
		lbl_neg_txt = "GND 0V"
	elif absf(bv) < 1e-9:
		hdr_col = Color(0.42, 0.46, 0.52, 1.0)
		wire_pos_col = Color(0.55, 0.58, 0.64, 1.0)
		lbl_pos_txt = "0V"
		lbl_pos_col = Color(0.82, 0.85, 0.90)
		lbl_neg_txt = "GND"

	draw_rect(bat_rect, Color(0.18, 0.22, 0.30, 1.0))
	draw_rect(Rect2(bat_rect.position, Vector2(bat_rect.size.x, 26 * sc)), hdr_col)
	draw_line(bat_rect.position + Vector2(4, 4), bat_rect.position + Vector2(bat_rect.size.x - 4, 4), Color(1, 1, 1, 0.38), 2.0)
	draw_rect(bat_rect, CircuitData.COLOR_INK, false, 2.4)

	var font := _font()
	_draw_text(font, bat_rect.position + Vector2(6, 18), "FUENTE %s" % cid, 11, Color.WHITE)
	var val_txt := str(comp["value"])
	var val_len := val_txt.length()
	var val_sz := 14 if val_len <= 5 else (12 if val_len <= 8 else (10 if val_len <= 11 else 8))
	var tw := font.get_string_size(val_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, val_sz).x
	var tx := bat_rect.position.x + maxf(4.0, (bat_rect.size.x - tw) * 0.5)
	_draw_text(font, Vector2(tx, bat_rect.position.y + 50.0), val_txt, val_sz, Color.WHITE)
	_draw_text(font, bat_rect.position + Vector2(8, 76), lbl_pos_txt, 11, lbl_pos_col)
	_draw_text(font, bat_rect.position + Vector2(8, 90), lbl_neg_txt, 11, lbl_neg_col)

	var h_pos: String = pp.get("pos", "")
	var h_neg: String = pp.get("neg", "")
	if ProtoLayout.has_hole(h_pos):
		var p := ProtoLayout.get_hole_pos(h_pos)
		var exit_x := bat_rect.position.x if p.x < bat_rect.position.x else bat_rect.position.x + bat_rect.size.x
		var start_p := Vector2(exit_x, bat_rect.position.y + 16.0 * sc)
		var elbow_x := exit_x + (-10.0 if p.x < bat_rect.position.x else 10.0)
		var pts := PackedVector2Array([start_p, Vector2(p.x, start_p.y), p])
		if absf(p.y - start_p.y) > 1.0:
			pts = PackedVector2Array([start_p, Vector2(elbow_x, start_p.y), Vector2(elbow_x, p.y), p])
		SketchyFx.draw_styled_wire(self, pts, wire_pos_col, CircuitData.COLOR_INK, 1.0, true)
	if ProtoLayout.has_hole(h_neg):
		var p := ProtoLayout.get_hole_pos(h_neg)
		var exit_x := bat_rect.position.x if p.x < bat_rect.position.x else bat_rect.position.x + bat_rect.size.x
		var start_p := Vector2(exit_x, bat_rect.position.y + 40.0 * sc)
		var elbow_x := exit_x + (-6.0 if p.x < bat_rect.position.x else 6.0)
		var pts := PackedVector2Array([start_p, Vector2(elbow_x, start_p.y), Vector2(elbow_x, p.y), p])
		SketchyFx.draw_styled_wire(self, pts, CircuitData.COLOR_GND, CircuitData.COLOR_INK, 1.0, true)


func _draw_proto_gnd(cid: String, _comp: Dictionary, pp: Dictionary, is_sel: bool) -> void:
	var hid: String = str(pp.get("gnd", ""))
	if hid.is_empty() or not ProtoLayout.has_hole(hid):
		return
	var p := ProtoLayout.get_hole_pos(hid)
	if is_sel:
		SketchyFx.draw_white_circle_outline(self, p, 9.5)
	draw_circle(p, 5.2, CircuitData.COLOR_GND)
	draw_circle(p, 5.2, Color.WHITE, false, 1.4)
	var is_bot := hid.begins_with("rail_bot_")
	var dy := 11.0 if is_bot else -11.0
	draw_line(p, p + Vector2(0.0, dy * 0.65), CircuitData.COLOR_GND, 2.2)
	draw_line(p + Vector2(-7.0, dy * 0.65), p + Vector2(7.0, dy * 0.65), CircuitData.COLOR_GND, 2.2)
	draw_line(p + Vector2(-4.5, dy * 0.95), p + Vector2(4.5, dy * 0.95), CircuitData.COLOR_GND, 2.0)
	draw_line(p + Vector2(-2.0, dy * 1.25), p + Vector2(2.0, dy * 1.25), CircuitData.COLOR_GND, 1.8)
	var font := _font()
	var lbl_pos := p + Vector2(-12.0, dy * 2.15 if is_bot else dy * 1.65)
	draw_string(font, lbl_pos, cid, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CircuitData.COLOR_GND)


func _collect_used_proto_holes() -> Dictionary:
	var used: Dictionary = {}
	if circuit == null:
		return used
	for c_id in circuit.components:
		var cpp: Dictionary = circuit.components[c_id].get("meta", {}).get("proto_pins", {})
		for pk in cpp:
			var h := str(cpp[pk])
			if not h.is_empty():
				used[h] = true
	for w in circuit.proto_wires:
		used[str(w.get("from", ""))] = true
		used[str(w.get("to", ""))] = true
	return used


func _pick_free_hole_in_bus(hole: String, used_override: Dictionary = {}) -> String:
	var used: Dictionary = _collect_used_proto_holes() if used_override.is_empty() else used_override
	if not hole.is_empty() and not used.has(hole):
		return hole
	var bus := ProtoLayout.get_bus_id(hole)
	if bus.is_empty():
		return ""
	for h in ProtoLayout.get_holes_in_bus(bus):
		if not used.has(h):
			return h
	return ""


func _has_gnd_on_bus(bus_id: String) -> bool:
	if circuit == null or bus_id.is_empty():
		return false
	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		if str(comp.get("type", "")) != "gnd":
			continue
		var hid := str(comp.get("meta", {}).get("proto_pins", {}).get("gnd", ""))
		if not hid.is_empty() and ProtoLayout.get_bus_id(hid) == bus_id:
			return true
	return false


func _pick_nearest_free_rail_hole(rail_bus: String, target_col: int, used: Dictionary) -> String:
	for offset in range(0, ProtoLayout.NUM_COLS + 1):
		var candidates: Array[int] = [target_col + offset, target_col - offset]
		if offset == 0:
			candidates = [target_col]
		for c in candidates:
			if c >= 1 and c <= ProtoLayout.NUM_COLS:
				var h := ProtoLayout.make_rail_hole(rail_bus, c)
				if not h.is_empty() and not used.has(h):
					return h
	return ""


func _pick_auto_neg_rail_hole(anchor_hole: String) -> String:
	var used := _collect_used_proto_holes()
	var info := ProtoLayout.parse_hole(anchor_hole)
	var target_col := int(info.get("col", 2))
	var prefer_bot: bool = anchor_hole.begins_with("rail_bot_") or (str(info.get("kind", "")) == "strip" and str(info.get("half", "top")) == "bot")
	var rails: Array[String] = ["rail_top_neg", "rail_bot_neg"]
	if prefer_bot:
		rails = ["rail_bot_neg", "rail_top_neg"]
	for rail_bus in rails:
		var h := _pick_nearest_free_rail_hole(rail_bus, target_col, used)
		if not h.is_empty():
			return h
	return ""


func _auto_bridge_neg_rails_if_needed() -> void:
	if circuit == null:
		return
	var top_used := false
	var bot_used := false
	var used := _collect_used_proto_holes()
	for h in used:
		if str(h).begins_with("rail_top_neg_"):
			top_used = true
		elif str(h).begins_with("rail_bot_neg_"):
			bot_used = true
	if not (top_used and bot_used):
		return
	for w in circuit.proto_wires:
		var b1 := ProtoLayout.get_bus_id(str(w.get("from", "")))
		var b2 := ProtoLayout.get_bus_id(str(w.get("to", "")))
		if (b1 == "rail_top_neg" and b2 == "rail_bot_neg") or (b1 == "rail_bot_neg" and b2 == "rail_top_neg"):
			return
	for bc in range(ProtoLayout.NUM_COLS, 0, -1):
		var h_top := ProtoLayout.make_rail_hole("rail_top_neg", bc)
		var h_bot := ProtoLayout.make_rail_hole("rail_bot_neg", bc)
		if not used.has(h_top) and not used.has(h_bot):
			circuit.add_proto_wire(h_top, h_bot, CircuitData.COLOR_GND, 0)
			return


func _draw_proto_resistor(cid: String, comp: Dictionary, _pp: Dictionary, is_sel: bool) -> void:
	var pts := _get_component_endpoints(comp)
	if pts.size() < 2:
		return
	var anim := _get_comp_anim(cid)
	var sc: float = anim["scale"]
	var lift: float = anim["lift"]
	var rot_rad := deg_to_rad(float(anim["rot_offset"]))

	var p1 := pts[0]
	var p2 := pts[1]
	var mid := (p1 + p2) * 0.5 + Vector2(0.0, -lift * 0.45)
	var base_dir := (p2 - p1).normalized()
	var dir := base_dir.rotated(rot_rad)

	# Metallic leads with shine
	draw_line(p1, mid - dir * 18.0 * sc, Color(0.50, 0.54, 0.62), 3.8)
	draw_line(p2, mid + dir * 18.0 * sc, Color(0.50, 0.54, 0.62), 3.8)
	draw_line(p1, mid - dir * 18.0 * sc, Color(0.84, 0.88, 0.94), 1.3)
	draw_line(p2, mid + dir * 18.0 * sc, Color(0.84, 0.88, 0.94), 1.3)
	draw_circle(p1, 4.0, CircuitData.COLOR_INK)
	draw_circle(p1, 2.0, SketchyFx.COPPER_SHINE)
	draw_circle(p2, 4.0, CircuitData.COLOR_INK)
	draw_circle(p2, 2.0, SketchyFx.COPPER_SHINE)

	# Body geometry with overshoot rotation & grab zoom!
	var body_len := minf(44.0, p1.distance_to(p2) * 0.68) * sc
	var body_w := 15.0 * sc
	var perp := Vector2(-dir.y, dir.x)
	var c0 := mid - dir * (body_len * 0.5)
	var c1 := mid + dir * (body_len * 0.5)
	var poly := PackedVector2Array([
		c0 - perp * (body_w * 0.5),
		c1 - perp * (body_w * 0.5),
		c1 + perp * (body_w * 0.5),
		c0 + perp * (body_w * 0.5),
	])

	# Soft drop shadow
	var sh := Vector2(2.2 + lift * 0.4, 3.0 + lift * 0.7)
	var sh_poly := PackedVector2Array([poly[0] + sh, poly[1] + sh, poly[2] + sh, poly[3] + sh])
	draw_colored_polygon(sh_poly, Color(0.08, 0.12, 0.20, 0.19))

	if is_sel:
		SketchyFx.draw_white_poly_outline(self, poly, 7.6 * sc)

	# Ceramic body + subtle end caps + glossy top highlight
	draw_colored_polygon(poly, _gcol(Color(0.94, 0.83, 0.62, 1.0)))
	draw_circle(c0 + dir * (3.0 * sc), body_w * 0.52, _gcol(Color(0.90, 0.77, 0.54, 1.0)))
	draw_circle(c1 - dir * (3.0 * sc), body_w * 0.52, _gcol(Color(0.90, 0.77, 0.54, 1.0)))
	draw_line(c0 - perp * (body_w * 0.28), c1 - perp * (body_w * 0.28), Color(1.0, 0.98, 0.92, 0.55), 2.4 * sc)
	draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), _gcol(CircuitData.COLOR_INK), 2.1)

	# IEC Color Bands by resistor value
	var bands := CircuitData.get_resistor_band_colors(comp["value"], comp.get("meta", {}))
	for idx in range(bands.size()):
		var t_pos := -0.30 + float(idx) * 0.19
		var bx := mid + dir * (body_len * t_pos)
		draw_line(bx - perp * (body_w * 0.45), bx + perp * (body_w * 0.45), _gcol(bands[idx]), 3.5 * sc)


func _get_resistor_bands(val: String) -> Array[Color]:
	return CircuitData.get_resistor_band_colors(val)


func _draw_proto_led(cid: String, comp: Dictionary, _pp: Dictionary, is_sel: bool, is_lit: bool, is_over: bool, is_rev: bool) -> void:
	var pts := _get_component_endpoints(comp)
	if pts.size() < 2:
		return
	var anim := _get_comp_anim(cid)
	var sc: float = anim["scale"]
	var lift: float = anim["lift"]
	var rot_rad := deg_to_rad(float(anim["rot_offset"]))

	var p_a := pts[0]
	var p_c := pts[1]
	var mid := (p_a + p_c) * 0.5 + Vector2(0.0, -lift * 0.45)

	# Anode (+) and Cathode (-) leads
	draw_line(p_a, mid, Color(0.76, 0.78, 0.84), 3.2)
	draw_line(p_c, mid, Color(0.50, 0.54, 0.60), 3.2)
	draw_circle(p_a, 4.2, Color(0.86, 0.22, 0.22))
	draw_circle(p_c, 4.2, CircuitData.COLOR_INK)

	var lc_name: String = comp["meta"].get("led_color", "red")
	var base_col: Color = CircuitData.LED_COLORS.get(lc_name, CircuitData.LED_COLORS["red"])

	# Soft drop shadow
	draw_circle(mid + Vector2(2.4 + lift * 0.4, 3.2 + lift * 0.7), 12.2 * sc, Color(0.08, 0.12, 0.20, 0.20))

	if is_sel:
		SketchyFx.draw_white_circle_outline(self, mid, 16.0 * sc)

	draw_circle(mid, 12.0 * sc, _gcol(CircuitData.COLOR_INK))
	draw_circle(mid, 10.0 * sc, _gcol(base_col.lightened(0.32) if is_lit else base_col.darkened(0.22)))
	# Glossy dome specular highlights
	var hi_off := Vector2(-3.2, -3.2).rotated(rot_rad) * sc
	draw_circle(mid + hi_off, 3.1 * sc, _gcol(Color(1, 1, 1, 0.85)))
	draw_circle(mid + hi_off * 0.4 + Vector2(2.5, 2.5) * sc, 1.3 * sc, _gcol(Color(1, 1, 1, 0.45)))

	var font := _font()
	_draw_text(font, p_a + Vector2(-4, -8), "+", 12, Color(0.82, 0.16, 0.16))
	_draw_text(font, p_c + Vector2(-3, -8), "-", 13, CircuitData.COLOR_INK)

	if is_over:
		_draw_text(font, mid + Vector2(14, 4), "⚠ Sin R!", 12, Color(0.85, 0.42, 0.0))
	elif is_rev:
		_draw_text(font, mid + Vector2(14, 4), "↺ Al revés", 12, Color(0.75, 0.2, 0.2))


func _draw_proto_seven_seg(cid: String, comp: Dictionary, pp: Dictionary, is_sel: bool, lit_segs: Array) -> void:
	var h_tl: String = pp.get("g", "")
	var h_br: String = pp.get("dp", "")
	var p_tl := Vector2.ZERO
	var p_br := Vector2.ZERO
	if ProtoLayout.has_hole(h_tl) and ProtoLayout.has_hole(h_br):
		p_tl = ProtoLayout.get_hole_pos(h_tl)
		p_br = ProtoLayout.get_hole_pos(h_br)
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

	var anim := _get_comp_anim(cid)
	var sc: float = anim["scale"]
	var lift: float = anim["lift"]
	var raw_box := Rect2(p_tl.x - 10.0, p_tl.y - 4.0, (p_br.x - p_tl.x) + 20.0, (p_br.y - p_tl.y) + 8.0)
	var box := _scale_rect_about_center(raw_box, sc, lift)

	draw_rect(Rect2(box.position + Vector2(3.0 + lift * 0.4, 4.0 + lift * 0.7), box.size), Color(0.08, 0.12, 0.20, 0.22))
	if is_sel:
		SketchyFx.draw_white_rect_outline(self, box, 4.5)
	draw_rect(box, Color(0.14, 0.16, 0.20, 1.0))
	draw_rect(box, CircuitData.COLOR_INK, false, 2.4)

	var cx := box.position.x + box.size.x * 0.5
	var cy := box.position.y + box.size.y * 0.5
	var sw := 20.0 * sc
	var sh := 16.0 * sc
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
		draw_line(pts[0], pts[1], col, 3.8 if on else 2.6)
	var dp_on: bool = "dp" in lit_segs
	draw_circle(Vector2(cx + sw * 0.85, cy + sh), 2.5, Color(1.0, 0.28, 0.28) if dp_on else Color(0.28, 0.30, 0.35))

	# 7-seg label removed (shown in Tinkercad callout on selection)


func _draw_proto_lm324(cid: String, _comp: Dictionary, pp: Dictionary, is_sel: bool) -> void:
	var p1_pos := ProtoLayout.get_hole_pos(pp.get("p1", ""))
	var p7_pos := ProtoLayout.get_hole_pos(pp.get("p7", ""))
	var p14_pos := ProtoLayout.get_hole_pos(pp.get("p14", ""))
	if p1_pos == Vector2.ZERO or p7_pos == Vector2.ZERO or p14_pos == Vector2.ZERO:
		return

	var minx := 99999.0
	var maxx := -99999.0
	var miny := 99999.0
	var maxy := -99999.0
	for i in range(1, 15):
		var pin_pos := ProtoLayout.get_hole_pos(pp.get("p%d" % i, ""))
		if pin_pos != Vector2.ZERO:
			minx = minf(minx, pin_pos.x)
			maxx = maxf(maxx, pin_pos.x)
			miny = minf(miny, pin_pos.y)
			maxy = maxf(maxy, pin_pos.y)
	var center_y := (miny + maxy) * 0.5
	for i in range(1, 15):
		var pin_pos := ProtoLayout.get_hole_pos(pp.get("p%d" % i, ""))
		if pin_pos != Vector2.ZERO:
			var leg_dir := -8.0 if pin_pos.y > center_y else 8.0
			draw_line(pin_pos, pin_pos + Vector2(0, leg_dir), Color(0.78, 0.81, 0.86), 3.2)
			draw_line(pin_pos, pin_pos + Vector2(0, leg_dir), Color(0.95, 0.97, 1.0), 1.0)

	var anim := _get_comp_anim(cid)
	var sc: float = anim["scale"]
	var lift: float = anim["lift"]
	var raw_rect := Rect2(minx - 9.0, miny + 4.0, (maxx - minx) + 18.0, (maxy - miny) - 8.0)
	var body_rect := _scale_rect_about_center(raw_rect, sc, lift)

	draw_rect(Rect2(body_rect.position + Vector2(2.8 + lift * 0.4, 3.8 + lift * 0.7), body_rect.size), Color(0.08, 0.12, 0.20, 0.22))
	if is_sel:
		SketchyFx.draw_white_rect_outline(self, body_rect, 4.2)
	draw_rect(body_rect, _gcol(Color(0.14, 0.16, 0.20, 1.0)))
	draw_line(body_rect.position + Vector2(3, 3), body_rect.position + Vector2(body_rect.size.x - 3, 3), Color(1, 1, 1, 0.16), 1.8)
	draw_rect(body_rect, _gcol(CircuitData.COLOR_INK), false, 2.0)

	var flipped := p1_pos.x > p7_pos.x
	var notch_x := body_rect.end.x if flipped else body_rect.position.x
	var notch_center := Vector2(notch_x, body_rect.position.y + body_rect.size.y * 0.5)
	draw_circle(notch_center, 5.5, Color(0.28, 0.31, 0.36))
	var dot_pos := Vector2(body_rect.end.x - 8.0, body_rect.position.y + 6.0) if flipped else Vector2(body_rect.position.x + 8.0, body_rect.end.y - 6.0)
	draw_circle(dot_pos, 2.5, Color(0.88, 0.90, 0.94))

	var f := _font()
	_draw_text(f, Vector2(body_rect.position.x + 22, body_rect.position.y + 18), "LM324", 12, Color(0.92, 0.94, 0.98))


func _draw_proto_lm741(cid: String, _comp: Dictionary, pp: Dictionary, is_sel: bool) -> void:
	var p1_pos := ProtoLayout.get_hole_pos(pp.get("p1", ""))
	var p4_pos := ProtoLayout.get_hole_pos(pp.get("p4", ""))
	var p8_pos := ProtoLayout.get_hole_pos(pp.get("p8", ""))
	if p1_pos == Vector2.ZERO or p4_pos == Vector2.ZERO or p8_pos == Vector2.ZERO:
		return

	var minx := 99999.0
	var maxx := -99999.0
	var miny := 99999.0
	var maxy := -99999.0
	for i in range(1, 9):
		var pin_pos := ProtoLayout.get_hole_pos(pp.get("p%d" % i, ""))
		if pin_pos != Vector2.ZERO:
			minx = minf(minx, pin_pos.x)
			maxx = maxf(maxx, pin_pos.x)
			miny = minf(miny, pin_pos.y)
			maxy = maxf(maxy, pin_pos.y)
	var center_y := (miny + maxy) * 0.5
	for i in range(1, 9):
		var pin_pos := ProtoLayout.get_hole_pos(pp.get("p%d" % i, ""))
		if pin_pos != Vector2.ZERO:
			var leg_dir := -8.0 if pin_pos.y > center_y else 8.0
			draw_line(pin_pos, pin_pos + Vector2(0, leg_dir), Color(0.78, 0.81, 0.86), 3.2)
			draw_line(pin_pos, pin_pos + Vector2(0, leg_dir), Color(0.95, 0.97, 1.0), 1.0)

	var anim := _get_comp_anim(cid)
	var sc: float = anim["scale"]
	var lift: float = anim["lift"]
	var raw_rect := Rect2(minx - 9.0, miny + 4.0, (maxx - minx) + 18.0, (maxy - miny) - 8.0)
	var body_rect := _scale_rect_about_center(raw_rect, sc, lift)

	draw_rect(Rect2(body_rect.position + Vector2(2.8 + lift * 0.4, 3.8 + lift * 0.7), body_rect.size), Color(0.08, 0.12, 0.20, 0.22))
	if is_sel:
		SketchyFx.draw_white_rect_outline(self, body_rect, 4.2)
	draw_rect(body_rect, _gcol(Color(0.14, 0.16, 0.20, 1.0)))
	draw_line(body_rect.position + Vector2(3, 3), body_rect.position + Vector2(body_rect.size.x - 3, 3), Color(1, 1, 1, 0.16), 1.8)
	draw_rect(body_rect, _gcol(CircuitData.COLOR_INK), false, 2.0)

	var flipped := p1_pos.x > p4_pos.x
	var notch_x := body_rect.end.x if flipped else body_rect.position.x
	var notch_center := Vector2(notch_x, body_rect.position.y + body_rect.size.y * 0.5)
	draw_circle(notch_center, 5.0, Color(0.28, 0.31, 0.36))
	var dot_pos := Vector2(body_rect.end.x - 8.0, body_rect.position.y + 6.0) if flipped else Vector2(body_rect.position.x + 8.0, body_rect.end.y - 6.0)
	draw_circle(dot_pos, 2.5, Color(0.96, 0.68, 0.22))

	var f := _font()
	_draw_text(f, Vector2(body_rect.position.x + 14, body_rect.position.y + 18), "741", 11, Color(0.95, 0.96, 0.98))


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
	var anim := _get_comp_anim(cid)
	var sc: float = anim["scale"]
	var lift: float = anim["lift"]
	var body := _scale_rect_about_center(Rect2(min_x, min_y, max_x - min_x, 22.0), sc, lift)

	draw_rect(Rect2(body.position + Vector2(2.5 + lift * 0.4, 3.5 + lift * 0.7), body.size), Color(0.08, 0.12, 0.20, 0.20))
	if is_sel:
		SketchyFx.draw_white_rect_outline(self, body, 4.0)
	draw_rect(body, _gcol(Color(0.16, 0.46, 0.82, 1.0)))
	draw_line(body.position + Vector2(3, 3), body.position + Vector2(body.size.x - 3, 3), Color(1, 1, 1, 0.35), 1.8)
	draw_rect(body, _gcol(CircuitData.COLOR_INK), false, 2.0)

	# Cute rotary knob dial showing live wiper position!
	var dial_c := Vector2(body.end.x - 11.0 * sc, body.get_center().y)
	draw_circle(dial_c, 6.5 * sc, Color(0.95, 0.96, 0.98))
	draw_circle(dial_c, 6.5 * sc, CircuitData.COLOR_INK, false, 1.5)
	var p_ratio := clampf(circuit.sim_p1_kohm / 10.0, 0.0, 1.0) if circuit != null else 0.5
	var dial_ang := lerpf(-2.35, 0.78, p_ratio)
	draw_line(dial_c, dial_c + Vector2.from_angle(dial_ang) * (5.2 * sc), CircuitData.COLOR_INK, 2.0)

	# Potentiometer label removed (shown in Tinkercad callout on selection)


func _draw_proto_capacitor(cid: String, comp: Dictionary, _pp: Dictionary, is_sel: bool) -> void:
	var pts := _get_component_endpoints(comp)
	if pts.size() < 2:
		return
	var pa: Vector2 = pts[0]
	var pb: Vector2 = pts[1]
	var anim := _get_comp_anim(cid)
	var sc: float = anim["scale"]
	var lift: float = anim["lift"]
	draw_line(pa, pb, Color(0.76, 0.78, 0.82), 2.8)
	var mid := (pa + pb) * 0.5 + Vector2(0.0, -lift * 0.45)
	draw_circle(mid + Vector2(2.2 + lift * 0.4, 3.0 + lift * 0.7), 10.2 * sc, Color(0.08, 0.12, 0.20, 0.20))
	if is_sel:
		SketchyFx.draw_white_circle_outline(self, mid, 14.0 * sc)
	draw_circle(mid, 9.8 * sc, _gcol(Color(0.94, 0.58, 0.16, 1.0)))
	draw_circle(mid + Vector2(-2.6, -2.6) * sc, 2.5 * sc, Color(1, 0.95, 0.82, 0.7))
	draw_circle(mid, 9.8 * sc, _gcol(CircuitData.COLOR_INK), false, 2.0)


func _draw_proto_electrolytic_cap(cid: String, comp: Dictionary, _pp: Dictionary, is_sel: bool) -> void:
	var pts := _get_component_endpoints(comp)
	if pts.size() < 2:
		return
	var p_pos: Vector2 = pts[0]
	var p_neg: Vector2 = pts[1]
	var anim := _get_comp_anim(cid)
	var sc: float = anim["scale"]
	var lift: float = anim["lift"]
	var mid := (p_pos + p_neg) * 0.5 + Vector2(0.0, -lift * 0.45)
	var diff := p_neg - p_pos
	var dir := diff.normalized() if diff.length() > 0.001 else Vector2.RIGHT
	var perp := Vector2(-dir.y, dir.x)

	# Leads
	draw_line(p_pos, mid, Color(0.76, 0.78, 0.82), 2.8)
	draw_line(p_neg, mid, Color(0.76, 0.78, 0.82), 2.8)
	draw_circle(p_pos, 3.0, Color(0.88, 0.22, 0.22))
	draw_circle(p_neg, 3.0, Color(0.24, 0.42, 0.78))

	# Drop shadow
	var r := 11.5 * sc
	draw_circle(mid + Vector2(2.5 + lift * 0.4, 3.2 + lift * 0.7), r + 0.7 * sc, Color(0.08, 0.12, 0.20, 0.22))
	if is_sel:
		SketchyFx.draw_white_circle_outline(self, mid, 16.0 * sc)

	# Cylindrical radial body in board coordinates (no draw_set_transform!)
	draw_circle(mid, r, _gcol(Color(0.14, 0.34, 0.68, 1.0)))
	# White/silver cathode stripe on negative side (+dir)
	var stripe_pts := PackedVector2Array([
		mid + dir * (3.5 * sc) - perp * (9.8 * sc),
		mid + dir * (9.2 * sc) - perp * (6.6 * sc),
		mid + dir * (9.2 * sc) + perp * (6.6 * sc),
		mid + dir * (3.5 * sc) + perp * (9.8 * sc),
	])
	draw_colored_polygon(stripe_pts, Color(0.88, 0.91, 0.96, 0.95))
	draw_line(mid + dir * (6.5 * sc) - perp * (3.5 * sc), mid + dir * (6.5 * sc) + perp * (3.5 * sc), Color(0.16, 0.20, 0.28), 2.0 * sc)
	# Metallic top vent
	draw_circle(mid - dir * (1.5 * sc), 5.2 * sc, Color(0.74, 0.78, 0.84, 0.45))
	draw_circle(mid, r, _gcol(CircuitData.COLOR_INK), false, 2.0)

	var f := _font()
	_draw_text(f, p_pos + Vector2(-5, -8), "+", 12, Color(0.86, 0.18, 0.18))


func _draw_proto_diode(cid: String, comp: Dictionary, _pp: Dictionary, is_sel: bool) -> void:
	var pts := _get_component_endpoints(comp)
	if pts.size() < 2:
		return
	var pa: Vector2 = pts[0]
	var pc: Vector2 = pts[1]
	var anim := _get_comp_anim(cid)
	var sc: float = anim["scale"]
	var lift: float = anim["lift"]
	var mid := (pa + pc) * 0.5 + Vector2(0.0, -lift * 0.45)
	var diff := pc - pa
	var dir := diff.normalized() if diff.length() > 0.001 else Vector2.RIGHT
	var perp := Vector2(-dir.y, dir.x)

	# Leads
	draw_line(pa, pc, Color(0.76, 0.78, 0.82), 2.8)
	draw_circle(pa, 3.2, CircuitData.COLOR_INK)
	draw_circle(pa, 1.8, SketchyFx.COPPER_SHINE)
	draw_circle(pc, 3.2, CircuitData.COLOR_INK)
	draw_circle(pc, 1.8, SketchyFx.COPPER_SHINE)

	var body_len := minf(28.0, pa.distance_to(pc) * 0.62) * sc
	var body_w := 13.0 * sc
	var c0 := mid - dir * (body_len * 0.5)
	var c1 := mid + dir * (body_len * 0.5)
	var poly := PackedVector2Array([
		c0 - perp * (body_w * 0.5),
		c1 - perp * (body_w * 0.5),
		c1 + perp * (body_w * 0.5),
		c0 + perp * (body_w * 0.5),
	])

	var sh := Vector2(2.0 + lift * 0.4, 2.8 + lift * 0.7)
	var sh_poly := PackedVector2Array([poly[0] + sh, poly[1] + sh, poly[2] + sh, poly[3] + sh])
	draw_colored_polygon(sh_poly, Color(0.08, 0.12, 0.20, 0.22))

	if is_sel:
		SketchyFx.draw_white_poly_outline(self, poly, 7.6 * sc)

	# Dark epoxy body
	draw_colored_polygon(poly, _gcol(Color(0.16, 0.17, 0.21, 1.0)))
	# Silver cathode band toward pc (+dir)
	var b0 := c1 - dir * (7.0 * sc)
	var b1 := c1 - dir * (2.0 * sc)
	var band_poly := PackedVector2Array([
		b0 - perp * (body_w * 0.48),
		b1 - perp * (body_w * 0.48),
		b1 + perp * (body_w * 0.48),
		b0 + perp * (body_w * 0.48),
	])
	draw_colored_polygon(band_poly, Color(0.86, 0.88, 0.92, 0.98))
	draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), _gcol(CircuitData.COLOR_INK), 2.0)

	# Diode label removed (shown in Tinkercad callout on selection)


func _draw_tool_preview() -> void:
	if not _placing_comp_hole.is_empty():
		var p_start := ProtoLayout.get_hole_pos(_placing_comp_hole)
		var snapped_hole := not hovered_hole.is_empty() and hovered_hole != _placing_comp_hole
		var p_end := ProtoLayout.get_hole_pos(hovered_hole) if snapped_hole else _wire_cursor_board
		draw_circle(p_start, 8.2, Color(1, 1, 1, 0.8))
		draw_circle(p_start, 5.8, CircuitData.COLOR_FIECHAN)
		draw_line(p_start, p_end, Color(0.76, 0.80, 0.86, 0.9), 4.0)
		var mid := (p_start + p_end) * 0.5
		if _placing_comp_type == "resistor":
			var dir := (p_end - p_start)
			var ang := dir.angle() if dir.length() > 2.0 else 0.0
			var half := Vector2(18.0, 7.0)
			var box_poly := PackedVector2Array([
				mid + Vector2(-half.x, -half.y).rotated(ang),
				mid + Vector2(half.x, -half.y).rotated(ang),
				mid + Vector2(half.x, half.y).rotated(ang),
				mid + Vector2(-half.x, half.y).rotated(ang),
			])
			draw_colored_polygon(box_poly, Color(0.88, 0.72, 0.50, 0.78))
			var box_loop := box_poly.duplicate()
			box_loop.append(box_poly[0])
			draw_polyline(box_loop, CircuitData.COLOR_FIECHAN, 2.0, true)
		else:
			var col := Color(0.95, 0.25, 0.25, 0.78)
			draw_circle(mid, 10.0, col)
			draw_circle(mid, 10.0, CircuitData.COLOR_FIECHAN, false, 2.0)
		if snapped_hole:
			draw_circle(p_end, 8.2, Color(1, 1, 1, 0.85))
			draw_circle(p_end, 6.2, Color(0.22, 0.71, 1.0, 0.85))
			draw_circle(p_end, 8.4, CircuitData.COLOR_FIECHAN, false, 1.8)
		return
	if active_tool == "wire" and not wire_start_hole.is_empty():
		var snapped_hole := not hovered_hole.is_empty() and hovered_hole != wire_start_hole
		var target_pt := ProtoLayout.get_hole_pos(hovered_hole) if snapped_hole else _wire_cursor_board
		var pts: PackedVector2Array
		if not _wire_follow_cursor and snapped_hole:
			var widx := circuit.proto_wires.size() if circuit != null else 0
			var occupied_segments: Array = []
			if circuit != null:
				for j in range(circuit.proto_wires.size()):
					var pw: Dictionary = circuit.proto_wires[j]
					if ProtoLayout.has_hole(pw["from"]) and ProtoLayout.has_hole(pw["to"]):
						ProtoLayout.append_polyline_segments(_get_wire_polyline(pw, j), occupied_segments)
			pts = ProtoLayout.compute_smart_proto_path(wire_start_hole, hovered_hole, widx, wire_elbow, occupied_segments)
		elif not _wire_follow_cursor:
			pts = SketchyFx.build_live_wire_polyline([ProtoLayout.get_hole_pos(wire_start_hole)], target_pt, wire_elbow)
		else:
			pts = SketchyFx.build_live_wire_polyline(_wire_waypoints, target_pt, wire_elbow)
		SketchyFx.draw_live_copper_wire(self, pts, wire_color, _anim_time, snapped_hole)
		return
	if hovered_hole.is_empty():
		return
	if active_tool == "gnd":
		var hov_bus := ProtoLayout.get_bus_id(hovered_hole)
		if hov_bus == "rail_top_neg" or hov_bus == "rail_bot_neg":
			var gnd_h := _pick_auto_neg_rail_hole(hovered_hole)
			if not gnd_h.is_empty():
				var hp := ProtoLayout.get_hole_pos(gnd_h)
				draw_circle(hp, 8.2, Color(1, 1, 1, 0.80))
				draw_circle(hp, 6.0, CircuitData.COLOR_GND)
				draw_circle(hp, 8.4, CircuitData.COLOR_FIECHAN, false, 1.8)
		else:
			var src_h := _pick_free_hole_in_bus(hovered_hole)
			var neg_h := _pick_auto_neg_rail_hole(hovered_hole)
			if not src_h.is_empty() and not neg_h.is_empty():
				var p_src := ProtoLayout.get_hole_pos(src_h)
				var p_neg := ProtoLayout.get_hole_pos(neg_h)
				var preview_pts := SketchyFx.build_live_wire_polyline([p_src], p_neg, 0)
				SketchyFx.draw_styled_wire(self, preview_pts, Color(CircuitData.COLOR_GND.r, CircuitData.COLOR_GND.g, CircuitData.COLOR_GND.b, 0.85), CircuitData.COLOR_INK, 0.85, false)
				draw_circle(p_src, 7.2, Color(1, 1, 1, 0.80))
				draw_circle(p_src, 5.2, CircuitData.COLOR_GND)
				draw_circle(p_neg, 7.2, Color(1, 1, 1, 0.80))
				draw_circle(p_neg, 5.2, CircuitData.COLOR_GND)
	elif active_tool in ["resistor", "led", "diode", "capacitor", "electrolytic_cap", "seven_seg", "lm324", "lm741", "potentiometer"]:
		var pair := _compute_component_holes_from_anchor(active_tool, hovered_hole)
		if pair.has("preview_holes"):
			for h in pair["preview_holes"]:
				var hp := ProtoLayout.get_hole_pos(h)
				draw_circle(hp, 8.2, Color(1, 1, 1, 0.75))
				draw_circle(hp, 6.2, Color(0.22, 0.71, 1.0, 0.72))
				draw_circle(hp, 8.4, CircuitData.COLOR_FIECHAN, false, 1.8)


func _compute_component_holes_from_anchor(comp_type: String, anchor_hole: String, rot_override: int = -1) -> Dictionary:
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
		var rot := (rot_override if rot_override >= 0 else placement_rot) % 4
		var flipped := (rot >= 2)
		var pp: Dictionary = {}
		var ph: Array[String] = []
		for idx in range(7):
			var col_idx := (base_c + 6 - idx) if flipped else (base_c + idx)
			var r_low := "E" if flipped else "F"
			var r_high := "F" if flipped else "E"
			var hb := ProtoLayout.make_strip_hole(col_idx, r_low)
			var ht := ProtoLayout.make_strip_hole(col_idx, r_high)
			pp["p%d" % (idx + 1)] = hb
			pp["p%d" % (14 - idx)] = ht
			ph.append(hb)
			ph.append(ht)
		return {"pins": pp, "preview_holes": ph}

	if comp_type == "lm741":
		var base_c := clampi(c, 1, ProtoLayout.NUM_COLS - 3)
		var rot := (rot_override if rot_override >= 0 else placement_rot) % 4
		var flipped := (rot >= 2)
		var pp: Dictionary = {}
		var ph: Array[String] = []
		for idx in range(4):
			var col_idx := (base_c + 3 - idx) if flipped else (base_c + idx)
			var r_low := "E" if flipped else "F"
			var r_high := "F" if flipped else "E"
			var hb := ProtoLayout.make_strip_hole(col_idx, r_low)
			var ht := ProtoLayout.make_strip_hole(col_idx, r_high)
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
	var rot := (rot_override if rot_override >= 0 else placement_rot) % 4
	var span := DEFAULT_SPAN if comp_type == "resistor" else 3
	var h1 := anchor_hole
	var h2 := ""
	if rot == 0:
		var c2 := c + span if c + span <= ProtoLayout.NUM_COLS else c - span
		h2 = ProtoLayout.make_strip_hole(c2, row)
	elif rot == 1:
		# Vertical down across central trench
		if row in ProtoLayout.STRIP_TOP_ROWS:
			h2 = ProtoLayout.make_strip_hole(c, "F" if row == "E" else "G")
		else:
			h1 = ProtoLayout.make_strip_hole(c, "E")
			h2 = anchor_hole
	elif rot == 2:
		var c2 := c - span if c - span >= 1 else c + span
		h2 = ProtoLayout.make_strip_hole(c2, row)
	else:
		# Vertical up across central trench
		if row in ProtoLayout.STRIP_BOT_ROWS:
			h2 = ProtoLayout.make_strip_hole(c, "E" if row == "F" else "D")
		else:
			h1 = ProtoLayout.make_strip_hole(c, "F")
			h2 = anchor_hole

	if comp_type in ["resistor", "capacitor"]:
		return {"pins": {"a": h1, "b": h2}, "preview_holes": [h1, h2]}
	elif comp_type == "electrolytic_cap":
		return {"pins": {"pos": h1, "neg": h2}, "preview_holes": [h1, h2]}
	else:
		return {"pins": {"anode": h1, "cathode": h2}, "preview_holes": [h1, h2]}


func _find_component_at(board_pos: Vector2) -> String:
	if circuit == null:
		return ""
	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		var pp: Dictionary = comp["meta"].get("proto_pins", {})
		if comp["type"] == "battery":
			if _get_battery_rect(comp).has_point(board_pos):
				return cid
		elif comp["type"] in ["lm324", "lm741"]:
			var total_ic_pins := 14 if comp["type"] == "lm324" else 8
			var minx := 99999.0
			var maxx := -99999.0
			var miny := 99999.0
			var maxy := -99999.0
			var found_any := false
			for i in range(1, total_ic_pins + 1):
				var ppos := ProtoLayout.get_hole_pos(pp.get("p%d" % i, ""))
				if ppos != Vector2.ZERO:
					found_any = true
					minx = minf(minx, ppos.x)
					maxx = maxf(maxx, ppos.x)
					miny = minf(miny, ppos.y)
					maxy = maxf(maxy, ppos.y)
			if found_any and Rect2(minx - 10.0, miny, (maxx - minx) + 20.0, (maxy - miny)).has_point(board_pos):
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
				if board_pos.distance_to(mid) <= 22.0 or CircuitData._point_on_segment(board_pos, pts[0], pts[1], 11.0):
					return cid
	return ""


func _find_component_pin_at(board_pos: Vector2) -> Dictionary:
	if circuit == null:
		return {}
	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		if comp["type"] in ["lm324", "lm741"]:
			continue
		var pp: Dictionary = comp["meta"].get("proto_pins", {})
		for pname in pp:
			var hid: String = pp[pname]
			if ProtoLayout.has_hole(hid):
				var hp := ProtoLayout.get_hole_pos(hid)
				if board_pos.distance_to(hp) <= 13.5:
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
		if not ProtoLayout.has_hole(w.get("from", "")) or not ProtoLayout.has_hole(w.get("to", "")):
			continue
		var pts := _get_wire_polyline(w, i)
		for j in range(pts.size() - 1):
			if CircuitData._point_on_segment(board_pos, pts[j], pts[j + 1], 7.0):
				return i
	return -1


func _find_wire_corner_at(wire_idx: int, board_pos: Vector2) -> int:
	if circuit == null or wire_idx < 0 or wire_idx >= circuit.proto_wires.size():
		return -1
	var pts := _get_wire_polyline(circuit.proto_wires[wire_idx], wire_idx)
	for k in range(1, pts.size() - 1):
		if board_pos.distance_to(pts[k]) <= 10.5:
			return k
	return -1


func _find_wire_seg_mid_at(wire_idx: int, board_pos: Vector2) -> int:
	if circuit == null or wire_idx < 0 or wire_idx >= circuit.proto_wires.size():
		return -1
	var pts := _get_wire_polyline(circuit.proto_wires[wire_idx], wire_idx)
	for k in range(pts.size() - 1):
		if pts[k].distance_to(pts[k + 1]) >= 20.0:
			var mp := (pts[k] + pts[k + 1]) * 0.5
			if board_pos.distance_to(mp) <= 9.5:
				return k
	return -1


func _ensure_wire_waypoints(wire_idx: int) -> Array:
	var w: Dictionary = circuit.proto_wires[wire_idx]
	if w.has("waypoints") and w["waypoints"] is Array and w["waypoints"].size() >= 2:
		return w["waypoints"]
	var pts := _get_wire_polyline(w, wire_idx)
	var arr: Array = []
	for p in pts:
		arr.append(p)
	w["waypoints"] = arr
	return arr


func _clean_wire_waypoints(wps: Array) -> Array:
	if wps.size() <= 2:
		return wps
	var res: Array = [Vector2(wps[0])]
	for i in range(1, wps.size() - 1):
		var p := Vector2(wps[i])
		if p.distance_to(Vector2(res[res.size() - 1])) < 4.0:
			continue
		if p.distance_to(Vector2(wps[wps.size() - 1])) < 4.0:
			continue
		res.append(p)
	res.append(Vector2(wps[wps.size() - 1]))
	return res


func _snap_wire_point(bpos: Vector2, align_pts: Array = []) -> Vector2:
	if Input.is_key_pressed(KEY_SHIFT):
		return bpos
	var sx: float = ProtoLayout.BOARD_MARGIN_X + roundf((bpos.x - ProtoLayout.BOARD_MARGIN_X) / 12.0) * 12.0
	var sy: float = roundf(bpos.y / 12.0) * 12.0

	# Snap Y to the nearest breadboard row/rail/channel if close, since top/bottom strips have different Y offsets.
	var best_y_dist: float = 8.0
	var nearest_hole := ProtoLayout.find_nearest_hole(bpos, 14.0)
	if not nearest_hole.is_empty():
		var hpos := ProtoLayout.get_hole_pos(nearest_hole)
		if absf(bpos.y - hpos.y) < best_y_dist:
			best_y_dist = absf(bpos.y - hpos.y)
			sy = hpos.y
		if absf(bpos.x - hpos.x) < 8.0:
			sx = hpos.x
	for cy in ProtoLayout.H_CHANNELS:
		var d: float = absf(bpos.y - cy)
		if d < best_y_dist:
			best_y_dist = d
			sy = cy

	# Priority: align X or Y with adjacent corners/endpoints of the same wire so straight segments are exact.
	var best_ax: float = 9.0
	var best_ay: float = 9.0
	for pt in align_pts:
		var v := Vector2(pt)
		var dx: float = absf(bpos.x - v.x)
		if dx < best_ax:
			best_ax = dx
			sx = v.x
		var dy: float = absf(bpos.y - v.y)
		if dy < best_ay:
			best_ay = dy
			sy = v.y

	return Vector2(sx, sy)


func set_selected_wire_color(col: Color) -> void:
	wire_color = col
	if circuit != null and selected_wire_idx >= 0 and selected_wire_idx < circuit.proto_wires.size():
		circuit.proto_wires[selected_wire_idx]["color"] = col
		_play_click()
		queue_redraw()
		circuit_modified.emit()


func simplify_selected_wire() -> void:
	if circuit != null and selected_wire_idx >= 0 and selected_wire_idx < circuit.proto_wires.size():
		var w: Dictionary = circuit.proto_wires[selected_wire_idx]
		w.erase("waypoints")
		w["elbow"] = int(w.get("elbow", 0))
		_play_rotate()
		queue_redraw()
		circuit_modified.emit()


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
	_dragging_wire_wp_idx = -1
	_dragging_wire_seg_idx = -1
	_placing_comp_hole = ""
	_placing_comp_type = ""
	_placing_comp_dragged = false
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

		var over_rot := _rotate_btn_rect.has_point(event.position)
		if over_rot != _rotate_btn_hovered:
			_rotate_btn_hovered = over_rot
			queue_redraw()
		if _rotate_btn_pressed:
			accept_event()
			return
		if over_rot and _dragging_comp_id.is_empty() and _dragging_pin_name.is_empty() and _dragging_wire_idx == -1 and wire_start_hole.is_empty():
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			return

		var bpos := _local_to_board(event.position)
		_wire_cursor_board = bpos
		var prev_hole := hovered_hole
		var nh := ProtoLayout.find_nearest_hole(bpos, 13.0)
		if nh != hovered_hole:
			hovered_hole = nh
			var bus_id := ProtoLayout.get_bus_id(nh) if not nh.is_empty() else ""
			var net_id: String = bus_net_map.get(bus_id, "")
			hole_hovered.emit(nh, bus_id, net_id)

		if guide_mode:
			return

		if not _placing_comp_hole.is_empty():
			if bpos.distance_to(_placing_comp_press_pos) > 8.0:
				_placing_comp_dragged = true
			queue_redraw()
			return

		if _dragging_wire_idx != -1 and circuit != null and _dragging_wire_idx < circuit.proto_wires.size():
			var w: Dictionary = circuit.proto_wires[_dragging_wire_idx]
			if _dragging_wire_wp_idx >= 1:
				var wps := _ensure_wire_waypoints(_dragging_wire_idx)
				if _dragging_wire_wp_idx < wps.size() - 1:
					var align_pts: Array = [wps[_dragging_wire_wp_idx - 1], wps[_dragging_wire_wp_idx + 1]]
					wps[_dragging_wire_wp_idx] = _snap_wire_point(bpos, align_pts)
					_drag_changed = true
					queue_redraw()
				return
			elif _dragging_wire_seg_idx >= 0:
				var wps := _ensure_wire_waypoints(_dragging_wire_idx)
				if _dragging_wire_seg_idx < wps.size() - 1:
					var align_pts: Array = []
					if _dragging_wire_seg_idx > 0:
						align_pts.append(wps[_dragging_wire_seg_idx - 1])
					if _dragging_wire_seg_idx + 2 < wps.size():
						align_pts.append(wps[_dragging_wire_seg_idx + 2])
					var snapped := _snap_wire_point(bpos, align_pts)
					var a := Vector2(wps[_dragging_wire_seg_idx])
					var b := Vector2(wps[_dragging_wire_seg_idx + 1])
					if _dragging_wire_seg_idx > 0 and _dragging_wire_seg_idx + 1 < wps.size() - 1:
						if absf(a.y - b.y) < 1.5:
							wps[_dragging_wire_seg_idx] = Vector2(a.x, snapped.y)
							wps[_dragging_wire_seg_idx + 1] = Vector2(b.x, snapped.y)
						elif absf(a.x - b.x) < 1.5:
							wps[_dragging_wire_seg_idx] = Vector2(snapped.x, a.y)
							wps[_dragging_wire_seg_idx + 1] = Vector2(snapped.x, b.y)
						else:
							wps.insert(_dragging_wire_seg_idx + 1, snapped)
							_dragging_wire_wp_idx = _dragging_wire_seg_idx + 1
							_dragging_wire_seg_idx = -1
					else:
						wps.insert(_dragging_wire_seg_idx + 1, snapped)
						_dragging_wire_wp_idx = _dragging_wire_seg_idx + 1
						_dragging_wire_seg_idx = -1
					_drag_changed = true
					queue_redraw()
				return
			if not nh.is_empty():
				if _dragging_wire_end == "from" and w["from"] != nh and nh != w["to"]:
					w["from"] = nh
					w.erase("waypoints")
					_drag_changed = true
					queue_redraw()
				elif _dragging_wire_end == "to" and w["to"] != nh and nh != w["from"]:
					w["to"] = nh
					w.erase("waypoints")
					_drag_changed = true
					queue_redraw()
			return

		if not _dragging_comp_id.is_empty() and circuit != null and circuit.components.has(_dragging_comp_id):
			var comp: Dictionary = circuit.components[_dragging_comp_id]
			var pp: Dictionary = comp["meta"].get("proto_pins", {})
			if not _dragging_pin_name.is_empty():
				if not nh.is_empty() and pp.get(_dragging_pin_name, "") != nh:
					var same_comp_hole := false
					for other_p in pp:
						if other_p != _dragging_pin_name and pp[other_p] == nh:
							same_comp_hole = true
							break
					if not same_comp_hole:
						pp[_dragging_pin_name] = nh
						_drag_changed = true
						queue_redraw()
			elif comp["type"] == "battery":
				var new_pos: Vector2 = bpos - _drag_offset
				if Vector2(comp["meta"].get("proto_bench_pos", _get_battery_rect(comp).position)) != new_pos:
					comp["meta"]["proto_bench_pos"] = new_pos
					_drag_changed = true
					queue_redraw()
			elif not nh.is_empty():
				if not _drag_anchor_hole.is_empty() and not _drag_orig_pins.is_empty():
					var info_orig := ProtoLayout.parse_hole(_drag_anchor_hole)
					var info_new := ProtoLayout.parse_hole(nh)
					if not info_orig.is_empty() and not info_new.is_empty() and info_orig.get("kind", "") == "strip" and info_new.get("kind", "") == "strip":
						var d_col: int = info_new["col"] - info_orig["col"]
						var r_orig := ProtoLayout.ALL_STRIP_ROWS.find(info_orig["row"])
						var r_new := ProtoLayout.ALL_STRIP_ROWS.find(info_new["row"])
						var d_row := r_new - r_orig
						# Clamp d_col and d_row as a rigid body so component rotation & span are preserved
						var min_c := 999
						var max_c := -999
						var min_r := 999
						var max_r := -999
						for pn in _drag_orig_pins:
							var pinfo := ProtoLayout.parse_hole(_drag_orig_pins[pn])
							if pinfo.get("kind", "") == "strip":
								var pc: int = pinfo["col"]
								var pr := ProtoLayout.ALL_STRIP_ROWS.find(pinfo["row"])
								min_c = mini(min_c, pc)
								max_c = maxi(max_c, pc)
								min_r = mini(min_r, pr)
								max_r = maxi(max_r, pr)
						if min_c <= max_c:
							d_col = clampi(d_col, 1 - min_c, ProtoLayout.NUM_COLS - max_c)
							d_row = clampi(d_row, 0 - min_r, 9 - max_r)
						var new_pins: Dictionary = {}
						for pn in _drag_orig_pins:
							var ph: String = _drag_orig_pins[pn]
							var pinfo := ProtoLayout.parse_hole(ph)
							if pinfo.get("kind", "") == "strip":
								var nc: int = pinfo["col"] + d_col
								var nr: int = ProtoLayout.ALL_STRIP_ROWS.find(pinfo["row"]) + d_row
								new_pins[pn] = ProtoLayout.make_strip_hole(nc, ProtoLayout.ALL_STRIP_ROWS[nr])
							else:
								new_pins[pn] = ph
						if comp["meta"].get("proto_pins", {}) != new_pins:
							comp["meta"]["proto_pins"] = new_pins
							comp["meta"].erase("proto_bench_pos")
							_drag_changed = true
							queue_redraw()
				else:
					# Dragging from bench onto a protoboard strip hole!
					var saved_rot: int = int(comp["meta"].get("proto_rot", placement_rot))
					var placement := _compute_component_holes_from_anchor(comp["type"], nh, saved_rot)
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

		var prev_comp := hovered_comp_id
		hovered_comp_id = _find_component_at(bpos) if active_tool in ["select", "inspect"] else ""
		if has_node("/root/SketchyCursor"):
			get_node("/root/SketchyCursor").set_canvas_hover(true, not hovered_comp_id.is_empty() or not nh.is_empty())

		if active_tool == "wire" and not wire_start_hole.is_empty():
			if _wire_drag_started:
				if not _wire_follow_cursor and bpos.distance_to(_wire_press_pos) > 14.0:
					_wire_follow_cursor = true
				if _wire_follow_cursor:
					var cur_pt := ProtoLayout.get_hole_pos(nh) if not nh.is_empty() else Vector2(
						roundf(bpos.x / ProtoLayout.HOLE_SPACING) * ProtoLayout.HOLE_SPACING,
						roundf(bpos.y / ProtoLayout.HOLE_SPACING) * ProtoLayout.HOLE_SPACING
					)
					if SketchyFx.update_staircase_waypoints(_wire_waypoints, cur_pt, ProtoLayout.HOLE_SPACING):
						_play_wire_step()
			if not nh.is_empty() and nh != wire_start_hole:
				if has_node("/root/SketchySfx"):
					get_node("/root/SketchySfx").play_spark()
			queue_redraw()
		elif hovered_hole != prev_hole or hovered_comp_id != prev_comp:
			queue_redraw()

	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and _rotate_btn_rect.has_point(event.position):
				_rotate_btn_pressed = true
				queue_redraw()
				accept_event()
				return
			elif not event.pressed and _rotate_btn_pressed:
				_rotate_btn_pressed = false
				if _rotate_btn_rect.has_point(event.position):
					rotate_placement()
				queue_redraw()
				accept_event()
				return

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
				if not _placing_comp_hole.is_empty():
					var start_hole := _placing_comp_hole
					var ctype := _placing_comp_type
					var was_drag := _placing_comp_dragged
					_placing_comp_hole = ""
					_placing_comp_type = ""
					_placing_comp_dragged = false
					var comp_meta: Dictionary = {}
					if was_drag and not hole.is_empty() and hole != start_hole:
						var pins: Dictionary
						if ctype in ["resistor", "capacitor"]:
							pins = {"a": start_hole, "b": hole}
						elif ctype == "electrolytic_cap":
							pins = {"pos": start_hole, "neg": hole}
						else:
							pins = {"anode": start_hole, "cathode": hole}
						comp_meta = {"proto_pins": pins, "proto_rot": placement_rot}
						var i1 := ProtoLayout.parse_hole(start_hole)
						var i2 := ProtoLayout.parse_hole(hole)
						if i1.get("kind", "") == "strip" and i2.get("kind", "") == "strip" and i1["row"] == i2["row"] and i1["col"] != i2["col"]:
							comp_meta["proto_span"] = absi(int(i2["col"]) - int(i1["col"]))
							comp_meta["proto_row"] = i1["row"]
					else:
						var placement := _compute_component_holes_from_anchor(ctype, start_hole)
						if placement.has("pins"):
							comp_meta = {"proto_pins": placement["pins"], "proto_rot": placement_rot}
					if comp_meta.has("proto_pins"):
						var cid := circuit.add_component(ctype, "", "", comp_meta)
						circuit.rebuild_nets_from_proto()
						selected_comp_id = cid
						selected_wire_idx = -1
						wire_selected.emit(-1)
						component_selected.emit(cid)
						var a := _get_comp_anim(cid)
						a["scale"] = 0.50
						a["scale_vel"] = 5.4
						var burst_hole := hole if (was_drag and not hole.is_empty()) else start_hole
						SketchyFx.spawn_burst(_particles, ProtoLayout.get_hole_pos(burst_hole), "pop", 8, CircuitData.COLOR_FIECHAN)
						_play_drop()
						refresh_evaluation()
						circuit_modified.emit()
					else:
						queue_redraw()
					return
				if active_tool == "wire" and _wire_drag_started and not wire_start_hole.is_empty():
					var was_follow := _wire_follow_cursor
					_wire_drag_started = false
					if not hole.is_empty() and hole != wire_start_hole:
						_commit_proto_wire_to(hole)
						return
					if was_follow and hole.is_empty():
						# Released drag off-hole -> keep live wire in click-click mode or reset follow
						_wire_follow_cursor = false
				if _is_panning:
					_is_panning = false
					mouse_default_cursor_shape = Control.CURSOR_ARROW
					if has_node("/root/SketchyCursor"):
						get_node("/root/SketchyCursor").set_grabbing(false)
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
				var dropped_cid := _dragging_comp_id
				var changed := _drag_changed
				if _dragging_wire_idx != -1 and (_dragging_wire_wp_idx != -1 or _dragging_wire_seg_idx != -1) and circuit != null and _dragging_wire_idx < circuit.proto_wires.size():
					var w: Dictionary = circuit.proto_wires[_dragging_wire_idx]
					if w.has("waypoints") and w["waypoints"] is Array:
						w["waypoints"] = _clean_wire_waypoints(w["waypoints"])
				_dragging_wire_idx = -1
				_dragging_wire_end = ""
				_dragging_wire_wp_idx = -1
				_dragging_wire_seg_idx = -1
				_dragging_comp_id = ""
				_dragging_pin_name = ""
				_drag_anchor_hole = ""
				_drag_orig_pins = {}
				_drag_changed = false
				if has_node("/root/SketchyCursor"):
					get_node("/root/SketchyCursor").set_grabbing(false)
				if changed:
					circuit.rebuild_nets_from_proto()
					if not dropped_cid.is_empty() and circuit.components.has(dropped_cid):
						var epts := _get_component_endpoints(circuit.components[dropped_cid])
						if epts.size() >= 2:
							SketchyFx.spawn_burst(_particles, (epts[0] + epts[1]) * 0.5, "pop", 6, CircuitData.COLOR_FIECHAN)
					_play_drop()
					refresh_evaluation()
					circuit_modified.emit()
				queue_redraw()
			return

		grab_focus()

		if event.button_index == MOUSE_BUTTON_RIGHT:
			if not _placing_comp_hole.is_empty():
				_placing_comp_hole = ""
				_placing_comp_type = ""
				_placing_comp_dragged = false
				if has_node("/root/SketchySfx"):
					get_node("/root/SketchySfx").play_cancel()
				queue_redraw()
				return
			if not wire_start_hole.is_empty():
				wire_start_hole = ""
				_wire_waypoints.clear()
				_wire_drag_started = false
				if has_node("/root/SketchySfx"):
					get_node("/root/SketchySfx").play_cancel()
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
			# Priority 0: Tinkercad-style corner or segment handle on currently selected wire
			if selected_wire_idx != -1:
				var c_idx := _find_wire_corner_at(selected_wire_idx, bpos)
				if c_idx != -1:
					if event.double_click:
						var wps := _ensure_wire_waypoints(selected_wire_idx)
						if c_idx >= 1 and c_idx < wps.size() - 1:
							wps.remove_at(c_idx)
							circuit.proto_wires[selected_wire_idx]["waypoints"] = _clean_wire_waypoints(wps)
							_play_delete()
							queue_redraw()
							circuit_modified.emit()
							return
					_dragging_wire_idx = selected_wire_idx
					_dragging_wire_wp_idx = c_idx
					_play_click()
					return
				var s_idx := _find_wire_seg_mid_at(selected_wire_idx, bpos)
				if s_idx != -1:
					_dragging_wire_idx = selected_wire_idx
					_dragging_wire_seg_idx = s_idx
					_play_click()
					return

			# Priority 1: Did we click on a wire endpoint? (Drag endpoint to new hole/node)
			var w_end := _find_wire_endpoint_at(bpos)
			if not w_end.is_empty():
				selected_wire_idx = w_end["wire_idx"]
				selected_comp_id = ""
				_dragging_wire_idx = w_end["wire_idx"]
				_dragging_wire_end = w_end["endpoint"]
				wire_selected.emit(selected_wire_idx)
				_play_click()
				queue_redraw()
				return

			# Priority 2 & 3: Component pin (adjust node) or component body (adjust position)
			if _try_grab_component_or_pin(bpos, hole):
				wire_selected.emit(-1)
				return

			# Priority 4: Did we click on a wire body?
			var hit_widx := _find_wire_near(bpos)
			if hit_widx != -1:
				selected_wire_idx = hit_widx
				selected_comp_id = ""
				wire_selected.emit(selected_wire_idx)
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
				wire_selected.emit(-1)
				_is_panning = true
				mouse_default_cursor_shape = Control.CURSOR_DRAG
				queue_redraw()
			return

		if active_tool == "wire":
			if wire_start_hole.is_empty():
				# Allow editing handles of currently selected wire even with wire tool active!
				if selected_wire_idx != -1:
					var c_idx := _find_wire_corner_at(selected_wire_idx, bpos)
					if c_idx != -1:
						if event.double_click:
							var wps := _ensure_wire_waypoints(selected_wire_idx)
							if c_idx >= 1 and c_idx < wps.size() - 1:
								wps.remove_at(c_idx)
								circuit.proto_wires[selected_wire_idx]["waypoints"] = _clean_wire_waypoints(wps)
								_play_delete()
								queue_redraw()
								circuit_modified.emit()
								return
						_dragging_wire_idx = selected_wire_idx
						_dragging_wire_wp_idx = c_idx
						_play_click()
						return
					var s_idx := _find_wire_seg_mid_at(selected_wire_idx, bpos)
					if s_idx != -1:
						_dragging_wire_idx = selected_wire_idx
						_dragging_wire_seg_idx = s_idx
						_play_click()
						return
				# If clicking on an existing wire (not starting on a hole, or clicking wire body), select it for route/color editing
				var hit_wire := _find_wire_near(bpos)
				if hit_wire != -1 and (hole.is_empty() or hit_wire != selected_wire_idx):
					if hole.is_empty():
						selected_wire_idx = hit_wire
						selected_comp_id = ""
						wire_selected.emit(selected_wire_idx)
						_play_click()
						queue_redraw()
						return
			if hole.is_empty():
				selected_wire_idx = -1
				wire_selected.emit(-1)
				_is_panning = true
				mouse_default_cursor_shape = Control.CURSOR_DRAG
				if has_node("/root/SketchyCursor"):
					get_node("/root/SketchyCursor").set_grabbing(true)
				queue_redraw()
				return
			if wire_start_hole.is_empty():
				selected_wire_idx = -1
				wire_selected.emit(-1)
				wire_start_hole = hole
				var p_start := ProtoLayout.get_hole_pos(hole)
				_wire_waypoints = [p_start]
				_wire_cursor_board = p_start
				_wire_press_pos = bpos
				_wire_drag_started = true
				_wire_follow_cursor = false
				SketchyFx.spawn_burst(_particles, p_start, "spark", 5)
				_play_wire_start()
				queue_redraw()
			elif hole != wire_start_hole:
				_commit_proto_wire_to(hole)
			return

		if active_tool in ["resistor", "led", "diode", "capacitor", "electrolytic_cap", "battery", "gnd", "seven_seg", "lm324", "lm741", "potentiometer"]:
			# Allow touching an existing component or its pins to adjust position/nodes even while placing
			if _try_grab_component_or_pin(bpos, hole):
				return
			if active_tool == "gnd":
				var click_bus := ProtoLayout.get_bus_id(hole)
				var new_id := ""
				if click_bus == "rail_top_neg" or click_bus == "rail_bot_neg":
					var gnd_h := _pick_auto_neg_rail_hole(hole)
					if gnd_h.is_empty():
						return
					new_id = circuit.add_component("gnd", "0V", "", {"proto_pins": {"gnd": gnd_h}})
				else:
					var src_h := _pick_free_hole_in_bus(hole)
					var neg_h := _pick_auto_neg_rail_hole(hole)
					if src_h.is_empty() or neg_h.is_empty():
						return
					circuit.add_proto_wire(src_h, neg_h, CircuitData.COLOR_GND, 0)
					var neg_bus := ProtoLayout.get_bus_id(neg_h)
					if not _has_gnd_on_bus(neg_bus):
						var neg_info := ProtoLayout.parse_hole(neg_h)
						var base_col := int(neg_info.get("col", 1))
						var used_after := _collect_used_proto_holes()
						var gnd_h := _pick_nearest_free_rail_hole(neg_bus, base_col, used_after)
						if not gnd_h.is_empty():
							new_id = circuit.add_component("gnd", "0V", "", {"proto_pins": {"gnd": gnd_h}})
				_auto_bridge_neg_rails_if_needed()
				circuit.rebuild_nets_from_proto()
				if not new_id.is_empty():
					selected_comp_id = new_id
					component_selected.emit(new_id)
				circuit_modified.emit()
				_play_snap()
				queue_redraw()
				return
			if active_tool == "battery":
				var bat_count := 0
				var used_holes: Dictionary = {}
				for existing_id in circuit.components:
					var ec: Dictionary = circuit.components[existing_id]
					if ec.get("type", "") == "battery":
						bat_count += 1
						var epp: Dictionary = ec.get("meta", {}).get("proto_pins", {})
						for pk in epp:
							used_holes[str(epp[pk])] = true
				var bv := CircuitData.parse_voltage(default_battery_voltage, 5.0)
				var chosen_pins := {"pos": "rail_top_pos_02", "neg": "rail_top_neg_02"}
				var cols := ["02", "04", "06", "08", "10", "12"]
				var candidates: Array[Dictionary] = []
				if bv < 0.0:
					for c in cols:
						candidates.append({"pos": "rail_bot_neg_%s" % c, "neg": "rail_top_neg_%s" % c})
				else:
					candidates.append({"pos": "rail_top_pos_02", "neg": "rail_top_neg_02"})
					candidates.append({"pos": "rail_bot_pos_02", "neg": "rail_bot_neg_02"})
					for c in ["04", "06", "08", "10", "12"]:
						candidates.append({"pos": "rail_top_pos_%s" % c, "neg": "rail_top_neg_%s" % c})
				for cand in candidates:
					if not used_holes.has(cand["pos"]) and not used_holes.has(cand["neg"]):
						chosen_pins = cand
						break
				var bench_pos := Vector2(-94.0 - float(bat_count / 4) * 86.0, 16.0 + float(bat_count % 4) * 108.0)
				var cid := circuit.add_component("battery", default_battery_voltage, "", {
					"proto_pins": chosen_pins,
					"proto_bench_pos": bench_pos,
					"sch_pos": Vector2(140.0, 260.0 + float(bat_count) * 100.0),
				})
				circuit.rebuild_nets_from_proto()
				selected_comp_id = cid
				component_selected.emit(cid)
				var a := _get_comp_anim(cid)
				a["scale"] = 0.55
				a["scale_vel"] = 5.0
				SketchyFx.spawn_burst(_particles, bench_pos + Vector2(39.0, 48.0), "pop", 8, CircuitData.COLOR_FIECHAN)
				_play_drop()
				refresh_evaluation()
				circuit_modified.emit()
				return
			if hole.is_empty():
				return
			if active_tool in ["resistor", "led", "diode", "capacitor", "electrolytic_cap"]:
				_placing_comp_hole = hole
				_placing_comp_type = active_tool
				_placing_comp_dragged = false
				_placing_comp_press_pos = bpos
				_play_click()
				queue_redraw()
				return
			var placement := _compute_component_holes_from_anchor(active_tool, hole)
			if placement.has("pins"):
				var init_val := ""
				var comp_meta: Dictionary = {"proto_pins": placement["pins"], "proto_rot": placement_rot}
				if active_tool == "resistor":
					init_val = default_resistor_value
					if not default_resistor_bands.is_empty():
						comp_meta["resistor_bands"] = default_resistor_bands.duplicate()
				elif active_tool == "led":
					init_val = default_led_label
					comp_meta["led_color"] = default_led_color
				elif default_comp_values.has(active_tool):
					init_val = str(default_comp_values[active_tool])
				var cid := circuit.add_component(active_tool, init_val, "", comp_meta)
				circuit.rebuild_nets_from_proto()
				selected_comp_id = cid
				selected_wire_idx = -1
				wire_selected.emit(-1)
				component_selected.emit(cid)
				var a := _get_comp_anim(cid)
				a["scale"] = 0.50
				a["scale_vel"] = 5.4
				SketchyFx.spawn_burst(_particles, ProtoLayout.get_hole_pos(hole), "pop", 8, CircuitData.COLOR_FIECHAN)
				_play_drop()
				refresh_evaluation()
				circuit_modified.emit()


func _commit_proto_wire_to(target_hole: String) -> void:
	var p_end := ProtoLayout.get_hole_pos(target_hole)
	var custom_wp: Array = []
	if _wire_follow_cursor and _wire_waypoints.size() >= 3:
		var pts := SketchyFx.build_live_wire_polyline(_wire_waypoints, p_end, wire_elbow)
		if pts.size() >= 3:
			custom_wp = Array(pts)
	circuit.add_proto_wire(wire_start_hole, target_hole, wire_color, wire_elbow, NAN, custom_wp)
	circuit.rebuild_nets_from_proto()
	wire_start_hole = ""
	_wire_waypoints.clear()
	_wire_drag_started = false
	_wire_follow_cursor = false
	selected_wire_idx = circuit.proto_wires.size() - 1
	selected_comp_id = ""
	SketchyFx.spawn_burst(_particles, p_end, "spark", 10)
	SketchyFx.spawn_burst(_particles, p_end, "ring", 1, CircuitData.COLOR_FIECHAN)
	_play_wire_snap()
	refresh_evaluation()
	wire_selected.emit(selected_wire_idx)
	circuit_modified.emit()


func _try_grab_component_or_pin(bpos: Vector2, hole: String) -> bool:
	# Priority 1: Individual pin of a component (drag pin to new hole/node)
	var c_pin := _find_component_pin_at(bpos)
	if not c_pin.is_empty():
		selected_comp_id = c_pin["comp_id"]
		selected_wire_idx = -1
		_dragging_comp_id = c_pin["comp_id"]
		_dragging_pin_name = c_pin["pin_name"]
		_drag_anchor_hole = c_pin["hole_id"]
		var a := _get_comp_anim(selected_comp_id)
		a["scale_vel"] = float(a["scale_vel"]) + 2.6
		if has_node("/root/SketchyCursor"):
			get_node("/root/SketchyCursor").set_grabbing(true)
		component_selected.emit(selected_comp_id)
		_play_grab()
		queue_redraw()
		return true

	# Priority 2: Body of a component (drag entire component)
	var hit_cid := _find_component_at(bpos)
	if not hit_cid.is_empty():
		selected_comp_id = hit_cid
		selected_wire_idx = -1
		_dragging_comp_id = hit_cid
		_dragging_pin_name = ""
		var comp: Dictionary = circuit.components[hit_cid]
		var pp: Dictionary = comp["meta"].get("proto_pins", {})
		_drag_orig_pins = pp.duplicate(true)
		if comp["type"] == "battery":
			_drag_offset = bpos - _get_battery_rect(comp).position
		if comp["pins"].size() > 0 and pp.has(comp["pins"][0]):
			_drag_anchor_hole = pp.get(comp["pins"][0], hole)
		else:
			_drag_anchor_hole = ""
		var a := _get_comp_anim(hit_cid)
		a["scale_vel"] = float(a["scale_vel"]) + 2.8
		if has_node("/root/SketchyCursor"):
			get_node("/root/SketchyCursor").set_grabbing(true)
		component_selected.emit(selected_comp_id)
		_play_grab()
		queue_redraw()
		return true

	return false


func _delete_at(bpos: Vector2) -> void:
	if circuit == null:
		return
	var cid := _find_component_at(bpos)
	if not cid.is_empty():
		circuit.remove_component(cid)
		if selected_comp_id == cid:
			selected_comp_id = ""
		circuit.rebuild_nets_from_proto()
		SketchyFx.spawn_burst(_particles, bpos, "dust", 9)
		_play_delete()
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
		SketchyFx.spawn_burst(_particles, bpos, "dust", 7)
		_play_delete()
		refresh_evaluation()
		circuit_modified.emit()


func delete_selected() -> void:
	if not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id):
		var epts := _get_component_endpoints(circuit.components[selected_comp_id])
		if epts.size() >= 2:
			SketchyFx.spawn_burst(_particles, (epts[0] + epts[1]) * 0.5, "dust", 9)
		circuit.remove_component(selected_comp_id)
		selected_comp_id = ""
		component_selected.emit("")
		circuit.rebuild_nets_from_proto()
		_play_delete()
		refresh_evaluation()
		circuit_modified.emit()
	elif selected_wire_idx != -1 and circuit != null and selected_wire_idx < circuit.proto_wires.size():
		circuit.proto_wires.remove_at(selected_wire_idx)
		selected_wire_idx = -1
		circuit.rebuild_nets_from_proto()
		_play_delete()
		refresh_evaluation()
		circuit_modified.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var fo := get_viewport().gui_get_focus_owner()
	if fo is LineEdit or fo is TextEdit:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_HOME, KEY_0, KEY_KP_0]:
			reset_view_transform()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_SPACE and active_tool == "wire" and not wire_start_hole.is_empty():
			wire_elbow = (wire_elbow + 1) % 3
			_play_wire_step()
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and not wire_start_hole.is_empty():
			wire_start_hole = ""
			_wire_waypoints.clear()
			_wire_drag_started = false
			if has_node("/root/SketchySfx"):
				get_node("/root/SketchySfx").play_cancel()
			queue_redraw()
			get_viewport().set_input_as_handled()


func _play_grab() -> void:
	if has_node("/root/SketchySfx"):
		get_node("/root/SketchySfx").play_grab()
	elif click_sfx and click_sfx.stream:
		click_sfx.play()


func _play_drop() -> void:
	if has_node("/root/SketchySfx"):
		get_node("/root/SketchySfx").play_drop()
	elif snap_sfx and snap_sfx.stream:
		snap_sfx.play()


func _play_rotate() -> void:
	if has_node("/root/SketchySfx"):
		get_node("/root/SketchySfx").play_rotate()
	elif click_sfx and click_sfx.stream:
		click_sfx.play()


func _play_wire_start() -> void:
	if has_node("/root/SketchySfx"):
		get_node("/root/SketchySfx").play_wire_start()
	elif click_sfx and click_sfx.stream:
		click_sfx.play()


func _play_wire_step() -> void:
	if has_node("/root/SketchySfx"):
		get_node("/root/SketchySfx").play_wire_step()


func _play_wire_snap() -> void:
	if has_node("/root/SketchySfx"):
		get_node("/root/SketchySfx").play_wire_snap()
	elif snap_sfx and snap_sfx.stream:
		snap_sfx.play()


func _play_delete() -> void:
	if has_node("/root/SketchySfx"):
		get_node("/root/SketchySfx").play_delete()
	elif click_sfx and click_sfx.stream:
		click_sfx.play()


func _play_click() -> void:
	if has_node("/root/SketchySfx"):
		get_node("/root/SketchySfx").play_select()
	elif click_sfx and click_sfx.stream:
		click_sfx.play()


func _play_snap() -> void:
	_play_wire_snap()
