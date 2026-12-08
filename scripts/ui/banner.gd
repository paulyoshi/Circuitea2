extends Control

const FONT_TITLE: Font = preload("res://assets/fonts/CabinSketch-Bold.ttf")
const ICON_TEX: Texture2D = preload("res://icon.png")
const FIECHAN_TEX: Texture2D = preload("res://assets/sprites/fie-chan-damian/hola_open.png")

const INK_COLOR := Color(0.11, 0.14, 0.20, 1.0)
const PAPER_BG := Color(0.97, 0.97, 0.985, 1.0)
const GRID_LINE := Color(0.76, 0.84, 0.94, 0.42)
const MARGIN_RED := Color(0.92, 0.46, 0.48, 0.36)
const ACCENT_BLUE := Color(0.18, 0.52, 0.84, 1.0)
const FIECHAN_BLUE := Color(0.22, 0.71, 1.0, 1.0)


func _ready() -> void:
	_setup_layout()
	_check_auto_capture()


func _check_auto_capture() -> void:
	var user_args := OS.get_cmdline_user_args()
	var capture_path := ""
	for i in range(user_args.size()):
		if user_args[i] == "--capture" and i + 1 < user_args.size():
			capture_path = user_args[i + 1]
			break
	if capture_path.is_empty():
		return

	if has_node("/root/SketchyCursor"):
		get_node("/root/SketchyCursor").visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

	await get_tree().process_frame
	if has_node("/root/SketchyCursor"):
		get_node("/root/SketchyCursor").visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var err := img.save_png(capture_path)
		if err != OK:
			push_error("Failed to save banner capture to %s (err=%d)" % [capture_path, err])
	get_tree().quit()


func _setup_layout() -> void:
	var title_lbl := get_node_or_null("ContentRow/GameTitle") as Label
	if title_lbl != null:
		title_lbl.add_theme_font_override("font", FONT_TITLE)
		title_lbl.add_theme_color_override("font_color", INK_COLOR)

	var icon_card := get_node_or_null("ContentRow/IconCard") as PanelContainer
	if icon_card != null:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(1.0, 1.0, 1.0, 0.96)
		style.border_color = INK_COLOR
		style.set_border_width_all(4)
		style.set_corner_radius_all(22)
		style.shadow_color = Color(0.11, 0.14, 0.20, 0.16)
		style.shadow_size = 10
		style.shadow_offset = Vector2(4, 6)
		style.set_content_margin_all(14)
		icon_card.add_theme_stylebox_override("panel", style)

	var icon_rect := get_node_or_null("ContentRow/IconCard/GameIcon") as TextureRect
	if icon_rect != null:
		icon_rect.texture = ICON_TEX

	var fiechan_rect := get_node_or_null("FiechanSprite") as TextureRect
	if fiechan_rect != null:
		fiechan_rect.texture = FIECHAN_TEX


func _draw() -> void:
	var w := size.x
	var h := size.y

	# Notebook graph paper background
	draw_rect(Rect2(Vector2.ZERO, size), PAPER_BG, true)
	var step := 28.0
	var x := step
	while x < w:
		draw_line(Vector2(x, 0.0), Vector2(x, h), GRID_LINE, 1.2)
		x += step
	var y := step
	while y < h:
		draw_line(Vector2(0.0, y), Vector2(w, y), GRID_LINE, 1.2)
		y += step

	# Notebook left red margin line
	var margin_x := maxf(56.0, w * 0.045)
	draw_line(Vector2(margin_x, 0.0), Vector2(margin_x, h), MARGIN_RED, 2.5)

	# Soft Fie-chan cyan halo on the right
	var halo_center := Vector2(w * 0.835, h * 0.52)
	draw_circle(halo_center, h * 0.43, Color(FIECHAN_BLUE.r, FIECHAN_BLUE.g, FIECHAN_BLUE.b, 0.12))
	draw_arc(halo_center, h * 0.43, 0.0, TAU, 64, Color(FIECHAN_BLUE.r, FIECHAN_BLUE.g, FIECHAN_BLUE.b, 0.35), 3.0, true)

	# Subtle decorative circuit traces
	var trace_col := Color(ACCENT_BLUE.r, ACCENT_BLUE.g, ACCENT_BLUE.b, 0.20)
	draw_polyline(PackedVector2Array([
		Vector2(margin_x + 24.0, h * 0.86),
		Vector2(w * 0.24, h * 0.86),
		Vector2(w * 0.27, h * 0.80),
		Vector2(w * 0.60, h * 0.80),
		Vector2(w * 0.63, h * 0.88),
		Vector2(w * 0.70, h * 0.88)
	]), trace_col, 3.0, true)
	draw_circle(Vector2(w * 0.70, h * 0.88), 6.0, trace_col)

	draw_polyline(PackedVector2Array([
		Vector2(w * 0.56, 0.0),
		Vector2(w * 0.56, h * 0.12),
		Vector2(w * 0.60, h * 0.18),
		Vector2(w * 0.69, h * 0.18)
	]), trace_col, 3.0, true)
	draw_circle(Vector2(w * 0.69, h * 0.18), 6.0, trace_col)

	# Sketchy underline cleanly below the title
	var title_lbl := get_node_or_null("ContentRow/GameTitle") as Control
	var line_y := 272.0
	var line_x1 := 372.0
	var line_x2 := 975.0
	if title_lbl != null:
		var r := title_lbl.get_rect()
		var cr: Vector2 = (get_node("ContentRow") as Control).position
		line_x1 = cr.x + r.position.x + 4.0
		line_x2 = cr.x + r.end.x - 4.0
		line_y = cr.y + r.end.y - 14.0
	draw_line(Vector2(line_x1, line_y), Vector2(line_x2, line_y), Color(FIECHAN_BLUE.r, FIECHAN_BLUE.g, FIECHAN_BLUE.b, 0.75), 5.0, true)

	# Outer subtle frame
	draw_rect(Rect2(Vector2(8, 8), Vector2(w - 16, h - 16)), Color(INK_COLOR.r, INK_COLOR.g, INK_COLOR.b, 0.18), false, 2.0)
