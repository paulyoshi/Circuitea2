class_name SchematicView
extends Control

signal pin_hovered(comp_id: String, pin_id: String, net_id: String)
signal component_selected(comp_id: String)
signal wire_selected(wire_idx: int)
signal node_selected(node_id: String)
signal node_rename_requested(node_id: String)
signal circuit_modified

const LOGICAL_RECT := Rect2(20.0, 40.0, 740.0, 420.0)
const GRID_STEP: float = 20.0
const SKETCH_FONT: Font = preload("res://assets/fonts/PatrickHand-Regular.ttf")

var circuit: CircuitData = null
var eval_result: Dictionary = {}

var active_tool: String = "select" # select, inspect, wire, battery, resistor, led, seven_seg, delete
var placement_rot: int = 0
var wire_elbow: int = 0
var wire_color: Color = CircuitData.COLOR_INK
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

var hovered_pin: Dictionary = {} # {comp_id, pin_id, pos, net_id}
var hovered_grid: Vector2 = Vector2.ZERO
var hovered_net_id: String = ""
var hovered_comp_id: String = ""
var hovered_node_id: String = ""
var selected_comp_id: String = ""
var selected_wire_idx: int = -1
var selected_node_id: String = ""
var wire_start_pt: Vector2 = Vector2(-9999, -9999)
var _wire_waypoints: Array[Vector2] = []
var _wire_drag_started: bool = false
var _wire_press_pos: Vector2 = Vector2.ZERO
var _wire_follow_cursor: bool = false

var _dragging_comp_id: String = ""
var _drag_offset: Vector2 = Vector2.ZERO
var _dragging_node_id: String = ""
var _node_drag_offset: Vector2 = Vector2.ZERO
var _node_badge_rects: Dictionary = {} # node_id -> Rect2
var _dragging_wire_idx: int = -1
var _dragging_wire_end: String = ""
var _dragging_wire_wp_idx: int = -1
var _dragging_wire_seg_idx: int = -1
var _drag_changed: bool = false
var _pulse_time: float = 0.0
var _anim_time: float = 0.0
var _static_layer: Control = null
var _pulse_layer: Control = null
var _last_size: Vector2 = Vector2.ZERO
var _last_zoom: float = 1.0
var _last_pan: Vector2 = Vector2.ZERO
var _cached_content_rect: Rect2 = LOGICAL_RECT
var _last_content_rect: Rect2 = LOGICAL_RECT
var _rotate_btn_rect: Rect2 = Rect2()
var _rotate_btn_hovered: bool = false
var _rotate_btn_pressed: bool = false

# Per-component spring animations: scale (grab zoom), rot_offset (overshoot), lift (shadow)
var _comp_anim: Dictionary = {}
var _particles: Array = []

var _zoom_level: float = 1.0
var _pan_offset: Vector2 = Vector2.ZERO
var _is_panning: bool = false
var _active_touches: Dictionary = {} # touch_index -> Vector2
var _pinch_active: bool = false
var _last_pinch_dist: float = 0.0
var _last_pinch_center: Vector2 = Vector2.ZERO
var _suppress_mouse_until_release: bool = false
const MIN_ZOOM: float = 0.45
const MAX_ZOOM: float = 5.0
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
	if not is_visible_in_tree():
		return
	var dt := minf(delta, 0.05)
	_anim_time += dt
	var need_redraw := false

	if _pulse_layer != null and not eval_result.get("lit_leds", []).is_empty():
		_pulse_time += dt
		_pulse_layer.self_modulate.a = 0.70 + 0.30 * sin(_pulse_time * 6.5)

	# Keep copper-tip sparks alive only while actively drawing a wire
	if active_tool == "wire" and wire_start_pt.x > -1000.0:
		need_redraw = true

	# Step per-component spring animations
	var dead_keys: Array[String] = []
	for cid in _comp_anim:
		if circuit == null or not circuit.components.has(cid):
			dead_keys.append(cid)
			continue
		var a: Dictionary = _comp_anim[cid]
		var is_grabbed: bool = (cid == _dragging_comp_id)
		var is_hovered: bool = (cid == hovered_comp_id and active_tool in ["select", "inspect"])
		var target_scale := 1.18 if is_grabbed else (1.05 if is_hovered else 1.0)
		var target_lift := 7.0 if is_grabbed else (2.0 if is_hovered else 0.0)

		# Spring for scale
		var s_cur: float = a["scale"]
		var s_vel: float = a["scale_vel"]
		var s_force := (target_scale - s_cur) * 280.0 - s_vel * 16.0
		s_vel += s_force * dt
		s_cur += s_vel * dt
		a["scale"] = s_cur
		a["scale_vel"] = s_vel

		# Underdamped spring for rotation overshoot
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

		# Smooth shadow lift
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
	var changed := (data != circuit)
	circuit = data
	_comp_anim.clear()
	if changed:
		_zoom_level = 1.0
		_pan_offset = Vector2.ZERO
	refresh_evaluation()


func refresh_evaluation() -> void:
	if circuit == null:
		eval_result = {}
	else:
		eval_result = circuit.evaluate_topology()
	if _dragging_comp_id.is_empty() and _dragging_wire_idx == -1:
		_update_content_rect()
	queue_redraw()


func set_tool(tool_name: String) -> void:
	if tool_name == "inspect":
		tool_name = "select"
	active_tool = tool_name
	wire_start_pt = Vector2(-9999, -9999)
	_wire_waypoints.clear()
	_wire_drag_started = false
	_dragging_comp_id = ""
	if has_node("/root/SketchyCursor"):
		get_node("/root/SketchyCursor").set_grabbing(false)
	queue_redraw()


func rotate_placement() -> void:
	if not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id):
		var meta: Dictionary = circuit.components[selected_comp_id]["meta"]
		meta["sch_rot"] = (int(meta.get("sch_rot", 0)) + 90) % 360
		# Trigger juicy overshoot rotation spring!
		var a := _get_comp_anim(selected_comp_id)
		a["rot_offset"] = float(a["rot_offset"]) - 90.0
		a["rot_vel"] = float(a["rot_vel"]) + 135.0
		a["scale_vel"] = float(a["scale_vel"]) + 2.4
		var pos: Vector2 = meta.get("sch_pos", Vector2(300, 240))
		SketchyFx.spawn_burst(_particles, pos, "pop", 6, CircuitData.COLOR_FIECHAN)
		_play_rotate()
		circuit.rebuild_nets_from_schematic()
		refresh_evaluation()
		circuit_modified.emit()
	elif selected_wire_idx != -1 and circuit != null and selected_wire_idx < circuit.sch_wires.size():
		var w: Dictionary = circuit.sch_wires[selected_wire_idx]
		var pts_raw: Array = w.get("points", [])
		if pts_raw.size() >= 2:
			var p0 := Vector2(pts_raw[0])
			var p1 := Vector2(pts_raw[pts_raw.size() - 1])
			var next_elbow := (int(w.get("elbow", 0)) + 1) % 2
			w["elbow"] = next_elbow
			var start_wps: Array[Vector2] = [p0]
			var new_pts := SketchyFx.build_live_wire_polyline(start_wps, p1, next_elbow)
			w["points"] = Array(new_pts)
			_play_rotate()
			circuit.rebuild_nets_from_schematic()
			refresh_evaluation()
			circuit_modified.emit()
			queue_redraw()
	else:
		placement_rot = (placement_rot + 90) % 360
		wire_elbow = (wire_elbow + 1) % 2
		_play_rotate()
		queue_redraw()


func _get_comp_half_size(comp_type: String) -> Vector2:
	match comp_type:
		"lm324", "seven_seg":
			return Vector2(80.0, 96.0)
		"lm741":
			return Vector2(80.0, 72.0)
		"potentiometer":
			return Vector2(60.0, 56.0)
	return Vector2(64.0, 52.0)


func _update_content_rect() -> void:
	var r := LOGICAL_RECT
	if circuit != null:
		for cid in circuit.components:
			var comp: Dictionary = circuit.components[cid]
			var meta: Dictionary = comp.get("meta", {})
			var pos := Vector2(meta.get("sch_pos", Vector2(300, 240)))
			var rot := ((int(roundf(float(meta.get("sch_rot", 0)))) % 360) + 360) % 360
			var hs := _get_comp_half_size(str(comp.get("type", "")))
			if rot % 180 != 0:
				hs = Vector2(hs.y, hs.x)
			r = r.merge(Rect2(pos - hs, hs * 2.0))
		for w in circuit.sch_wires:
			var pts_raw: Array = w.get("points", [])
			for p in pts_raw:
				var pt := Vector2(p)
				r = r.merge(Rect2(pt - Vector2(36.0, 36.0), Vector2(72.0, 72.0)))
	_cached_content_rect = r
	if _cached_content_rect != _last_content_rect:
		_last_content_rect = _cached_content_rect
		if _static_layer != null:
			_static_layer.queue_redraw()
		if _pulse_layer != null:
			_pulse_layer.queue_redraw()


func _get_base_transform() -> Dictionary:
	var cr := _cached_content_rect
	var sx := maxf(0.1, size.x / cr.size.x)
	var sy := maxf(0.1, size.y / cr.size.y)
	var base_s := minf(sx, sy)
	var draw_w := cr.size.x * base_s
	var draw_h := cr.size.y * base_s
	var ox := (size.x - draw_w) * 0.5 - cr.position.x * base_s
	var oy := (size.y - draw_h) * 0.5 - cr.position.y * base_s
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
	_update_content_rect()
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


func _font() -> Font:
	return SKETCH_FONT if SKETCH_FONT != null else ThemeDB.fallback_font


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
		var r := maxf(0.9, 1.15 * s)
		var d := r * 2.0
		var dot_col := Color(0.80, 0.84, 0.90, 0.85)
		var y := y0
		while y < size.y:
			var x := x0
			while x < size.x:
				_static_layer.draw_rect(Rect2(x - r, y - r, d, d), dot_col)
				x += step
			y += step

	_static_layer.draw_set_transform(off, 0.0, Vector2(s, s))
	_static_layer.draw_rect(_cached_content_rect, Color(0.82, 0.86, 0.92, 0.72), false, 1.6)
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
		_pulse_layer.draw_circle(pos, 32.0, Color(base_col.r, base_col.g, base_col.b, 0.22))
		_pulse_layer.draw_circle(pos, 20.0, Color(base_col.r, base_col.g, base_col.b, 0.42))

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
		_draw_components(off, s)
		_draw_nodes()

	_draw_tool_preview()
	SketchyFx.draw_particles(self, _particles)
	_rotate_btn_rect = Rect2()
	if circuit != null and not selected_comp_id.is_empty() and circuit.components.has(selected_comp_id):
		var sel_comp: Dictionary = circuit.components[selected_comp_id]
		var info := SketchyFx.format_component_callout(selected_comp_id, sel_comp)
		var anchor := _get_sch_callout_anchor(selected_comp_id, sel_comp)
		var callout_rect := SketchyFx.draw_tinkercad_callout(self, _font(), anchor, info["title"], info["subtitle"], s, off, size)
		_rotate_btn_rect = SketchyFx.draw_floating_rotate_button(self, callout_rect, size, _rotate_btn_hovered, _rotate_btn_pressed)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _get_sch_callout_anchor(cid: String, comp: Dictionary) -> Vector2:
	var pos: Vector2 = comp.get("meta", {}).get("sch_pos", Vector2(300, 240))
	var rot_deg: float = float(comp.get("meta", {}).get("sch_rot", 0))
	var anim := _get_comp_anim(cid)
	var lift: float = anim["lift"]
	var t: String = str(comp.get("type", ""))
	var is_vert := int(roundf(rot_deg)) % 180 != 0
	var top_off := -22.0
	match t:
		"battery":
			top_off = -44.0
		"lm324":
			top_off = -76.0
		"lm741":
			top_off = -52.0
		"seven_seg":
			top_off = -62.0
		"potentiometer":
			top_off = -34.0 if is_vert else -28.0
		_:
			top_off = -42.0 if is_vert else -22.0
	return pos + Vector2(0.0, top_off - lift * 0.5)


func _draw_wires() -> void:
	for i in range(circuit.sch_wires.size()):
		var w: Dictionary = circuit.sch_wires[i]
		var pts_raw: Array = w.get("points", [])
		if pts_raw.size() < 2:
			continue
		var pts := PackedVector2Array()
		for p in pts_raw:
			pts.append(Vector2(p))
		var col: Color = w.get("color", CircuitData.COLOR_INK)
		var is_sel := (i == selected_wire_idx)
		var is_hl := false
		if not hovered_net_id.is_empty():
			is_hl = _wire_belongs_to_net(pts, hovered_net_id)
		if is_sel:
			draw_polyline(pts, Color.WHITE, 9.2, true)
			draw_polyline(pts, CircuitData.COLOR_FIECHAN, 6.4, true)
		elif is_hl:
			draw_polyline(pts, Color.WHITE, 8.2, true)
			draw_polyline(pts, CircuitData.COLOR_FIECHAN, 6.2, true)
		SketchyFx.draw_styled_wire(self, pts, col, CircuitData.COLOR_INK, 0.80, true)
		if is_sel:
			for e_pt in [pts[0], pts[pts.size() - 1]]:
				draw_circle(e_pt, 6.5, Color.WHITE)
				draw_circle(e_pt, 4.5, CircuitData.COLOR_FIECHAN)
			for j in range(1, pts.size() - 1):
				draw_circle(pts[j], 5.6, Color.WHITE)
				draw_circle(pts[j], 4.0, CircuitData.COLOR_FIECHAN)
				draw_circle(pts[j], 5.6, CircuitData.COLOR_INK, false, 1.4)
			for j in range(pts.size() - 1):
				var mid := (pts[j] + pts[j + 1]) * 0.5
				if pts[j].distance_to(pts[j + 1]) >= 18.0:
					draw_circle(mid, 4.2, Color.WHITE)
					draw_circle(mid, 2.8, Color(0.22, 0.71, 1.0))
					draw_circle(mid, 4.2, CircuitData.COLOR_INK, false, 1.2)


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
		draw_circle(jpt + Vector2(1.0, 1.4), 4.8, Color(0.10, 0.14, 0.22, 0.18))
		draw_circle(jpt, 4.8, CircuitData.COLOR_INK)
		draw_circle(jpt, 2.1, SketchyFx.COPPER_SHINE)


func _draw_nodes() -> void:
	if circuit == null:
		return
	var font := _font()
	var pulse := 0.75 + 0.25 * sin(_anim_time * 6.0)
	var dense := circuit.nets.size() > 6
	var vcc_val := default_battery_voltage.strip_edges().trim_prefix("+")
	if vcc_val.is_empty():
		vcc_val = "5V"
	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		if comp.get("type", "") == "battery" and not comp.get("meta", {}).get("is_vin", false):
			var raw_v := str(comp.get("value", "")).strip_edges().trim_prefix("+")
			if not raw_v.is_empty():
				vcc_val = raw_v
			break

	# Draw user-placed named schematic nodes first
	_node_badge_rects.clear()
	var custom_named_nets: Dictionary = {}
	for n in circuit.sch_nodes:
		var nid := str(n.get("id", ""))
		var nname := str(n.get("name", "")).strip_edges()
		if nname.is_empty():
			nname = "Nodo"
		var npos := Vector2(n.get("pos", Vector2.ZERO))
		custom_named_nets[nname] = true

		var is_sel := (nid == selected_node_id)
		var is_hov := (nid == hovered_node_id)
		var bg_col := Color(0.96, 0.98, 1.0, 0.98)
		var border_col := CircuitData.COLOR_FIECHAN
		var text_col := Color(0.10, 0.14, 0.22)
		var dot_col := CircuitData.COLOR_INK

		if nname == "VCC":
			bg_col = Color(1.0, 0.93, 0.93, 0.98)
			border_col = CircuitData.COLOR_VCC
			text_col = CircuitData.COLOR_VCC
			dot_col = CircuitData.COLOR_VCC
		elif nname == "GND":
			bg_col = Color(0.91, 0.94, 1.0, 0.98)
			border_col = CircuitData.COLOR_GND
			text_col = CircuitData.COLOR_GND
			dot_col = CircuitData.COLOR_GND

		if is_sel:
			draw_circle(npos, 9.5 + 1.5 * sin(_anim_time * 6.0), Color(0.22, 0.71, 1.0, 0.28))
			border_col = CircuitData.COLOR_FIECHAN
			bg_col = Color(0.86, 0.95, 1.0, 1.0)
		elif is_hov:
			draw_circle(npos, 8.2, Color(0.22, 0.71, 1.0, 0.20))
			border_col = CircuitData.COLOR_FIECHAN

		draw_circle(npos + Vector2(1.0, 1.4), 5.2, Color(0.10, 0.14, 0.22, 0.20))
		draw_circle(npos, 5.2, dot_col)
		draw_circle(npos, 2.3, CircuitData.COLOR_FIECHAN if is_sel else SketchyFx.COPPER_SHINE)

		var str_sz := font.get_string_size(nname, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		var pad := Vector2(10, 4)
		var badge_pos := npos + Vector2(0, -16)
		var box_rect := Rect2(badge_pos - Vector2(str_sz.x * 0.5 + pad.x * 0.5, 14), str_sz + pad)
		_node_badge_rects[nid] = box_rect

		draw_rect(Rect2(box_rect.position + Vector2(2.0, 2.0), box_rect.size), Color(0.1, 0.15, 0.2, 0.18))
		draw_rect(box_rect, bg_col)
		draw_rect(box_rect, border_col, false, 2.4 if (is_sel or is_hov) else 1.6)
		draw_string(font, Vector2(box_rect.position.x + pad.x * 0.5, box_rect.position.y + str_sz.y), nname, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, text_col)

	for net_id in circuit.nets:
		if custom_named_nets.has(net_id):
			continue
		if dense and net_id != "VCC" and net_id != "GND" and net_id != hovered_net_id:
			continue
		var refs: Array = circuit.nets[net_id]
		if refs.is_empty():
			continue

		var badge_pos := Vector2.ZERO
		var found_pos := false

		if net_id == "VCC" or net_id == "GND":
			var best_seg_len := -1.0
			var best_y := INF if net_id == "VCC" else -INF
			var best_mid_x := 0.0
			for w in circuit.sch_wires:
				var pts_raw: Array = w.get("points", [])
				if pts_raw.size() < 2:
					continue
				var pts := PackedVector2Array()
				for p in pts_raw:
					pts.append(Vector2(p))
				if not _wire_belongs_to_net(pts, net_id):
					continue
				for j in range(pts.size() - 1):
					var a := pts[j]
					var b := pts[j + 1]
					var seg_mid_y := (a.y + b.y) * 0.5
					var seg_len := a.distance_to(b)
					var better := false
					if net_id == "VCC":
						better = (seg_mid_y < best_y - 1.0) or (absf(seg_mid_y - best_y) <= 1.0 and seg_len > best_seg_len)
					else:
						better = (seg_mid_y > best_y + 1.0) or (absf(seg_mid_y - best_y) <= 1.0 and seg_len > best_seg_len)
					if better:
						best_y = seg_mid_y
						best_seg_len = seg_len
						best_mid_x = (a.x + b.x) * 0.5
			if best_seg_len >= 0.0:
				badge_pos = Vector2(best_mid_x, best_y - 16.0 if net_id == "VCC" else best_y + 22.0)
				found_pos = true

		if not found_pos:
			for jpt in circuit.sch_junctions:
				for r in refs:
					var ppos := circuit.get_schematic_pin_pos(r["comp_id"], r["pin_id"])
					if jpt.distance_to(ppos) <= 60.0:
						badge_pos = jpt + Vector2(10, -12)
						found_pos = true
						break
				if found_pos:
					break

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

		if not found_pos:
			var avg := Vector2.ZERO
			for r in refs:
				avg += circuit.get_schematic_pin_pos(r["comp_id"], r["pin_id"])
			badge_pos = (avg / float(refs.size())) + Vector2(0, -22)

		var label := ""
		var bg_col := Color(1, 1, 1, 0.96)
		var border_col := CircuitData.COLOR_INK
		var text_col := CircuitData.COLOR_INK

		if net_id == "VCC":
			label = "+%s [VCC]" % vcc_val
			bg_col = Color(1.0, 0.93, 0.93, 0.96)
			border_col = CircuitData.COLOR_VCC
			text_col = CircuitData.COLOR_VCC
		elif net_id == "GND":
			label = "0V [GND]"
			bg_col = Color(0.91, 0.94, 1.0, 0.96)
			border_col = CircuitData.COLOR_GND
			text_col = CircuitData.COLOR_GND
		else:
			var n_short: String = net_id.replace("net_", "N").to_upper()
			label = "Nodo %s" % n_short
			bg_col = Color(0.96, 0.98, 1.0, 0.96)
			border_col = CircuitData.COLOR_FIECHAN
			text_col = Color(0.10, 0.14, 0.22)

		var is_hl: bool = (net_id == hovered_net_id)
		if is_hl:
			border_col = CircuitData.COLOR_FIECHAN
			bg_col = Color(0.86, 0.95, 1.0, 1.0)

		var str_sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		var pad := Vector2(8, 3)
		var box_rect := Rect2(badge_pos - Vector2(str_sz.x * 0.5 + pad.x * 0.5, 13), str_sz + pad)

		draw_rect(Rect2(box_rect.position + Vector2(2.0, 2.0), box_rect.size), Color(0.1, 0.15, 0.2, 0.16))
		draw_rect(box_rect, bg_col)
		draw_rect(box_rect, border_col, false, 2.2 if is_hl else 1.4)
		draw_string(font, Vector2(box_rect.position.x + pad.x * 0.5, box_rect.position.y + str_sz.y - 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, text_col)

		if is_hl:
			draw_circle(badge_pos + Vector2(0, -2), 3.0 * pulse, CircuitData.COLOR_FIECHAN)


func _draw_components(view_off: Vector2, view_s: float) -> void:
	var lit_leds: Array = eval_result.get("lit_leds", [])
	var over_leds: Array = eval_result.get("overcurrent_leds", [])
	var rev_leds: Array = eval_result.get("reversed_leds", [])
	var lit_segs_map: Dictionary = eval_result.get("lit_segments", {})

	var sorted_cids := circuit.components.keys()
	sorted_cids.sort()
	# Draw selected/dragged component on top so it pops cleanly above neighbors
	if not selected_comp_id.is_empty() and selected_comp_id in sorted_cids:
		sorted_cids.erase(selected_comp_id)
		sorted_cids.append(selected_comp_id)

	for cid in sorted_cids:
		var comp: Dictionary = circuit.components[cid]
		var pos: Vector2 = comp["meta"].get("sch_pos", Vector2(300, 240))
		var base_rot: float = float(comp["meta"].get("sch_rot", 0))
		var is_sel: bool = (cid == selected_comp_id)

		var anim := _get_comp_anim(cid)
		var sc: float = anim["scale"]
		var rot_deg: float = base_rot + float(anim["rot_offset"])
		var lift: float = anim["lift"]
		var draw_pos := pos + Vector2(0.0, -lift * 0.5)

		match comp["type"]:
			"battery":
				_draw_sch_battery(cid, comp, draw_pos, rot_deg, sc, lift, is_sel)
			"gnd":
				_draw_sch_gnd(cid, comp, draw_pos, rot_deg, sc, lift, is_sel)
			"resistor":
				_draw_sch_resistor(cid, comp, draw_pos, rot_deg, sc, lift, is_sel)
			"led":
				_draw_sch_led(cid, comp, draw_pos, rot_deg, sc, lift, is_sel, cid in lit_leds, cid in over_leds, cid in rev_leds)
			"diode":
				_draw_sch_diode(cid, comp, draw_pos, rot_deg, sc, lift, is_sel)
			"capacitor":
				_draw_sch_capacitor(cid, comp, draw_pos, rot_deg, sc, lift, is_sel)
			"electrolytic_cap":
				_draw_sch_electrolytic_cap(cid, comp, draw_pos, rot_deg, sc, lift, is_sel)
			"seven_seg":
				draw_set_transform(view_off + draw_pos * view_s, deg_to_rad(rot_deg), Vector2(view_s, view_s))
				_draw_sch_seven_seg(cid, comp, Vector2.ZERO, sc, lift, is_sel, lit_segs_map.get(cid, []))
				draw_set_transform(view_off, 0.0, Vector2(view_s, view_s))
			"potentiometer":
				_draw_sch_potentiometer(cid, comp, draw_pos, rot_deg, sc, lift, is_sel)
			"lm741":
				draw_set_transform(view_off + draw_pos * view_s, deg_to_rad(rot_deg), Vector2(view_s, view_s))
				_draw_sch_lm741(cid, comp, Vector2.ZERO, sc, lift, is_sel)
				draw_set_transform(view_off, 0.0, Vector2(view_s, view_s))
			"lm324":
				draw_set_transform(view_off + draw_pos * view_s, deg_to_rad(rot_deg), Vector2(view_s, view_s))
				_draw_sch_lm324(cid, comp, Vector2.ZERO, sc, lift, is_sel)
				draw_set_transform(view_off, 0.0, Vector2(view_s, view_s))

		# Pin terminals
		for pin_id in comp["pins"]:
			var ppos := circuit.get_schematic_pin_pos(cid, pin_id)
			var nid := circuit.get_pin_net(cid, pin_id)
			var hl: bool = (not hovered_net_id.is_empty() and nid == hovered_net_id) or (
				not hovered_pin.is_empty() and hovered_pin.get("comp_id", "") == cid and hovered_pin.get("pin_id", "") == pin_id
			)
			if hl:
				draw_circle(ppos, 7.2, Color.WHITE)
				draw_circle(ppos, 5.8, CircuitData.COLOR_FIECHAN)
			draw_circle(ppos, 3.4, Color.WHITE)
			draw_circle(ppos, 3.4, CircuitData.COLOR_INK, false, 1.6)


func _xform_pt(local: Vector2, origin: Vector2, rot_deg: float, sc: float = 1.0) -> Vector2:
	return origin + (local * sc).rotated(deg_to_rad(rot_deg))


func _draw_selected_white_box(origin: Vector2, half_sz: Vector2, rot_deg: float, sc: float) -> void:
	var corners := PackedVector2Array([
		_xform_pt(Vector2(-half_sz.x, -half_sz.y), origin, rot_deg, sc),
		_xform_pt(Vector2(half_sz.x, -half_sz.y), origin, rot_deg, sc),
		_xform_pt(Vector2(half_sz.x, half_sz.y), origin, rot_deg, sc),
		_xform_pt(Vector2(-half_sz.x, half_sz.y), origin, rot_deg, sc),
	])
	SketchyFx.draw_white_poly_outline(self, corners, 6.2)
	var loop := corners.duplicate()
	loop.append(corners[0])
	draw_polyline(loop, Color(0.22, 0.71, 1.0, 0.75), 1.6, true)


func _draw_sch_battery(cid: String, comp: Dictionary, pos: Vector2, rot_deg: float, sc: float, lift: float, is_sel: bool) -> void:
	if is_sel:
		_draw_selected_white_box(pos, Vector2(32, 46), rot_deg, sc)

	# Soft drop shadow
	var sh := Vector2(2.0 + lift * 0.4, 2.5 + lift * 0.7)
	draw_line(_xform_pt(Vector2(-22, -8), pos + sh, rot_deg, sc), _xform_pt(Vector2(22, -8), pos + sh, rot_deg, sc), Color(0.1, 0.14, 0.22, 0.16), 4.0)
	draw_line(_xform_pt(Vector2(-11, 8), pos + sh, rot_deg, sc), _xform_pt(Vector2(11, 8), pos + sh, rot_deg, sc), Color(0.1, 0.14, 0.22, 0.16), 5.6)

	var p_top := _xform_pt(Vector2(0, -40), pos, rot_deg, sc)
	var p_bot := _xform_pt(Vector2(0, 40), pos, rot_deg, sc)
	var plate_pos_mid := _xform_pt(Vector2(0, -8), pos, rot_deg, sc)
	var plate_neg_mid := _xform_pt(Vector2(0, 8), pos, rot_deg, sc)

	var bv := CircuitData.parse_voltage(str(comp.get("value", "5V")), 5.0)
	var plate_hi_col := CircuitData.COLOR_VCC
	var sym_top := "+"
	var sym_bot := "-"
	if bv < 0.0:
		plate_hi_col = Color(0.72, 0.32, 0.88, 1.0)
		sym_top = "-"
		sym_bot = "0"
	elif absf(bv) < 1e-9:
		plate_hi_col = Color(0.50, 0.54, 0.60, 1.0)
		sym_top = "0"
		sym_bot = "-"

	draw_line(p_top, plate_pos_mid, CircuitData.COLOR_INK, 2.6 * sc)
	draw_line(p_bot, plate_neg_mid, CircuitData.COLOR_INK, 2.6 * sc)
	# Long thin terminal plate, short thick reference plate
	draw_line(_xform_pt(Vector2(-23, -8), pos, rot_deg, sc), _xform_pt(Vector2(23, -8), pos, rot_deg, sc), plate_hi_col, 3.0 * sc)
	draw_line(_xform_pt(Vector2(-12, 8), pos, rot_deg, sc), _xform_pt(Vector2(12, 8), pos, rot_deg, sc), CircuitData.COLOR_GND, 5.2 * sc)

	var font := _font()
	draw_string(font, _xform_pt(Vector2(-29, -15), pos, rot_deg, sc), sym_top, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, plate_hi_col)
	draw_string(font, _xform_pt(Vector2(-26, 22), pos, rot_deg, sc), sym_bot, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CircuitData.COLOR_GND)


func _draw_sch_gnd(cid: String, _comp: Dictionary, pos: Vector2, rot_deg: float, sc: float, lift: float, is_sel: bool) -> void:
	if is_sel:
		_draw_selected_white_box(pos, Vector2(24, 24), rot_deg, sc)

	var sh := Vector2(1.8 + lift * 0.4, 2.2 + lift * 0.7)
	draw_line(_xform_pt(Vector2(-16, -2), pos + sh, rot_deg, sc), _xform_pt(Vector2(16, -2), pos + sh, rot_deg, sc), Color(0.1, 0.14, 0.22, 0.16), 3.6)
	draw_line(_xform_pt(Vector2(-10, 5), pos + sh, rot_deg, sc), _xform_pt(Vector2(10, 5), pos + sh, rot_deg, sc), Color(0.1, 0.14, 0.22, 0.16), 3.4)
	draw_line(_xform_pt(Vector2(-4, 12), pos + sh, rot_deg, sc), _xform_pt(Vector2(4, 12), pos + sh, rot_deg, sc), Color(0.1, 0.14, 0.22, 0.16), 3.2)

	var p_top := _xform_pt(Vector2(0, -20), pos, rot_deg, sc)
	var p_mid := _xform_pt(Vector2(0, -2), pos, rot_deg, sc)
	draw_line(p_top, p_mid, CircuitData.COLOR_INK, 2.6 * sc)
	draw_line(_xform_pt(Vector2(-16, -2), pos, rot_deg, sc), _xform_pt(Vector2(16, -2), pos, rot_deg, sc), CircuitData.COLOR_GND, 3.2 * sc)
	draw_line(_xform_pt(Vector2(-10, 5), pos, rot_deg, sc), _xform_pt(Vector2(10, 5), pos, rot_deg, sc), CircuitData.COLOR_GND, 3.0 * sc)
	draw_line(_xform_pt(Vector2(-4, 12), pos, rot_deg, sc), _xform_pt(Vector2(4, 12), pos, rot_deg, sc), CircuitData.COLOR_GND, 2.8 * sc)

	var font := _font()
	var lbl_pos := _xform_pt(Vector2(-13, 27), pos, rot_deg, sc)
	draw_string(font, lbl_pos, "GND", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, CircuitData.COLOR_GND)


func _draw_sch_resistor(cid: String, comp: Dictionary, pos: Vector2, rot_deg: float, sc: float, lift: float, is_sel: bool) -> void:
	var local_pts := [
		Vector2(-40, 0), Vector2(-24, 0),
		Vector2(-20, -11), Vector2(-12, 11),
		Vector2(-4, -11), Vector2(4, 11),
		Vector2(12, -11), Vector2(20, 11),
		Vector2(24, 0), Vector2(40, 0)
	]
	var pts := PackedVector2Array()
	var sh_pts := PackedVector2Array()
	var sh := Vector2(1.8 + lift * 0.4, 2.4 + lift * 0.7)
	for lp in local_pts:
		var wp := _xform_pt(lp, pos, rot_deg, sc)
		pts.append(wp)
		sh_pts.append(wp + sh)

	if is_sel:
		# White die-cut contour right along the resistor silhouette!
		draw_polyline(pts, SketchyFx.OUTLINE_BACKING, 12.5 * sc, true)
		draw_polyline(pts, SketchyFx.WHITE_OUTLINE, 9.2 * sc, true)
		_draw_selected_white_box(pos, Vector2(44, 19), rot_deg, sc)

	draw_polyline(sh_pts, Color(0.10, 0.14, 0.22, 0.16), 3.2 * sc, true)
	draw_polyline(pts, CircuitData.COLOR_INK, 2.8 * sc, true)


func _draw_sch_led(cid: String, comp: Dictionary, pos: Vector2, rot_deg: float, sc: float, lift: float, is_sel: bool, is_lit: bool, is_over: bool, is_rev: bool) -> void:
	var lc_name: String = comp["meta"].get("led_color", "red")
	var base_col: Color = CircuitData.LED_COLORS.get(lc_name, CircuitData.LED_COLORS["red"])

	var tri := PackedVector2Array([
		_xform_pt(Vector2(-13, -14), pos, rot_deg, sc),
		_xform_pt(Vector2(-13, 14), pos, rot_deg, sc),
		_xform_pt(Vector2(13, 0), pos, rot_deg, sc),
	])

	if is_sel:
		SketchyFx.draw_white_poly_outline(self, tri, 8.5 * sc)
		_draw_selected_white_box(pos, Vector2(44, 24), rot_deg, sc)

	var sh := Vector2(2.0 + lift * 0.4, 2.5 + lift * 0.7)
	var sh_tri := PackedVector2Array([tri[0] + sh, tri[1] + sh, tri[2] + sh])
	draw_colored_polygon(sh_tri, Color(0.10, 0.14, 0.22, 0.16))

	draw_line(_xform_pt(Vector2(-40, 0), pos, rot_deg, sc), _xform_pt(Vector2(-13, 0), pos, rot_deg, sc), CircuitData.COLOR_INK, 2.6 * sc)
	draw_line(_xform_pt(Vector2(13, 0), pos, rot_deg, sc), _xform_pt(Vector2(40, 0), pos, rot_deg, sc), CircuitData.COLOR_INK, 2.6 * sc)

	draw_colored_polygon(tri, base_col.lightened(0.15) if is_lit else Color(base_col.r, base_col.g, base_col.b, 0.34))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), CircuitData.COLOR_INK, 2.6 * sc)
	# Specular highlight stroke inside LED triangle
	draw_line(_xform_pt(Vector2(-9, -7), pos, rot_deg, sc), _xform_pt(Vector2(3, -1), pos, rot_deg, sc), Color(1, 1, 1, 0.65), 1.8 * sc)
	# Cathode bar
	draw_line(_xform_pt(Vector2(13, -14), pos, rot_deg, sc), _xform_pt(Vector2(13, 14), pos, rot_deg, sc), CircuitData.COLOR_INK, 3.0 * sc)

	# Outward light arrows (pulsing when lit!)
	var arrow_col := base_col if is_lit else CircuitData.COLOR_INK
	var ray_ext := (2.5 * sin(_anim_time * 9.0)) if is_lit else 0.0
	for dy in [-6.0, 2.0]:
		var a0 := _xform_pt(Vector2(-2, -18 + dy), pos, rot_deg, sc)
		var a1 := _xform_pt(Vector2(9 + ray_ext, -29 + dy - ray_ext), pos, rot_deg, sc)
		draw_line(a0, a1, arrow_col, 2.2 * sc)
		draw_circle(a1, 2.2 * sc, arrow_col)

	var font := _font()
	var norm_rot := ((int(roundf(rot_deg)) % 360) + 360) % 360
	var lbl_off := Vector2(-12, 30)
	if norm_rot == 180:
		lbl_off = Vector2(-12, -22)
	elif norm_rot % 180 != 0:
		lbl_off = Vector2(20, 4)
	if is_over:
		draw_string(font, pos + lbl_off, "⚠ Sin R!", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.85, 0.42, 0.0))
	elif is_rev:
		draw_string(font, pos + lbl_off, "↺ Al revés", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.2, 0.2))


func _draw_sch_diode(cid: String, comp: Dictionary, pos: Vector2, rot_deg: float, sc: float, lift: float, is_sel: bool) -> void:
	var tri := PackedVector2Array([
		_xform_pt(Vector2(-12, -13), pos, rot_deg, sc),
		_xform_pt(Vector2(-12, 13), pos, rot_deg, sc),
		_xform_pt(Vector2(12, 0), pos, rot_deg, sc),
	])
	if is_sel:
		SketchyFx.draw_white_poly_outline(self, tri, 8.5 * sc)
		_draw_selected_white_box(pos, Vector2(44, 24), rot_deg, sc)
	var sh := Vector2(2.0 + lift * 0.4, 2.5 + lift * 0.7)
	draw_colored_polygon(PackedVector2Array([tri[0] + sh, tri[1] + sh, tri[2] + sh]), Color(0.10, 0.14, 0.22, 0.16))
	draw_line(_xform_pt(Vector2(-40, 0), pos, rot_deg, sc), _xform_pt(Vector2(-12, 0), pos, rot_deg, sc), CircuitData.COLOR_INK, 2.6 * sc)
	draw_line(_xform_pt(Vector2(12, 0), pos, rot_deg, sc), _xform_pt(Vector2(40, 0), pos, rot_deg, sc), CircuitData.COLOR_INK, 2.6 * sc)
	draw_colored_polygon(tri, Color(0.24, 0.26, 0.32, 0.90))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), CircuitData.COLOR_INK, 2.6 * sc)
	draw_line(_xform_pt(Vector2(12, -13), pos, rot_deg, sc), _xform_pt(Vector2(12, 13), pos, rot_deg, sc), CircuitData.COLOR_INK, 3.2 * sc)


func _draw_sch_capacitor(cid: String, comp: Dictionary, pos: Vector2, rot_deg: float, sc: float, lift: float, is_sel: bool) -> void:
	if is_sel:
		_draw_selected_white_box(pos, Vector2(44, 26), rot_deg, sc)
	draw_line(_xform_pt(Vector2(-40, 0), pos, rot_deg, sc), _xform_pt(Vector2(-6, 0), pos, rot_deg, sc), CircuitData.COLOR_INK, 2.6 * sc)
	draw_line(_xform_pt(Vector2(6, 0), pos, rot_deg, sc), _xform_pt(Vector2(40, 0), pos, rot_deg, sc), CircuitData.COLOR_INK, 2.6 * sc)
	draw_line(_xform_pt(Vector2(-6, -15), pos, rot_deg, sc), _xform_pt(Vector2(-6, 15), pos, rot_deg, sc), CircuitData.COLOR_INK, 3.4 * sc)
	draw_line(_xform_pt(Vector2(6, -15), pos, rot_deg, sc), _xform_pt(Vector2(6, 15), pos, rot_deg, sc), CircuitData.COLOR_INK, 3.4 * sc)


func _draw_sch_electrolytic_cap(cid: String, comp: Dictionary, pos: Vector2, rot_deg: float, sc: float, lift: float, is_sel: bool) -> void:
	if is_sel:
		_draw_selected_white_box(pos, Vector2(44, 26), rot_deg, sc)
	draw_line(_xform_pt(Vector2(-40, 0), pos, rot_deg, sc), _xform_pt(Vector2(-6, 0), pos, rot_deg, sc), CircuitData.COLOR_INK, 2.6 * sc)
	draw_line(_xform_pt(Vector2(6, 0), pos, rot_deg, sc), _xform_pt(Vector2(40, 0), pos, rot_deg, sc), CircuitData.COLOR_INK, 2.6 * sc)
	# Flat positive plate
	draw_line(_xform_pt(Vector2(-6, -15), pos, rot_deg, sc), _xform_pt(Vector2(-6, 15), pos, rot_deg, sc), CircuitData.COLOR_INK, 3.4 * sc)
	# Curved negative plate
	var curve_pts := PackedVector2Array()
	for i in range(9):
		var t := float(i) / 8.0
		var ang := lerpf(-0.9, 0.9, t)
		curve_pts.append(_xform_pt(Vector2(14.0 - cos(ang) * 8.0, sin(ang) * 19.0), pos, rot_deg, sc))
	draw_polyline(curve_pts, CircuitData.COLOR_INK, 3.2 * sc)
	var font := _font()
	var plus_pt := _xform_pt(Vector2(-16, -12), pos, rot_deg, sc)
	draw_string(font, plus_pt, "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.82, 0.16, 0.16))


func _draw_sch_seven_seg(cid: String, _comp: Dictionary, pos: Vector2, sc: float, lift: float, is_sel: bool, lit_segs: Array) -> void:
	var half := Vector2(60, 74) * sc
	var box := Rect2(pos - half, half * 2.0)
	if is_sel:
		SketchyFx.draw_white_rect_outline(self, box, 4.5)
	draw_rect(Rect2(box.position + Vector2(3.0 + lift * 0.4, 4.0 + lift * 0.7), box.size), Color(0.10, 0.14, 0.22, 0.18))
	draw_rect(box, Color(0.99, 0.99, 0.97, 1.0))
	draw_rect(box, CircuitData.COLOR_INK, false, 2.6)

	var font := _font()

	var offsets := circuit.get_schematic_pin_offsets("seven_seg")
	for pin_id in offsets:
		var off: Vector2 = offsets[pin_id] * sc
		var lbl: String = "COM" if str(pin_id).begins_with("com") else str(pin_id)
		var lx := pos.x + off.x + (8 if off.x < 0 else -32)
		draw_string(font, Vector2(lx, pos.y + off.y + 4), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, CircuitData.COLOR_INK)

	var cx := pos.x + 8.0 * sc
	var cy := pos.y - 6.0 * sc
	var sw := 24.0 * sc
	var sh := 22.0 * sc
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
		if on:
			draw_line(pts[0], pts[1], Color(1.0, 0.35, 0.25, 0.35), 8.0)
		draw_line(pts[0], pts[1], Color(0.95, 0.2, 0.2) if on else Color(0.84, 0.86, 0.90), 4.2 if on else 2.5)


func _draw_sch_potentiometer(cid: String, comp: Dictionary, pos: Vector2, rot_deg: float, sc: float, lift: float, is_sel: bool) -> void:
	if is_sel:
		_draw_selected_white_box(pos, Vector2(46, 36), rot_deg, sc)
	var local_pts := [
		Vector2(-40, 0), Vector2(-24, 0),
		Vector2(-20, -11), Vector2(-12, 11),
		Vector2(-4, -11), Vector2(4, 11),
		Vector2(12, -11), Vector2(20, 11),
		Vector2(24, 0), Vector2(40, 0)
	]
	var pts := PackedVector2Array()
	var sh_pts := PackedVector2Array()
	var sh := Vector2(1.8 + lift * 0.4, 2.4 + lift * 0.7)
	for lp in local_pts:
		var wp := _xform_pt(lp, pos, rot_deg, sc)
		pts.append(wp)
		sh_pts.append(wp + sh)
	draw_polyline(sh_pts, Color(0.10, 0.14, 0.22, 0.15), 3.0 * sc, true)
	draw_polyline(pts, CircuitData.COLOR_INK, 2.8 * sc, true)
	var w_top := _xform_pt(Vector2(0, -40), pos, rot_deg, sc)
	var w_tip := _xform_pt(Vector2(0, -10), pos, rot_deg, sc)
	draw_line(w_top, w_tip, Color(0.16, 0.46, 0.82), 2.6 * sc)
	var arrow := PackedVector2Array([
		w_tip,
		_xform_pt(Vector2(-6, -18), pos, rot_deg, sc),
		_xform_pt(Vector2(6, -18), pos, rot_deg, sc),
	])
	draw_colored_polygon(arrow, Color(0.16, 0.46, 0.82))


func _rounded_rect_pts(rect: Rect2, radius: float) -> PackedVector2Array:
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.45)
	var pts := PackedVector2Array()
	var corners := [
		Vector2(rect.position.x + r, rect.position.y + r),
		Vector2(rect.position.x + rect.size.x - r, rect.position.y + r),
		Vector2(rect.position.x + rect.size.x - r, rect.position.y + rect.size.y - r),
		Vector2(rect.position.x + r, rect.position.y + rect.size.y - r),
	]
	var angles := [PI, 1.5 * PI, 0.0, 0.5 * PI]
	for i in range(4):
		var c: Vector2 = corners[i]
		var a0: float = angles[i]
		for s in range(5):
			var a := a0 + (PI * 0.5) * (float(s) / 4.0)
			pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


func _draw_ic_package(box: Rect2, sc: float, lift: float, is_sel: bool) -> void:
	if is_sel:
		SketchyFx.draw_white_rect_outline(self, box, 4.5)
	var sh_off := Vector2(3.0 + lift * 0.4, 4.0 + lift * 0.7)
	var sh_pts := _rounded_rect_pts(Rect2(box.position + sh_off, box.size), 9.0 * sc)
	draw_colored_polygon(sh_pts, Color(0.10, 0.14, 0.22, 0.18))

	var body_pts := _rounded_rect_pts(box, 9.0 * sc)
	draw_colored_polygon(body_pts, Color(0.99, 0.99, 0.97, 1.0))
	var closed := PackedVector2Array(body_pts)
	closed.append(body_pts[0])
	draw_polyline(closed, CircuitData.COLOR_INK, 2.5)

	# Top DIP orientation notch
	var cx := box.position.x + box.size.x * 0.5
	var ny := box.position.y
	var nr := 9.0 * sc
	var notch := PackedVector2Array()
	for s in range(9):
		var a := PI * (float(s) / 8.0)
		notch.append(Vector2(cx - cos(a) * nr, ny + sin(a) * nr * 0.75))
	draw_colored_polygon(notch, Color(0.76, 0.79, 0.84, 1.0))
	draw_polyline(notch, CircuitData.COLOR_INK, 2.0)


func _draw_ic_pin_tab(pin_pos: Vector2, is_left: bool, num_str: String, sc: float) -> void:
	var font := _font()
	var tab_w := 16.0 * sc
	var tab_h := 13.0 * sc
	var tab_x := pin_pos.x + (4.0 * sc if is_left else -4.0 * sc - tab_w)
	var tab_rect := Rect2(Vector2(tab_x, pin_pos.y - tab_h * 0.5), Vector2(tab_w, tab_h))
	var lead_end := Vector2(tab_x if is_left else tab_x + tab_w, pin_pos.y)
	draw_line(pin_pos, lead_end, CircuitData.COLOR_INK, 1.8)
	draw_rect(tab_rect, Color(0.84, 0.91, 0.98, 1.0))
	draw_rect(tab_rect, CircuitData.COLOR_INK, false, 1.6)
	var txt_x := tab_rect.position.x + (3.0 if num_str.length() == 1 else 1.5) * sc
	draw_string(font, Vector2(txt_x, pin_pos.y + 3.5 * sc), num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, CircuitData.COLOR_INK)


func _draw_opamp_triangle(base_x: float, tip_x: float, top_y: float, bot_y: float, pos: Vector2, sc: float, minus_on_top: bool) -> void:
	var mid_y := (top_y + bot_y) * 0.5
	var tri := PackedVector2Array([
		pos + Vector2(base_x, top_y) * sc,
		pos + Vector2(base_x, bot_y) * sc,
		pos + Vector2(tip_x, mid_y) * sc,
	])
	draw_colored_polygon(tri, Color(0.84, 0.91, 0.98, 0.85))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), CircuitData.COLOR_INK, 1.9)

	var font := _font()
	var dir := 1.0 if tip_x > base_x else -1.0
	var sx := pos.x + (base_x + dir * 5.0) * sc - (2.5 * sc if dir < 0.0 else 0.0)
	var top_sym := "-" if minus_on_top else "+"
	var bot_sym := "+" if minus_on_top else "-"
	draw_string(font, Vector2(sx, pos.y + (top_y + 10.5) * sc), top_sym, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CircuitData.COLOR_INK)
	draw_string(font, Vector2(sx, pos.y + (bot_y - 3.0) * sc), bot_sym, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CircuitData.COLOR_INK)


func _draw_sch_polyline(pts_local: Array, pos: Vector2, sc: float) -> void:
	var pts := PackedVector2Array()
	for lp in pts_local:
		pts.append(pos + lp * sc)
	draw_polyline(pts, CircuitData.COLOR_INK, 1.6)


func _draw_sch_lm741(cid: String, _comp: Dictionary, pos: Vector2, sc: float, lift: float, is_sel: bool) -> void:
	var box := Rect2(pos - Vector2(50, 54) * sc, Vector2(100, 92) * sc)
	_draw_ic_package(box, sc, lift, is_sel)

	var font := _font()

	var offsets := circuit.get_schematic_pin_offsets("lm741")
	for pin_id in offsets:
		var off: Vector2 = offsets[pin_id] * sc
		var num_str: String = str(pin_id).substr(1)
		_draw_ic_pin_tab(pos + off, off.x < 0.0, num_str, sc)

	draw_string(font, pos + Vector2(-36, -37) * sc, "offset", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, CircuitData.COLOR_INK)
	draw_string(font, pos + Vector2(21, -37) * sc, "NC", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, CircuitData.COLOR_INK)
	draw_string(font, pos + Vector2(10, 23) * sc, "offset", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, CircuitData.COLOR_INK)
	draw_string(font, pos + Vector2(18, -23) * sc, "V+", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.72, 0.18, 0.18))
	draw_string(font, pos + Vector2(-22, 31) * sc, "V-", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.16, 0.34, 0.62))

	# Internal op-amp symbol (- on top, + on bottom)
	_draw_opamp_triangle(-16.0, 16.0, -20.0, 12.0, pos, sc, true)

	# Internal routing: pin 2 -> (-), pin 3 -> (+), pin 7 -> V+, pin 4 -> V-, OUT -> pin 6
	_draw_sch_polyline([Vector2(-40, -20), Vector2(-28, -20), Vector2(-28, -11), Vector2(-16, -11)], pos, sc)
	_draw_sch_polyline([Vector2(-40, 0), Vector2(-28, 0), Vector2(-28, 3), Vector2(-16, 3)], pos, sc)
	_draw_sch_polyline([Vector2(40, -20), Vector2(0, -20), Vector2(0, -12)], pos, sc)
	_draw_sch_polyline([Vector2(-40, 20), Vector2(0, 20), Vector2(0, 4)], pos, sc)
	_draw_sch_polyline([Vector2(16, -4), Vector2(28, -4), Vector2(28, 0), Vector2(40, 0)], pos, sc)


func _draw_sch_lm324(cid: String, _comp: Dictionary, pos: Vector2, sc: float, lift: float, is_sel: bool) -> void:
	var box := Rect2(pos - Vector2(52, 76) * sc, Vector2(104, 152) * sc)
	_draw_ic_package(box, sc, lift, is_sel)

	var font := _font()

	var offsets := circuit.get_schematic_pin_offsets("lm324")
	for pin_id in offsets:
		var off: Vector2 = offsets[pin_id] * sc
		var num_str: String = str(pin_id).substr(1)
		_draw_ic_pin_tab(pos + off, off.x < 0.0, num_str, sc)

	# 4 internal op-amps
	# OpAmp 1 (top-left): p1=OUT1, p2=-IN1, p3=+IN1
	_draw_opamp_triangle(-26.0, -6.0, -46.0, -18.0, pos, sc, true)
	_draw_sch_polyline([Vector2(-40, -40), Vector2(-26, -40)], pos, sc)
	_draw_sch_polyline([Vector2(-40, -20), Vector2(-32, -20), Vector2(-32, -24), Vector2(-26, -24)], pos, sc)
	_draw_sch_polyline([Vector2(-6, -32), Vector2(-3, -32), Vector2(-3, -60), Vector2(-40, -60)], pos, sc)

	# OpAmp 2 (bottom-left): p5=+IN2, p6=-IN2, p7=OUT2
	_draw_opamp_triangle(-26.0, -6.0, 18.0, 46.0, pos, sc, false)
	_draw_sch_polyline([Vector2(-40, 20), Vector2(-32, 20), Vector2(-32, 24), Vector2(-26, 24)], pos, sc)
	_draw_sch_polyline([Vector2(-40, 40), Vector2(-26, 40)], pos, sc)
	_draw_sch_polyline([Vector2(-6, 32), Vector2(-3, 32), Vector2(-3, 60), Vector2(-40, 60)], pos, sc)

	# OpAmp 4 (top-right): p14=OUT4, p13=-IN4, p12=+IN4
	_draw_opamp_triangle(26.0, 6.0, -46.0, -18.0, pos, sc, true)
	_draw_sch_polyline([Vector2(40, -40), Vector2(26, -40)], pos, sc)
	_draw_sch_polyline([Vector2(40, -20), Vector2(32, -20), Vector2(32, -24), Vector2(26, -24)], pos, sc)
	_draw_sch_polyline([Vector2(6, -32), Vector2(3, -32), Vector2(3, -60), Vector2(40, -60)], pos, sc)

	# OpAmp 3 (bottom-right): p10=+IN3, p9=-IN3, p8=OUT3
	_draw_opamp_triangle(26.0, 6.0, 18.0, 46.0, pos, sc, false)
	_draw_sch_polyline([Vector2(40, 20), Vector2(32, 20), Vector2(32, 24), Vector2(26, 24)], pos, sc)
	_draw_sch_polyline([Vector2(40, 40), Vector2(26, 40)], pos, sc)
	_draw_sch_polyline([Vector2(6, 32), Vector2(3, 32), Vector2(3, 60), Vector2(40, 60)], pos, sc)

	# Power pins (p4 = V+, p11 = V-)
	_draw_sch_polyline([Vector2(-40, 0), Vector2(-26, 0)], pos, sc)
	_draw_sch_polyline([Vector2(40, 0), Vector2(26, 0)], pos, sc)
	draw_string(font, pos + Vector2(-24, 3) * sc, "V+", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.72, 0.18, 0.18))
	draw_string(font, pos + Vector2(12, 3) * sc, "V-", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.16, 0.34, 0.62))


func _draw_tool_preview() -> void:
	if active_tool == "wire" and wire_start_pt.x > -1000.0:
		var snapped_pin := not hovered_pin.is_empty()
		var target: Vector2 = hovered_pin.get("pos", hovered_grid) if snapped_pin else hovered_grid
		var base_wps: Array[Vector2] = []
		if _wire_follow_cursor and _wire_waypoints.size() >= 2:
			base_wps = _wire_waypoints
		else:
			base_wps = [wire_start_pt]
		var pts := SketchyFx.build_live_wire_polyline(base_wps, target, wire_elbow)
		SketchyFx.draw_live_copper_wire(self, pts, wire_color, _anim_time, snapped_pin)
	elif active_tool in ["battery", "gnd", "resistor", "led", "diode", "capacitor", "electrolytic_cap", "seven_seg", "potentiometer", "lm741", "lm324"]:
		if _dragging_comp_id.is_empty() and _find_component_at(hovered_grid).is_empty():
			var pulse := 1.0 + 0.04 * sin(_anim_time * 8.0)
			var base_sz := Vector2(80, 36)
			match active_tool:
				"lm324":
					base_sz = Vector2(120, 152)
				"lm741":
					base_sz = Vector2(120, 96)
				"seven_seg":
					base_sz = Vector2(120, 148)
				"potentiometer":
					base_sz = Vector2(80, 56)
				"battery":
					base_sz = Vector2(52, 80)
				"gnd":
					base_sz = Vector2(44, 44)
			var half_sz := base_sz * 0.5 * pulse
			var preview_poly := PackedVector2Array([
				_xform_pt(Vector2(-half_sz.x, -half_sz.y), hovered_grid, float(placement_rot)),
				_xform_pt(Vector2(half_sz.x, -half_sz.y), hovered_grid, float(placement_rot)),
				_xform_pt(Vector2(half_sz.x, half_sz.y), hovered_grid, float(placement_rot)),
				_xform_pt(Vector2(-half_sz.x, half_sz.y), hovered_grid, float(placement_rot)),
			])
			draw_colored_polygon(preview_poly, Color(1, 1, 1, 0.45))
			var preview_loop := preview_poly.duplicate()
			preview_loop.append(preview_poly[0])
			draw_polyline(preview_loop, Color(0.22, 0.71, 1.0, 0.75), 2.2, true)
			draw_circle(hovered_grid, 4.2, CircuitData.COLOR_FIECHAN)
	elif active_tool == "node":
		var snapped_pin := not hovered_pin.is_empty()
		var target: Vector2 = hovered_pin.get("pos", hovered_grid) if snapped_pin else hovered_grid
		var pulse := 1.0 + 0.08 * sin(_anim_time * 8.0)
		draw_circle(target, 8.0 * pulse, Color(0.22, 0.71, 1.0, 0.22))
		draw_circle(target, 5.2, CircuitData.COLOR_INK)
		draw_circle(target, 2.3, CircuitData.COLOR_FIECHAN)
		var font := _font()
		var lbl := "Nodo"
		var str_sz := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		var pad := Vector2(8, 3)
		var box_rect := Rect2(target + Vector2(0, -16) - Vector2(str_sz.x * 0.5 + pad.x * 0.5, 13), str_sz + pad)
		draw_rect(box_rect, Color(0.95, 0.98, 1.0, 0.85))
		draw_rect(box_rect, CircuitData.COLOR_FIECHAN, false, 1.6)
		draw_string(font, Vector2(box_rect.position.x + pad.x * 0.5, box_rect.position.y + str_sz.y - 1), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, CircuitData.COLOR_INK)


func _find_node_at(spos: Vector2) -> String:
	if circuit == null:
		return ""
	for i in range(circuit.sch_nodes.size() - 1, -1, -1):
		var n: Dictionary = circuit.sch_nodes[i]
		var nid := str(n.get("id", ""))
		if _node_badge_rects.has(nid):
			var r: Rect2 = (_node_badge_rects[nid] as Rect2).grow(4.0)
			if r.has_point(spos):
				return nid
		var npos := Vector2(n.get("pos", Vector2.ZERO))
		if spos.distance_to(npos) <= 13.0:
			return nid
	return ""


func rename_node(node_id: String, new_name: String) -> void:
	if circuit == null or node_id.is_empty():
		return
	var trimmed := new_name.strip_edges()
	if trimmed.is_empty():
		return
	circuit.rename_sch_node(node_id, trimmed)
	circuit.rebuild_nets_from_schematic()
	refresh_evaluation()
	circuit_modified.emit()
	queue_redraw()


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
	var hp := _find_pin_near(spos, 16.0)
	if not hp.is_empty():
		return hp.get("comp_id", "")

	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		var pos: Vector2 = comp["meta"].get("sch_pos", Vector2.ZERO)
		var rot_deg: float = float(comp["meta"].get("sch_rot", 0))
		var local_pt := (spos - pos).rotated(-deg_to_rad(rot_deg))
		if comp["type"] in ["seven_seg", "lm324"]:
			var box := Rect2(-Vector2(65, 80), Vector2(130, 160))
			if box.has_point(local_pt):
				return cid
		elif comp["type"] == "lm741":
			var box := Rect2(-Vector2(65, 56), Vector2(130, 100))
			if box.has_point(local_pt):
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


func _find_wire_endpoint_at(spos: Vector2) -> Dictionary:
	if circuit == null:
		return {}
	for i in range(circuit.sch_wires.size()):
		var pts: Array = circuit.sch_wires[i].get("points", [])
		if pts.size() < 2:
			continue
		if spos.distance_to(Vector2(pts[0])) <= 11.0:
			return {"wire_idx": i, "endpoint": "from"}
		if spos.distance_to(Vector2(pts[pts.size() - 1])) <= 11.0:
			return {"wire_idx": i, "endpoint": "to"}
	return {}


func _find_wire_corner_at(wire_idx: int, spos: Vector2) -> int:
	if circuit == null or wire_idx < 0 or wire_idx >= circuit.sch_wires.size():
		return -1
	var pts: Array = circuit.sch_wires[wire_idx].get("points", [])
	for j in range(1, pts.size() - 1):
		if spos.distance_to(Vector2(pts[j])) <= 10.5:
			return j
	return -1


func _find_wire_seg_mid_at(wire_idx: int, spos: Vector2) -> int:
	if circuit == null or wire_idx < 0 or wire_idx >= circuit.sch_wires.size():
		return -1
	var pts: Array = circuit.sch_wires[wire_idx].get("points", [])
	for j in range(pts.size() - 1):
		var a := Vector2(pts[j])
		var b := Vector2(pts[j + 1])
		if a.distance_to(b) >= 18.0:
			var mid := (a + b) * 0.5
			if spos.distance_to(mid) <= 10.5:
				return j
	return -1


func _clean_wire_waypoints(wps: Array) -> Array:
	var out: Array = []
	for p in wps:
		var vp := Vector2(p)
		if out.is_empty() or Vector2(out[out.size() - 1]).distance_to(vp) > 1.5:
			out.append(vp)
	var idx := 1
	while idx < out.size() - 1:
		var a := Vector2(out[idx - 1])
		var b := Vector2(out[idx])
		var c := Vector2(out[idx + 1])
		var cross := absf((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x))
		if cross < 1.0 and (b - a).dot(c - b) >= 0.0:
			out.remove_at(idx)
		else:
			idx += 1
	return out


func set_selected_wire_color(col: Color) -> void:
	if circuit == null or selected_wire_idx < 0 or selected_wire_idx >= circuit.sch_wires.size():
		return
	circuit.sch_wires[selected_wire_idx]["color"] = col
	wire_color = col
	_play_click()
	queue_redraw()
	circuit_modified.emit()


func simplify_selected_wire() -> void:
	if circuit == null or selected_wire_idx < 0 or selected_wire_idx >= circuit.sch_wires.size():
		return
	var w: Dictionary = circuit.sch_wires[selected_wire_idx]
	var pts_raw: Array = w.get("points", [])
	if pts_raw.size() >= 2:
		var p0 := Vector2(pts_raw[0])
		var p1 := Vector2(pts_raw[pts_raw.size() - 1])
		var start_wps: Array[Vector2] = [p0]
		var new_pts := SketchyFx.build_live_wire_polyline(start_wps, p1, int(w.get("elbow", 0)))
		w["points"] = Array(new_pts)
		circuit.rebuild_nets_from_schematic()
		_play_rotate()
		refresh_evaluation()
		circuit_modified.emit()


func _commit_wire_to(pt: Vector2) -> void:
	var base_wps: Array[Vector2] = []
	if _wire_follow_cursor and _wire_waypoints.size() >= 2:
		base_wps = _wire_waypoints
	else:
		base_wps = [wire_start_pt]
	var pts := SketchyFx.build_live_wire_polyline(base_wps, pt, wire_elbow)
	if pts.size() >= 2:
		circuit.add_sch_wire(Array(pts), wire_color)
		circuit.rebuild_nets_from_schematic()
		selected_wire_idx = circuit.sch_wires.size() - 1
		selected_comp_id = ""
		SketchyFx.spawn_burst(_particles, pt, "spark", 10)
		SketchyFx.spawn_burst(_particles, pt, "ring", 1, CircuitData.COLOR_FIECHAN)
		_play_wire_snap()
		refresh_evaluation()
		wire_selected.emit(selected_wire_idx)
		circuit_modified.emit()
	wire_start_pt = Vector2(-9999, -9999)
	_wire_waypoints.clear()
	_wire_drag_started = false
	_wire_follow_cursor = false
	queue_redraw()


func _cancel_active_drags() -> void:
	_is_panning = false
	_dragging_comp_id = ""
	_dragging_wire_idx = -1
	_dragging_wire_end = ""
	_dragging_wire_wp_idx = -1
	_dragging_wire_seg_idx = -1
	_drag_changed = false
	wire_start_pt = Vector2(-9999, -9999)
	_wire_waypoints.clear()
	_wire_drag_started = false
	_wire_follow_cursor = false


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
				queue_redraw()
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
				queue_redraw()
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
		queue_redraw()
		accept_event()
		return

	if event is InputEventMouseMotion:
		if _is_panning:
			_pan_offset += event.relative
			queue_redraw()
			return

		var over_rot := _rotate_btn_rect.has_point(event.position)
		if over_rot != _rotate_btn_hovered:
			_rotate_btn_hovered = over_rot
			queue_redraw()
		if _rotate_btn_pressed:
			accept_event()
			return
		if over_rot and _dragging_comp_id.is_empty() and _dragging_wire_idx == -1 and _dragging_node_id.is_empty() and not (active_tool == "wire" and wire_start_pt.x > -1000.0):
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			return

		var spos := _local_to_sch(event.position)
		var prev_grid := hovered_grid
		hovered_grid = _snap(spos)
		if _dragging_wire_idx != -1 and circuit != null and _dragging_wire_idx < circuit.sch_wires.size():
			var w: Dictionary = circuit.sch_wires[_dragging_wire_idx]
			var pts: Array = w.get("points", [])
			var snap_pt: Vector2 = _find_pin_near(spos).get("pos", hovered_grid)
			if _dragging_wire_wp_idx >= 1 and _dragging_wire_wp_idx < pts.size() - 1:
				pts[_dragging_wire_wp_idx] = hovered_grid
				w["points"] = pts
				_drag_changed = true
				queue_redraw()
				return
			elif _dragging_wire_seg_idx >= 0 and _dragging_wire_seg_idx < pts.size() - 1:
				var a := Vector2(pts[_dragging_wire_seg_idx])
				var b := Vector2(pts[_dragging_wire_seg_idx + 1])
				if _dragging_wire_seg_idx > 0 and _dragging_wire_seg_idx + 1 < pts.size() - 1:
					if absf(a.y - b.y) < 1.5:
						pts[_dragging_wire_seg_idx] = Vector2(a.x, hovered_grid.y)
						pts[_dragging_wire_seg_idx + 1] = Vector2(b.x, hovered_grid.y)
					elif absf(a.x - b.x) < 1.5:
						pts[_dragging_wire_seg_idx] = Vector2(hovered_grid.x, a.y)
						pts[_dragging_wire_seg_idx + 1] = Vector2(hovered_grid.x, b.y)
					else:
						pts.insert(_dragging_wire_seg_idx + 1, hovered_grid)
						_dragging_wire_wp_idx = _dragging_wire_seg_idx + 1
						_dragging_wire_seg_idx = -1
				else:
					pts.insert(_dragging_wire_seg_idx + 1, hovered_grid)
					_dragging_wire_wp_idx = _dragging_wire_seg_idx + 1
					_dragging_wire_seg_idx = -1
				w["points"] = pts
				_drag_changed = true
				queue_redraw()
				return
			elif _dragging_wire_end == "from" and pts.size() >= 2:
				if Vector2(pts[0]) != snap_pt:
					pts[0] = snap_pt
					w["points"] = pts
					_drag_changed = true
					queue_redraw()
				return
			elif _dragging_wire_end == "to" and pts.size() >= 2:
				if Vector2(pts[pts.size() - 1]) != snap_pt:
					pts[pts.size() - 1] = snap_pt
					w["points"] = pts
					_drag_changed = true
					queue_redraw()
				return

		if not _dragging_node_id.is_empty() and circuit != null:
			var n_dict := circuit.get_sch_node(_dragging_node_id)
			if not n_dict.is_empty():
				var new_pos := _snap(spos - _node_drag_offset)
				var drag_bounds := _cached_content_rect.grow(180.0)
				new_pos.x = clampf(new_pos.x, drag_bounds.position.x + 20.0, drag_bounds.end.x - 20.0)
				new_pos.y = clampf(new_pos.y, drag_bounds.position.y + 20.0, drag_bounds.end.y - 20.0)
				var old_pos := Vector2(n_dict.get("pos", Vector2.ZERO))
				if new_pos != old_pos:
					n_dict["pos"] = new_pos
					_drag_changed = true
					circuit.rebuild_nets_from_schematic()
					refresh_evaluation()
					queue_redraw()
			return

		if not _dragging_comp_id.is_empty() and circuit != null and circuit.components.has(_dragging_comp_id):
			var new_pos := _snap(spos - _drag_offset)
			var drag_bounds := _cached_content_rect.grow(180.0)
			new_pos.x = clampf(new_pos.x, drag_bounds.position.x + 30.0, drag_bounds.end.x - 30.0)
			new_pos.y = clampf(new_pos.y, drag_bounds.position.y + 30.0, drag_bounds.end.y - 30.0)
			var old_pos: Vector2 = circuit.components[_dragging_comp_id]["meta"].get("sch_pos", Vector2.ZERO)
			if new_pos != old_pos:
				circuit.components[_dragging_comp_id]["meta"]["sch_pos"] = new_pos
				_drag_changed = true
				circuit.rebuild_nets_from_schematic()
				refresh_evaluation()
				queue_redraw()
			return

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
		var prev_pin := hovered_pin
		var prev_net := hovered_net_id
		var prev_comp := hovered_comp_id
		var prev_node := hovered_node_id
		hovered_pin = hp
		hovered_net_id = new_net
		hovered_comp_id = _find_component_at(spos) if active_tool in ["select", "inspect"] else ""
		hovered_node_id = _find_node_at(spos) if active_tool in ["select", "inspect", "node", "delete"] else ""

		if has_node("/root/SketchyCursor"):
			get_node("/root/SketchyCursor").set_canvas_hover(true, not hovered_comp_id.is_empty() or not hp.is_empty() or not hovered_node_id.is_empty())

		var is_drawing_wire := (active_tool == "wire" and wire_start_pt.x > -1000.0)
		# Freehand / staircase wire tracking as cursor moves!
		if is_drawing_wire:
			if _wire_drag_started and not _wire_follow_cursor and spos.distance_to(_wire_press_pos) > 14.0:
				_wire_follow_cursor = true
			var cur_pt: Vector2 = hp.get("pos", hovered_grid) if not hp.is_empty() else hovered_grid
			if _wire_follow_cursor:
				if SketchyFx.update_staircase_waypoints(_wire_waypoints, cur_pt, GRID_STEP):
					_play_wire_step()
			if not hp.is_empty() and cur_pt.distance_to(wire_start_pt) > 2.0:
				if has_node("/root/SketchySfx"):
					get_node("/root/SketchySfx").play_spark()

		var needs_tool_preview := (active_tool not in ["select", "inspect"]) and (hovered_grid != prev_grid)
		if is_drawing_wire or needs_tool_preview or hovered_pin != prev_pin or hovered_net_id != prev_net or hovered_comp_id != prev_comp or hovered_node_id != prev_node:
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
					if has_node("/root/SketchyCursor"):
						get_node("/root/SketchyCursor").set_grabbing(true)
			else:
				_is_panning = false
				if has_node("/root/SketchyCursor"):
					get_node("/root/SketchyCursor").set_grabbing(false)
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
			# Support drag-and-release wire snapping onto a target pin or grid point!
			if active_tool == "wire" and _wire_drag_started and wire_start_pt.x > -1000.0:
				var was_follow := _wire_follow_cursor
				_wire_drag_started = false
				var rel_pin := _find_pin_near(spos)
				if not rel_pin.is_empty():
					var target_pt: Vector2 = rel_pin["pos"]
					if target_pt.distance_to(wire_start_pt) > 2.0:
						_commit_wire_to(target_pt)
						return
				elif was_follow:
					var grid_pt := _snap(spos)
					if grid_pt.distance_to(wire_start_pt) > 2.0:
						_commit_wire_to(grid_pt)
						return
			if _dragging_wire_idx != -1:
				var w_idx := _dragging_wire_idx
				var changed := _drag_changed
				if (_dragging_wire_wp_idx != -1 or _dragging_wire_seg_idx != -1) and circuit != null and w_idx < circuit.sch_wires.size():
					var w: Dictionary = circuit.sch_wires[w_idx]
					if w.has("points") and w["points"] is Array:
						w["points"] = _clean_wire_waypoints(w["points"])
				_dragging_wire_idx = -1
				_dragging_wire_end = ""
				_dragging_wire_wp_idx = -1
				_dragging_wire_seg_idx = -1
				_drag_changed = false
				if has_node("/root/SketchyCursor"):
					get_node("/root/SketchyCursor").set_grabbing(false)
				if changed:
					circuit.rebuild_nets_from_schematic()
					_play_drop()
					refresh_evaluation()
					circuit_modified.emit()
				queue_redraw()
				return
			if not _dragging_node_id.is_empty():
				var dropped_nid := _dragging_node_id
				var changed := _drag_changed
				_dragging_node_id = ""
				_drag_changed = false
				if has_node("/root/SketchyCursor"):
					get_node("/root/SketchyCursor").set_grabbing(false)
				if circuit != null and changed:
					var n_dict := circuit.get_sch_node(dropped_nid)
					var dpos := Vector2(n_dict.get("pos", spos))
					SketchyFx.spawn_burst(_particles, dpos, "pop", 5, CircuitData.COLOR_FIECHAN)
					_play_drop()
					circuit_modified.emit()
				queue_redraw()
				return
			if not _dragging_comp_id.is_empty():
				var dropped_id := _dragging_comp_id
				var changed := _drag_changed
				_dragging_comp_id = ""
				_drag_changed = false
				if has_node("/root/SketchyCursor"):
					get_node("/root/SketchyCursor").set_grabbing(false)
				if circuit != null and circuit.components.has(dropped_id):
					var dpos: Vector2 = circuit.components[dropped_id]["meta"].get("sch_pos", spos)
					if changed:
						SketchyFx.spawn_burst(_particles, dpos, "pop", 6, CircuitData.COLOR_FIECHAN)
						_play_drop()
						circuit_modified.emit()
				queue_redraw()
			return

		grab_focus()
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if wire_start_pt.x > -1000.0:
				wire_start_pt = Vector2(-9999, -9999)
				_wire_waypoints.clear()
				_wire_drag_started = false
				if has_node("/root/SketchySfx"):
					get_node("/root/SketchySfx").play_cancel()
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
			# Priority 0: Tinkercad-style corner or segment handle on currently selected wire
			if selected_wire_idx != -1:
				var c_idx := _find_wire_corner_at(selected_wire_idx, spos)
				if c_idx != -1:
					if event.double_click:
						var pts: Array = circuit.sch_wires[selected_wire_idx].get("points", [])
						if c_idx >= 1 and c_idx < pts.size() - 1:
							pts.remove_at(c_idx)
							circuit.sch_wires[selected_wire_idx]["points"] = _clean_wire_waypoints(pts)
							circuit.rebuild_nets_from_schematic()
							_play_delete()
							refresh_evaluation()
							circuit_modified.emit()
							return
					_dragging_wire_idx = selected_wire_idx
					_dragging_wire_wp_idx = c_idx
					_play_click()
					return
				var s_idx := _find_wire_seg_mid_at(selected_wire_idx, spos)
				if s_idx != -1:
					_dragging_wire_idx = selected_wire_idx
					_dragging_wire_seg_idx = s_idx
					_play_click()
					return

			# Priority 1: Wire endpoint (drag endpoint to new pin or grid)
			var w_end := _find_wire_endpoint_at(spos)
			if not w_end.is_empty():
				selected_wire_idx = w_end["wire_idx"]
				selected_comp_id = ""
				_dragging_wire_idx = w_end["wire_idx"]
				_dragging_wire_end = w_end["endpoint"]
				wire_selected.emit(selected_wire_idx)
				_play_click()
				queue_redraw()
				return

			# Priority 1.5: Named schematic node (dot or badge)
			var hit_nid := _find_node_at(spos)
			if not hit_nid.is_empty():
				selected_node_id = hit_nid
				selected_comp_id = ""
				selected_wire_idx = -1
				wire_selected.emit(-1)
				component_selected.emit("")
				node_selected.emit(hit_nid)
				var n_dict := circuit.get_sch_node(hit_nid)
				_dragging_node_id = hit_nid
				_node_drag_offset = spos - Vector2(n_dict.get("pos", spos))
				if has_node("/root/SketchyCursor"):
					get_node("/root/SketchyCursor").set_grabbing(true)
				_play_grab()
				if event.double_click:
					_dragging_node_id = ""
					if has_node("/root/SketchyCursor"):
						get_node("/root/SketchyCursor").set_grabbing(false)
					node_rename_requested.emit(hit_nid)
				queue_redraw()
				return

			# Priority 2: Component body
			var cid := _find_component_at(spos)
			if not cid.is_empty():
				selected_comp_id = cid
				selected_wire_idx = -1
				selected_node_id = ""
				wire_selected.emit(-1)
				node_selected.emit("")
				component_selected.emit(cid)
				_dragging_comp_id = cid
				_drag_offset = spos - Vector2(circuit.components[cid]["meta"].get("sch_pos", spos))
				var a := _get_comp_anim(cid)
				a["scale_vel"] = float(a["scale_vel"]) + 2.8
				if has_node("/root/SketchyCursor"):
					get_node("/root/SketchyCursor").set_grabbing(true)
				_play_grab()
				queue_redraw()
				return

			# Priority 3: Wire body
			var hit_widx := _find_wire_near(spos)
			if hit_widx != -1:
				selected_wire_idx = hit_widx
				selected_comp_id = ""
				wire_selected.emit(selected_wire_idx)
				_play_click()
				queue_redraw()
				return

			selected_comp_id = ""
			selected_wire_idx = -1
			selected_node_id = ""
			wire_selected.emit(-1)
			component_selected.emit("")
			node_selected.emit("")
			queue_redraw()
			return

		if active_tool == "node" and circuit != null:
			var existing_nid := _find_node_at(spos)
			if not existing_nid.is_empty():
				selected_node_id = existing_nid
				selected_comp_id = ""
				selected_wire_idx = -1
				wire_selected.emit(-1)
				component_selected.emit("")
				node_selected.emit(existing_nid)
				var n_dict := circuit.get_sch_node(existing_nid)
				_dragging_node_id = existing_nid
				_node_drag_offset = spos - Vector2(n_dict.get("pos", spos))
				if has_node("/root/SketchyCursor"):
					get_node("/root/SketchyCursor").set_grabbing(true)
				_play_grab()
				if event.double_click:
					_dragging_node_id = ""
					if has_node("/root/SketchyCursor"):
						get_node("/root/SketchyCursor").set_grabbing(false)
					node_rename_requested.emit(existing_nid)
				queue_redraw()
				return
			var target: Vector2 = hovered_pin.get("pos", _snap(spos)) if not hovered_pin.is_empty() else _snap(spos)
			var created: Dictionary = circuit.add_sch_node(target)
			var new_nid := str(created.get("id", ""))
			circuit.rebuild_nets_from_schematic()
			selected_node_id = new_nid
			selected_comp_id = ""
			selected_wire_idx = -1
			wire_selected.emit(-1)
			component_selected.emit("")
			node_selected.emit(new_nid)
			node_rename_requested.emit(new_nid)
			SketchyFx.spawn_burst(_particles, target, "pop", 7, CircuitData.COLOR_FIECHAN)
			_play_drop()
			refresh_evaluation()
			circuit_modified.emit()
			queue_redraw()
			return

		if active_tool == "wire":
			var pt: Vector2 = hovered_pin.get("pos", _snap(spos)) if not hovered_pin.is_empty() else _snap(spos)
			if wire_start_pt.x < -1000.0:
				# Allow editing handles of currently selected wire even with wire tool active
				if selected_wire_idx != -1:
					var c_idx := _find_wire_corner_at(selected_wire_idx, spos)
					if c_idx != -1:
						if event.double_click:
							var pts: Array = circuit.sch_wires[selected_wire_idx].get("points", [])
							if c_idx >= 1 and c_idx < pts.size() - 1:
								pts.remove_at(c_idx)
								circuit.sch_wires[selected_wire_idx]["points"] = _clean_wire_waypoints(pts)
								circuit.rebuild_nets_from_schematic()
								_play_delete()
								refresh_evaluation()
								circuit_modified.emit()
								return
						_dragging_wire_idx = selected_wire_idx
						_dragging_wire_wp_idx = c_idx
						_play_click()
						return
					var s_idx := _find_wire_seg_mid_at(selected_wire_idx, spos)
					if s_idx != -1:
						_dragging_wire_idx = selected_wire_idx
						_dragging_wire_seg_idx = s_idx
						_play_click()
						return
				var hit_wire := _find_wire_near(spos)
				if hit_wire != -1 and hovered_pin.is_empty():
					selected_wire_idx = hit_wire
					selected_comp_id = ""
					wire_selected.emit(selected_wire_idx)
					_play_click()
					queue_redraw()
					return
				selected_wire_idx = -1
				wire_selected.emit(-1)
				wire_start_pt = pt
				_wire_waypoints = [pt]
				_wire_press_pos = spos
				_wire_drag_started = true
				_wire_follow_cursor = false
				SketchyFx.spawn_burst(_particles, pt, "spark", 5)
				_play_wire_start()
				queue_redraw()
			elif pt.distance_to(wire_start_pt) > 2.0:
				_commit_wire_to(pt)
			return

		if active_tool in ["battery", "gnd", "resistor", "led", "diode", "capacitor", "electrolytic_cap", "seven_seg", "potentiometer", "lm741", "lm324"]:
			var existing_cid := _find_component_at(spos)
			if not existing_cid.is_empty():
				selected_comp_id = existing_cid
				selected_wire_idx = -1
				wire_selected.emit(-1)
				component_selected.emit(existing_cid)
				_dragging_comp_id = existing_cid
				_drag_offset = spos - Vector2(circuit.components[existing_cid]["meta"].get("sch_pos", spos))
				var a := _get_comp_anim(existing_cid)
				a["scale_vel"] = float(a["scale_vel"]) + 2.8
				if has_node("/root/SketchyCursor"):
					get_node("/root/SketchyCursor").set_grabbing(true)
				_play_grab()
				queue_redraw()
				return
			var snap_pos := _snap(spos)
			var init_val := ""
			var comp_meta: Dictionary = {"sch_pos": snap_pos, "sch_rot": placement_rot}
			if active_tool == "battery":
				init_val = default_battery_voltage
			elif active_tool == "resistor":
				init_val = default_resistor_value
				if not default_resistor_bands.is_empty():
					comp_meta["resistor_bands"] = default_resistor_bands.duplicate()
			elif active_tool == "led":
				init_val = default_led_label
				comp_meta["led_color"] = default_led_color
			elif default_comp_values.has(active_tool):
				init_val = str(default_comp_values[active_tool])
			var cid := circuit.add_component(active_tool, init_val, "", comp_meta)
			circuit.rebuild_nets_from_schematic()
			selected_comp_id = cid
			component_selected.emit(cid)
			var a := _get_comp_anim(cid)
			a["scale"] = 0.48
			a["scale_vel"] = 5.5
			SketchyFx.spawn_burst(_particles, snap_pos, "pop", 8, CircuitData.COLOR_FIECHAN)
			_play_drop()
			refresh_evaluation()
			circuit_modified.emit()


func _delete_at(spos: Vector2) -> void:
	if circuit == null:
		return
	var nid := _find_node_at(spos)
	if not nid.is_empty():
		var n_dict := circuit.get_sch_node(nid)
		var npos := Vector2(n_dict.get("pos", spos))
		circuit.remove_sch_node(nid)
		if selected_node_id == nid:
			selected_node_id = ""
			node_selected.emit("")
		circuit.rebuild_nets_from_schematic()
		SketchyFx.spawn_burst(_particles, npos, "dust", 7)
		_play_delete()
		refresh_evaluation()
		circuit_modified.emit()
		queue_redraw()
		return
	var cid := _find_component_at(spos)
	if not cid.is_empty():
		var cpos: Vector2 = circuit.components[cid]["meta"].get("sch_pos", spos)
		circuit.remove_component(cid)
		if selected_comp_id == cid:
			selected_comp_id = ""
			component_selected.emit("")
		circuit.rebuild_nets_from_schematic()
		SketchyFx.spawn_burst(_particles, cpos, "dust", 9)
		_play_delete()
		refresh_evaluation()
		circuit_modified.emit()
		return
	var wi := _find_wire_near(spos)
	if wi != -1:
		circuit.sch_wires.remove_at(wi)
		if selected_wire_idx == wi:
			selected_wire_idx = -1
			wire_selected.emit(-1)
		elif selected_wire_idx > wi:
			selected_wire_idx -= 1
		circuit.rebuild_nets_from_schematic()
		SketchyFx.spawn_burst(_particles, spos, "dust", 7)
		_play_delete()
		refresh_evaluation()
		circuit_modified.emit()


func delete_selected() -> void:
	if not selected_node_id.is_empty() and circuit != null:
		var n_dict := circuit.get_sch_node(selected_node_id)
		if not n_dict.is_empty():
			var npos := Vector2(n_dict.get("pos", Vector2(300, 240)))
			circuit.remove_sch_node(selected_node_id)
			selected_node_id = ""
			node_selected.emit("")
			circuit.rebuild_nets_from_schematic()
			SketchyFx.spawn_burst(_particles, npos, "dust", 7)
			_play_delete()
			refresh_evaluation()
			circuit_modified.emit()
			queue_redraw()
			return
	if not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id):
		var cpos: Vector2 = circuit.components[selected_comp_id]["meta"].get("sch_pos", Vector2(300, 240))
		circuit.remove_component(selected_comp_id)
		selected_comp_id = ""
		component_selected.emit("")
		circuit.rebuild_nets_from_schematic()
		SketchyFx.spawn_burst(_particles, cpos, "dust", 9)
		_play_delete()
		refresh_evaluation()
		circuit_modified.emit()
	elif selected_wire_idx >= 0 and circuit != null and selected_wire_idx < circuit.sch_wires.size():
		var pts: Array = circuit.sch_wires[selected_wire_idx].get("points", [])
		var mid := Vector2(pts[0]) if pts.size() > 0 else Vector2(300, 240)
		circuit.sch_wires.remove_at(selected_wire_idx)
		selected_wire_idx = -1
		wire_selected.emit(-1)
		circuit.rebuild_nets_from_schematic()
		SketchyFx.spawn_burst(_particles, mid, "dust", 7)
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
		if event.keycode == KEY_SPACE and active_tool == "wire" and wire_start_pt.x > -1000.0:
			wire_elbow = (wire_elbow + 1) % 2
			_play_wire_step()
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and wire_start_pt.x > -1000.0:
			wire_start_pt = Vector2(-9999, -9999)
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
