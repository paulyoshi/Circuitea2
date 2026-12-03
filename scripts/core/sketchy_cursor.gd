extends CanvasLayer

## Expressive sketchy hand cursor overlay.
## Displays a cute hand-drawn open hand, grabbing closed fist on click/drag,
## pointing hand on hover, copper-tip wire mode, or eraser in delete mode.

enum HandMode {
	OPEN,
	GRAB,
	POINT,
	WIRE,
	DELETE,
}

const INK := Color(0.11, 0.14, 0.21, 1.0)
const FILL := Color(1.0, 0.99, 0.96, 1.0)
const SHADE := Color(0.90, 0.92, 0.96, 1.0)
const SHADOW := Color(0.08, 0.12, 0.20, 0.22)
const COPPER := Color(0.86, 0.47, 0.20, 1.0)
const COPPER_HI := Color(1.0, 0.80, 0.56, 1.0)

var _drawer: Control = null
var _mouse_pos: Vector2 = Vector2(-200, -200)
var _prev_pos: Vector2 = Vector2(-200, -200)
var _vel_tilt: float = 0.0
var _time: float = 0.0
var _is_pressed: bool = false
var _force_grab: bool = false
var _context_tool: String = "select"
var _hovering_interactive: bool = false
var _over_canvas: bool = false
var _enabled: bool = true

var _scale_cur: float = 1.0
var _scale_vel: float = 0.0
var _grab_pop_timer: float = 0.0


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS

	_drawer = Control.new()
	_drawer.name = "SketchyCursorDrawer"
	_drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drawer.draw.connect(_on_draw_cursor)
	add_child(_drawer)

	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		_enabled = false
		_drawer.visible = false
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)


func _exit_tree() -> void:
	if _enabled:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func set_tool_context(tool_name: String) -> void:
	_context_tool = tool_name


func set_canvas_hover(over_canvas: bool, hovering_item: bool = false) -> void:
	_over_canvas = over_canvas
	_hovering_interactive = hovering_item


func set_grabbing(grabbing: bool) -> void:
	if grabbing and not _force_grab:
		_trigger_grab_pop()
	_force_grab = grabbing


func _trigger_grab_pop() -> void:
	_scale_vel = -3.8
	_grab_pop_timer = 0.16


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		# Disable custom desktop cursor when touch input is used
		if _enabled:
			_enabled = false
			_drawer.visible = false
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return

	if not _enabled:
		return

	if event is InputEventMouseMotion:
		_mouse_pos = event.position
		if not _has_active_subwindow() and Input.get_mouse_mode() != Input.MOUSE_MODE_HIDDEN:
			Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	elif event is InputEventMouseButton:
		_mouse_pos = event.position
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_MIDDLE:
			var was := _is_pressed
			_is_pressed = event.pressed
			if _is_pressed and not was:
				_trigger_grab_pop()
			elif not _is_pressed and was:
				_scale_vel = 2.6


func _has_active_subwindow() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	for w: Window in vp.get_embedded_subwindows():
		if not is_instance_valid(w) or not w.visible:
			continue
		if w.get_flag(Window.FLAG_MOUSE_PASSTHROUGH):
			continue
		return true
	return false


func _process(delta: float) -> void:
	if not _enabled or _drawer == null:
		return

	if _has_active_subwindow():
		if _drawer.visible:
			_drawer.visible = false
		_is_pressed = false
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return

	if not _drawer.visible:
		_drawer.visible = true
		var vp := get_viewport()
		if vp != null:
			_mouse_pos = vp.get_mouse_position()
			_prev_pos = _mouse_pos
	if Input.get_mouse_mode() != Input.MOUSE_MODE_HIDDEN:
		Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

	_time += delta
	if _grab_pop_timer > 0.0:
		_grab_pop_timer = maxf(0.0, _grab_pop_timer - delta)

	# Smooth velocity-based tilt
	var dx := _mouse_pos.x - _prev_pos.x
	_prev_pos = _mouse_pos
	var target_tilt := clampf(dx * 0.014, -0.28, 0.28)
	_vel_tilt = lerpf(_vel_tilt, target_tilt, minf(1.0, delta * 14.0))

	# Spring scale animation on click/release
	var target_scale := 0.90 if (_is_pressed or _force_grab) else 1.0
	var force := (target_scale - _scale_cur) * 280.0 - _scale_vel * 18.0
	_scale_vel += force * delta
	_scale_cur = clampf(_scale_cur + _scale_vel * delta, 0.72, 1.25)

	_drawer.queue_redraw()


func _get_active_mode() -> HandMode:
	if _force_grab or _is_pressed:
		if _over_canvas and _context_tool == "delete":
			return HandMode.DELETE
		return HandMode.GRAB
	if _over_canvas:
		if _context_tool == "wire":
			return HandMode.WIRE
		if _context_tool == "delete":
			return HandMode.DELETE
		if _hovering_interactive:
			return HandMode.OPEN
		return HandMode.OPEN
	# Over UI controls
	return HandMode.POINT if _is_over_button() else HandMode.OPEN


func _is_over_button() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var hovered := vp.gui_get_hovered_control()
	return hovered is BaseButton or hovered is Slider


func _on_draw_cursor() -> void:
	if _mouse_pos.x < -50.0:
		return

	# Subtle 8-fps sketchy boil wobble
	var boil_step: float = floorf(_time * 8.0)
	var jitter := Vector2(sin(boil_step * 12.7) * 0.45, cos(boil_step * 19.3) * 0.45)

	var mode := _get_active_mode()
	var pos := _mouse_pos + jitter
	var rot := _vel_tilt - 0.14
	if mode == HandMode.GRAB:
		rot = _vel_tilt - 0.10
	elif mode == HandMode.DELETE:
		rot = _vel_tilt + 0.18

	_drawer.draw_set_transform(pos, rot, Vector2(_scale_cur, _scale_cur))
	match mode:
		HandMode.OPEN:
			_draw_open_hand()
		HandMode.GRAB:
			_draw_grab_hand()
		HandMode.POINT:
			_draw_point_hand()
		HandMode.WIRE:
			_draw_wire_hand()
		HandMode.DELETE:
			_draw_eraser_hand()
	_drawer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_capsule(a: Vector2, b: Vector2, r: float, fill_col: Color, outline: bool = true) -> void:
	var dir := (b - a)
	var l := dir.length()
	if l < 0.001:
		if outline:
			_drawer.draw_circle(a, r + 1.8, INK)
		_drawer.draw_circle(a, r, fill_col)
		return
	var n := Vector2(-dir.y, dir.x) / l
	var pts := PackedVector2Array([
		a + n * r,
		b + n * r,
		b - n * r,
		a - n * r,
	])
	if outline:
		var out_pts := PackedVector2Array([
			a + n * (r + 1.8),
			b + n * (r + 1.8),
			b - n * (r + 1.8),
			a - n * (r + 1.8),
		])
		_drawer.draw_circle(a, r + 1.8, INK)
		_drawer.draw_circle(b, r + 1.8, INK)
		_drawer.draw_colored_polygon(out_pts, INK)
	_drawer.draw_circle(a, r, fill_col)
	_drawer.draw_circle(b, r, fill_col)
	_drawer.draw_colored_polygon(pts, fill_col)


func _draw_open_hand() -> void:
	# Soft offset shadow
	var sh := Vector2(2.5, 3.2)
	_drawer.draw_circle(Vector2(7, 13) + sh, 9.5, SHADOW)
	_drawer.draw_line(Vector2(1, 2) + sh, Vector2(5, 11) + sh, SHADOW, 6.0)
	_drawer.draw_line(Vector2(7, 0) + sh, Vector2(8, 10) + sh, SHADOW, 6.0)
	_drawer.draw_line(Vector2(13, 3) + sh, Vector2(11, 11) + sh, SHADOW, 5.5)

	# Four cute sketchy fingers (outline pass then fill pass for clean silhouette)
	var fingers := [
		[Vector2(1.0, 2.0), Vector2(4.2, 11.5), 2.7],   # Index (tip near hotspot 0,0)
		[Vector2(6.5, 0.5), Vector2(7.6, 11.0), 2.8],   # Middle
		[Vector2(12.0, 2.5), Vector2(10.8, 12.0), 2.6], # Ring
		[Vector2(16.2, 6.5), Vector2(13.2, 14.0), 2.3], # Pinky
		[Vector2(-4.0, 12.5), Vector2(3.0, 15.5), 2.9], # Thumb
	]
	# Ink outline pass
	for f in fingers:
		_draw_capsule(f[0], f[1], f[2], INK, true)
	_drawer.draw_circle(Vector2(8.0, 15.5), 9.6, INK)
	_drawer.draw_rect(Rect2(Vector2(2.2, 21.5), Vector2(11.6, 5.2)), INK)

	# White paper glove fill pass
	for f in fingers:
		_draw_capsule(f[0], f[1], f[2], FILL, false)
	_drawer.draw_circle(Vector2(8.0, 15.5), 7.8, FILL)
	# Cute sleeve cuff
	_drawer.draw_rect(Rect2(Vector2(3.6, 22.0), Vector2(8.8, 3.6)), Color(0.22, 0.71, 1.0, 1.0))

	# Sketchy knuckle crease & palm shading lines
	_drawer.draw_line(Vector2(4.5, 15.0), Vector2(11.8, 14.5), SHADE, 1.8)
	_drawer.draw_line(Vector2(5.2, 18.2), Vector2(10.8, 18.0), INK, 1.2)
	_drawer.draw_line(Vector2(7.8, 19.6), Vector2(9.2, 21.2), INK, 1.2)


func _draw_grab_hand() -> void:
	# Top-down closed fist grabbing downward onto the board around hotspot (0, 0)
	var sh := Vector2(2.2, 3.4)
	_drawer.draw_circle(Vector2(5.5, 9.5) + sh, 10.2, SHADOW)

	# Wrist / sleeve cuff extending from the bottom-right (top-down perspective)
	_drawer.draw_rect(Rect2(Vector2(2.2, 16.2), Vector2(10.6, 5.4)), INK)

	# Curled finger tips tucked underneath at the front/top-left edge (pointing down into board)
	var finger_tips := [
		Vector2(-0.5, 4.2),
		Vector2(3.2, 3.0),
		Vector2(7.0, 3.6),
		Vector2(10.6, 5.2),
	]
	for fp in finger_tips:
		_drawer.draw_circle(fp, 3.4, INK)
	# Thumb tucked along the left side
	_drawer.draw_circle(Vector2(-3.2, 10.0), 3.6, INK)

	# Back of the hand (dorsum) viewed from above
	var hand_center := Vector2(5.2, 10.2)
	_drawer.draw_circle(hand_center, 10.0, INK)

	# Fill pass: tucked fingers, thumb, back of hand, cuff
	for fp in finger_tips:
		_drawer.draw_circle(fp, 1.9, SHADE)
	_drawer.draw_circle(Vector2(-3.2, 10.0), 2.1, FILL)
	_drawer.draw_circle(hand_center, 8.2, FILL)
	_drawer.draw_rect(Rect2(Vector2(3.6, 16.8), Vector2(7.8, 3.6)), Color(0.22, 0.71, 1.0, 1.0))

	# Knuckle ridge & back-of-hand shading lines (top-down view)
	_drawer.draw_line(Vector2(-0.8, 6.8), Vector2(10.8, 7.6), INK, 1.4)
	_drawer.draw_line(Vector2(1.5, 10.4), Vector2(9.0, 11.0), SHADE, 1.8)
	_drawer.draw_line(Vector2(3.2, 13.8), Vector2(7.8, 14.0), SHADE, 1.5)

	# Subtle downward/inward grip action lines around the grabbed point
	var pulse := 1.0 + 0.12 * sin(_time * 24.0)
	var line_col := Color(0.22, 0.71, 1.0, 0.92) if _grab_pop_timer > 0.0 else Color(0.11, 0.14, 0.21, 0.50)
	_drawer.draw_line(Vector2(-8.0, 5.0) * pulse, Vector2(-11.5, 3.5) * pulse, line_col, 1.6)
	_drawer.draw_line(Vector2(15.5, 4.0) * pulse, Vector2(19.0, 2.5) * pulse, line_col, 1.6)
	_drawer.draw_line(Vector2(4.0, -2.5) * pulse, Vector2(4.0, -6.0) * pulse, line_col, 1.6)


func _draw_point_hand() -> void:
	# Top-down pointing hand (dorsum / back of hand facing viewer, index extended to hotspot (0, 0))
	var sh := Vector2(2.4, 3.4)
	_drawer.draw_circle(Vector2(7.5, 14.5) + sh, 9.2, SHADOW)
	_drawer.draw_line(Vector2(0.5, 1.0) + sh, Vector2(4.2, 12.0) + sh, SHADOW, 5.6)

	# Wrist / sleeve cuff at bottom
	_drawer.draw_rect(Rect2(Vector2(2.4, 20.2), Vector2(10.8, 5.0)), INK)

	# Curled middle, ring, pinky fingers tucked underneath (peek out at front-right edge)
	var curled_tips := [
		Vector2(7.6, 8.8),
		Vector2(11.0, 9.6),
		Vector2(13.8, 11.4),
	]
	for fp in curled_tips:
		_drawer.draw_circle(fp, 3.0, INK)

	# Tucked thumb peeking on left side
	_drawer.draw_circle(Vector2(-1.4, 13.8), 3.3, INK)

	# Extended index finger + back of the hand (dorsum) outline pass
	_draw_capsule(Vector2(0.5, 1.0), Vector2(4.2, 12.0), 2.8, INK, true)
	_drawer.draw_circle(Vector2(7.5, 14.8), 9.2, INK)

	# Fill pass: tucked fingers & thumb (shaded slightly as they curl underneath)
	for fp in curled_tips:
		_drawer.draw_circle(fp, 1.6, SHADE)
	_drawer.draw_circle(Vector2(-1.4, 13.8), 1.9, SHADE)

	# Back of the hand & extended index finger fill (covers finger bases for clean top-down overlap)
	_drawer.draw_circle(Vector2(7.5, 14.8), 7.4, FILL)
	_draw_capsule(Vector2(0.5, 1.0), Vector2(4.2, 12.0), 2.8, FILL, false)
	_drawer.draw_rect(Rect2(Vector2(3.8, 20.8), Vector2(8.0, 3.4)), Color(0.22, 0.71, 1.0, 1.0))

	# Top-down knuckle ridge, fingernail hint on index, and back-of-hand shading
	_drawer.draw_line(Vector2(5.4, 11.4), Vector2(12.8, 12.8), INK, 1.3)
	_drawer.draw_line(Vector2(4.5, 15.2), Vector2(11.2, 15.6), SHADE, 1.8)
	_drawer.draw_line(Vector2(0.4, 2.2), Vector2(1.8, 3.6), SHADE, 1.4)


func _draw_wire_hand() -> void:
	# Insulated wire held by the sketchy hand, poking out to hotspot (0, 0) with copper tip + sparks!
	# Insulated wire body
	_drawer.draw_line(Vector2(12, 14), Vector2(4.5, 5.5), INK, 6.2)
	_drawer.draw_line(Vector2(12, 14), Vector2(4.5, 5.5), Color(0.22, 0.71, 1.0, 1.0), 3.4)
	# Exposed shiny copper tip right at (0, 0)
	_drawer.draw_line(Vector2(4.8, 5.8), Vector2(0.0, 0.0), INK, 4.0)
	_drawer.draw_line(Vector2(4.8, 5.8), Vector2(0.0, 0.0), COPPER, 2.2)
	_drawer.draw_circle(Vector2(0.0, 0.0), 1.5, COPPER_HI)

	# Tiny crackling electric sparks at the copper tip
	var sp_phase: float = floorf(_time * 14.0)
	for i in range(3):
		var ang := -2.3 + float(i) * 1.15 + sin(sp_phase * 2.7 + float(i)) * 0.45
		var d1 := Vector2.from_angle(ang) * 4.5
		var d2 := Vector2.from_angle(ang + 0.35) * 7.2
		var d3 := Vector2.from_angle(ang - 0.15) * 10.5
		var scol := Color(1.0, 0.88, 0.25, 0.95) if i % 2 == 0 else Color(0.45, 0.92, 1.0, 0.95)
		_drawer.draw_polyline(PackedVector2Array([Vector2.ZERO, d1, d2, d3]), scol, 1.6)

	# Cute hand gripping the wire behind it
	_drawer.draw_circle(Vector2(13.0, 16.0), 8.8, INK)
	_drawer.draw_circle(Vector2(13.0, 16.0), 7.0, FILL)
	_draw_capsule(Vector2(6.5, 11.5), Vector2(12.0, 14.0), 2.5, FILL, true)
	_drawer.draw_rect(Rect2(Vector2(9.2, 22.0), Vector2(8.0, 3.5)), Color(0.22, 0.71, 1.0, 1.0))


func _draw_eraser_hand() -> void:
	# Cute sketchy pink & blue rubber eraser angled toward hotspot (0, 0)
	var body := PackedVector2Array([
		Vector2(-1, 1), Vector2(10, -4), Vector2(20, 10), Vector2(9, 15)
	])
	var blue_half := PackedVector2Array([
		Vector2(5, 8), Vector2(15, 3), Vector2(20, 10), Vector2(9, 15)
	])
	var sh := PackedVector2Array()
	for p in body:
		sh.append(p + Vector2(2.5, 3.0))
	_drawer.draw_colored_polygon(sh, SHADOW)
	_drawer.draw_colored_polygon(body, Color(0.98, 0.62, 0.68, 1.0))
	_drawer.draw_colored_polygon(blue_half, Color(0.42, 0.68, 0.96, 1.0))
	_drawer.draw_polyline(PackedVector2Array([body[0], body[1], body[2], body[3], body[0]]), INK, 2.2)
	_drawer.draw_line(Vector2(5, 8), Vector2(15, 3), INK, 1.6)
