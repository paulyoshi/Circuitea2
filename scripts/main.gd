extends Control

@onready var lesson_buttons := [
	$RootVBox/TopBar/LessonRow/BtnL1,
	$RootVBox/TopBar/LessonRow/BtnL2,
	$RootVBox/TopBar/LessonRow/BtnL3,
	$RootVBox/TopBar/LessonRow/BtnL4,
	$RootVBox/TopBar/LessonRow/BtnSandbox,
]

@onready var btn_view_proto: Button = $RootVBox/TopBar/ViewRow/BtnViewProto
@onready var btn_view_sch: Button = $RootVBox/TopBar/ViewRow/BtnViewSch
@onready var btn_view_dual: Button = $RootVBox/TopBar/ViewRow/BtnViewDual
@onready var btn_squiggle: Button = $RootVBox/TopBar/ViewRow/BtnSquiggle
@onready var btn_toggle_rails: Button = $RootVBox/TopBar/ViewRow/BtnToggleRails

@onready var tool_buttons := {
	"select": $RootVBox/ToolBar/ToolRow/BtnSelect,
	"wire": $RootVBox/ToolBar/ToolRow/BtnWire,
	"battery": $RootVBox/ToolBar/ToolRow/BtnBattery,
	"resistor": $RootVBox/ToolBar/ToolRow/BtnResistor,
	"led": $RootVBox/ToolBar/ToolRow/BtnLed,
	"seven_seg": $RootVBox/ToolBar/ToolRow/Btn7Seg,
	"delete": $RootVBox/ToolBar/ToolRow/BtnDelete,
}

@onready var btn_rotate: Button = $RootVBox/ToolBar/ActionRow/BtnRotate
@onready var btn_prop: Button = $RootVBox/ToolBar/ActionRow/BtnProp
@onready var btn_sch_to_proto: Button = $RootVBox/ToolBar/ActionRow/BtnSchToProto
@onready var btn_proto_to_sch: Button = $RootVBox/ToolBar/ActionRow/BtnProtoToSch
@onready var btn_example: Button = $RootVBox/ToolBar/ActionRow/BtnExample
@onready var btn_clear: Button = $RootVBox/ToolBar/ActionRow/BtnClear
@onready var btn_verify: Button = $RootVBox/ToolBar/ActionRow/BtnVerify

@onready var proto_panel: PanelContainer = $RootVBox/Workspace/ProtoPanel
@onready var proto_status: Label = $RootVBox/Workspace/ProtoPanel/ProtoVBox/ProtoHeader/ProtoHeaderRow/ProtoStatus
@onready var proto_view: ProtoboardView = $RootVBox/Workspace/ProtoPanel/ProtoVBox/ProtoboardView

@onready var sch_panel: PanelContainer = $RootVBox/Workspace/SchPanel
@onready var sch_status: Label = $RootVBox/Workspace/SchPanel/SchVBox/SchHeader/SchHeaderRow/SchStatus
@onready var sch_view: SchematicView = $RootVBox/Workspace/SchPanel/SchVBox/SchematicView

@onready var dialogue_box: DialogueBox = $DialogueBox
@onready var success_sfx: AudioStreamPlayer = $SuccessSfx
@onready var error_sfx: AudioStreamPlayer = $ErrorSfx
@onready var bgm_music: AudioStreamPlayer = $BgmMusic

var circuit: CircuitData = CircuitData.new()
var lesson_mgr: LessonManager = LessonManager.new()
var current_view_mode: String = "dual"
var current_tool: String = "inspect"
var selected_comp_id: String = ""
var active_panel: String = "proto"
var _sandbox_preset_idx: int = 0

const MAX_HISTORY_STEPS: int = 64
var _history: Array[CircuitData] = []
var _history_idx: int = -1
var btn_undo: Button = null
var btn_redo: Button = null
var _analog_bar: HBoxContainer = null
var _vin_slider: HSlider = null
var _vin_val_label: Label = null
var _p1_slider: HSlider = null
var _p1_val_label: Label = null
var _p1_title_label: Label = null
var _btn_guide: Button = null
var _btn_guide_next: Button = null
var _btn_guide_reset: Button = null
var _btn_guide_all: Button = null
var _guide_prog_label: Label = null
var btn_pot: Button = null
var btn_lm324: Button = null
var btn_lm741: Button = null
var btn_export_krk: Button = null
var btn_import_krk: Button = null
var _fallback_io_popup: Window = null
var _fallback_file_dialog: FileDialog = null
var _fallback_fd_mode: String = ""


func _ready() -> void:
	_setup_undo_redo_buttons()
	_setup_sandbox_components_and_icons()
	_setup_krk_io_controls()
	_setup_voltmeter_controls()
	_apply_notebook_theme()
	_connect_signals()
	_setup_bgm()
	_load_lesson(LessonManager.LessonId.LESSON_5_VOLTMETER)


func _setup_sandbox_components_and_icons() -> void:
	var tool_row := $RootVBox/ToolBar/ToolRow
	if not tool_row:
		return

	# Add Potentiometer, LM324, and LM741 buttons before BtnDelete
	var del_idx := tool_buttons["delete"].get_index()

	btn_pot = Button.new()
	btn_pot.name = "BtnPot"
	btn_pot.toggle_mode = true
	btn_pot.text = "Pot."
	btn_pot.tooltip_text = "Potenciómetro ajustable (10 kΩ)"
	tool_row.add_child(btn_pot)
	tool_row.move_child(btn_pot, del_idx)
	tool_buttons["potentiometer"] = btn_pot

	btn_lm324 = Button.new()
	btn_lm324.name = "BtnLM324"
	btn_lm324.toggle_mode = true
	btn_lm324.text = "LM324"
	btn_lm324.tooltip_text = "Amplificador Operacional Cuádruple LM324 (DIP-14)"
	tool_row.add_child(btn_lm324)
	tool_row.move_child(btn_lm324, del_idx + 1)
	tool_buttons["lm324"] = btn_lm324

	btn_lm741 = Button.new()
	btn_lm741.name = "BtnLM741"
	btn_lm741.toggle_mode = true
	btn_lm741.text = "LM741"
	btn_lm741.tooltip_text = "Amplificador Operacional LM741 (DIP-8)"
	tool_row.add_child(btn_lm741)
	tool_row.move_child(btn_lm741, del_idx + 2)
	tool_buttons["lm741"] = btn_lm741

	# Compact labels + crisp icons for every component & tool in the top toolbar
	var labels := {
		"select": "Selec.",
		"wire": "Cable",
		"battery": "Fuente",
		"resistor": "Res.",
		"led": "LED",
		"seven_seg": "7-Seg",
		"potentiometer": "Pot.",
		"lm324": "LM324",
		"lm741": "LM741",
		"delete": "Borrar",
	}
	var tooltips := {
		"select": "Seleccionar / Arrastrar componentes",
		"wire": "Dibujar cable / jumper",
		"battery": "Fuente de alimentación (5V / 9V / 12V)",
		"resistor": "Resistencia",
		"led": "Diodo LED",
		"seven_seg": "Display 7 Segmentos (5161AS)",
		"potentiometer": "Potenciómetro ajustable",
		"lm324": "Amplificador Operacional LM324 (DIP-14)",
		"lm741": "Amplificador Operacional LM741 (DIP-8)",
		"delete": "Borrar componente o cable",
	}
	var font_ref: Font = tool_buttons["select"].get_theme_font("font")
	for k in tool_buttons:
		var b: Button = tool_buttons[k]
		b.icon = ComponentIcons.get_icon(k, 22)
		b.text = labels.get(k, b.text)
		b.tooltip_text = tooltips.get(k, b.tooltip_text)
		b.expand_icon = false
		if font_ref != null:
			b.add_theme_font_override("font", font_ref)
		b.add_theme_font_size_override("font_size", 14)


func _setup_krk_io_controls() -> void:
	var action_row := $RootVBox/ToolBar/ActionRow
	if not action_row:
		return
	var font_ref: Font = btn_clear.get_theme_font("font")

	btn_export_krk = Button.new()
	btn_export_krk.name = "BtnExportKrk"
	btn_export_krk.text = "Exportar .krk"
	btn_export_krk.icon = ComponentIcons.get_icon("export_krk", 20)
	btn_export_krk.tooltip_text = "Exportar circuito en formato Kirk (.krk) (Ctrl+S)"
	if font_ref != null:
		btn_export_krk.add_theme_font_override("font", font_ref)
	btn_export_krk.add_theme_font_size_override("font_size", 14)
	btn_export_krk.pressed.connect(_on_export_krk_pressed)
	action_row.add_child(btn_export_krk)

	btn_import_krk = Button.new()
	btn_import_krk.name = "BtnImportKrk"
	btn_import_krk.text = "Importar .krk"
	btn_import_krk.icon = ComponentIcons.get_icon("import_krk", 20)
	btn_import_krk.tooltip_text = "Importar circuito desde archivo Kirk (.krk) (Ctrl+O)"
	if font_ref != null:
		btn_import_krk.add_theme_font_override("font", font_ref)
	btn_import_krk.add_theme_font_size_override("font_size", 14)
	btn_import_krk.pressed.connect(_on_import_krk_pressed)
	action_row.add_child(btn_import_krk)


func _setup_voltmeter_controls() -> void:
	var lesson_row := $RootVBox/TopBar/LessonRow
	if lesson_row:
		var btn_v := Button.new()
		btn_v.name = "BtnL5"
		btn_v.text = "5. Voltímetro 10 LEDs"
		btn_v.toggle_mode = true
		lesson_row.add_child(btn_v)
		lesson_buttons.append(btn_v)

		var btn_g := Button.new()
		btn_g.name = "BtnL6"
		btn_g.text = "6. Generador Funciones"
		btn_g.toggle_mode = true
		lesson_row.add_child(btn_g)
		lesson_buttons.append(btn_g)

	var root_vbox := $RootVBox
	_analog_bar = HBoxContainer.new()
	_analog_bar.name = "AnalogSimBar"
	_analog_bar.add_theme_constant_override("separation", 14)
	_analog_bar.visible = false

	_p1_title_label = Label.new()
	_p1_title_label.text = "Pot P1 (0→12V):"
	_analog_bar.add_child(_p1_title_label)

	_p1_slider = HSlider.new()
	_p1_slider.min_value = 0.0
	_p1_slider.max_value = 10.0
	_p1_slider.step = 0.2
	_p1_slider.value = 5.0
	_p1_slider.custom_minimum_size = Vector2(200, 24)
	_p1_slider.value_changed.connect(func(val: float):
		if circuit != null:
			circuit.sim_p1_kohm = val
			var v_cur := 12.0 * (val / 10.0)
			_p1_val_label.text = "%.1f V (%.1f kΩ)" % [v_cur, val]
			proto_view.refresh_evaluation()
			_refresh_status_bars()
	)
	_analog_bar.add_child(_p1_slider)

	_p1_val_label = Label.new()
	_p1_val_label.text = "6.0 V (5.0 kΩ)"
	_p1_val_label.custom_minimum_size = Vector2(115, 0)
	_analog_bar.add_child(_p1_val_label)

	_btn_guide = Button.new()
	_btn_guide.text = "Guía Paso a Paso"
	_btn_guide.toggle_mode = true
	_btn_guide.toggled.connect(func(on: bool):
		proto_view.set_guide_mode(on)
		_btn_guide_next.visible = on
		_btn_guide_reset.visible = on
		_btn_guide_all.visible = on
		_guide_prog_label.visible = on
		_update_guide_progress_ui()
		if on:
			dialogue_box.show_lines(["[happy][b]Modo Guía (Holograma)[/b] activado. Pasa el mouse sobre un elemento para aislarlo, y haz clic para marcarlo como puesto."], false)
	)
	_analog_bar.add_child(_btn_guide)

	_btn_guide_next = Button.new()
	_btn_guide_next.text = "Siguiente"
	_btn_guide_next.visible = false
	_btn_guide_next.pressed.connect(func():
		var info := proto_view.focus_next_guide_item()
		if not info.get("info", "").is_empty():
			dialogue_box.show_lines(["[happy]%s" % info["info"]], false)
	)
	_analog_bar.add_child(_btn_guide_next)

	_btn_guide_reset = Button.new()
	_btn_guide_reset.text = "Reiniciar"
	_btn_guide_reset.visible = false
	_btn_guide_reset.pressed.connect(func():
		proto_view.reset_guide()
		_update_guide_progress_ui()
	)
	_analog_bar.add_child(_btn_guide_reset)

	_btn_guide_all = Button.new()
	_btn_guide_all.text = "Marcar todo"
	_btn_guide_all.visible = false
	_btn_guide_all.pressed.connect(func():
		proto_view.mark_all_guide()
		_update_guide_progress_ui()
	)
	_analog_bar.add_child(_btn_guide_all)

	_guide_prog_label = Label.new()
	_guide_prog_label.text = "0/0"
	_guide_prog_label.visible = false
	_analog_bar.add_child(_guide_prog_label)

	root_vbox.add_child(_analog_bar)
	root_vbox.move_child(_analog_bar, 2)


func _setup_undo_redo_buttons() -> void:
	var action_row := $RootVBox/ToolBar/ActionRow
	if not action_row:
		return
	btn_undo = Button.new()
	btn_undo.name = "BtnUndo"
	btn_undo.text = "↶ Deshacer"
	btn_undo.tooltip_text = "Deshacer última acción (Ctrl+Z)"
	btn_undo.pressed.connect(undo)
	action_row.add_child(btn_undo)
	action_row.move_child(btn_undo, 0)

	btn_redo = Button.new()
	btn_redo.name = "BtnRedo"
	btn_redo.text = "↷ Rehacer"
	btn_redo.tooltip_text = "Rehacer acción (Ctrl+Y)"
	btn_redo.pressed.connect(redo)
	action_row.add_child(btn_redo)
	action_row.move_child(btn_redo, 1)


func _reset_history() -> void:
	_history.clear()
	if circuit != null:
		_history.append(circuit.duplicate_data())
		_history_idx = 0
	else:
		_history_idx = -1
	_update_undo_redo_buttons()


func _record_history_snapshot() -> void:
	if circuit == null:
		return
	while _history.size() > _history_idx + 1:
		_history.pop_back()
	_history.append(circuit.duplicate_data())
	if _history.size() > MAX_HISTORY_STEPS:
		_history.pop_front()
	_history_idx = _history.size() - 1
	_update_undo_redo_buttons()


func _update_undo_redo_buttons() -> void:
	if btn_undo:
		btn_undo.disabled = (_history_idx <= 0)
	if btn_redo:
		btn_redo.disabled = (_history_idx < 0 or _history_idx >= _history.size() - 1)


func undo() -> void:
	if _history_idx <= 0:
		return
	_history_idx -= 1
	_restore_from_history()


func redo() -> void:
	if _history_idx < 0 or _history_idx >= _history.size() - 1:
		return
	_history_idx += 1
	_restore_from_history()


func _restore_from_history() -> void:
	if _history_idx < 0 or _history_idx >= _history.size():
		return
	circuit = _history[_history_idx].duplicate_data()
	if not selected_comp_id.is_empty() and not circuit.components.has(selected_comp_id):
		selected_comp_id = ""
	proto_view.selected_comp_id = selected_comp_id
	proto_view.selected_wire_idx = -1
	proto_view.wire_start_hole = ""
	sch_view.selected_comp_id = selected_comp_id
	sch_view.wire_start_pt = Vector2(-9999, -9999)
	proto_view.set_circuit(circuit)
	sch_view.set_circuit(circuit)
	_update_prop_button()
	_update_undo_redo_buttons()
	_refresh_status_bars()
	_check_feedback(false)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.ctrl_pressed or event.command_or_control_autoremap:
			if event.keycode == KEY_Z:
				if event.shift_pressed:
					redo()
				else:
					undo()
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_Y:
				redo()
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_S:
				_on_export_krk_pressed()
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_O:
				_on_import_krk_pressed()
				get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_R:
			_on_rotate_pressed()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_DELETE or event.keycode == KEY_BACKSPACE:
			if active_panel == "proto" and proto_panel.visible:
				proto_view.delete_selected()
			elif active_panel == "sch" and sch_panel.visible:
				sch_view.delete_selected()
			elif proto_panel.visible:
				proto_view.delete_selected()
			elif sch_panel.visible:
				sch_view.delete_selected()
			get_viewport().set_input_as_handled()


func _setup_bgm() -> void:
	if not bgm_music:
		return
	if bgm_music.stream is AudioStreamOggVorbis:
		(bgm_music.stream as AudioStreamOggVorbis).loop = true
	if not bgm_music.finished.is_connected(_on_bgm_finished):
		bgm_music.finished.connect(_on_bgm_finished)
	if not bgm_music.playing:
		bgm_music.play()


func _on_bgm_finished() -> void:
	if bgm_music:
		bgm_music.play()


func _apply_notebook_theme() -> void:
	var t := Theme.new()
	var sb_normal := StyleBoxFlat.new()
	sb_normal.bg_color = Color(1, 1, 1, 0.98)
	sb_normal.set_border_width_all(2)
	sb_normal.border_color = CircuitData.COLOR_INK
	sb_normal.set_corner_radius_all(6)
	sb_normal.content_margin_left = 8
	sb_normal.content_margin_right = 8
	sb_normal.content_margin_top = 4
	sb_normal.content_margin_bottom = 4

	var sb_hover := sb_normal.duplicate()
	sb_hover.bg_color = Color(0.90, 0.96, 1.0, 1.0)
	sb_hover.border_color = CircuitData.COLOR_FIECHAN

	var sb_pressed := sb_normal.duplicate()
	sb_pressed.bg_color = CircuitData.COLOR_FIECHAN
	sb_pressed.border_color = CircuitData.COLOR_INK

	var sb_disabled := sb_normal.duplicate()
	sb_disabled.bg_color = Color(0.92, 0.93, 0.95, 0.7)
	sb_disabled.border_color = Color(0.65, 0.68, 0.74, 0.8)

	t.set_stylebox("normal", "Button", sb_normal)
	t.set_stylebox("hover", "Button", sb_hover)
	t.set_stylebox("pressed", "Button", sb_pressed)
	t.set_stylebox("focus", "Button", sb_hover)
	t.set_stylebox("disabled", "Button", sb_disabled)
	t.set_color("font_color", "Button", CircuitData.COLOR_INK)
	t.set_color("font_hover_color", "Button", CircuitData.COLOR_INK)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.58, 0.64))
	theme = t


func _connect_signals() -> void:
	for i in range(lesson_buttons.size()):
		var idx := i
		lesson_buttons[i].pressed.connect(func(): _load_lesson(idx))

	btn_view_proto.pressed.connect(func(): _set_view_mode("proto"))
	btn_view_sch.pressed.connect(func(): _set_view_mode("sch"))
	btn_view_dual.pressed.connect(func(): _set_view_mode("dual"))
	btn_squiggle.toggled.connect(_on_squiggle_toggled)
	btn_toggle_rails.toggled.connect(_on_toggle_rails_toggled)

	for tool_key in tool_buttons:
		var k: String = tool_key
		tool_buttons[k].pressed.connect(func(): _set_tool(k))

	btn_rotate.pressed.connect(_on_rotate_pressed)
	btn_prop.pressed.connect(_on_cycle_property_pressed)
	btn_sch_to_proto.pressed.connect(_on_sch_to_proto_pressed)
	btn_proto_to_sch.pressed.connect(_on_proto_to_sch_pressed)
	btn_example.pressed.connect(_on_example_pressed)
	btn_clear.pressed.connect(_on_clear_pressed)
	btn_verify.pressed.connect(_on_verify_pressed)

	proto_view.hole_hovered.connect(_on_proto_hole_hovered)
	proto_view.hole_clicked.connect(_on_proto_hole_clicked)
	proto_view.guide_item_clicked.connect(func(item_key: String, info_text: String):
		_update_guide_progress_ui()
		var p := proto_view.get_guide_progress()
		if proto_view.guide_built_items.get(item_key, false):
			dialogue_box.show_lines(["[happy]¡Puesto! (%d/%d) %s" % [p.x, p.y, info_text]], false)
		else:
			dialogue_box.show_lines(["[neutral]Desmarcado (%d/%d): %s" % [p.x, p.y, info_text]], false)
	)
	proto_view.guide_item_hovered.connect(func(item_key: String, info_text: String):
		if not item_key.is_empty():
			dialogue_box.show_lines(["[neutral]%s" % info_text], false)
	)
	proto_view.component_selected.connect(func(cid: String): _on_component_selected(cid, "proto"))
	proto_view.circuit_modified.connect(_on_proto_modified)
	proto_view.gui_input.connect(_on_proto_gui_input)

	sch_view.pin_hovered.connect(_on_sch_pin_hovered)
	sch_view.component_selected.connect(func(cid: String): _on_component_selected(cid, "sch"))
	sch_view.circuit_modified.connect(_on_sch_modified)
	sch_view.gui_input.connect(_on_sch_gui_input)


func _on_proto_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		active_panel = "proto"


func _on_sch_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		active_panel = "sch"


func _load_lesson(lesson_id: int) -> void:
	var setup := lesson_mgr.start_lesson(lesson_id)
	circuit = setup["circuit"]
	selected_comp_id = ""
	proto_view.selected_comp_id = ""
	sch_view.selected_comp_id = ""
	proto_view.show_internal_bars = btn_toggle_rails.button_pressed
	proto_view.selected_bus = ""
	proto_view.selected_hole = ""
	proto_view.set_circuit(circuit)
	sch_view.set_circuit(circuit)
	_reset_history()

	_set_view_mode(setup.get("view_mode", "dual"))
	var init_tool: String = setup.get("tool", "select")
	if init_tool == "inspect":
		init_tool = "select"
	_set_tool(init_tool)
	_update_lesson_buttons(lesson_id)
	_update_prop_button()
	_refresh_status_bars()

	var show_analog_tools := (
		lesson_id == LessonManager.LessonId.SANDBOX
		or lesson_id == LessonManager.LessonId.LESSON_5_VOLTMETER
		or lesson_id == LessonManager.LessonId.LESSON_6_FUNC_GEN
	)
	if btn_pot != null:
		btn_pot.visible = show_analog_tools
	if btn_lm324 != null:
		btn_lm324.visible = show_analog_tools
	if btn_lm741 != null:
		btn_lm741.visible = show_analog_tools

	_refresh_analog_bar_visibility(lesson_id)

	if lesson_id == LessonManager.LessonId.SANDBOX:
		btn_example.text = "Cargar Preset"
	else:
		btn_example.text = "Auto-Ejemplo"

	dialogue_box.show_lines(setup["lines"], setup.get("wait_for_advance", false))


func _has_potentiometer_in_circuit() -> bool:
	if circuit == null:
		return false
	for cid in circuit.components:
		if circuit.components[cid].get("type", "") == "potentiometer":
			return true
	return false


func _refresh_analog_bar_visibility(lesson_id: int = -1) -> void:
	if _analog_bar == null:
		return
	var lid := lesson_id if lesson_id >= 0 else lesson_mgr.current_lesson
	var is_l5 := (lid == LessonManager.LessonId.LESSON_5_VOLTMETER)
	var is_l6 := (lid == LessonManager.LessonId.LESSON_6_FUNC_GEN)
	var is_sb_pot := (lid == LessonManager.LessonId.SANDBOX and _has_potentiometer_in_circuit())
	_analog_bar.visible = is_l5 or is_l6 or is_sb_pot
	_p1_title_label.visible = is_l5 or is_sb_pot
	_p1_slider.visible = is_l5 or is_sb_pot
	_p1_val_label.visible = is_l5 or is_sb_pot
	if _btn_guide != null:
		_btn_guide.visible = is_l5 or is_l6
	if lesson_id >= 0:
		proto_view.reset_guide()
		if _btn_guide != null:
			_btn_guide.set_pressed_no_signal(false)
			proto_view.set_guide_mode(false)
			_btn_guide_next.visible = false
			_btn_guide_reset.visible = false
			_btn_guide_all.visible = false
			_guide_prog_label.visible = false
	if (is_l5 or is_sb_pot) and circuit != null:
		_p1_slider.set_value_no_signal(circuit.sim_p1_kohm)
		var v_cur := 12.0 * (circuit.sim_p1_kohm / 10.0)
		_p1_val_label.text = "%.1f V (%.1f kΩ)" % [v_cur, circuit.sim_p1_kohm]


func _update_guide_progress_ui() -> void:
	if _guide_prog_label == null:
		return
	var p := proto_view.get_guide_progress()
	_guide_prog_label.text = "%d/%d" % [p.x, p.y]


func _update_lesson_buttons(active_idx: int) -> void:
	for i in range(lesson_buttons.size()):
		lesson_buttons[i].button_pressed = (i == active_idx)


func _set_view_mode(mode: String) -> void:
	current_view_mode = mode
	btn_view_proto.button_pressed = (mode == "proto")
	btn_view_sch.button_pressed = (mode == "sch")
	btn_view_dual.button_pressed = (mode == "dual")

	proto_panel.visible = (mode == "proto" or mode == "dual")
	sch_panel.visible = (mode == "sch" or mode == "dual")
	if mode == "proto":
		active_panel = "proto"
	elif mode == "sch":
		active_panel = "sch"


func _set_tool(tool_name: String) -> void:
	if tool_name == "inspect":
		tool_name = "select"
	current_tool = tool_name
	for k in tool_buttons:
		tool_buttons[k].button_pressed = (k == tool_name)
	proto_view.set_tool(tool_name)
	sch_view.set_tool(tool_name)


func _on_toggle_rails_toggled(enabled: bool) -> void:
	proto_view.show_internal_bars = enabled
	proto_view.queue_redraw()
	btn_toggle_rails.text = "Ocultar Raíles" if enabled else "Ver Raíles"


func _on_squiggle_toggled(enabled: bool) -> void:
	if has_node("/root/SquiggleOverlay"):
		get_node("/root/SquiggleOverlay").set_squiggle_enabled(enabled)


func _on_rotate_pressed() -> void:
	if active_panel == "proto" and proto_panel.visible:
		proto_view.rotate_placement()
	elif active_panel == "sch" and sch_panel.visible:
		sch_view.rotate_placement()
	elif proto_panel.visible:
		proto_view.rotate_placement()
	elif sch_panel.visible:
		sch_view.rotate_placement()


func _on_component_selected(cid: String, source_panel: String = "") -> void:
	if not source_panel.is_empty():
		active_panel = source_panel
	selected_comp_id = cid
	proto_view.selected_comp_id = cid
	sch_view.selected_comp_id = cid
	proto_view.queue_redraw()
	sch_view.queue_redraw()
	_update_prop_button()


func _update_prop_button() -> void:
	if selected_comp_id.is_empty() or not circuit.components.has(selected_comp_id):
		btn_prop.disabled = true
		btn_prop.text = "Valor / Color"
		return
	var comp: Dictionary = circuit.components[selected_comp_id]
	match comp["type"]:
		"resistor":
			btn_prop.disabled = false
			btn_prop.text = "Ω: %s" % comp["value"]
		"potentiometer":
			btn_prop.disabled = false
			btn_prop.text = "Pot: %s" % comp["value"]
		"battery":
			btn_prop.disabled = false
			btn_prop.text = "V: %s" % comp["value"]
		"led":
			btn_prop.disabled = false
			btn_prop.text = "LED: %s" % comp["value"]
		_:
			btn_prop.disabled = true
			btn_prop.text = "Valor / Color"


func _on_cycle_property_pressed() -> void:
	if selected_comp_id.is_empty() or not circuit.components.has(selected_comp_id):
		return
	var comp: Dictionary = circuit.components[selected_comp_id]
	if comp["type"] == "resistor":
		var vals := ["220 Ω", "330 Ω", "1 kΩ", "10 kΩ"]
		var idx := vals.find(comp["value"])
		comp["value"] = vals[(idx + 1) % vals.size()]
	elif comp["type"] == "potentiometer":
		var vals := ["1 kΩ", "5 kΩ", "10 kΩ", "50 kΩ", "100 kΩ"]
		var idx := vals.find(comp["value"])
		comp["value"] = vals[(idx + 1) % vals.size()]
	elif comp["type"] == "battery":
		var vals := ["5V", "9V", "12V"]
		var idx := vals.find(comp["value"])
		comp["value"] = vals[(idx + 1) % vals.size()]
	elif comp["type"] == "led":
		var cols := [["red", "Rojo"], ["green", "Verde"], ["blue", "Azul"], ["yellow", "Amarillo"]]
		var curr_c: String = comp["meta"].get("led_color", "red")
		var next_idx := 0
		for i in range(cols.size()):
			if cols[i][0] == curr_c:
				next_idx = (i + 1) % cols.size()
				break
		comp["meta"]["led_color"] = cols[next_idx][0]
		comp["value"] = cols[next_idx][1]
	_update_prop_button()
	proto_view.refresh_evaluation()
	sch_view.refresh_evaluation()
	_record_history_snapshot()


func _on_sch_to_proto_pressed() -> void:
	circuit.rebuild_nets_from_schematic()
	CircuitConverter.schematic_to_proto(circuit)
	proto_view.set_circuit(circuit)
	sch_view.set_circuit(circuit)
	_record_history_snapshot()
	_refresh_status_bars()
	if current_view_mode == "sch":
		_set_view_mode("dual")
	dialogue_box.say("[happy]¡Convertido de [b]Esquemático ➔ Protoboard[/b]! Los nodos compartidos se agruparon en columnas de 5 pines y se enrutaron con jumpers a 90°.", false)
	_check_feedback(false)


func _on_proto_to_sch_pressed() -> void:
	circuit.rebuild_nets_from_proto()
	CircuitConverter.proto_to_schematic(circuit)
	proto_view.set_circuit(circuit)
	sch_view.set_circuit(circuit)
	_record_history_snapshot()
	_refresh_status_bars()
	if current_view_mode == "proto":
		_set_view_mode("dual")
	dialogue_box.say("[happy]¡Convertido de [b]Protoboard ➔ Esquemático[/b]! La fuente queda a la izquierda, VCC arriba, GND abajo y el flujo de izquierda a derecha.", false)
	_check_feedback(false)


func _on_example_pressed() -> void:
	if lesson_mgr.current_lesson == LessonManager.LessonId.SANDBOX:
		var presets := ["lesson2_led", "lesson3_series", "lesson4_parallel", "sandbox_7seg"]
		var names := ["LED Simple", "Resistencias en Serie", "Resistencias en Paralelo", "Display 7-Segmentos"]
		var pname: String = presets[_sandbox_preset_idx % presets.size()]
		var label: String = names[_sandbox_preset_idx % names.size()]
		_sandbox_preset_idx += 1
		circuit = CircuitData.build_preset(pname)
		CircuitConverter.schematic_to_proto(circuit)
		proto_view.set_circuit(circuit)
		sch_view.set_circuit(circuit)
		_record_history_snapshot()
		_refresh_status_bars()
		dialogue_box.say("[happy]Preset cargado: [b]%s[/b]. ¡Explora los buses iluminados o edítalo libremente!" % label, false)
	else:
		circuit = lesson_mgr.get_example_preset_for_lesson()
		proto_view.set_circuit(circuit)
		sch_view.set_circuit(circuit)
		_record_history_snapshot()
		_refresh_status_bars()
		_check_feedback(true)


func _on_clear_pressed() -> void:
	circuit = CircuitData.new()
	selected_comp_id = ""
	proto_view.selected_comp_id = ""
	sch_view.selected_comp_id = ""
	proto_view.selected_bus = ""
	proto_view.selected_hole = ""
	proto_view.set_circuit(circuit)
	sch_view.set_circuit(circuit)
	_record_history_snapshot()
	_update_prop_button()
	_refresh_status_bars()
	dialogue_box.say("[neutral]Mesa de trabajo limpia. ¡Coloca nuevos componentes cuando quieras!", false)


func _on_verify_pressed() -> void:
	_check_feedback(true)


func _on_proto_hole_hovered(hole_id: String, bus_id: String, net_id: String) -> void:
	if hole_id.is_empty():
		_refresh_status_bars()
		return
	var lbl := ProtoLayout.format_hole_label(hole_id)
	var net_txt := (" | Nodo: %s" % net_id) if not net_id.is_empty() else (" | Bus: %s" % bus_id)
	proto_status.text = "%s%s" % [lbl, net_txt]


func _on_proto_hole_clicked(hole_id: String, bus_id: String, net_id: String) -> void:
	var res := lesson_mgr.on_proto_hole_clicked(hole_id, bus_id, net_id)
	if res.is_empty():
		return
	if res.has("show_internal_bars"):
		proto_view.show_internal_bars = res["show_internal_bars"]
		proto_view.queue_redraw()
	if res.has("dialogue"):
		dialogue_box.say(res["dialogue"], false)
	if res.get("completed", false):
		_play_success()


func _on_sch_pin_hovered(comp_id: String, pin_id: String, net_id: String) -> void:
	if comp_id.is_empty():
		_refresh_status_bars()
		return
	var net_txt := (" | Nodo: %s" % net_id) if not net_id.is_empty() else ""
	sch_status.text = "Pin %s.%s%s" % [comp_id, pin_id, net_txt]


func _on_proto_modified() -> void:
	CircuitConverter.proto_to_schematic(circuit)
	sch_view.set_circuit(circuit)
	proto_view.refresh_evaluation()
	_record_history_snapshot()
	_refresh_analog_bar_visibility()
	_refresh_status_bars()
	_check_feedback(false)


func _on_sch_modified() -> void:
	CircuitConverter.schematic_to_proto(circuit)
	proto_view.set_circuit(circuit)
	sch_view.refresh_evaluation()
	_record_history_snapshot()
	_refresh_analog_bar_visibility()
	_refresh_status_bars()
	_check_feedback(false)


func _check_feedback(explicit: bool) -> void:
	var fb := lesson_mgr.evaluate_circuit_feedback(circuit, explicit)
	if fb.is_empty():
		return
	if fb.has("dialogue"):
		dialogue_box.say(fb["dialogue"], false)
	var st: String = fb.get("status", "")
	if st == "ok" and fb.get("completed", false):
		_play_success()
	elif st == "error" or st == "warn":
		_play_error()


func _refresh_status_bars() -> void:
	var ev := circuit.evaluate_topology()
	if ev["short_circuit"]:
		proto_status.text = "⚠ CORTOCIRCUITO (VCC = GND)"
		sch_status.text = "⚠ CORTOCIRCUITO (VCC = GND)"
		return
	var lit_count: int = ev["lit_leds"].size()
	var seg_count := 0
	for cid in ev["lit_segments"]:
		seg_count += ev["lit_segments"][cid].size()
	var summary := "Componentes: %d | Nodos: %d" % [circuit.components.size(), circuit.nets.size()]
	if lit_count > 0:
		summary += " | ⚡ %d LED encendido" % lit_count
	if seg_count > 0:
		summary += " | 🔢 %d seg. activos" % seg_count
	proto_status.text = summary
	sch_status.text = summary


func _play_success() -> void:
	if success_sfx and success_sfx.stream:
		success_sfx.play()


func _play_error() -> void:
	if error_sfx and error_sfx.stream:
		error_sfx.play()


# --- Exportar / Importar Circuitos Kirk (.krk) ---
func _on_export_krk_pressed() -> void:
	var default_dir := CircuitIO.get_default_circuits_dir()
	var default_name := "mi_circuito%s" % CircuitIO.EXTENSION
	if CircuitIO.supports_native_file_dialog():
		var filters := PackedStringArray(["*.krk;Circuito Kirk (.krk)"])
		var err := DisplayServer.file_dialog_show(
			"Exportar circuito Kirk (.krk)",
			default_dir,
			default_name,
			false,
			DisplayServer.FILE_DIALOG_MODE_SAVE_FILE,
			filters,
			_on_native_export_selected
		)
		if err == OK:
			return
	_open_fallback_export_dialog()


func _on_import_krk_pressed() -> void:
	var default_dir := CircuitIO.get_default_circuits_dir()
	if CircuitIO.supports_native_file_dialog():
		var is_android := (OS.get_name() == "Android")
		var filters := PackedStringArray(["*.*;Circuito Kirk (.krk)"]) if is_android else PackedStringArray(["*.krk;Circuito Kirk (.krk)"])
		var err := DisplayServer.file_dialog_show(
			"Importar circuito Kirk (.krk)",
			default_dir,
			"",
			false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
			filters,
			_on_native_import_selected
		)
		if err == OK:
			return
	_open_fallback_import_dialog()


func _on_native_export_selected(status: bool, selected_paths: PackedStringArray, _filter_idx: int) -> void:
	if not status or selected_paths.is_empty():
		return
	call_deferred("_finish_export_krk", selected_paths[0])


func _on_native_import_selected(status: bool, selected_paths: PackedStringArray, _filter_idx: int) -> void:
	if not status or selected_paths.is_empty():
		return
	call_deferred("_finish_import_krk", selected_paths[0])


func _finish_export_krk(path: String) -> void:
	var res := CircuitIO.save_to_path(circuit, path)
	if res.get("ok", false):
		var saved_path: String = res.get("path", path)
		_play_success()
		dialogue_box.say("[happy]¡Circuito exportado como [b]%s[/b]! Guardado en: %s" % [saved_path.get_file(), saved_path], false)
	else:
		_play_error()
		dialogue_box.say("[sad]No se pudo exportar el circuito: %s" % res.get("error", "Error desconocido."), false)


func _finish_import_krk(path: String) -> void:
	if not path.begins_with("content://") and not path.to_lower().ends_with(CircuitIO.EXTENSION):
		_play_error()
		dialogue_box.say("[sad]El archivo seleccionado no tiene extensión [b].krk[/b]. Selecciona un circuito Kirk válido.", false)
		return
	var res := CircuitIO.load_from_path(path)
	if not res.get("ok", false) or res.get("circuit") == null:
		_play_error()
		dialogue_box.say("[sad]Error al importar circuito .krk: %s" % res.get("error", "Archivo inválido."), false)
		return

	circuit = res["circuit"]
	selected_comp_id = ""
	proto_view.selected_comp_id = ""
	proto_view.selected_wire_idx = -1
	proto_view.wire_start_hole = ""
	sch_view.selected_comp_id = ""
	sch_view.wire_start_pt = Vector2(-9999, -9999)
	proto_view.set_circuit(circuit)
	sch_view.set_circuit(circuit)
	_record_history_snapshot()
	_update_prop_button()
	_refresh_analog_bar_visibility()
	_refresh_status_bars()
	_play_success()
	var cname: String = res.get("name", path.get_file().get_basename())
	dialogue_box.say("[happy]¡Circuito [b]%s.krk[/b] importado con éxito! (%d componentes)" % [cname, circuit.components.size()], false)


func _close_fallback_io_popup() -> void:
	if _fallback_io_popup != null and is_instance_valid(_fallback_io_popup):
		_fallback_io_popup.queue_free()
		_fallback_io_popup = null


func _open_fallback_export_dialog() -> void:
	_close_fallback_io_popup()
	var win := Window.new()
	win.title = "Exportar circuito Kirk (.krk)"
	win.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	win.size = Vector2i(460, 210)
	win.transient = true
	win.exclusive = true
	win.close_requested.connect(_close_fallback_io_popup)
	add_child(win)
	_fallback_io_popup = win

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	win.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var lbl := Label.new()
	lbl.text = "Nombre del circuito (se guardará con extensión .krk):"
	vbox.add_child(lbl)

	var line := LineEdit.new()
	line.text = "mi_circuito"
	line.placeholder_text = "Ej: amplificador_741"
	line.custom_minimum_size = Vector2(0, 38)
	vbox.add_child(line)

	var dir_lbl := Label.new()
	dir_lbl.text = "Carpeta: %s" % CircuitIO.get_default_circuits_dir()
	dir_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(dir_lbl)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	vbox.add_child(hbox)

	var btn_save := Button.new()
	btn_save.text = "Guardar .krk"
	btn_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_save.custom_minimum_size = Vector2(0, 42)
	btn_save.pressed.connect(func():
		var raw_name := line.text.strip_edges()
		if raw_name.is_empty():
			raw_name = "mi_circuito"
		var full_path := CircuitIO.get_default_circuits_dir().path_join(CircuitIO.ensure_krk_extension(raw_name))
		_close_fallback_io_popup()
		_finish_export_krk(full_path)
	)
	hbox.add_child(btn_save)

	var btn_browse := Button.new()
	btn_browse.text = "Elegir ubicación..."
	btn_browse.custom_minimum_size = Vector2(0, 42)
	btn_browse.pressed.connect(func():
		_close_fallback_io_popup()
		_open_godot_file_dialog("export")
	)
	hbox.add_child(btn_browse)

	var btn_cancel := Button.new()
	btn_cancel.text = "Cancelar"
	btn_cancel.custom_minimum_size = Vector2(0, 42)
	btn_cancel.pressed.connect(_close_fallback_io_popup)
	hbox.add_child(btn_cancel)


func _open_fallback_import_dialog() -> void:
	_close_fallback_io_popup()
	var win := Window.new()
	win.title = "Importar circuito Kirk (.krk)"
	win.initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	win.size = Vector2i(480, 340)
	win.transient = true
	win.exclusive = true
	win.close_requested.connect(_close_fallback_io_popup)
	add_child(win)
	_fallback_io_popup = win

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	win.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var lbl := Label.new()
	lbl.text = "Circuitos .krk encontrados:"
	vbox.add_child(lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var list_box := VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(list_box)

	var files := CircuitIO.list_local_krk_files()
	if files.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No se encontraron archivos .krk en Documentos/Circuitea2.\nUsa 'Explorar...' para buscar en tu dispositivo."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list_box.add_child(empty_lbl)
	else:
		for item in files:
			var fpath: String = item["path"]
			var b := Button.new()
			b.text = item["name"]
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size = Vector2(0, 42)
			b.pressed.connect(func():
				_close_fallback_io_popup()
				_finish_import_krk(fpath)
			)
			list_box.add_child(b)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	vbox.add_child(hbox)

	var btn_browse := Button.new()
	btn_browse.text = "Explorar..."
	btn_browse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_browse.custom_minimum_size = Vector2(0, 42)
	btn_browse.pressed.connect(func():
		_close_fallback_io_popup()
		_open_godot_file_dialog("import")
	)
	hbox.add_child(btn_browse)

	var btn_cancel := Button.new()
	btn_cancel.text = "Cancelar"
	btn_cancel.custom_minimum_size = Vector2(0, 42)
	btn_cancel.pressed.connect(_close_fallback_io_popup)
	hbox.add_child(btn_cancel)


func _open_godot_file_dialog(mode: String) -> void:
	if _fallback_file_dialog == null or not is_instance_valid(_fallback_file_dialog):
		_fallback_file_dialog = FileDialog.new()
		_fallback_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_fallback_file_dialog.use_native_dialog = true
		_fallback_file_dialog.file_selected.connect(func(path: String):
			if _fallback_fd_mode == "export":
				_finish_export_krk(path)
			elif _fallback_fd_mode == "import":
				_finish_import_krk(path)
		)
		add_child(_fallback_file_dialog)
	_fallback_fd_mode = mode
	_fallback_file_dialog.current_dir = CircuitIO.get_default_circuits_dir()
	_fallback_file_dialog.filters = PackedStringArray(["*.krk ; Circuito Kirk (.krk)"])
	if mode == "export":
		_fallback_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_fallback_file_dialog.title = "Exportar circuito Kirk (.krk)"
		_fallback_file_dialog.current_file = "mi_circuito.krk"
	else:
		_fallback_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_fallback_file_dialog.title = "Importar circuito Kirk (.krk)"
		_fallback_file_dialog.current_file = ""
	_fallback_file_dialog.popup_centered_ratio(0.75)
