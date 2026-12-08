extends Control

const MAIN_WORKSPACE_SCENE := "res://scenes/main.tscn"
const FONT_TITLE: Font = preload("res://assets/fonts/CabinSketch-Bold.ttf")
const FONT_UI: Font = preload("res://assets/fonts/PatrickHand-Regular.ttf")
const CircuitIO = preload("res://scripts/core/circuit_io.gd")

const INK_COLOR := Color(0.11, 0.14, 0.20, 1.0)
const INK_MUTED := Color(0.38, 0.42, 0.50, 1.0)
const PAPER_BG := Color(0.97, 0.97, 0.985, 1.0)
const GRID_LINE := Color(0.76, 0.84, 0.94, 0.34)
const MARGIN_RED := Color(0.92, 0.46, 0.48, 0.32)
const ACCENT_BLUE := Color(0.18, 0.52, 0.84, 1.0)
const FIECHAN_BLUE := Color(0.22, 0.71, 1.0, 1.0)
const DANGER_RED := Color(0.84, 0.24, 0.24, 1.0)
const SUCCESS_GREEN := Color(0.18, 0.56, 0.34, 1.0)

const CARD_WIDTH := 330.0
const CARD_HEIGHT := 340.0
const CARD_GAP := 28.0

@onready var click_sfx: AudioStreamPlayer = $ClickSfx
@onready var success_sfx: AudioStreamPlayer = $SuccessSfx
@onready var error_sfx: AudioStreamPlayer = $ErrorSfx

var _home_view: Control = null
var _circuits_view: Control = null
var _settings_view: Control = null
var _credits_view: Control = null
var _credits_viewport: Control = null
var _credits_track: Control = null
var _credits_cards: Array[Control] = []
var _credits_index: int = 0
var _credits_counter_lbl: Label = null
var _btn_prev_credit: Button = null
var _btn_next_credit: Button = null
var _credits_drag_start_x: float = 0.0
var _credits_is_dragging: bool = false

# Carousel state
var _carousel_viewport: Control = null
var _carousel_track: Control = null
var _carousel_cards: Array[Control] = []
var _carousel_items: Array[Dictionary] = []
var _all_circuit_items: Array[Dictionary] = []
var _circuit_search_input: LineEdit = null
var _circuit_search_query: String = ""
var _carousel_empty_lbl: Label = null
var _carousel_index: int = 0
var _carousel_scroll_x: float = 0.0
var _carousel_target_x: float = 0.0
var _is_dragging: bool = false
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_last_x: float = 0.0
var _drag_total_dist: float = 0.0
var _drag_velocity: float = 0.0
var _carousel_counter_lbl: Label = null
var _btn_prev_card: Button = null
var _btn_next_card: Button = null
var _card_popup_menu: PopupMenu = null
var _popup_item_data: Dictionary = {}

# Settings widgets
var _chk_squiggle: CheckBox = null
var _sld_squiggle: HSlider = null
var _lbl_squiggle_val: Label = null
var _sld_master: HSlider = null
var _lbl_master_val: Label = null
var _sld_music: HSlider = null
var _lbl_music_val: Label = null
var _sld_sfx: HSlider = null
var _lbl_sfx_val: Label = null

# Toast & dialogs
var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_tween: Tween = null
var _modal_window: Window = null
var _file_dialog: FileDialog = null
var _file_dialog_mode: String = ""
var _pending_export_circuit: CircuitData = null
var _pending_export_name: String = "mi_circuito"
var _transition_overlay: TextureRect = null
var _transition_mat: ShaderMaterial = null
var _current_view: String = ""
var _is_transitioning: bool = false


func _ready() -> void:
	_apply_menu_theme()
	_build_home_view()
	_build_circuits_view()
	_build_settings_view()
	_build_credits_view()
	_build_toast()
	_build_card_popup_menu()
	_build_transition_overlay()
	_show_view("home", true)

	if has_node("/root/AppState"):
		get_node("/root/AppState").ensure_bgm_playing()

	resized.connect(_on_viewport_resized)
	call_deferred("_rebuild_circuits_carousel")


func _process(delta: float) -> void:
	if _circuits_view != null and _circuits_view.visible and not _carousel_cards.is_empty():
		if not _is_dragging:
			_carousel_scroll_x = lerpf(_carousel_scroll_x, _carousel_target_x, clampf(delta * 11.0, 0.0, 1.0))
		_layout_carousel_cards()


func _draw() -> void:
	# Notebook graph paper background
	draw_rect(Rect2(Vector2.ZERO, size), PAPER_BG, true)
	var step := 28.0
	var x := step
	while x < size.x:
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), GRID_LINE, 1.0)
		x += step
	var y := step
	while y < size.y:
		draw_line(Vector2(0.0, y), Vector2(size.x, y), GRID_LINE, 1.0)
		y += step
	# Notebook left red margin line
	var margin_x := maxf(56.0, size.x * 0.065)
	draw_line(Vector2(margin_x, 0.0), Vector2(margin_x, size.y), MARGIN_RED, 2.0)


func _on_viewport_resized() -> void:
	queue_redraw()
	if _circuits_view != null and _circuits_view.visible:
		_snap_carousel_to(_carousel_index, true)
	if _credits_view != null and _credits_view.visible:
		_update_credits_carousel(true)


func _apply_menu_theme() -> void:
	var t := Theme.new()
	t.default_font = FONT_UI
	t.default_font_size = 18

	var sb_normal := StyleBoxFlat.new()
	sb_normal.bg_color = Color(1.0, 1.0, 1.0, 0.97)
	sb_normal.set_border_width_all(2)
	sb_normal.border_color = INK_COLOR
	sb_normal.set_corner_radius_all(10)
	sb_normal.content_margin_left = 16
	sb_normal.content_margin_right = 16
	sb_normal.content_margin_top = 10
	sb_normal.content_margin_bottom = 10
	sb_normal.shadow_color = Color(0.10, 0.13, 0.20, 0.12)
	sb_normal.shadow_size = 2
	sb_normal.shadow_offset = Vector2(3, 3)

	var sb_hover := sb_normal.duplicate()
	sb_hover.bg_color = Color(0.91, 0.97, 1.0, 1.0)
	sb_hover.border_color = ACCENT_BLUE

	var sb_pressed := sb_normal.duplicate()
	sb_pressed.bg_color = FIECHAN_BLUE
	sb_pressed.border_color = INK_COLOR
	sb_pressed.shadow_offset = Vector2(1, 1)

	var sb_disabled := sb_normal.duplicate()
	sb_disabled.bg_color = Color(0.93, 0.94, 0.96, 0.7)
	sb_disabled.border_color = Color(0.66, 0.70, 0.76, 0.7)

	t.set_stylebox("normal", "Button", sb_normal)
	t.set_stylebox("hover", "Button", sb_hover)
	t.set_stylebox("pressed", "Button", sb_pressed)
	t.set_stylebox("focus", "Button", sb_hover)
	t.set_stylebox("disabled", "Button", sb_disabled)
	t.set_font("font", "Button", FONT_UI)
	t.set_font_size("font_size", "Button", 20)
	t.set_color("font_color", "Button", INK_COLOR)
	t.set_color("font_hover_color", "Button", INK_COLOR)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", INK_COLOR)
	t.set_color("font_disabled_color", "Button", INK_MUTED)

	t.set_font("font", "Label", FONT_UI)
	t.set_font_size("font_size", "Label", 18)
	t.set_color("font_color", "Label", INK_COLOR)

	var sb_chk := StyleBoxEmpty.new()
	sb_chk.content_margin_left = 6
	sb_chk.content_margin_right = 6
	sb_chk.content_margin_top = 4
	sb_chk.content_margin_bottom = 4
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		t.set_stylebox(state, "CheckBox", sb_chk)
	t.set_constant("h_separation", "CheckBox", 10)
	t.set_font("font", "CheckBox", FONT_UI)
	t.set_font_size("font_size", "CheckBox", 19)
	t.set_color("font_color", "CheckBox", INK_COLOR)
	t.set_color("font_hover_color", "CheckBox", INK_COLOR)
	t.set_color("font_pressed_color", "CheckBox", INK_COLOR)
	t.set_color("font_hover_pressed_color", "CheckBox", INK_COLOR)
	t.set_color("font_focus_color", "CheckBox", INK_COLOR)
	t.set_color("font_disabled_color", "CheckBox", INK_MUTED)

	theme = t


func _make_card_stylebox(bg: Color = Color(1.0, 1.0, 1.0, 0.98), border: Color = INK_COLOR, radius: int = 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_border_width_all(2)
	sb.border_color = border
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.10, 0.12, 0.18, 0.14)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(4, 4)
	return sb


# --- VIEW 1: HOME MENU (4 OPTIONS) ---

func _build_home_view() -> void:
	_home_view = Control.new()
	_home_view.name = "HomeView"
	_home_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_home_view)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_home_view.add_child(center)

	# Centered column: Title + 5 main buttons
	var left_vbox := VBoxContainer.new()
	left_vbox.custom_minimum_size = Vector2(390, 0)
	left_vbox.add_theme_constant_override("separation", 14)
	left_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(left_vbox)

	var title := Label.new()
	title.text = "Circuitea2"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FONT_TITLE)
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", INK_COLOR)
	left_vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Laboratorio interactivo de protoboard y circuitos"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 18)
	subtitle.add_theme_color_override("font_color", INK_MUTED)
	left_vbox.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	left_vbox.add_child(spacer)

	var btn_start := _make_home_button("Iniciar", "Lecciones guiadas paso a paso", ACCENT_BLUE)
	btn_start.pressed.connect(func():
		_play_click()
		_launch_lessons()
	)
	left_vbox.add_child(btn_start)

	var btn_circuits := _make_home_button("Circuitos", "Explora, crea, guarda e importa (.krk)", SUCCESS_GREEN)
	btn_circuits.pressed.connect(func():
		_play_click()
		_show_view("circuits")
	)
	left_vbox.add_child(btn_circuits)

	var btn_settings := _make_home_button("Ajustes", "Efecto squiggle y volúmenes de audio", Color(0.45, 0.36, 0.72))
	btn_settings.pressed.connect(func():
		_play_click()
		_show_view("settings")
	)
	left_vbox.add_child(btn_settings)

	var btn_credits := _make_home_button("Créditos", "Acerca de Circuitea 2 y agradecimientos", Color(0.85, 0.52, 0.16))
	btn_credits.pressed.connect(func():
		_play_click()
		_show_view("credits")
	)
	left_vbox.add_child(btn_credits)

	var btn_quit := _make_home_button("Salir", "Cerrar Circuitea 2", DANGER_RED)
	btn_quit.pressed.connect(func():
		_play_click()
		get_tree().quit()
	)
	left_vbox.add_child(btn_quit)


func _make_home_button(title_text: String, sub_text: String, accent: Color) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(360, 68)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	btn.add_child(row)

	var bar := ColorRect.new()
	bar.color = accent
	bar.custom_minimum_size = Vector2(8, 0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	text_col.add_theme_constant_override("separation", -2)
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text_col)

	var lbl_main := Label.new()
	lbl_main.text = title_text
	lbl_main.add_theme_font_override("font", FONT_TITLE)
	lbl_main.add_theme_font_size_override("font_size", 26)
	lbl_main.add_theme_color_override("font_color", INK_COLOR)
	lbl_main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(lbl_main)

	var lbl_sub := Label.new()
	lbl_sub.text = sub_text
	lbl_sub.add_theme_font_size_override("font_size", 15)
	lbl_sub.add_theme_color_override("font_color", INK_MUTED)
	lbl_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(lbl_sub)

	return btn


# --- VIEW 2: CIRCUITS CAROUSEL ---

func _build_circuits_view() -> void:
	_circuits_view = VBoxContainer.new()
	_circuits_view.name = "CircuitsView"
	_circuits_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_circuits_view.add_theme_constant_override("separation", 12)
	_circuits_view.visible = false
	add_child(_circuits_view)

	# Top Header
	var header_margin := MarginContainer.new()
	header_margin.add_theme_constant_override("margin_left", 32)
	header_margin.add_theme_constant_override("margin_right", 32)
	header_margin.add_theme_constant_override("margin_top", 24)
	header_margin.add_theme_constant_override("margin_bottom", 4)
	_circuits_view.add_child(header_margin)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 18)
	header_margin.add_child(header_row)

	var btn_back := Button.new()
	btn_back.text = "← Volver"
	btn_back.custom_minimum_size = Vector2(124, 46)
	btn_back.pressed.connect(func():
		_play_click()
		_show_view("home")
	)
	header_row.add_child(btn_back)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", -4)
	header_row.add_child(title_box)

	var title := Label.new()
	title.text = "Circuitos"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FONT_TITLE)
	title.add_theme_font_size_override("font_size", 38)
	title_box.add_child(title)

	var hint := Label.new()
	hint.text = "Desliza con el dedo o arrastra con el cursor para recorrer tus circuitos (.krk)"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", INK_MUTED)
	title_box.add_child(hint)

	_carousel_counter_lbl = Label.new()
	_carousel_counter_lbl.text = "1 / 4"
	_carousel_counter_lbl.custom_minimum_size = Vector2(124, 0)
	_carousel_counter_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_carousel_counter_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_carousel_counter_lbl.add_theme_font_override("font", FONT_TITLE)
	_carousel_counter_lbl.add_theme_font_size_override("font_size", 24)
	_carousel_counter_lbl.add_theme_color_override("font_color", ACCENT_BLUE)
	header_row.add_child(_carousel_counter_lbl)

	# Search Bar Row
	var search_margin := MarginContainer.new()
	search_margin.add_theme_constant_override("margin_left", 32)
	search_margin.add_theme_constant_override("margin_right", 32)
	search_margin.add_theme_constant_override("margin_top", 0)
	search_margin.add_theme_constant_override("margin_bottom", 4)
	_circuits_view.add_child(search_margin)

	var search_center := HBoxContainer.new()
	search_center.alignment = BoxContainer.ALIGNMENT_CENTER
	search_margin.add_child(search_center)

	var search_box := PanelContainer.new()
	search_box.custom_minimum_size = Vector2(460, 46)
	var search_sb := StyleBoxFlat.new()
	search_sb.bg_color = Color(1.0, 1.0, 1.0, 0.96)
	search_sb.set_border_width_all(2)
	search_sb.border_color = Color(0.18, 0.52, 0.84, 0.55)
	search_sb.set_corner_radius_all(12)
	search_sb.content_margin_left = 12
	search_sb.content_margin_right = 8
	search_sb.content_margin_top = 4
	search_sb.content_margin_bottom = 4
	search_box.add_theme_stylebox_override("panel", search_sb)
	search_center.add_child(search_box)

	var search_row := HBoxContainer.new()
	search_row.add_theme_constant_override("separation", 8)
	search_box.add_child(search_row)

	var search_icon := Label.new()
	search_icon.text = "🔍"
	search_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	search_icon.add_theme_font_size_override("font_size", 18)
	search_icon.add_theme_color_override("font_color", ACCENT_BLUE)
	search_row.add_child(search_icon)

	_circuit_search_input = LineEdit.new()
	_circuit_search_input.name = "CircuitSearchInput"
	_circuit_search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_circuit_search_input.placeholder_text = "Buscar circuito (tolera mayúsculas, acentos y typos)..."
	_circuit_search_input.clear_button_enabled = true
	_circuit_search_input.caret_blink = true
	_circuit_search_input.add_theme_font_override("font", FONT_UI)
	_circuit_search_input.add_theme_font_size_override("font_size", 18)
	_circuit_search_input.add_theme_color_override("font_color", INK_COLOR)
	_circuit_search_input.add_theme_color_override("font_placeholder_color", INK_MUTED)
	var empty_sb := StyleBoxEmpty.new()
	_circuit_search_input.add_theme_stylebox_override("normal", empty_sb)
	_circuit_search_input.add_theme_stylebox_override("focus", empty_sb)
	_circuit_search_input.text_changed.connect(_on_circuit_search_changed)
	search_row.add_child(_circuit_search_input)

	# Middle Carousel Area (Left arrow + Swipe Viewport + Right arrow)
	var mid_row := HBoxContainer.new()
	mid_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_row.add_theme_constant_override("separation", 8)
	_circuits_view.add_child(mid_row)

	var left_pad := MarginContainer.new()
	left_pad.add_theme_constant_override("margin_left", 16)
	mid_row.add_child(left_pad)

	_btn_prev_card = Button.new()
	_btn_prev_card.text = "◀"
	_btn_prev_card.custom_minimum_size = Vector2(52, 86)
	_btn_prev_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_btn_prev_card.pressed.connect(func():
		_play_click()
		_snap_carousel_to(_carousel_index - 1)
	)
	left_pad.add_child(_btn_prev_card)

	_carousel_viewport = Control.new()
	_carousel_viewport.name = "CarouselViewport"
	_carousel_viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_carousel_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_carousel_viewport.clip_contents = true
	_carousel_viewport.mouse_filter = Control.MOUSE_FILTER_STOP
	_carousel_viewport.gui_input.connect(_on_carousel_gui_input)
	mid_row.add_child(_carousel_viewport)

	_carousel_track = Control.new()
	_carousel_track.name = "CarouselTrack"
	_carousel_track.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_carousel_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_carousel_viewport.add_child(_carousel_track)

	_carousel_empty_lbl = Label.new()
	_carousel_empty_lbl.name = "CarouselEmptyLabel"
	_carousel_empty_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_carousel_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_carousel_empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_carousel_empty_lbl.add_theme_font_override("font", FONT_TITLE)
	_carousel_empty_lbl.add_theme_font_size_override("font_size", 24)
	_carousel_empty_lbl.add_theme_color_override("font_color", INK_MUTED)
	_carousel_empty_lbl.visible = false
	_carousel_empty_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_carousel_viewport.add_child(_carousel_empty_lbl)

	var right_pad := MarginContainer.new()
	right_pad.add_theme_constant_override("margin_right", 16)
	mid_row.add_child(right_pad)

	_btn_next_card = Button.new()
	_btn_next_card.text = "▶"
	_btn_next_card.custom_minimum_size = Vector2(52, 86)
	_btn_next_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_btn_next_card.pressed.connect(func():
		_play_click()
		_snap_carousel_to(_carousel_index + 1)
	)
	right_pad.add_child(_btn_next_card)

	var bottom_spacer := Control.new()
	bottom_spacer.custom_minimum_size = Vector2(0, 22)
	_circuits_view.add_child(bottom_spacer)


func _rebuild_circuits_carousel(focus_id: String = "") -> void:
	_all_circuit_items.clear()

	var app = get_node("/root/AppState")

	# 1. Built-in: Voltímetro de Barras
	var volt_cd: CircuitData = app.build_builtin_circuit("voltmeter")
	_all_circuit_items.append({
		"kind": "builtin",
		"preset_key": "voltmeter",
		"id": "builtin_voltmeter",
		"name": "Voltímetro de Barras",
		"badge": "Integrado • 10 LEDs (3×LM324)",
		"circuit": volt_cd,
		"comp_count": volt_cd.components.size(),
		"wire_count": volt_cd.proto_wires.size(),
	})

	# 2. Built-in: Generador de Funciones
	var fgen_cd: CircuitData = app.build_builtin_circuit("func_gen")
	_all_circuit_items.append({
		"kind": "builtin",
		"preset_key": "func_gen",
		"id": "builtin_func_gen",
		"name": "Generador de Funciones",
		"badge": "Integrado • 1×LM324",
		"circuit": fgen_cd,
		"comp_count": fgen_cd.components.size(),
		"wire_count": fgen_cd.proto_wires.size(),
	})

	# 3. User saved circuits (.krk)
	var saved_list: Array[Dictionary] = app.list_saved_circuits()
	for entry in saved_list:
		var loaded: Dictionary = app.load_user_circuit(entry["id"])
		var cd: CircuitData = loaded.get("circuit", CircuitData.new())
		if cd == null:
			cd = CircuitData.new()
		_all_circuit_items.append({
			"kind": "user",
			"id": entry["id"],
			"name": entry["name"],
			"badge": "Guardado • .krk",
			"circuit": cd,
			"comp_count": cd.components.size(),
			"wire_count": cd.proto_wires.size(),
		})

	# 4. Action card: New Circuit (+)
	_all_circuit_items.append({
		"kind": "new",
		"id": "__new__",
		"name": "Nuevo Circuito",
		"badge": "Modo Sandbox • Protoboard vacía",
	})

	# 5. Action card: Import Circuit (+ ↓)
	_all_circuit_items.append({
		"kind": "import",
		"id": "__import__",
		"name": "Importar Circuito",
		"badge": "Abrir archivo .krk",
	})

	_apply_circuit_filter(focus_id)


func _on_circuit_search_changed(new_text: String) -> void:
	_circuit_search_query = new_text
	_apply_circuit_filter()


func _apply_circuit_filter(focus_id: String = "") -> void:
	for c in _carousel_cards:
		if is_instance_valid(c):
			c.queue_free()
	_carousel_cards.clear()
	_carousel_items.clear()

	var query_norm := _normalize_search_text(_circuit_search_query)
	if query_norm.is_empty():
		for item in _all_circuit_items:
			_carousel_items.append(item)
	else:
		var scored: Array[Dictionary] = []
		for i in range(_all_circuit_items.size()):
			var item: Dictionary = _all_circuit_items[i]
			var score := _score_circuit_match(query_norm, item)
			if score >= 0.0:
				scored.append({"item": item, "score": score, "order": i})
		scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if not is_equal_approx(float(a["score"]), float(b["score"])):
				return float(a["score"]) > float(b["score"])
			return int(a["order"]) < int(b["order"])
		)
		for entry in scored:
			_carousel_items.append(entry["item"])

	if _carousel_empty_lbl != null:
		_carousel_empty_lbl.visible = _carousel_items.is_empty()
		if _carousel_items.is_empty():
			_carousel_empty_lbl.text = "No se encontraron circuitos para \"%s\"" % _circuit_search_query.strip_edges()

	if _carousel_items.is_empty():
		_carousel_index = 0
		_carousel_scroll_x = 0.0
		_carousel_target_x = 0.0
		_update_carousel_controls()
		return

	# Instantiate cards
	var target_idx := 0 if not query_norm.is_empty() else clampi(_carousel_index, 0, _carousel_items.size() - 1)
	for i in range(_carousel_items.size()):
		var item: Dictionary = _carousel_items[i]
		if not focus_id.is_empty() and str(item.get("id", "")) == focus_id:
			target_idx = i
		var card := _create_carousel_card(item, i)
		_carousel_track.add_child(card)
		_carousel_cards.append(card)

	_snap_carousel_to(target_idx, true)


func _normalize_search_text(text: String) -> String:
	var s := text.to_lower()
	var replacements := {
		"á": "a", "à": "a", "ä": "a", "â": "a", "ã": "a", "å": "a",
		"é": "e", "è": "e", "ë": "e", "ê": "e",
		"í": "i", "ì": "i", "ï": "i", "î": "i",
		"ó": "o", "ò": "o", "ö": "o", "ô": "o", "õ": "o",
		"ú": "u", "ù": "u", "ü": "u", "û": "u",
		"ñ": "n", "ç": "c",
		"Á": "a", "À": "a", "Ä": "a", "Â": "a", "Ã": "a",
		"É": "e", "È": "e", "Ë": "e", "Ê": "e",
		"Í": "i", "Ì": "i", "Ï": "i", "Î": "i",
		"Ó": "o", "Ò": "o", "Ö": "o", "Ô": "o", "Õ": "o",
		"Ú": "u", "Ù": "u", "Ü": "u", "Û": "u",
		"Ñ": "n", "Ç": "c",
	}
	var out := ""
	for i in range(s.length()):
		var ch := s[i]
		out += replacements.get(ch, ch)
	var parts := out.strip_edges().split(" ", false)
	return " ".join(parts)


func _score_circuit_match(query_norm: String, item: Dictionary) -> float:
	var name_norm := _normalize_search_text(str(item.get("name", "")))
	var badge_norm := _normalize_search_text(str(item.get("badge", "")))

	if name_norm == query_norm:
		return 1000.0
	if name_norm.begins_with(query_norm):
		return 900.0
	if name_norm.contains(query_norm):
		return 800.0
	if badge_norm.contains(query_norm):
		return 650.0

	var query_words := query_norm.split(" ", false)
	var name_words := name_norm.split(" ", false)
	var all_words := name_words.duplicate()
	for bw in badge_norm.split(" ", false):
		all_words.append(bw)

	# Token-by-token matching with typo tolerance
	var total_word_score := 0.0
	var all_tokens_matched := not query_words.is_empty()
	for qw in query_words:
		var best_w := -1.0
		var max_err := _max_typo_distance(qw.length())
		for tw in all_words:
			if tw.begins_with(qw):
				best_w = maxf(best_w, 120.0)
			elif tw.contains(qw):
				best_w = maxf(best_w, 100.0)
			elif qw.length() >= 3 and tw.length() >= 3:
				var d := _damerau_levenshtein(qw, tw)
				if d <= max_err:
					best_w = maxf(best_w, 85.0 - float(d) * 20.0)
				elif tw.length() > qw.length() + 1:
					# Prefix typo check against longer target word
					var prefix := tw.substr(0, qw.length())
					var dp := _damerau_levenshtein(qw, prefix)
					if dp <= max_err:
						best_w = maxf(best_w, 75.0 - float(dp) * 20.0)
		if best_w < 0.0:
			all_tokens_matched = false
			break
		total_word_score += best_w

	if all_tokens_matched:
		return 400.0 + total_word_score / float(query_words.size())

	# Full-string fuzzy match (e.g., missing space or multiple typos across full name)
	if query_norm.length() >= 3:
		var full_dist := _damerau_levenshtein(query_norm, name_norm)
		var full_max := maxi(1, int(floor(float(query_norm.length()) * 0.3)))
		if full_dist <= full_max:
			return 300.0 - float(full_dist) * 25.0

	return -1.0


func _max_typo_distance(len_val: int) -> int:
	if len_val <= 2:
		return 0
	if len_val <= 5:
		return 1
	if len_val <= 9:
		return 2
	return 3


func _damerau_levenshtein(a: String, b: String) -> int:
	var n := a.length()
	var m := b.length()
	if n == 0:
		return m
	if m == 0:
		return n

	var dp: Array = []
	dp.resize(n + 1)
	for i in range(n + 1):
		var row: Array[int] = []
		row.resize(m + 1)
		row[0] = i
		dp[i] = row
	for j in range(m + 1):
		dp[0][j] = j

	for i in range(1, n + 1):
		for j in range(1, m + 1):
			var cost := 0 if a[i - 1] == b[j - 1] else 1
			var del_cost: int = dp[i - 1][j] + 1
			var ins_cost: int = dp[i][j - 1] + 1
			var sub_cost: int = dp[i - 1][j - 1] + cost
			var val: int = mini(del_cost, mini(ins_cost, sub_cost))
			if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
				val = mini(val, dp[i - 2][j - 2] + cost)
			dp[i][j] = val
	return dp[n][m]


func _create_carousel_card(item: Dictionary, idx: int) -> PanelContainer:
	var kind: String = item.get("kind", "user")
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(CARD_WIDTH, CARD_HEIGHT)
	card.size = Vector2(CARD_WIDTH, CARD_HEIGHT)
	card.pivot_offset = Vector2(CARD_WIDTH * 0.5, CARD_HEIGHT * 0.5)
	card.mouse_filter = Control.MOUSE_FILTER_PASS

	var border_col := INK_COLOR
	var bg_col := Color(1.0, 1.0, 1.0, 0.99)
	if kind == "new":
		border_col = ACCENT_BLUE
		bg_col = Color(0.97, 0.99, 1.0, 0.99)
	elif kind == "import":
		border_col = SUCCESS_GREEN
		bg_col = Color(0.97, 1.0, 0.98, 0.99)
	card.add_theme_stylebox_override("panel", _make_card_stylebox(bg_col, border_col, 16))

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 14)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(vbox)

	# Top row: Circuit Name + Three-dots menu button (⋮)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	top_row.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(top_row)

	var name_lbl := Label.new()
	name_lbl.text = str(item.get("name", "Circuito"))
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_override("font", FONT_TITLE)
	name_lbl.add_theme_font_size_override("font_size", 24)
	name_lbl.add_theme_color_override("font_color", INK_COLOR)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(name_lbl)

	if kind == "builtin" or kind == "user":
		var btn_dots := Button.new()
		btn_dots.text = "⋮"
		btn_dots.tooltip_text = "Opciones del circuito"
		btn_dots.custom_minimum_size = Vector2(36, 36)
		btn_dots.add_theme_font_size_override("font_size", 22)
		var dots_sb := StyleBoxFlat.new()
		dots_sb.bg_color = Color(0.95, 0.96, 0.98, 0.9)
		dots_sb.set_border_width_all(1)
		dots_sb.border_color = Color(0.15, 0.18, 0.24, 0.35)
		dots_sb.set_corner_radius_all(8)
		btn_dots.add_theme_stylebox_override("normal", dots_sb)
		btn_dots.pressed.connect(func():
			_play_click()
			_open_card_options_menu(item, btn_dots)
		)
		top_row.add_child(btn_dots)

	# Middle: Miniature Protoboard Preview (or + / Import icon)
	var thumb := CircuitThumbPreview.new()
	thumb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thumb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	thumb.custom_minimum_size = Vector2(0, 175)
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if kind == "new":
		thumb.setup_action("new")
	elif kind == "import":
		thumb.setup_action("import")
	else:
		thumb.setup_circuit(item.get("circuit", null))
	vbox.add_child(thumb)

	# Footer: Badge + stats
	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 2)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(footer)

	var badge_lbl := Label.new()
	badge_lbl.text = str(item.get("badge", ""))
	badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge_lbl.add_theme_font_size_override("font_size", 15)
	badge_lbl.add_theme_color_override("font_color", ACCENT_BLUE if kind != "import" else SUCCESS_GREEN)
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(badge_lbl)

	if kind == "builtin" or kind == "user":
		var stats_lbl := Label.new()
		stats_lbl.text = "%d componentes  •  %d cables" % [int(item.get("comp_count", 0)), int(item.get("wire_count", 0))]
		stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stats_lbl.add_theme_font_size_override("font_size", 14)
		stats_lbl.add_theme_color_override("font_color", INK_MUTED)
		stats_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		footer.add_child(stats_lbl)
	else:
		var action_lbl := Label.new()
		action_lbl.text = "Toca para crear en Sandbox" if kind == "new" else "Toca para buscar archivo .krk"
		action_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		action_lbl.add_theme_font_size_override("font_size", 14)
		action_lbl.add_theme_color_override("font_color", INK_MUTED)
		action_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		footer.add_child(action_lbl)

	# Click / swipe forwarding on the card itself
	card.gui_input.connect(func(ev: InputEvent): _on_card_gui_input(ev, idx))
	return card


func _on_card_gui_input(event: InputEvent, card_idx: int) -> void:
	_on_carousel_gui_input(event, card_idx)


func _on_carousel_gui_input(event: InputEvent, tapped_card_idx: int = -1) -> void:
	if _carousel_cards.is_empty():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_LEFT or (mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed):
			if mb.pressed:
				_snap_carousel_to(_carousel_index - 1)
			return
		elif mb.button_index == MOUSE_BUTTON_WHEEL_RIGHT or (mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed):
			if mb.pressed:
				_snap_carousel_to(_carousel_index + 1)
			return

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_is_dragging = true
				_drag_start_pos = mb.global_position
				_drag_last_x = mb.global_position.x
				_drag_total_dist = 0.0
				_drag_velocity = 0.0
			else:
				if _is_dragging:
					_is_dragging = false
					if _drag_total_dist < 14.0 and tapped_card_idx >= 0:
						_on_card_activated(tapped_card_idx)
					else:
						_finish_carousel_swipe()

	elif event is InputEventMouseMotion and _is_dragging:
		var mm := event as InputEventMouseMotion
		var dx := mm.global_position.x - _drag_last_x
		_drag_last_x = mm.global_position.x
		_drag_total_dist += absf(dx)
		_drag_velocity = dx
		_carousel_scroll_x -= dx
		_clamp_carousel_scroll()

	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_is_dragging = true
			_drag_start_pos = st.position
			_drag_last_x = st.position.x
			_drag_total_dist = 0.0
			_drag_velocity = 0.0
		else:
			if _is_dragging:
				_is_dragging = false
				if _drag_total_dist < 16.0 and tapped_card_idx >= 0:
					_on_card_activated(tapped_card_idx)
				else:
					_finish_carousel_swipe()

	elif event is InputEventScreenDrag and _is_dragging:
		var sd := event as InputEventScreenDrag
		var dx := sd.relative.x
		_drag_total_dist += absf(dx)
		_drag_velocity = dx
		_carousel_scroll_x -= dx
		_clamp_carousel_scroll()


func _clamp_carousel_scroll() -> void:
	var stride := CARD_WIDTH + CARD_GAP
	var max_scroll := maxf(0.0, float(_carousel_cards.size() - 1) * stride)
	_carousel_scroll_x = clampf(_carousel_scroll_x, -60.0, max_scroll + 60.0)


func _finish_carousel_swipe() -> void:
	var stride := CARD_WIDTH + CARD_GAP
	var projected := _carousel_scroll_x - _drag_velocity * 6.0
	var nearest := int(round(projected / stride))
	_snap_carousel_to(nearest)


func _snap_carousel_to(idx: int, instant: bool = false) -> void:
	if _carousel_cards.is_empty():
		_update_carousel_controls()
		return
	_carousel_index = clampi(idx, 0, _carousel_cards.size() - 1)
	var stride := CARD_WIDTH + CARD_GAP
	_carousel_target_x = float(_carousel_index) * stride
	if instant:
		_carousel_scroll_x = _carousel_target_x
	_update_carousel_controls()
	_layout_carousel_cards()


func _update_carousel_controls() -> void:
	if _carousel_cards.is_empty():
		if _carousel_counter_lbl != null:
			_carousel_counter_lbl.text = "0 / 0"
		if _btn_prev_card != null:
			_btn_prev_card.disabled = true
		if _btn_next_card != null:
			_btn_next_card.disabled = true
		return
	if _carousel_counter_lbl != null:
		_carousel_counter_lbl.text = "%d / %d" % [_carousel_index + 1, _carousel_cards.size()]
	if _btn_prev_card != null:
		_btn_prev_card.disabled = (_carousel_index <= 0)
	if _btn_next_card != null:
		_btn_next_card.disabled = (_carousel_index >= _carousel_cards.size() - 1)


func _layout_carousel_cards() -> void:
	if _carousel_viewport == null or _carousel_cards.is_empty():
		return
	var vp_size := _carousel_viewport.size
	var center_x := vp_size.x * 0.5
	var center_y := vp_size.y * 0.5
	var stride := CARD_WIDTH + CARD_GAP

	for i in range(_carousel_cards.size()):
		var card: Control = _carousel_cards[i]
		var card_center_x := center_x + float(i) * stride - _carousel_scroll_x
		card.position = Vector2(card_center_x - CARD_WIDTH * 0.5, center_y - CARD_HEIGHT * 0.5)
		var dist_norm := clampf(absf(card_center_x - center_x) / stride, 0.0, 1.5)
		var s := lerpf(1.03, 0.91, clampf(dist_norm, 0.0, 1.0))
		card.scale = Vector2(s, s)
		card.modulate.a = lerpf(1.0, 0.72, clampf(dist_norm, 0.0, 1.0))


func _on_card_activated(idx: int) -> void:
	if idx < 0 or idx >= _carousel_items.size():
		return
	if idx != _carousel_index:
		_play_click()
		_snap_carousel_to(idx)
		return

	_play_click()
	var item: Dictionary = _carousel_items[idx]
	var kind: String = item.get("kind", "")
	match kind:
		"builtin":
			_launch_builtin_circuit(str(item.get("preset_key", "")), str(item.get("name", "")))
		"user":
			_launch_user_circuit(str(item.get("id", "")), str(item.get("name", "")))
		"new":
			_launch_new_circuit()
		"import":
			_start_import_krk()


# --- THREE-DOTS (⋮) POPUP MENU ---

func _build_card_popup_menu() -> void:
	_card_popup_menu = PopupMenu.new()
	_card_popup_menu.id_pressed.connect(_on_card_popup_id_pressed)
	add_child(_card_popup_menu)


func _open_card_options_menu(item: Dictionary, anchor_btn: Button) -> void:
	_popup_item_data = item
	_card_popup_menu.clear()
	var kind: String = item.get("kind", "")
	if kind == "user":
		_card_popup_menu.add_item("Renombrar", 1)
		_card_popup_menu.add_item("Exportar (.krk)", 2)
		_card_popup_menu.add_separator()
		_card_popup_menu.add_item("Borrar circuito", 3)
	else:
		_card_popup_menu.add_item("Exportar (.krk)", 2)

	var pos := anchor_btn.get_screen_position() + Vector2(0, anchor_btn.size.y + 4)
	_card_popup_menu.position = Vector2i(pos)
	_card_popup_menu.popup()


func _on_card_popup_id_pressed(id: int) -> void:
	_play_click()
	match id:
		1:
			_open_rename_dialog(_popup_item_data)
		2:
			_start_export_card(_popup_item_data)
		3:
			_open_delete_confirm_dialog(_popup_item_data)


func _start_export_card(item: Dictionary) -> void:
	var cd: CircuitData = item.get("circuit", null)
	if cd == null:
		_play_error()
		_show_toast("No se pudo preparar el circuito para exportar.", DANGER_RED)
		return
	_pending_export_circuit = cd
	_pending_export_name = str(item.get("name", "mi_circuito"))

	var default_dir := CircuitIO.get_default_circuits_dir()
	var safe_file := _sanitize_filename(_pending_export_name) + CircuitIO.EXTENSION
	if CircuitIO.supports_native_file_dialog():
		var filters := PackedStringArray(["*.krk;Circuito Kirk (.krk)"])
		var err := DisplayServer.file_dialog_show(
			"Exportar circuito (.krk)",
			default_dir,
			safe_file,
			false,
			DisplayServer.FILE_DIALOG_MODE_SAVE_FILE,
			filters,
			_on_native_export_selected
		)
		if err == OK:
			return
	_open_godot_file_dialog("export", safe_file)


func _start_import_krk() -> void:
	var default_dir := CircuitIO.get_default_circuits_dir()
	if CircuitIO.supports_native_file_dialog():
		var is_android := (OS.get_name() == "Android")
		var filters := PackedStringArray(["*.*;Circuito Kirk (.krk)"]) if is_android else PackedStringArray(["*.krk;Circuito Kirk (.krk)"])
		var err := DisplayServer.file_dialog_show(
			"Importar circuito (.krk)",
			default_dir,
			"",
			false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
			filters,
			_on_native_import_selected
		)
		if err == OK:
			return
	_open_godot_file_dialog("import")


func _on_native_export_selected(status: bool, selected_paths: PackedStringArray, _filter_idx: int) -> void:
	if not status or selected_paths.is_empty():
		return
	call_deferred("_finish_export_krk", selected_paths[0])


func _on_native_import_selected(status: bool, selected_paths: PackedStringArray, _filter_idx: int) -> void:
	if not status or selected_paths.is_empty():
		return
	call_deferred("_finish_import_krk", selected_paths[0])


func _finish_export_krk(path: String) -> void:
	if _pending_export_circuit == null:
		return
	var res := CircuitIO.save_to_path(_pending_export_circuit, path, _pending_export_name)
	if res.get("ok", false):
		_play_success()
		_show_toast("Exportado: %s" % str(res.get("path", path)).get_file(), SUCCESS_GREEN)
	else:
		_play_error()
		_show_toast("Error al exportar: %s" % str(res.get("error", "")), DANGER_RED)


func _finish_import_krk(path: String) -> void:
	if not path.begins_with("content://") and not path.to_lower().ends_with(CircuitIO.EXTENSION):
		_play_error()
		_show_toast("Selecciona un archivo con extensión .krk", DANGER_RED)
		return
	var app = get_node("/root/AppState")
	var res: Dictionary = app.import_external_circuit_to_library(path)
	if res.get("ok", false):
		_play_success()
		_rebuild_circuits_carousel(str(res.get("id", "")))
		_show_toast("Circuito importado: %s" % str(res.get("name", "")), SUCCESS_GREEN)
	else:
		_play_error()
		_show_toast("Error al importar: %s" % str(res.get("error", "")), DANGER_RED)


func _open_godot_file_dialog(mode: String, default_file: String = "") -> void:
	if _file_dialog == null or not is_instance_valid(_file_dialog):
		_file_dialog = FileDialog.new()
		_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_file_dialog.use_native_dialog = true
		_file_dialog.file_selected.connect(func(path: String):
			if _file_dialog_mode == "export":
				_finish_export_krk(path)
			elif _file_dialog_mode == "import":
				_finish_import_krk(path)
		)
		add_child(_file_dialog)
	_file_dialog_mode = mode
	_file_dialog.current_dir = CircuitIO.get_default_circuits_dir()
	_file_dialog.filters = PackedStringArray(["*.krk ; Circuito Kirk (.krk)"])
	if mode == "export":
		_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_file_dialog.title = "Exportar circuito (.krk)"
		_file_dialog.current_file = default_file if not default_file.is_empty() else "mi_circuito.krk"
	else:
		_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_file_dialog.title = "Importar circuito (.krk)"
		_file_dialog.current_file = ""
	_file_dialog.popup_centered_ratio(0.75)


func _close_modal() -> void:
	if _modal_window != null and is_instance_valid(_modal_window):
		_modal_window.queue_free()
		_modal_window = null


func _open_rename_dialog(item: Dictionary) -> void:
	_close_modal()
	var win := Window.new()
	win.title = "Renombrar circuito"
	win.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	win.size = Vector2i(420, 175)
	win.transient = true
	win.exclusive = true
	win.close_requested.connect(_close_modal)
	add_child(win)
	_modal_window = win

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	win.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var lbl := Label.new()
	lbl.text = "Nuevo nombre del circuito (.krk):"
	vbox.add_child(lbl)

	var line := LineEdit.new()
	line.text = str(item.get("name", ""))
	line.custom_minimum_size = Vector2(0, 38)
	vbox.add_child(line)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vbox.add_child(row)

	var btn_ok := Button.new()
	btn_ok.text = "Guardar nombre"
	btn_ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_ok.pressed.connect(func():
		var new_name := line.text.strip_edges()
		if new_name.is_empty():
			return
		var app = get_node("/root/AppState")
		var cid: String = str(item.get("id", ""))
		var cd: CircuitData = item.get("circuit", CircuitData.new())
		var res: Dictionary = app.save_user_circuit(cd, new_name, cid)
		_close_modal()
		if res.get("ok", false):
			_play_success()
			_rebuild_circuits_carousel(cid)
			_show_toast("Renombrado a: %s" % new_name, SUCCESS_GREEN)
	)
	row.add_child(btn_ok)

	var btn_cancel := Button.new()
	btn_cancel.text = "Cancelar"
	btn_cancel.pressed.connect(_close_modal)
	row.add_child(btn_cancel)


func _open_delete_confirm_dialog(item: Dictionary) -> void:
	_close_modal()
	var win := Window.new()
	win.title = "Borrar circuito"
	win.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	win.size = Vector2i(420, 165)
	win.transient = true
	win.exclusive = true
	win.close_requested.connect(_close_modal)
	add_child(win)
	_modal_window = win

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	win.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	var lbl := Label.new()
	lbl.text = "¿Seguro que quieres borrar \"%s\"?\nEsta acción eliminará el archivo .krk guardado." % str(item.get("name", ""))
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vbox.add_child(row)

	var btn_del := Button.new()
	btn_del.text = "Borrar"
	btn_del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_del.pressed.connect(func():
		var app = get_node("/root/AppState")
		var ok: bool = app.delete_user_circuit(str(item.get("id", "")))
		_close_modal()
		if ok:
			_play_click()
			_rebuild_circuits_carousel()
			_show_toast("Circuito borrado.", INK_MUTED)
		else:
			_play_error()
			_show_toast("No se pudo borrar el circuito.", DANGER_RED)
	)
	row.add_child(btn_del)

	var btn_cancel := Button.new()
	btn_cancel.text = "Cancelar"
	btn_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_cancel.pressed.connect(_close_modal)
	row.add_child(btn_cancel)


# --- VIEW 3: SETTINGS ---

func _build_settings_view() -> void:
	_settings_view = Control.new()
	_settings_view.name = "SettingsView"
	_settings_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_view.visible = false
	add_child(_settings_view)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_view.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(580, 0)
	panel.add_theme_stylebox_override("panel", _make_card_stylebox(Color(1.0, 1.0, 1.0, 0.98), INK_COLOR, 18))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	vbox.add_child(header)

	var btn_back := Button.new()
	btn_back.text = "← Volver"
	btn_back.custom_minimum_size = Vector2(118, 44)
	btn_back.pressed.connect(func():
		_play_click()
		_show_view("home")
	)
	header.add_child(btn_back)

	var title := Label.new()
	title.text = "Ajustes"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FONT_TITLE)
	title.add_theme_font_size_override("font_size", 36)
	header.add_child(title)

	var header_spacer := Control.new()
	header_spacer.custom_minimum_size = Vector2(118, 0)
	header.add_child(header_spacer)

	# Section 1: Squiggle / Boiled Lines
	var sec1 := Label.new()
	sec1.text = "Estilo Visual (Squiggle / Boiled Lines)"
	sec1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sec1.add_theme_font_override("font", FONT_TITLE)
	sec1.add_theme_font_size_override("font_size", 22)
	sec1.add_theme_color_override("font_color", ACCENT_BLUE)
	vbox.add_child(sec1)

	_chk_squiggle = CheckBox.new()
	_chk_squiggle.text = "Activar efecto Squiggle / Boiled Lines"
	_chk_squiggle.focus_mode = Control.FOCUS_NONE
	_chk_squiggle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_chk_squiggle.toggled.connect(func(on: bool):
		_play_click()
		var app = get_node("/root/AppState")
		app.set_squiggle_enabled(on)
		_sld_squiggle.editable = on
		_lbl_squiggle_val.modulate.a = 1.0 if on else 0.45
	)
	vbox.add_child(_chk_squiggle)

	var sq_row := _make_slider_row("Intensidad:", 0.0, 100.0, 1.0)
	_sld_squiggle = sq_row["slider"]
	_lbl_squiggle_val = sq_row["value_label"]
	_sld_squiggle.value_changed.connect(func(val: float):
		var app = get_node("/root/AppState")
		var strength: float = (val / 100.0) * app.MAX_SQUIGGLE_INTENSITY
		app.set_squiggle_intensity(strength)
		_lbl_squiggle_val.text = "%d%%" % int(round(val))
	)
	vbox.add_child(sq_row["container"])

	var sep := HSeparator.new()
	vbox.add_child(sep)

	# Section 2: Audio Buses
	var sec2 := Label.new()
	sec2.text = "Volúmenes de Audio"
	sec2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sec2.add_theme_font_override("font", FONT_TITLE)
	sec2.add_theme_font_size_override("font_size", 22)
	sec2.add_theme_color_override("font_color", ACCENT_BLUE)
	vbox.add_child(sec2)

	var master_row := _make_slider_row("General (Master):", 0.0, 100.0, 1.0)
	_sld_master = master_row["slider"]
	_lbl_master_val = master_row["value_label"]
	_sld_master.value_changed.connect(func(val: float):
		var app = get_node("/root/AppState")
		app.set_bus_volume(app.BUS_MASTER, val / 100.0)
		_lbl_master_val.text = "%d%%" % int(round(val))
	)
	vbox.add_child(master_row["container"])

	var music_row := _make_slider_row("Música:", 0.0, 100.0, 1.0)
	_sld_music = music_row["slider"]
	_lbl_music_val = music_row["value_label"]
	_sld_music.value_changed.connect(func(val: float):
		var app = get_node("/root/AppState")
		app.set_bus_volume(app.BUS_MUSIC, val / 100.0)
		_lbl_music_val.text = "%d%%" % int(round(val))
	)
	vbox.add_child(music_row["container"])

	var sfx_row := _make_slider_row("Efectos:", 0.0, 100.0, 1.0)
	_sld_sfx = sfx_row["slider"]
	_lbl_sfx_val = sfx_row["value_label"]
	_sld_sfx.value_changed.connect(func(val: float):
		var app = get_node("/root/AppState")
		app.set_bus_volume(app.BUS_SFX, val / 100.0)
		_lbl_sfx_val.text = "%d%%" % int(round(val))
	)
	var btn_test_sfx := Button.new()
	btn_test_sfx.text = "Probar"
	btn_test_sfx.custom_minimum_size = Vector2(82, 34)
	btn_test_sfx.add_theme_font_size_override("font_size", 16)
	btn_test_sfx.pressed.connect(_play_success)
	sfx_row["container"].add_child(btn_test_sfx)
	vbox.add_child(sfx_row["container"])


func _make_slider_row(label_text: String, min_v: float, max_v: float, step_v: float) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(148, 0)
	row.add_child(lbl)

	var sld := HSlider.new()
	sld.min_value = min_v
	sld.max_value = max_v
	sld.step = step_v
	sld.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sld.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(sld)

	var val_lbl := Label.new()
	val_lbl.text = "100%"
	val_lbl.custom_minimum_size = Vector2(52, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val_lbl)

	return {"container": row, "slider": sld, "value_label": val_lbl}


func _sync_settings_ui() -> void:
	if not has_node("/root/AppState"):
		return
	var app = get_node("/root/AppState")
	_chk_squiggle.set_pressed_no_signal(bool(app.squiggle_enabled))
	var sq_pct: float = (float(app.squiggle_intensity) / float(app.MAX_SQUIGGLE_INTENSITY)) * 100.0
	_sld_squiggle.set_value_no_signal(sq_pct)
	_sld_squiggle.editable = bool(app.squiggle_enabled)
	_lbl_squiggle_val.text = "%d%%" % int(round(sq_pct))
	_lbl_squiggle_val.modulate.a = 1.0 if bool(app.squiggle_enabled) else 0.45

	_sld_master.set_value_no_signal(float(app.volume_master) * 100.0)
	_lbl_master_val.text = "%d%%" % int(round(float(app.volume_master) * 100.0))

	_sld_music.set_value_no_signal(float(app.volume_music) * 100.0)
	_lbl_music_val.text = "%d%%" % int(round(float(app.volume_music) * 100.0))

	_sld_sfx.set_value_no_signal(float(app.volume_sfx) * 100.0)
	_lbl_sfx_val.text = "%d%%" % int(round(float(app.volume_sfx) * 100.0))


# --- NAVIGATION & LAUNCH ---

func _build_transition_overlay() -> void:
	_transition_overlay = TextureRect.new()
	_transition_overlay.name = "EraserTransitionOverlay"
	_transition_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_transition_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_transition_overlay.stretch_mode = TextureRect.STRETCH_SCALE
	_transition_overlay.z_index = 100
	_transition_overlay.visible = false
	_transition_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: Shader = load("res://shaders/eraser_wipe.gdshader") as Shader
	if shader != null:
		_transition_mat = ShaderMaterial.new()
		_transition_mat.shader = shader
		_transition_mat.set_shader_parameter("progress", 0.0)
		_transition_mat.set_shader_parameter("smudge_color", Color(0.95, 0.94, 0.92, 1.0))
		_transition_mat.set_shader_parameter("ink_color", Color(0.18, 0.20, 0.24, 1.0))
		_transition_overlay.material = _transition_mat
	add_child(_transition_overlay)


func _show_view(view_name: String, instant: bool = false) -> void:
	if _is_transitioning:
		return
	if view_name == _current_view and not instant:
		return
	if instant or _transition_overlay == null:
		_apply_view(view_name)
		return

	var vp := get_viewport()
	if vp == null or vp.get_texture() == null:
		_apply_view(view_name)
		return

	_is_transitioning = true
	var img: Image = vp.get_texture().get_image()
	if img == null or img.is_empty():
		_apply_view(view_name)
		_is_transitioning = false
		return

	_transition_overlay.texture = ImageTexture.create_from_image(img)
	_transition_overlay.modulate.a = 1.0
	_transition_overlay.visible = true
	_transition_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	if _transition_mat != null:
		_transition_mat.set_shader_parameter("progress", 0.0)

	# Cambiar inmediatamente al menú destino debajo de la captura
	_apply_view(view_name)

	var sfx := get_node_or_null("/root/SketchySfx")
	if sfx != null and sfx.has_method("play_eraser"):
		sfx.play_eraser()

	if _transition_mat != null:
		var erase_tween := create_tween()
		erase_tween.tween_method(
			func(p: float) -> void: _transition_mat.set_shader_parameter("progress", p),
			0.0,
			1.0,
			0.56
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await erase_tween.finished
	else:
		var fade_in := create_tween()
		fade_in.tween_property(_transition_overlay, "modulate:a", 0.0, 0.30)
		await fade_in.finished

	_transition_overlay.visible = false
	_transition_overlay.texture = null
	_transition_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_transitioning = false


func _apply_view(view_name: String) -> void:
	_current_view = view_name
	_home_view.visible = (view_name == "home")
	_circuits_view.visible = (view_name == "circuits")
	_settings_view.visible = (view_name == "settings")
	_credits_view.visible = (view_name == "credits")
	if view_name == "circuits" and _carousel_cards.is_empty():
		_rebuild_circuits_carousel()
	elif view_name == "settings":
		_sync_settings_ui()
	elif view_name == "credits":
		_update_credits_carousel(true)
		_update_credits_carousel.call_deferred(true)


func _build_credits_view() -> void:
	_credits_view = VBoxContainer.new()
	_credits_view.name = "CreditsView"
	_credits_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_credits_view.add_theme_constant_override("separation", 12)
	_credits_view.visible = false
	add_child(_credits_view)

	# Header
	var header_margin := MarginContainer.new()
	header_margin.add_theme_constant_override("margin_left", 32)
	header_margin.add_theme_constant_override("margin_right", 32)
	header_margin.add_theme_constant_override("margin_top", 24)
	header_margin.add_theme_constant_override("margin_bottom", 4)
	_credits_view.add_child(header_margin)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 18)
	header_margin.add_child(header_row)

	var btn_back := Button.new()
	btn_back.text = "← Volver"
	btn_back.custom_minimum_size = Vector2(124, 46)
	btn_back.pressed.connect(func():
		_play_click()
		_show_view("home")
	)
	header_row.add_child(btn_back)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", -4)
	header_row.add_child(title_box)

	var title := Label.new()
	title.text = "Créditos"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FONT_TITLE)
	title.add_theme_font_size_override("font_size", 38)
	title_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Desliza o usa las flechas para recorrer las categorías"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", INK_MUTED)
	title_box.add_child(subtitle)

	var version_text := str(ProjectSettings.get_setting("application/config/version", "0.0.13"))
	var version_label := Label.new()
	version_label.text = "v" + version_text
	version_label.custom_minimum_size = Vector2(124, 0)
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	version_label.add_theme_font_size_override("font_size", 16)
	version_label.add_theme_color_override("font_color", INK_MUTED)
	header_row.add_child(version_label)

	# Carousel Viewport
	_credits_viewport = Control.new()
	_credits_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_credits_viewport.clip_contents = true
	_credits_viewport.gui_input.connect(_on_credits_gui_input)
	_credits_viewport.resized.connect(func():
		if _credits_view != null and _credits_view.visible:
			_update_credits_carousel(true)
	)
	_credits_view.add_child(_credits_viewport)

	_credits_track = Control.new()
	_credits_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_credits_viewport.add_child(_credits_track)

	var categories := [
		{
			"title": "Desarrollo",
			"accent": ACCENT_BLUE,
			"items": [
				"Creador: PaulYoshi",
				"Arte de FIE-chan: Hiro",
				"Creado con ayuda de Antigravity Gemini 4",
			],
			"note": "Circuitea2 es un laboratorio interactivo de electrónica para aprender, diseñar y armar circuitos en protoboard y diagrama esquemático."
		},
		{
			"title": "Agradecimientos especiales",
			"accent": Color(0.85, 0.52, 0.16),
			"columns": 3,
			"items": [
				"Benny",
				"Lair",
				"Trejo",
				"Héctor",
				"Chaquetín",
				"Naranjo",
				"Alva Majo",
				"Eduarkness",
				"Iván",
				"AnguTheMangaka",
				"Harrison",
				"Sofi",
				"Gio",
				"Maiko",
				"Omar",
				"Pedro",
				"Obed",
				"Matycp",
				"Shadow",
				"Ángel",
				"David",
			],
			"note": ""
		}
	]

	_credits_cards.clear()
	for idx in range(categories.size()):
		var cat: Dictionary = categories[idx]
		var card := _create_credits_card(cat, idx)
		_credits_track.add_child(card)
		_credits_cards.append(card)

	# Bottom navigation bar
	var nav_margin := MarginContainer.new()
	nav_margin.add_theme_constant_override("margin_bottom", 24)
	_credits_view.add_child(nav_margin)

	var nav_row := HBoxContainer.new()
	nav_row.alignment = BoxContainer.ALIGNMENT_CENTER
	nav_row.add_theme_constant_override("separation", 20)
	nav_margin.add_child(nav_row)

	_btn_prev_credit = Button.new()
	_btn_prev_credit.text = "‹ Anterior"
	_btn_prev_credit.custom_minimum_size = Vector2(130, 44)
	_btn_prev_credit.pressed.connect(func():
		_play_click()
		_select_credits_card(_credits_index - 1)
	)
	nav_row.add_child(_btn_prev_credit)

	_credits_counter_lbl = Label.new()
	_credits_counter_lbl.custom_minimum_size = Vector2(120, 0)
	_credits_counter_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_credits_counter_lbl.add_theme_font_size_override("font_size", 18)
	_credits_counter_lbl.add_theme_color_override("font_color", INK_MUTED)
	nav_row.add_child(_credits_counter_lbl)

	_btn_next_credit = Button.new()
	_btn_next_credit.text = "Siguiente ›"
	_btn_next_credit.custom_minimum_size = Vector2(130, 44)
	_btn_next_credit.pressed.connect(func():
		_play_click()
		_select_credits_card(_credits_index + 1)
	)
	nav_row.add_child(_btn_next_credit)


func _create_credits_card(cat: Dictionary, idx: int) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 410)
	card.size = Vector2(540, 410)
	card.pivot_offset = Vector2(270, 205)
	var accent: Color = cat.get("accent", ACCENT_BLUE)
	card.add_theme_stylebox_override("panel", _make_card_stylebox(Color(1.0, 1.0, 1.0, 0.98), accent, 18))
	card.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and idx != _credits_index:
				_play_click()
				_select_credits_card(idx)
	)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(vbox)

	var cat_title := Label.new()
	cat_title.text = str(cat.get("title", ""))
	cat_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cat_title.add_theme_font_override("font", FONT_TITLE)
	cat_title.add_theme_font_size_override("font_size", 28)
	cat_title.add_theme_color_override("font_color", accent)
	cat_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(cat_title)

	var sep := HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_vbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	list_vbox.add_theme_constant_override("separation", 8)
	list_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(list_vbox)

	var items: Array = cat.get("items", [])
	var columns: int = mini(items.size(), maxi(1, int(cat.get("columns", 1))))
	if columns > 1:
		var cols_margin := MarginContainer.new()
		cols_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols_margin.add_theme_constant_override("margin_left", 4)
		cols_margin.add_theme_constant_override("margin_right", 6)
		cols_margin.add_theme_constant_override("margin_bottom", 6)
		cols_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		list_vbox.add_child(cols_margin)

		var cols_hbox := HBoxContainer.new()
		cols_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols_hbox.add_theme_constant_override("separation", 8 if columns >= 3 else 10)
		cols_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cols_margin.add_child(cols_hbox)

		var font_size: int = 15 if columns >= 3 else 18
		var base_count: int = items.size() / columns
		var remainder: int = items.size() % columns
		var offset: int = 0
		for col_idx in range(columns):
			var col_vbox := VBoxContainer.new()
			col_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col_vbox.add_theme_constant_override("separation", 8)
			col_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cols_hbox.add_child(col_vbox)

			var count: int = base_count + (1 if col_idx < remainder else 0)
			for j in range(count):
				col_vbox.add_child(_make_credits_item_row(str(items[offset + j]), font_size))
			offset += count
	else:
		for item_text in items:
			list_vbox.add_child(_make_credits_item_row(str(item_text), 19))

	var note := str(cat.get("note", ""))
	if not note.is_empty():
		var note_lbl := Label.new()
		note_lbl.text = note
		note_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note_lbl.add_theme_font_size_override("font_size", 16)
		note_lbl.add_theme_color_override("font_color", INK_MUTED)
		note_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		list_vbox.add_child(note_lbl)

	return card


func _make_credits_item_row(item_text: String, font_size: int = 19) -> PanelContainer:
	var row_panel := PanelContainer.new()
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_panel.add_theme_stylebox_override("panel", _make_card_stylebox(Color(0.96, 0.97, 0.99, 1.0), Color(0.82, 0.85, 0.90), 10))
	row_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lbl := Label.new()
	lbl.text = "•  " + item_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", INK_COLOR)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_panel.add_child(lbl)
	return row_panel


func _on_credits_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_credits_is_dragging = true
				_credits_drag_start_x = mb.position.x
			elif _credits_is_dragging:
				_credits_is_dragging = false
				var dx := mb.position.x - _credits_drag_start_x
				if dx < -50.0 and _credits_index < _credits_cards.size() - 1:
					_play_click()
					_select_credits_card(_credits_index + 1)
				elif dx > 50.0 and _credits_index > 0:
					_play_click()
					_select_credits_card(_credits_index - 1)


func _select_credits_card(idx: int) -> void:
	if _credits_cards.is_empty():
		return
	_credits_index = clampi(idx, 0, _credits_cards.size() - 1)
	_update_credits_carousel(false)


func _update_credits_carousel(instant: bool) -> void:
	if _credits_cards.is_empty() or _credits_viewport == null:
		return

	var card_w := 540.0
	var card_h := 410.0
	var vp_size := _credits_viewport.size
	if vp_size.x <= 10.0 or vp_size.y <= 10.0:
		var full := get_viewport_rect().size
		vp_size = Vector2(full.x, maxf(card_h, full.y - 200.0))
	var gap := 36.0
	var center_x := vp_size.x * 0.5
	var center_y := maxf(8.0, (vp_size.y - card_h) * 0.5)

	for i in range(_credits_cards.size()):
		var card := _credits_cards[i]
		var target_x := center_x - card_w * 0.5 + float(i - _credits_index) * (card_w + gap)
		var is_active := (i == _credits_index)
		var target_scale := Vector2.ONE if is_active else Vector2(0.88, 0.88)
		var target_alpha := 1.0 if is_active else 0.52

		if instant:
			card.position = Vector2(target_x, center_y)
			card.scale = target_scale
			card.modulate.a = target_alpha
		else:
			var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "position", Vector2(target_x, center_y), 0.28)
			tw.tween_property(card, "scale", target_scale, 0.28)
			tw.tween_property(card, "modulate:a", target_alpha, 0.28)

	if _credits_counter_lbl != null:
		_credits_counter_lbl.text = "%d / %d" % [_credits_index + 1, _credits_cards.size()]
	if _btn_prev_credit != null:
		_btn_prev_credit.disabled = (_credits_index <= 0)
	if _btn_next_credit != null:
		_btn_next_credit.disabled = (_credits_index >= _credits_cards.size() - 1)


func _launch_lessons() -> void:
	if _is_transitioning:
		return
	var app = get_node("/root/AppState")
	app.launch_mode = "lessons"
	app.launch_lesson_id = LessonManager.LessonId.LESSON_1_ANATOMY
	app.launch_preset_key = ""
	app.launch_user_circuit_id = ""
	app.launch_user_circuit_name = ""
	_transition_to_workspace()


func _launch_builtin_circuit(preset_key: String, display_name: String) -> void:
	if _is_transitioning:
		return
	var app = get_node("/root/AppState")
	app.launch_mode = "circuit_preset"
	app.launch_preset_key = preset_key
	app.launch_user_circuit_id = ""
	app.launch_user_circuit_name = display_name
	_transition_to_workspace()


func _launch_user_circuit(circuit_id: String, display_name: String) -> void:
	if _is_transitioning:
		return
	var app = get_node("/root/AppState")
	app.launch_mode = "circuit_user"
	app.launch_preset_key = ""
	app.launch_user_circuit_id = circuit_id
	app.launch_user_circuit_name = display_name
	_transition_to_workspace()


func _launch_new_circuit() -> void:
	if _is_transitioning:
		return
	var app = get_node("/root/AppState")
	if app.has_autosave_circuit():
		_open_autosave_prompt_dialog()
		return
	_start_fresh_new_circuit()


func _start_fresh_new_circuit() -> void:
	if _is_transitioning:
		return
	var app = get_node("/root/AppState")
	app.launch_mode = "circuit_new"
	app.launch_preset_key = ""
	app.launch_user_circuit_id = ""
	app.launch_user_circuit_name = "Nuevo Circuito"
	_transition_to_workspace()


func _open_autosave_prompt_dialog() -> void:
	_close_modal()
	var win := Window.new()
	win.title = "Circuito auto-guardado"
	win.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	win.size = Vector2i(420, 165)
	win.transient = true
	win.exclusive = true
	win.close_requested.connect(_close_modal)
	add_child(win)
	_modal_window = win

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	win.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	var lbl := Label.new()
	lbl.text = "¿Circuito auto-guardado, quieres continuar?"
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vbox.add_child(row)

	var btn_continue := Button.new()
	btn_continue.text = "Continuar"
	btn_continue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_continue.pressed.connect(func():
		_close_modal()
		_play_click()
		var app = get_node("/root/AppState")
		app.launch_mode = "circuit_autosave"
		app.launch_preset_key = ""
		app.launch_user_circuit_id = ""
		app.launch_user_circuit_name = ""
		_transition_to_workspace()
	)
	row.add_child(btn_continue)

	var btn_discard := Button.new()
	btn_discard.text = "Descartar"
	btn_discard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_discard.pressed.connect(func():
		_close_modal()
		_play_click()
		var app = get_node("/root/AppState")
		app.clear_autosave_circuit()
		_start_fresh_new_circuit()
	)
	row.add_child(btn_discard)


func _transition_to_workspace() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true

	AppState.transition_to_scene(MAIN_WORKSPACE_SCENE)


# --- TOAST & AUDIO HELPERS ---

func _build_toast() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast_panel.offset_bottom = -22
	_toast_panel.offset_top = -64
	_toast_panel.add_theme_stylebox_override("panel", _make_card_stylebox(Color(1.0, 1.0, 1.0, 0.98), INK_COLOR, 10))
	add_child(_toast_panel)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 18)
	m.add_theme_constant_override("margin_right", 18)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 8)
	_toast_panel.add_child(m)

	_toast_label = Label.new()
	_toast_label.add_theme_font_size_override("font_size", 17)
	m.add_child(_toast_label)


func _show_toast(msg: String, col: Color = INK_COLOR) -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_label.text = msg
	_toast_label.add_theme_color_override("font_color", col)
	_toast_panel.visible = true
	_toast_panel.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.18)
	_toast_tween.tween_interval(2.6)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(func(): _toast_panel.visible = false)


func _sanitize_filename(raw: String) -> String:
	var s := raw.strip_edges().to_lower()
	var out := ""
	for i in range(s.length()):
		var ch := s[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
		elif ch == " ":
			out += "_"
	return out if not out.is_empty() else "mi_circuito"


func _play_click() -> void:
	if click_sfx != null and click_sfx.stream != null:
		click_sfx.play()


func _play_success() -> void:
	if success_sfx != null and success_sfx.stream != null:
		success_sfx.play()


func _play_error() -> void:
	if error_sfx != null and error_sfx.stream != null:
		error_sfx.play()
