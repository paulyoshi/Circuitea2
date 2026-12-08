extends Control

const ComponentIcons = preload("res://scripts/core/component_icons.gd")
const CircuitIO = preload("res://scripts/core/circuit_io.gd")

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
var _btn_toggle_fiechan: Button = null
var btn_pot: Button = null
var btn_gnd: Button = null
var btn_lm324: Button = null
var btn_lm741: Button = null
var btn_diode: Button = null
var btn_capacitor: Button = null
var btn_electrolytic: Button = null
var btn_node: Button = null
var btn_export_krk: Button = null
var btn_import_krk: Button = null
var btn_save_circuit: Button = null
var _wire_submenu: PanelContainer = null
var _resistor_submenu: PanelContainer = null
var _res_title_label: Label = null
var _res_val_input: LineEdit = null
var _res_unit_opt: OptionButton = null
var _res_band_opts: Array[OptionButton] = []
var _res_syncing: bool = false
var _battery_submenu: PanelContainer = null
var _bat_title_lbl: Label = null
var _bat_voltage_input: LineEdit = null
var _bat_feedback_lbl: Label = null
var _bat_preset_btns: Array[Button] = []
var _bat_preset_vals: Array[String] = ["-12V", "1V", "5V", "9V", "12V"]
var active_battery_voltage: String = "5V"
var _comp_submenu: PanelContainer = null
var _node_submenu: PanelContainer = null
var _node_title_lbl: Label = null
var _node_name_input: LineEdit = null
var _node_delete_btn: Button = null
var _comp_title_lbl: Label = null
var _comp_presets_lbl: Label = null
var _comp_presets_grid: GridContainer = null
var _comp_custom_box: VBoxContainer = null
var _comp_custom_lbl: Label = null
var _comp_val_input: LineEdit = null
var _comp_unit_opt: OptionButton = null
var _comp_feedback_lbl: Label = null
var btn_back_menu: Button = null
var _circuit_name_box: HBoxContainer = null
var _circuit_name_edit: LineEdit = null
var _app_mode: String = "lessons"
var _current_saved_circuit_id: String = ""
var _auto_save_timer: Timer = null
var _fallback_io_popup: Window = null
var _fallback_file_dialog: FileDialog = null
var _fallback_fd_mode: String = ""


func _ready() -> void:
	_setup_menu_and_circuit_header()
	_setup_undo_redo_buttons()
	_setup_sandbox_components_and_icons()
	_setup_krk_io_controls()
	_setup_voltmeter_controls()
	_setup_contextual_submenus()
	_apply_notebook_theme()
	_setup_android_friendly_ui()
	_connect_signals()
	_setup_bgm()
	_sync_squiggle_button()
	_setup_auto_save()
	_apply_launch_mode()
	call_deferred("_on_viewport_size_changed")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		_flush_auto_save()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _fallback_io_popup != null and _fallback_io_popup.visible:
			_close_fallback_io_popup()
			return
		for sm in [_wire_submenu, _resistor_submenu, _battery_submenu, _comp_submenu]:
			if sm != null and sm.visible:
				_hide_all_submenus()
				return
		_flush_auto_save()
		AppState.transition_to_scene("res://scenes/main_menu.tscn")


func _setup_sandbox_components_and_icons() -> void:
	var tool_row := $RootVBox/ToolBar/ToolRow
	if not tool_row:
		return

	# Add Potentiometer, LM324, and LM741 buttons before BtnDelete
	var del_btn: Button = tool_buttons["delete"]
	var del_idx: int = del_btn.get_index()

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

	btn_diode = Button.new()
	btn_diode.name = "BtnDiode"
	btn_diode.toggle_mode = true
	btn_diode.text = "Diodo"
	btn_diode.tooltip_text = "Diodo rectificador / de señal (1N4148 / 1N4007)"
	tool_row.add_child(btn_diode)
	tool_row.move_child(btn_diode, del_idx + 3)
	tool_buttons["diode"] = btn_diode

	btn_capacitor = Button.new()
	btn_capacitor.name = "BtnCapacitor"
	btn_capacitor.toggle_mode = true
	btn_capacitor.text = "Cap."
	btn_capacitor.tooltip_text = "Capacitor cerámico (no polarizado)"
	tool_row.add_child(btn_capacitor)
	tool_row.move_child(btn_capacitor, del_idx + 4)
	tool_buttons["capacitor"] = btn_capacitor

	btn_electrolytic = Button.new()
	btn_electrolytic.name = "BtnElectrolytic"
	btn_electrolytic.toggle_mode = true
	btn_electrolytic.text = "Cap. Elec."
	btn_electrolytic.tooltip_text = "Capacitor electrolítico (polarizado + / -)"
	tool_row.add_child(btn_electrolytic)
	tool_row.move_child(btn_electrolytic, del_idx + 5)
	tool_buttons["electrolytic_cap"] = btn_electrolytic

	btn_node = Button.new()
	btn_node.name = "BtnNode"
	btn_node.toggle_mode = true
	btn_node.text = "Nodo"
	btn_node.tooltip_text = "Añadir nodo con nombre al esquemático"
	tool_row.add_child(btn_node)
	tool_row.move_child(btn_node, del_idx + 6)
	tool_buttons["node"] = btn_node

	btn_gnd = Button.new()
	btn_gnd.name = "BtnGND"
	btn_gnd.toggle_mode = true
	btn_gnd.text = "GND"
	btn_gnd.tooltip_text = "Símbolo de Tierra / GND (0V)"
	tool_row.add_child(btn_gnd)
	tool_row.move_child(btn_gnd, del_idx + 6)
	tool_buttons["gnd"] = btn_gnd

	# Compact labels + crisp icons for every component & tool in the top toolbar
	var labels := {
		"select": "Selec.",
		"wire": "Cable",
		"battery": "Fuente",
		"gnd": "GND",
		"resistor": "Res.",
		"led": "LED",
		"diode": "Diodo",
		"capacitor": "Cap.",
		"electrolytic_cap": "Cap.E",
		"seven_seg": "7-Seg",
		"potentiometer": "Pot.",
		"lm324": "LM324",
		"lm741": "LM741",
		"node": "Nodo",
		"delete": "Borrar",
	}
	var tooltips := {
		"select": "Seleccionar / Arrastrar componentes",
		"wire": "Dibujar cable / jumper",
		"battery": "Fuente de alimentación (-12V / 1V / 5V / 9V / 12V / voltaje libre)",
		"gnd": "Símbolo de Tierra / GND (0V)",
		"resistor": "Resistencia",
		"led": "Diodo LED",
		"diode": "Diodo rectificador / de señal (1N4148 / 1N4007)",
		"capacitor": "Capacitor cerámico (no polarizado)",
		"electrolytic_cap": "Capacitor electrolítico (polarizado + / -)",
		"seven_seg": "Display 7 Segmentos (5161AS)",
		"potentiometer": "Potenciómetro ajustable",
		"lm324": "Amplificador Operacional LM324 (DIP-14)",
		"lm741": "Amplificador Operacional LM741 (DIP-8)",
		"node": "Añadir o renombrar nodo en el esquemático",
		"delete": "Borrar componente o cable",
	}
	var font_ref: Font = tool_buttons["select"].get_theme_font("font")
	for k in tool_buttons:
		var b: Button = tool_buttons[k]
		b.icon = ComponentIcons.get_icon(k, 18)
		b.text = labels.get(k, b.text)
		b.tooltip_text = tooltips.get(k, b.tooltip_text)
		b.expand_icon = false
		if font_ref != null:
			b.add_theme_font_override("font", font_ref)
		b.add_theme_font_size_override("font_size", 14)


func _setup_menu_and_circuit_header() -> void:
	var top_bar := $RootVBox/TopBar
	if not top_bar:
		return

	btn_back_menu = Button.new()
	btn_back_menu.name = "BtnBackMenu"
	btn_back_menu.text = "← Menú"
	btn_back_menu.tooltip_text = "Volver al menú principal"
	btn_back_menu.pressed.connect(func():
		_flush_auto_save()
		AppState.transition_to_scene("res://scenes/main_menu.tscn")
	)
	top_bar.add_child(btn_back_menu)
	top_bar.move_child(btn_back_menu, 0)

	_circuit_name_box = HBoxContainer.new()
	_circuit_name_box.name = "CircuitNameBox"
	_circuit_name_box.add_theme_constant_override("separation", 8)
	_circuit_name_box.visible = false
	top_bar.add_child(_circuit_name_box)
	top_bar.move_child(_circuit_name_box, 1)

	var name_lbl := Label.new()
	name_lbl.text = "Circuito:"
	_circuit_name_box.add_child(name_lbl)

	_circuit_name_edit = LineEdit.new()
	_circuit_name_edit.name = "CircuitNameEdit"
	_circuit_name_edit.placeholder_text = "Nombre del circuito (.krk)"
	_circuit_name_edit.text = "Nuevo Circuito"
	_circuit_name_edit.custom_minimum_size = Vector2(220, 30)
	_circuit_name_edit.text_changed.connect(func(_new_text: String):
		_schedule_auto_save()
	)
	_circuit_name_edit.text_submitted.connect(func(_new_text: String):
		_flush_auto_save()
	)
	_circuit_name_edit.focus_exited.connect(_flush_auto_save)
	_circuit_name_box.add_child(_circuit_name_edit)

	var view_row := $RootVBox/TopBar/ViewRow
	if view_row != null and dialogue_box != null:
		_btn_toggle_fiechan = Button.new()
		_btn_toggle_fiechan.name = "BtnToggleFiechan"
		_btn_toggle_fiechan.text = "Fie-chan"
		_btn_toggle_fiechan.tooltip_text = "Mostrar u ocultar a Fie-chan"
		_btn_toggle_fiechan.toggle_mode = true
		_btn_toggle_fiechan.button_pressed = dialogue_box.visible
		_btn_toggle_fiechan.toggled.connect(func(on: bool):
			dialogue_box.visible = on
		)
		view_row.add_child(_btn_toggle_fiechan)
		dialogue_box.visibility_changed.connect(func():
			if _btn_toggle_fiechan != null:
				_btn_toggle_fiechan.set_pressed_no_signal(dialogue_box.visible)
			_update_workspace_bottom_offset()
		)
		_update_workspace_bottom_offset()


func _update_workspace_bottom_offset() -> void:
	var root_vbox := get_node_or_null("RootVBox") as Control
	if root_vbox != null and dialogue_box != null:
		var safe := _get_safe_area_insets()
		var dlg_h: float = dialogue_box.size.y if dialogue_box.size.y > 0.0 else 174.0
		root_vbox.offset_bottom = -(dlg_h + 10.0 + safe.w) if dialogue_box.visible else -(8.0 + safe.w)


func _sync_squiggle_button() -> void:
	if has_node("/root/AppState") and btn_squiggle != null:
		btn_squiggle.set_pressed_no_signal(get_node("/root/AppState").squiggle_enabled)


func _apply_launch_mode() -> void:
	var mode := "lessons"
	var lesson_id: int = LessonManager.LessonId.LESSON_1_ANATOMY
	var preset_key := ""
	var user_id := ""
	var user_name := "Nuevo Circuito"

	if has_node("/root/AppState"):
		var app = get_node("/root/AppState")
		mode = app.launch_mode
		lesson_id = app.launch_lesson_id
		preset_key = app.launch_preset_key
		user_id = app.launch_user_circuit_id
		user_name = app.launch_user_circuit_name

	_app_mode = mode
	_current_saved_circuit_id = user_id

	var lesson_row := $RootVBox/TopBar/LessonRow
	if mode == "lessons":
		if lesson_row != null:
			lesson_row.visible = true
		if _circuit_name_box != null:
			_circuit_name_box.visible = false
		if btn_save_circuit != null:
			btn_save_circuit.visible = false
		if btn_export_krk != null:
			btn_export_krk.visible = false
		if btn_import_krk != null:
			btn_import_krk.visible = false
		# En el modo Iniciar (Lecciones), ocultamos Sandbox y los circuitos integrados (L5/L6)
		for i in range(lesson_buttons.size()):
			var b: Button = lesson_buttons[i]
			b.visible = (i <= LessonManager.LessonId.LESSON_4_PARALLEL)
		_load_lesson(lesson_id)
		return

	# Modos de Circuitos (Nuevo, Guardado, o Integrado)
	if lesson_row != null:
		lesson_row.visible = false
	if _circuit_name_box != null:
		_circuit_name_box.visible = true
	if btn_save_circuit != null:
		btn_save_circuit.visible = true
	if btn_export_krk != null:
		btn_export_krk.visible = true
	if btn_import_krk != null:
		btn_import_krk.visible = true

	match mode:
		"circuit_preset":
			if _circuit_name_edit != null:
				_circuit_name_edit.text = user_name if not user_name.is_empty() else "Circuito Integrado"
			if preset_key == "voltmeter":
				_load_lesson(LessonManager.LessonId.LESSON_5_VOLTMETER)
			elif preset_key == "func_gen":
				_load_lesson(LessonManager.LessonId.LESSON_6_FUNC_GEN)
			else:
				_load_lesson(LessonManager.LessonId.SANDBOX)
		"circuit_user":
			_load_lesson(LessonManager.LessonId.SANDBOX)
			if _circuit_name_edit != null:
				_circuit_name_edit.text = user_name if not user_name.is_empty() else "Mi Circuito"
			if has_node("/root/AppState") and not user_id.is_empty():
				var res: Dictionary = get_node("/root/AppState").load_user_circuit(user_id)
				if res.get("ok", false) and res.get("circuit") != null:
					circuit = res["circuit"]
					proto_view.set_circuit(circuit)
					sch_view.set_circuit(circuit)
					_reset_history()
					_refresh_analog_bar_visibility()
					_refresh_status_bars()
					dialogue_box.show_lines(["[happy]Circuito [b]%s.krk[/b] cargado. Edítalo libremente y pulsa [b]Guardar cambios[/b] o [b]Exportar .krk[/b]." % _circuit_name_edit.text], false)
		"circuit_autosave":
			_load_lesson(LessonManager.LessonId.SANDBOX)
			if has_node("/root/AppState"):
				var res: Dictionary = get_node("/root/AppState").load_autosave_circuit()
				if res.get("ok", false) and res.get("circuit") != null:
					circuit = res["circuit"]
					var loaded_name := str(res.get("name", "")).strip_edges()
					if _circuit_name_edit != null:
						_circuit_name_edit.text = loaded_name if not loaded_name.is_empty() else "Nuevo Circuito"
					proto_view.set_circuit(circuit)
					sch_view.set_circuit(circuit)
					_reset_history()
					_refresh_analog_bar_visibility()
					_refresh_status_bars()
					dialogue_box.show_lines(["[happy]¡Circuito auto-guardado restaurado! Puedes seguir trabajando y pulsar [b]Guardar[/b] para añadirlo al carrusel."], false)
		_:
			# circuit_new -> Sandbox con protoboard vacía
			_load_lesson(LessonManager.LessonId.SANDBOX)
			if _circuit_name_edit != null:
				_circuit_name_edit.text = "Nuevo Circuito"
			_set_view_mode("proto")
			dialogue_box.show_lines(["[happy]¡Protoboard vacía lista en modo [b]Sandbox[/b]! Ponle un nombre arriba, arma tu circuito y guárdalo o expórtalo como [b].krk[/b]."], false)


func _setup_krk_io_controls() -> void:
	var action_row := $RootVBox/ToolBar/ActionRow
	if not action_row:
		return
	var font_ref: Font = btn_clear.get_theme_font("font")

	btn_save_circuit = Button.new()
	btn_save_circuit.name = "BtnSaveCircuit"
	btn_save_circuit.text = "Guardar cambios"
	btn_save_circuit.tooltip_text = "Guardar circuito en la galería del juego (.krk) (Ctrl+S)"
	if font_ref != null:
		btn_save_circuit.add_theme_font_override("font", font_ref)
	btn_save_circuit.add_theme_font_size_override("font_size", 14)
	btn_save_circuit.pressed.connect(_on_save_circuit_pressed)
	btn_save_circuit.visible = false
	action_row.add_child(btn_save_circuit)

	btn_export_krk = Button.new()
	btn_export_krk.name = "BtnExportKrk"
	btn_export_krk.text = "Exportar .krk"
	btn_export_krk.icon = ComponentIcons.get_icon("export_krk", 16)
	btn_export_krk.tooltip_text = "Exportar circuito en formato Kirk (.krk)"
	if font_ref != null:
		btn_export_krk.add_theme_font_override("font", font_ref)
	btn_export_krk.add_theme_font_size_override("font_size", 14)
	btn_export_krk.pressed.connect(_on_export_krk_pressed)
	action_row.add_child(btn_export_krk)

	btn_import_krk = Button.new()
	btn_import_krk.name = "BtnImportKrk"
	btn_import_krk.text = "Importar .krk"
	btn_import_krk.icon = ComponentIcons.get_icon("import_krk", 16)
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
		btn_v.text = "L5: Voltímetro"
		btn_v.tooltip_text = "Lección 5: Voltímetro de Barras de 10 LEDs (3×LM324)"
		btn_v.toggle_mode = true
		lesson_row.add_child(btn_v)
		lesson_buttons.append(btn_v)

		var btn_g := Button.new()
		btn_g.name = "BtnL6"
		btn_g.text = "L6: Generador"
		btn_g.tooltip_text = "Lección 6: Generador de Funciones (1×LM324)"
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
		var info := proto_view.advance_and_mark_current_guide_item()
		if not info.get("marked", false) and not info.get("info", "").is_empty():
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
	_auto_save_free_circuit()


func _unhandled_key_input(event: InputEvent) -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		return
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
				if _app_mode != "lessons":
					_on_save_circuit_pressed()
					get_viewport().set_input_as_handled()
			elif event.keycode == KEY_O:
				if _app_mode != "lessons":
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
	if has_node("/root/AppState"):
		get_node("/root/AppState").ensure_bgm_playing()
		if bgm_music and bgm_music.playing:
			bgm_music.stop()
		return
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
	var is_touch := _is_touch_ui()
	var font_sz: int = 16 if is_touch else 14
	var t := Theme.new()
	var ui_font: Font = preload("res://assets/fonts/PatrickHand-Regular.ttf")
	t.default_font = ui_font
	t.default_font_size = font_sz

	var sb_normal := StyleBoxFlat.new()
	sb_normal.bg_color = Color(1, 1, 1, 0.98)
	sb_normal.set_border_width_all(2)
	sb_normal.border_color = CircuitData.COLOR_INK
	sb_normal.set_corner_radius_all(8 if is_touch else 6)
	sb_normal.content_margin_left = 12 if is_touch else 7
	sb_normal.content_margin_right = 12 if is_touch else 7
	sb_normal.content_margin_top = 7 if is_touch else 3
	sb_normal.content_margin_bottom = 7 if is_touch else 3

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
	t.set_font("font", "Button", ui_font)
	t.set_font_size("font_size", "Button", font_sz)
	t.set_color("font_color", "Button", CircuitData.COLOR_INK)
	t.set_color("font_hover_color", "Button", CircuitData.COLOR_INK)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.58, 0.64))
	t.set_font("font", "Label", ui_font)
	t.set_font_size("font_size", "Label", font_sz)
	t.set_color("font_color", "Label", CircuitData.COLOR_INK)
	t.set_font("font", "LineEdit", ui_font)
	t.set_font_size("font_size", "LineEdit", font_sz)
	t.set_font("font", "OptionButton", ui_font)
	t.set_font_size("font_size", "OptionButton", font_sz)
	theme = t


func _is_touch_ui() -> bool:
	return OS.get_name() == "Android" or DisplayServer.is_touchscreen_available()


func _get_safe_area_insets() -> Vector4:
	# Returns Vector4(left, top, right, bottom) in viewport coordinates.
	if OS.get_name() != "Android":
		return Vector4.ZERO
	var safe_px := DisplayServer.get_display_safe_area()
	var screen_px := DisplayServer.screen_get_size()
	var vp_size := get_viewport_rect().size
	if screen_px.x <= 0 or screen_px.y <= 0 or vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return Vector4.ZERO
	var sx: float = vp_size.x / float(screen_px.x)
	var sy: float = vp_size.y / float(screen_px.y)
	var left: float = maxf(0.0, float(safe_px.position.x) * sx)
	var top: float = maxf(0.0, float(safe_px.position.y) * sy)
	var right: float = maxf(0.0, float(screen_px.x - (safe_px.position.x + safe_px.size.x)) * sx)
	var bottom: float = maxf(0.0, float(screen_px.y - (safe_px.position.y + safe_px.size.y)) * sy)
	return Vector4(left, top, right, bottom)


func _setup_android_friendly_ui() -> void:
	var is_touch := _is_touch_ui()
	var btn_min_h: float = 42.0 if is_touch else 0.0
	var close_min := Vector2(44, 42) if is_touch else Vector2(34, 30)

	var top_bar := get_node_or_null("RootVBox/TopBar") as Control
	var tool_bar := get_node_or_null("RootVBox/ToolBar") as Control
	var tool_row := get_node_or_null("RootVBox/ToolBar/ToolRow") as Control
	var action_row := get_node_or_null("RootVBox/ToolBar/ActionRow") as Control

	for bar in [top_bar, tool_row, action_row, _analog_bar]:
		if bar != null:
			if is_touch and bar is BoxContainer:
				(bar as BoxContainer).add_theme_constant_override("separation", 8)
			_apply_touch_targets_recursive(bar, btn_min_h, close_min)
			_wrap_bar_in_horizontal_scroll(bar, 48.0 if is_touch else 36.0)

	if is_touch and tool_bar is VBoxContainer:
		(tool_bar as VBoxContainer).add_theme_constant_override("separation", 6)

	for sm in [_wire_submenu, _resistor_submenu, _battery_submenu, _comp_submenu]:
		if sm != null:
			_apply_touch_targets_recursive(sm, 42.0 if is_touch else 32.0, close_min)

	# Use numeric virtual keyboard on Android/touch for component value inputs
	for num_input in [_res_val_input, _bat_voltage_input, _comp_val_input]:
		if num_input != null:
			num_input.virtual_keyboard_enabled = true
			num_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL

	if _vin_slider != null:
		_vin_slider.custom_minimum_size.y = 36.0 if is_touch else 24.0
	if _p1_slider != null:
		_p1_slider.custom_minimum_size.y = 36.0 if is_touch else 24.0

	if get_tree() != null and get_tree().root != null and not get_tree().root.size_changed.is_connected(_on_viewport_size_changed):
		get_tree().root.size_changed.connect(_on_viewport_size_changed)


func _wrap_bar_in_horizontal_scroll(bar: Control, min_h: float) -> void:
	if bar == null or bar.get_parent() == null or bar.get_parent() is ScrollContainer:
		return
	var parent := bar.get_parent()
	var idx := bar.get_index()
	var scroll := ScrollContainer.new()
	scroll.name = bar.name + "Scroll"
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	scroll.clip_contents = true
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, min_h)
	scroll.visible = bar.visible

	# Keep ScrollContainer visibility synced with the wrapped bar (e.g. _analog_bar)
	bar.visibility_changed.connect(func():
		scroll.visible = bar.visible
		call_deferred("_position_submenus")
	)

	parent.remove_child(bar)
	parent.add_child(scroll)
	parent.move_child(scroll, idx)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(bar)


func _apply_touch_targets_recursive(node: Node, btn_min_h: float, close_min: Vector2) -> void:
	for child in node.get_children():
		if child is Button:
			var b := child as Button
			if b.text == "×" or b.text == "✕":
				b.custom_minimum_size = Vector2(maxf(b.custom_minimum_size.x, close_min.x), maxf(b.custom_minimum_size.y, close_min.y))
			elif btn_min_h > 0.0:
				b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, btn_min_h)
		elif child is LineEdit and btn_min_h > 0.0:
			var le := child as LineEdit
			le.custom_minimum_size.y = maxf(le.custom_minimum_size.y, btn_min_h)
		_apply_touch_targets_recursive(child, btn_min_h, close_min)


func _on_viewport_size_changed() -> void:
	_apply_safe_area_margins()
	_position_submenus()


func _apply_safe_area_margins() -> void:
	var safe := _get_safe_area_insets()
	var root_vbox := get_node_or_null("RootVBox") as Control
	if root_vbox != null:
		root_vbox.offset_left = 10.0 + safe.x
		root_vbox.offset_top = 8.0 + safe.y
		root_vbox.offset_right = -(10.0 + safe.z)
	if dialogue_box != null:
		dialogue_box.offset_left = 10.0 + safe.x
		dialogue_box.offset_right = -(10.0 + safe.z)
		dialogue_box.offset_bottom = -(8.0 + safe.w)
	_update_workspace_bottom_offset()


func _position_submenus() -> void:
	var safe := _get_safe_area_insets()
	var top_y: float = 110.0 + safe.y
	var workspace := get_node_or_null("RootVBox/Workspace") as Control
	if workspace != null and workspace.global_position.y > 0.0:
		top_y = workspace.global_position.y + 6.0
	var right_x: float = -(16.0 + safe.z)
	var vp_h: float = get_viewport_rect().size.y
	var max_bottom: float = vp_h - (16.0 + safe.w)

	for sm in [_wire_submenu, _resistor_submenu, _battery_submenu, _comp_submenu]:
		if sm == null:
			continue
		sm.offset_right = right_x
		sm.offset_left = right_x - (360.0 if _is_touch_ui() else 344.0)
		sm.offset_top = top_y
		var min_h: float = sm.get_combined_minimum_size().y
		sm.offset_bottom = minf(top_y + maxf(min_h, 120.0), max_bottom)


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
	proto_view.wire_selected.connect(_on_proto_wire_selected)
	proto_view.circuit_modified.connect(_on_proto_modified)
	proto_view.gui_input.connect(_on_proto_gui_input)

	sch_view.pin_hovered.connect(_on_sch_pin_hovered)
	sch_view.component_selected.connect(func(cid: String): _on_component_selected(cid, "sch"))
	sch_view.node_selected.connect(_on_sch_node_selected)
	sch_view.node_rename_requested.connect(_on_sch_node_rename_requested)
	sch_view.wire_selected.connect(_on_sch_wire_selected)
	sch_view.circuit_modified.connect(_on_sch_modified)
	sch_view.gui_input.connect(_on_sch_gui_input)


func _on_proto_gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		active_panel = "proto"


func _on_sch_gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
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
	_apply_lesson_ui_visibility(lesson_id, setup, show_analog_tools)

	_refresh_analog_bar_visibility(lesson_id)

	if lesson_id == LessonManager.LessonId.SANDBOX:
		btn_example.text = "Cargar Preset"
	else:
		btn_example.text = "Auto-Ejemplo"

	var in_lesson := (_app_mode == "lessons" and lesson_id <= LessonManager.LessonId.LESSON_4_PARALLEL)
	dialogue_box.set_can_hide(not in_lesson)
	if _btn_toggle_fiechan != null:
		_btn_toggle_fiechan.visible = not in_lesson
	_update_workspace_bottom_offset()

	dialogue_box.show_lines(setup["lines"], setup.get("wait_for_advance", false))


func _apply_lesson_ui_visibility(lesson_id: int, setup: Dictionary, show_analog_tools: bool) -> void:
	var tool_row := get_node_or_null("RootVBox/ToolBar/ToolRow") as Control
	if setup.has("allowed_tools"):
		var allowed: Array = setup["allowed_tools"]
		if tool_row != null:
			tool_row.visible = not allowed.is_empty()
		for k in tool_buttons:
			tool_buttons[k].visible = allowed.has(k)
	else:
		if tool_row != null:
			tool_row.visible = true
		for k in tool_buttons:
			if k in ["potentiometer", "lm324", "lm741"]:
				tool_buttons[k].visible = show_analog_tools
			else:
				tool_buttons[k].visible = true

	var is_l1 := (lesson_id == LessonManager.LessonId.LESSON_1_ANATOMY)
	for ctrl in [btn_undo, btn_redo, btn_rotate, btn_prop, btn_sch_to_proto, btn_proto_to_sch, btn_example, btn_clear]:
		if ctrl != null:
			ctrl.visible = not is_l1

	if btn_view_sch != null:
		btn_view_sch.visible = not is_l1
	if btn_view_dual != null:
		btn_view_dual.visible = not is_l1

	var show_io := (_app_mode != "lessons")
	if btn_save_circuit != null:
		btn_save_circuit.visible = show_io
	if btn_export_krk != null:
		btn_export_krk.visible = show_io
	if btn_import_krk != null:
		btn_import_krk.visible = show_io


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
	var changed := (current_tool != tool_name)
	current_tool = tool_name
	for k in tool_buttons:
		tool_buttons[k].button_pressed = (k == tool_name)
	proto_view.set_tool(tool_name)
	sch_view.set_tool(tool_name)
	var sel_type := ""
	if not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id):
		sel_type = str(circuit.components[selected_comp_id].get("type", ""))
	if tool_name == "battery":
		_open_battery_submenu(selected_comp_id if sel_type == "battery" else "")
	elif tool_name == "wire":
		_open_wire_submenu()
	elif tool_name == "resistor":
		_open_resistor_submenu(selected_comp_id if sel_type == "resistor" else "")
	elif tool_name in ["led", "capacitor", "electrolytic_cap", "potentiometer", "diode"]:
		_open_comp_submenu(selected_comp_id if sel_type == tool_name else "", tool_name)
	elif tool_name == "node":
		_open_node_submenu(sch_view.selected_node_id if sch_view else "", false)
	else:
		_hide_all_submenus()
	if has_node("/root/SketchyCursor"):
		get_node("/root/SketchyCursor").set_tool_context(tool_name)
	if changed and has_node("/root/SketchySfx"):
		get_node("/root/SketchySfx").play_ui_click()


func _on_toggle_rails_toggled(enabled: bool) -> void:
	proto_view.show_internal_bars = enabled
	proto_view.queue_redraw()
	btn_toggle_rails.text = "Ocultar Raíles" if enabled else "Ver Raíles"


func _on_squiggle_toggled(enabled: bool) -> void:
	if has_node("/root/AppState"):
		get_node("/root/AppState").set_squiggle_enabled(enabled)
	elif has_node("/root/SquiggleOverlay"):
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
	if _wire_submenu:
		_wire_submenu.visible = false
	var sel_type := ""
	if not cid.is_empty() and circuit.components.has(cid):
		sel_type = str(circuit.components[cid].get("type", ""))
	if sel_type == "resistor":
		_open_resistor_submenu(cid)
	elif sel_type == "battery":
		_open_battery_submenu(cid)
	elif sel_type in ["led", "capacitor", "electrolytic_cap", "potentiometer", "diode"]:
		_open_comp_submenu(cid)
	else:
		_hide_all_submenus()
		if _battery_submenu and current_tool == "battery":
			_open_battery_submenu("")
	proto_view.queue_redraw()
	sch_view.queue_redraw()
	_update_prop_button()


func _on_proto_wire_selected(wire_idx: int) -> void:
	if wire_idx >= 0:
		selected_comp_id = ""
		sch_view.selected_comp_id = ""
		sch_view.selected_wire_idx = -1
		_open_wire_submenu()
	else:
		if _wire_submenu and current_tool != "wire" and (sch_view == null or sch_view.selected_wire_idx == -1):
			_wire_submenu.visible = false
		elif _wire_submenu and current_tool == "wire":
			_open_wire_submenu()
	_update_prop_button()


func _on_sch_wire_selected(wire_idx: int) -> void:
	if wire_idx >= 0:
		selected_comp_id = ""
		proto_view.selected_comp_id = ""
		proto_view.selected_wire_idx = -1
		_open_wire_submenu()
	else:
		if _wire_submenu and current_tool != "wire" and (proto_view == null or proto_view.selected_wire_idx == -1):
			_wire_submenu.visible = false
		elif _wire_submenu and current_tool == "wire":
			_open_wire_submenu()
	_update_prop_button()


func _update_prop_button() -> void:
	if selected_comp_id.is_empty() or not circuit.components.has(selected_comp_id):
		if sch_view and not sch_view.selected_node_id.is_empty():
			var nd := circuit.get_sch_node(sch_view.selected_node_id)
			btn_prop.disabled = false
			btn_prop.text = "Nodo: %s" % str(nd.get("name", ""))
			return
		if (proto_view and proto_view.selected_wire_idx != -1) or (sch_view and sch_view.selected_wire_idx != -1):
			btn_prop.disabled = false
			btn_prop.text = "Color Cable"
			return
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
		"diode":
			btn_prop.disabled = false
			btn_prop.text = "Diodo: %s" % comp["value"]
		"capacitor":
			btn_prop.disabled = false
			btn_prop.text = "Cap: %s" % comp["value"]
		"electrolytic_cap":
			btn_prop.disabled = false
			btn_prop.text = "Cap.E: %s" % comp["value"]
		_:
			btn_prop.disabled = true
			btn_prop.text = "Valor / Color"


func _on_cycle_property_pressed() -> void:
	if (selected_comp_id.is_empty() or not circuit.components.has(selected_comp_id)) and sch_view and not sch_view.selected_node_id.is_empty():
		_open_node_submenu(sch_view.selected_node_id, true)
		return
	if (selected_comp_id.is_empty() or not circuit.components.has(selected_comp_id)) and proto_view and proto_view.selected_wire_idx != -1:
		if _wire_submenu:
			_wire_submenu.visible = not _wire_submenu.visible
		return
	if selected_comp_id.is_empty() or not circuit.components.has(selected_comp_id):
		return
	var comp: Dictionary = circuit.components[selected_comp_id]
	if comp["type"] == "resistor":
		if _resistor_submenu:
			if _resistor_submenu.visible:
				_resistor_submenu.visible = false
			else:
				_open_resistor_submenu(selected_comp_id)
		return
	elif comp["type"] == "battery":
		if _battery_submenu:
			if _battery_submenu.visible:
				_battery_submenu.visible = false
			else:
				_open_battery_submenu(selected_comp_id)
		return
	elif comp["type"] in ["led", "potentiometer", "diode", "capacitor", "electrolytic_cap"]:
		if _comp_submenu:
			if _comp_submenu.visible:
				_comp_submenu.visible = false
			else:
				_open_comp_submenu(selected_comp_id)
		return


func _make_swatch_icon(col: Color) -> ImageTexture:
	var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	img.fill(col)
	for x in range(14):
		img.set_pixel(x, 0, CircuitData.COLOR_INK)
		img.set_pixel(x, 13, CircuitData.COLOR_INK)
	for y in range(14):
		img.set_pixel(0, y, CircuitData.COLOR_INK)
		img.set_pixel(13, y, CircuitData.COLOR_INK)
	return ImageTexture.create_from_image(img)


func _make_submenu_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.99, 0.98, 0.94, 0.97)
	sb.border_color = CircuitData.COLOR_INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(0.10, 0.12, 0.18, 0.22)
	sb.shadow_size = 6
	return sb


func _setup_contextual_submenus() -> void:
	# 1) Wire Color & Route Submenu
	_wire_submenu = PanelContainer.new()
	_wire_submenu.name = "WireColorSubmenu"
	_wire_submenu.visible = false
	_wire_submenu.add_theme_stylebox_override("panel", _make_submenu_style())
	add_child(_wire_submenu)
	_wire_submenu.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_wire_submenu.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_wire_submenu.offset_left = -360
	_wire_submenu.offset_right = -16
	_wire_submenu.offset_top = 104
	_wire_submenu.offset_bottom = 224

	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 6)
	_wire_submenu.add_child(wv)

	var whdr := HBoxContainer.new()
	wv.add_child(whdr)
	var wtitle := Label.new()
	wtitle.name = "WireTitle"
	wtitle.text = "Cable seleccionado"
	wtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	whdr.add_child(wtitle)
	var wclose := Button.new()
	wclose.text = "×"
	wclose.pressed.connect(func(): _wire_submenu.visible = false)
	whdr.add_child(wclose)

	var wgrid := GridContainer.new()
	wgrid.columns = 4
	wgrid.add_theme_constant_override("h_separation", 6)
	wgrid.add_theme_constant_override("v_separation", 6)
	wv.add_child(wgrid)

	var wire_palette := [
		["Rojo", Color(0.90, 0.22, 0.27, 1.0)],
		["Azul", Color(0.22, 0.71, 1.0, 1.0)],
		["Verde", Color(0.16, 0.70, 0.35, 1.0)],
		["Amar.", Color(0.95, 0.80, 0.13, 1.0)],
		["Naran.", Color(0.95, 0.48, 0.10, 1.0)],
		["Morado", Color(0.61, 0.36, 0.90, 1.0)],
		["Negro", Color(0.15, 0.17, 0.22, 1.0)],
		["Blanco", Color(0.91, 0.93, 0.95, 1.0)],
	]
	for item in wire_palette:
		var b := Button.new()
		b.text = item[0]
		b.icon = _make_swatch_icon(item[1])
		var col: Color = item[1]
		b.pressed.connect(func():
			if proto_view:
				proto_view.wire_color = col
				proto_view.queue_redraw()
			if sch_view:
				sch_view.wire_color = col
				sch_view.queue_redraw()
			if sch_view and sch_view.selected_wire_idx != -1:
				sch_view.set_selected_wire_color(col)
				_record_history_snapshot()
			elif proto_view and proto_view.selected_wire_idx != -1:
				proto_view.set_selected_wire_color(col)
				_record_history_snapshot()
		)
		wgrid.add_child(b)

	var wactions := HBoxContainer.new()
	wactions.add_theme_constant_override("separation", 6)
	wv.add_child(wactions)
	var btn_simplify := Button.new()
	btn_simplify.name = "BtnSimplify"
	btn_simplify.text = "Simplificar ruta"
	btn_simplify.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_simplify.tooltip_text = "Reinicia el cable a la ruta óptima sin tapar puntos"
	btn_simplify.pressed.connect(func():
		if sch_view and sch_view.selected_wire_idx != -1:
			sch_view.simplify_selected_wire()
		else:
			proto_view.simplify_selected_wire()
		_record_history_snapshot()
	)
	wactions.add_child(btn_simplify)

	# 2) Resistor Value + Unit + Color Bands Submenu
	_resistor_submenu = PanelContainer.new()
	_resistor_submenu.name = "ResistorSubmenu"
	_resistor_submenu.visible = false
	_resistor_submenu.add_theme_stylebox_override("panel", _make_submenu_style())
	add_child(_resistor_submenu)
	_resistor_submenu.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_resistor_submenu.offset_left = -360
	_resistor_submenu.offset_right = -16
	_resistor_submenu.offset_top = 104
	_resistor_submenu.offset_bottom = 330

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	_resistor_submenu.add_child(rv)

	var rhdr := HBoxContainer.new()
	rv.add_child(rhdr)
	_res_title_label = Label.new()
	_res_title_label.text = "Resistencia"
	_res_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rhdr.add_child(_res_title_label)
	var rclose := Button.new()
	rclose.text = "×"
	rclose.pressed.connect(func(): _resistor_submenu.visible = false)
	rhdr.add_child(rclose)

	var rval_row := HBoxContainer.new()
	rval_row.add_theme_constant_override("separation", 6)
	rv.add_child(rval_row)

	_res_val_input = LineEdit.new()
	_res_val_input.placeholder_text = "Ej. 220"
	_res_val_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_val_input.text_submitted.connect(func(_t: String): _apply_resistor_value_from_ui())
	rval_row.add_child(_res_val_input)

	_res_unit_opt = OptionButton.new()
	for u in ["µΩ", "mΩ", "Ω", "kΩ", "MΩ", "GΩ"]:
		_res_unit_opt.add_item(u)
	_res_unit_opt.selected = 2
	_res_unit_opt.item_selected.connect(func(_idx: int): _apply_resistor_value_from_ui())
	rval_row.add_child(_res_unit_opt)

	var btn_apply_res := Button.new()
	btn_apply_res.text = "Aplicar"
	btn_apply_res.pressed.connect(_apply_resistor_value_from_ui)
	rval_row.add_child(btn_apply_res)

	var lbl_bands := Label.new()
	lbl_bands.text = "O elige las barras de colores:"
	rv.add_child(lbl_bands)

	var bgrid := GridContainer.new()
	bgrid.columns = 2
	bgrid.add_theme_constant_override("h_separation", 8)
	bgrid.add_theme_constant_override("v_separation", 4)
	rv.add_child(bgrid)

	_res_band_opts.clear()
	var band_labels := ["Banda 1:", "Banda 2:", "Multiplicador:", "Tolerancia:"]
	for bi in range(4):
		var bl := Label.new()
		bl.text = band_labels[bi]
		bgrid.add_child(bl)

		var opt := OptionButton.new()
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if bi < 2:
			for di in range(CircuitData.RESISTOR_DIGIT_NAMES.size()):
				opt.add_icon_item(_make_swatch_icon(CircuitData.RESISTOR_DIGIT_COLORS[di]), CircuitData.RESISTOR_DIGIT_NAMES[di])
		elif bi == 2:
			for mi in range(CircuitData.RESISTOR_MULT_ITEMS.size()):
				var item: Dictionary = CircuitData.RESISTOR_MULT_ITEMS[mi]
				opt.add_icon_item(_make_swatch_icon(item["color"]), item["name"])
		else:
			for ti in range(CircuitData.RESISTOR_TOL_ITEMS.size()):
				var item: Dictionary = CircuitData.RESISTOR_TOL_ITEMS[ti]
				opt.add_icon_item(_make_swatch_icon(item["color"]), item["name"])
		opt.item_selected.connect(func(_idx: int): _apply_resistor_bands_from_ui())
		bgrid.add_child(opt)
		_res_band_opts.append(opt)

	# 3) Voltage Source Presets (-12V, 1V, 5V, 9V, 12V) + Free (-inf to +inf) Input Submenu
	_battery_submenu = PanelContainer.new()
	_battery_submenu.name = "BatterySubmenu"
	_battery_submenu.visible = false
	_battery_submenu.add_theme_stylebox_override("panel", _make_submenu_style())
	add_child(_battery_submenu)
	_battery_submenu.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_battery_submenu.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_battery_submenu.offset_left = -368
	_battery_submenu.offset_right = -16
	_battery_submenu.offset_top = 104
	_battery_submenu.offset_bottom = 350

	var bv_box := VBoxContainer.new()
	bv_box.add_theme_constant_override("separation", 8)
	_battery_submenu.add_child(bv_box)

	var bhdr := HBoxContainer.new()
	bv_box.add_child(bhdr)
	_bat_title_lbl = Label.new()
	_bat_title_lbl.text = "Fuente de voltaje"
	_bat_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bhdr.add_child(_bat_title_lbl)
	var bclose := Button.new()
	bclose.text = "×"
	bclose.pressed.connect(func(): _battery_submenu.visible = false)
	bhdr.add_child(bclose)

	var presets_lbl := Label.new()
	presets_lbl.text = "Tipos de fuente rápidos:"
	bv_box.add_child(presets_lbl)

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 5)
	bv_box.add_child(p_row)
	_bat_preset_btns.clear()
	for p_val in _bat_preset_vals:
		var pb := Button.new()
		pb.text = p_val
		pb.toggle_mode = true
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v_cap: String = p_val
		pb.pressed.connect(func(): _apply_battery_voltage(v_cap))
		p_row.add_child(pb)
		_bat_preset_btns.append(pb)

	var custom_lbl := Label.new()
	custom_lbl.text = "Voltaje personalizado (-∞ a +∞ V):"
	bv_box.add_child(custom_lbl)

	var c_row := HBoxContainer.new()
	c_row.add_theme_constant_override("separation", 6)
	bv_box.add_child(c_row)

	_bat_voltage_input = LineEdit.new()
	_bat_voltage_input.placeholder_text = "Ej: -12, 1, 5, -24.5, 1000"
	_bat_voltage_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bat_voltage_input.select_all_on_focus = true
	_bat_voltage_input.text_submitted.connect(_on_bat_custom_submitted)
	c_row.add_child(_bat_voltage_input)

	var unit_v := Label.new()
	unit_v.text = "V"
	c_row.add_child(unit_v)

	var btn_apply_bat := Button.new()
	btn_apply_bat.text = "Aplicar"
	btn_apply_bat.pressed.connect(_on_bat_custom_apply_pressed)
	c_row.add_child(btn_apply_bat)

	var nudge_row := HBoxContainer.new()
	nudge_row.add_theme_constant_override("separation", 5)
	bv_box.add_child(nudge_row)
	var nudges := [
		["-10V", -10.0],
		["-1V", -1.0],
		["±", 0.0],
		["+1V", 1.0],
		["+10V", 10.0],
	]
	for item in nudges:
		var nb := Button.new()
		nb.text = str(item[0])
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var delta_v: float = float(item[1])
		if str(item[0]) == "±":
			nb.pressed.connect(_invert_battery_voltage)
		else:
			nb.pressed.connect(func(): _nudge_battery_voltage(delta_v))
		nudge_row.add_child(nb)

	_bat_feedback_lbl = Label.new()
	_bat_feedback_lbl.add_theme_font_size_override("font_size", 12)
	_bat_feedback_lbl.text = ""
	bv_box.add_child(_bat_feedback_lbl)

	# 4) Generic Component Parameter Submenu (LED, Capacitor, Electrolytic Cap, Potentiometer, Diode)
	_comp_submenu = PanelContainer.new()
	_comp_submenu.name = "ComponentParamSubmenu"
	_comp_submenu.visible = false
	_comp_submenu.add_theme_stylebox_override("panel", _make_submenu_style())
	add_child(_comp_submenu)
	_comp_submenu.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_comp_submenu.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_comp_submenu.offset_left = -360
	_comp_submenu.offset_right = -16
	_comp_submenu.offset_top = 104
	_comp_submenu.offset_bottom = 260

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	_comp_submenu.add_child(cv)

	var chdr := HBoxContainer.new()
	cv.add_child(chdr)
	_comp_title_lbl = Label.new()
	_comp_title_lbl.text = "Componente"
	_comp_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chdr.add_child(_comp_title_lbl)
	var cclose := Button.new()
	cclose.text = "×"
	cclose.pressed.connect(func(): _comp_submenu.visible = false)
	chdr.add_child(cclose)

	_comp_presets_lbl = Label.new()
	_comp_presets_lbl.text = "Opciones:"
	cv.add_child(_comp_presets_lbl)

	_comp_presets_grid = GridContainer.new()
	_comp_presets_grid.columns = 3
	_comp_presets_grid.add_theme_constant_override("h_separation", 6)
	_comp_presets_grid.add_theme_constant_override("v_separation", 6)
	cv.add_child(_comp_presets_grid)

	_comp_custom_box = VBoxContainer.new()
	_comp_custom_box.add_theme_constant_override("separation", 6)
	_comp_custom_box.visible = false
	cv.add_child(_comp_custom_box)

	_comp_custom_lbl = Label.new()
	_comp_custom_lbl.text = "Valor personalizado:"
	_comp_custom_box.add_child(_comp_custom_lbl)

	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 6)
	_comp_custom_box.add_child(crow)

	_comp_val_input = LineEdit.new()
	_comp_val_input.placeholder_text = "Ej. 100"
	_comp_val_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_comp_val_input.select_all_on_focus = true
	_comp_val_input.text_submitted.connect(func(_t: String): _apply_comp_custom_value())
	crow.add_child(_comp_val_input)

	_comp_unit_opt = OptionButton.new()
	_comp_unit_opt.item_selected.connect(func(_idx: int): _apply_comp_custom_value())
	crow.add_child(_comp_unit_opt)

	var btn_apply_comp := Button.new()
	btn_apply_comp.text = "Aplicar"
	btn_apply_comp.pressed.connect(_apply_comp_custom_value)
	crow.add_child(btn_apply_comp)

	_comp_feedback_lbl = Label.new()
	_comp_feedback_lbl.add_theme_font_size_override("font_size", 12)
	_comp_feedback_lbl.visible = false
	cv.add_child(_comp_feedback_lbl)

	# 5) Schematic Node Name Submenu
	_node_submenu = PanelContainer.new()
	_node_submenu.name = "SchNodeSubmenu"
	_node_submenu.visible = false
	_node_submenu.add_theme_stylebox_override("panel", _make_submenu_style())
	add_child(_node_submenu)
	_node_submenu.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_node_submenu.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_node_submenu.offset_left = -340
	_node_submenu.offset_right = -16
	_node_submenu.offset_top = 104
	_node_submenu.offset_bottom = 250

	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 8)
	_node_submenu.add_child(nv)

	var nhdr := HBoxContainer.new()
	nv.add_child(nhdr)
	_node_title_lbl = Label.new()
	_node_title_lbl.text = "Nodo del esquemático"
	_node_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nhdr.add_child(_node_title_lbl)
	var nclose := Button.new()
	nclose.text = "×"
	nclose.pressed.connect(func(): _node_submenu.visible = false)
	nhdr.add_child(nclose)

	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 6)
	nv.add_child(nrow)
	_node_name_input = LineEdit.new()
	_node_name_input.placeholder_text = "Nombre (ej. Vout, VCC, A)"
	_node_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_node_name_input.select_all_on_focus = true
	_node_name_input.text_submitted.connect(func(_t: String): _apply_node_name())
	nrow.add_child(_node_name_input)
	var btn_apply_node := Button.new()
	btn_apply_node.text = "Aplicar"
	btn_apply_node.pressed.connect(_apply_node_name)
	nrow.add_child(btn_apply_node)

	var npresets := GridContainer.new()
	npresets.columns = 3
	npresets.add_theme_constant_override("h_separation", 6)
	npresets.add_theme_constant_override("v_separation", 6)
	nv.add_child(npresets)
	for preset_name in ["VCC", "GND", "Vout", "Vin", "A", "B"]:
		var pb := Button.new()
		pb.text = preset_name
		pb.pressed.connect(func():
			if _node_name_input:
				_node_name_input.text = preset_name
			_apply_node_name()
		)
		npresets.add_child(pb)

	_node_delete_btn = Button.new()
	_node_delete_btn.text = "Eliminar nodo"
	_node_delete_btn.visible = false
	_node_delete_btn.pressed.connect(func():
		if sch_view and not sch_view.selected_node_id.is_empty():
			sch_view.delete_selected()
			_node_submenu.visible = false
	)
	nv.add_child(_node_delete_btn)


func _hide_all_submenus(except: PanelContainer = null) -> void:
	for sub in [_wire_submenu, _resistor_submenu, _battery_submenu, _comp_submenu, _node_submenu]:
		if sub != null and sub != except:
			sub.visible = false


func _open_node_submenu(node_id: String = "", focus_input: bool = true) -> void:
	_hide_all_submenus(_node_submenu)
	if _node_submenu == null:
		return
	var is_existing := not node_id.is_empty() and circuit != null and not circuit.get_sch_node(node_id).is_empty()
	if is_existing:
		var nd := circuit.get_sch_node(node_id)
		_node_title_lbl.text = "Nodo: %s" % str(nd.get("name", ""))
		_node_name_input.text = str(nd.get("name", ""))
		_node_name_input.editable = true
		_node_delete_btn.visible = true
	else:
		_node_title_lbl.text = "Haz clic en el esquemático para añadir un nodo"
		_node_name_input.text = ""
		_node_name_input.editable = false
		_node_delete_btn.visible = false
	_node_submenu.visible = true
	if is_existing and focus_input:
		_node_name_input.grab_focus()
		_node_name_input.select_all()


func _apply_node_name() -> void:
	if sch_view == null or _node_name_input == null:
		return
	var nid := sch_view.selected_node_id
	if nid.is_empty():
		return
	var new_name := _node_name_input.text.strip_edges()
	if new_name.is_empty():
		return
	sch_view.rename_node(nid, new_name)
	_node_title_lbl.text = "Nodo: %s" % new_name
	_update_prop_button()


func _on_sch_node_selected(node_id: String) -> void:
	if not node_id.is_empty():
		selected_comp_id = ""
		if proto_view:
			proto_view.selected_comp_id = ""
			proto_view.selected_wire_idx = -1
		_open_node_submenu(node_id, false)
	elif current_tool != "node" and _node_submenu:
		_node_submenu.visible = false
	_update_prop_button()


func _on_sch_node_rename_requested(node_id: String) -> void:
	if not node_id.is_empty():
		_open_node_submenu(node_id, true)


func _open_wire_submenu() -> void:
	if _wire_submenu == null:
		return
	_hide_all_submenus(_wire_submenu)
	var has_sel := (proto_view != null and proto_view.selected_wire_idx != -1) or (sch_view != null and sch_view.selected_wire_idx != -1)
	var title_lbl := _wire_submenu.find_child("WireTitle", true, false) as Label
	if title_lbl:
		title_lbl.text = "Cable seleccionado" if has_sel else "Color del cable"
	var simplify_btn := _wire_submenu.find_child("BtnSimplify", true, false) as Button
	if simplify_btn:
		simplify_btn.visible = has_sel
	_wire_submenu.visible = true


func _open_resistor_submenu(cid: String = "") -> void:
	_hide_all_submenus(_resistor_submenu)
	if _resistor_submenu == null:
		return
	var is_existing := not cid.is_empty() and circuit != null and circuit.components.has(cid)
	var comp: Dictionary = circuit.components[cid] if is_existing else {}
	if is_existing and comp["type"] != "resistor":
		return
	_res_syncing = true
	_res_title_label.text = ("Resistencia %s" % cid) if is_existing else "Resistencia (nuevo)"
	var val_str := str(comp["value"]) if is_existing else (proto_view.default_resistor_value if proto_view else "220 Ω")
	var ohms := CircuitData.parse_resistor_ohms(val_str)
	var formatted := CircuitData.format_resistor_ohms(ohms)
	var parts := formatted.split(" ")
	_res_val_input.text = parts[0] if parts.size() >= 1 else "220"
	var unit := parts[1] if parts.size() >= 2 else "Ω"
	var units := ["µΩ", "mΩ", "Ω", "kΩ", "MΩ", "GΩ"]
	var u_idx := units.find(unit)
	_res_unit_opt.selected = u_idx if u_idx >= 0 else 2

	var idxs: Array[int] = []
	if is_existing and comp["meta"].has("resistor_bands") and comp["meta"]["resistor_bands"] is Array and comp["meta"]["resistor_bands"].size() >= 4:
		for v in comp["meta"]["resistor_bands"]:
			idxs.append(int(v))
	elif not is_existing and proto_view and proto_view.default_resistor_bands.size() >= 4:
		for v in proto_view.default_resistor_bands:
			idxs.append(int(v))
	else:
		idxs = CircuitData.compute_resistor_band_indices(ohms)
	for bi in range(4):
		if bi < _res_band_opts.size():
			_res_band_opts[bi].selected = clampi(idxs[bi], 0, _res_band_opts[bi].item_count - 1)
	_res_syncing = false
	_resistor_submenu.visible = true


func _format_numeric_value(num: float) -> String:
	var rounded := roundf(num)
	if absf(num - rounded) < 1e-6:
		return str(int(rounded))
	var s := String.num(num, 3)
	if s.contains("."):
		while s.ends_with("0"):
			s = s.substr(0, s.length() - 1)
		if s.ends_with("."):
			s = s.substr(0, s.length() - 1)
	return s


func _parse_capacitance_parts(val_str: String, default_unit: String) -> Array:
	var s := val_str.strip_edges()
	var units := ["pF", "nF", "µF", "uF", "mF", "F"]
	var found_unit := default_unit
	var num_part := s
	for u in units:
		if s.ends_with(u):
			found_unit = "µF" if u == "uF" else u
			num_part = s.substr(0, s.length() - u.length()).strip_edges()
			break
	if not num_part.replace(",", ".").is_valid_float():
		num_part = "100" if default_unit == "nF" else "10"
	return [num_part, found_unit]


func _open_comp_submenu(cid: String = "", tool_type: String = "") -> void:
	_hide_all_submenus(_comp_submenu)
	if _comp_submenu == null:
		return
	var is_existing := not cid.is_empty() and circuit != null and circuit.components.has(cid)
	var comp: Dictionary = circuit.components[cid] if is_existing else {}
	var ctype: String = str(comp.get("type", "")) if is_existing else tool_type
	if not ctype in ["led", "capacitor", "electrolytic_cap", "potentiometer", "diode"]:
		return

	for child in _comp_presets_grid.get_children():
		child.queue_free()
	_comp_feedback_lbl.visible = false
	_comp_feedback_lbl.text = ""
	_comp_custom_box.visible = false

	var tag := cid if is_existing else "(nuevo)"
	var curr_val := str(comp.get("value", "")) if is_existing else (proto_view.default_led_label if (ctype == "led" and proto_view) else str(proto_view.default_comp_values.get(ctype, "")) if proto_view else "")
	match ctype:
		"led":
			_comp_title_lbl.text = "LED %s (%s)" % [tag, curr_val if not curr_val.is_empty() else "Rojo"]
			_comp_presets_lbl.text = "Color del LED:"
			_comp_presets_grid.columns = 2
			var curr_color := str(comp.get("meta", {}).get("led_color", "red")) if is_existing else (proto_view.default_led_color if proto_view else "red")
			var led_colors := [
				["red", "Rojo", Color(0.92, 0.20, 0.22)],
				["green", "Verde", Color(0.18, 0.72, 0.34)],
				["blue", "Azul", Color(0.20, 0.56, 0.96)],
				["yellow", "Amarillo", Color(0.96, 0.80, 0.14)],
			]
			for item in led_colors:
				var b := Button.new()
				b.text = item[1]
				b.icon = _make_swatch_icon(item[2])
				b.toggle_mode = true
				b.button_pressed = (curr_color == item[0])
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var c_code: String = item[0]
				var c_label: String = item[1]
				b.pressed.connect(func(): _apply_led_color_from_submenu(c_code, c_label))
				_comp_presets_grid.add_child(b)
		"capacitor", "electrolytic_cap":
			var is_elec := (ctype == "electrolytic_cap")
			var def_val := "10 µF" if is_elec else "100 nF"
			var disp_val := curr_val if not curr_val.is_empty() else def_val
			_comp_title_lbl.text = "%s %s (%s)" % ["Cap. Electrolítico" if is_elec else "Cap. Cerámico", cid, disp_val]
			_comp_presets_lbl.text = "Capacitancia rápida:"
			var presets := ["1 µF", "10 µF", "47 µF", "100 µF", "470 µF", "1000 µF"] if is_elec else ["10 pF", "100 pF", "1 nF", "10 nF", "22 nF", "100 nF", "1 µF"]
			_comp_presets_grid.columns = 3 if is_elec else 4
			for p in presets:
				var b := Button.new()
				b.text = p
				b.toggle_mode = true
				b.button_pressed = (disp_val == p)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var p_val: String = p
				b.pressed.connect(func(): _apply_comp_value_from_submenu(p_val))
				_comp_presets_grid.add_child(b)
			_comp_custom_box.visible = true
			_comp_custom_lbl.text = "Capacitancia personalizada:"
			_comp_unit_opt.clear()
			var cap_units := ["pF", "nF", "µF", "mF"]
			for u in cap_units:
				_comp_unit_opt.add_item(u)
			var parts := _parse_capacitance_parts(disp_val, "µF" if is_elec else "nF")
			_comp_val_input.text = str(parts[0])
			var u_idx := cap_units.find(str(parts[1]))
			_comp_unit_opt.selected = u_idx if u_idx >= 0 else (2 if is_elec else 1)
		"potentiometer":
			var disp_val := curr_val if not curr_val.is_empty() else "10 kΩ"
			_comp_title_lbl.text = "Potenciómetro %s (%s)" % [tag, disp_val]
			_comp_presets_lbl.text = "Valores rápidos:"
			_comp_presets_grid.columns = 3
			for p in ["1 kΩ", "5 kΩ", "10 kΩ", "50 kΩ", "100 kΩ"]:
				var b := Button.new()
				b.text = p
				b.toggle_mode = true
				b.button_pressed = (disp_val == p)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var p_val: String = p
				b.pressed.connect(func(): _apply_comp_value_from_submenu(p_val))
				_comp_presets_grid.add_child(b)
			_comp_custom_box.visible = true
			_comp_custom_lbl.text = "Resistencia total personalizada:"
			_comp_unit_opt.clear()
			var pot_units := ["Ω", "kΩ", "MΩ"]
			for u in pot_units:
				_comp_unit_opt.add_item(u)
			var ohms := CircuitData.parse_resistor_ohms(disp_val)
			var formatted := CircuitData.format_resistor_ohms(ohms)
			var parts := formatted.split(" ")
			_comp_val_input.text = parts[0] if parts.size() >= 1 else "10"
			var unit := parts[1] if parts.size() >= 2 else "kΩ"
			var u_idx := pot_units.find(unit)
			_comp_unit_opt.selected = u_idx if u_idx >= 0 else 1
		"diode":
			var disp_val := curr_val if not curr_val.is_empty() else "1N4148"
			_comp_title_lbl.text = "Diodo %s (%s)" % [tag, disp_val]
			_comp_presets_lbl.text = "Modelo de diodo:"
			_comp_presets_grid.columns = 3
			for p in ["1N4148", "1N4007", "1N5819"]:
				var b := Button.new()
				b.text = p
				b.toggle_mode = true
				b.button_pressed = (disp_val == p)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var p_val: String = p
				b.pressed.connect(func(): _apply_comp_value_from_submenu(p_val))
				_comp_presets_grid.add_child(b)

	_comp_submenu.size = Vector2.ZERO
	_comp_submenu.visible = true


func _apply_led_color_from_submenu(color_code: String, color_label: String) -> void:
	if selected_comp_id.is_empty() or circuit == null or not circuit.components.has(selected_comp_id):
		if current_tool == "led":
			if proto_view:
				proto_view.default_led_color = color_code
				proto_view.default_led_label = color_label
			if sch_view:
				sch_view.default_led_color = color_code
				sch_view.default_led_label = color_label
			_open_comp_submenu("", "led")
		return
	var comp: Dictionary = circuit.components[selected_comp_id]
	if comp.get("type", "") != "led":
		return
	comp["meta"]["led_color"] = color_code
	comp["value"] = color_label
	_update_prop_button()
	proto_view.refresh_evaluation()
	sch_view.refresh_evaluation()
	_record_history_snapshot()
	_open_comp_submenu(selected_comp_id)


func _apply_comp_value_from_submenu(new_val: String) -> void:
	if selected_comp_id.is_empty() or circuit == null or not circuit.components.has(selected_comp_id):
		if current_tool in ["capacitor", "electrolytic_cap", "potentiometer", "diode"]:
			if proto_view:
				proto_view.default_comp_values[current_tool] = new_val
			if sch_view:
				sch_view.default_comp_values[current_tool] = new_val
			_open_comp_submenu("", current_tool)
		return
	var comp: Dictionary = circuit.components[selected_comp_id]
	comp["value"] = new_val
	_update_prop_button()
	proto_view.refresh_evaluation()
	sch_view.refresh_evaluation()
	_record_history_snapshot()
	_open_comp_submenu(selected_comp_id)


func _apply_comp_custom_value() -> void:
	var is_existing := not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id)
	var ctype: String = str(circuit.components[selected_comp_id].get("type", "")) if is_existing else current_tool
	if not ctype in ["capacitor", "electrolytic_cap", "potentiometer", "diode"]:
		return
	var txt := _comp_val_input.text.strip_edges().replace(",", ".")
	if not txt.is_valid_float() or float(txt) <= 0.0:
		_comp_feedback_lbl.add_theme_color_override("font_color", Color(0.82, 0.16, 0.18))
		_comp_feedback_lbl.text = "Ingresa un número positivo válido."
		_comp_feedback_lbl.visible = true
		return
	var num := float(txt)
	var unit := _comp_unit_opt.get_item_text(_comp_unit_opt.selected)
	var new_val := ""
	if ctype == "potentiometer":
		var mults := {"Ω": 1.0, "kΩ": 1e3, "MΩ": 1e6}
		var ohms := num * float(mults.get(unit, 1e3))
		new_val = CircuitData.format_resistor_ohms(ohms)
	else:
		new_val = "%s %s" % [_format_numeric_value(num), unit]
	_apply_comp_value_from_submenu(new_val)


func _strip_voltage_unit(val_str: String) -> String:
	var s := val_str.strip_edges()
	if s.ends_with("V") or s.ends_with("v"):
		s = s.substr(0, s.length() - 1).strip_edges()
	return s


func _sync_battery_preset_buttons(formatted_val: String) -> void:
	var target_v := CircuitData.parse_voltage(formatted_val, 5.0)
	for i in range(_bat_preset_btns.size()):
		var pv := CircuitData.parse_voltage(_bat_preset_vals[i], 0.0)
		_bat_preset_btns[i].set_pressed_no_signal(absf(target_v - pv) < 1e-9)


func _open_battery_submenu(cid: String = "") -> void:
	if _battery_submenu == null:
		return
	_hide_all_submenus(_battery_submenu)

	var curr_val := active_battery_voltage
	if not cid.is_empty() and circuit != null and circuit.components.has(cid):
		var comp: Dictionary = circuit.components[cid]
		if comp["type"] == "battery":
			curr_val = str(comp.get("value", active_battery_voltage))
			_bat_title_lbl.text = "Fuente %s (%s)" % [cid, curr_val]
		else:
			_bat_title_lbl.text = "Nueva fuente (%s)" % curr_val
	else:
		_bat_title_lbl.text = "Nueva fuente (%s)" % curr_val

	if _bat_voltage_input:
		_bat_voltage_input.text = _strip_voltage_unit(curr_val)
	if _bat_feedback_lbl:
		_bat_feedback_lbl.text = ""
	_sync_battery_preset_buttons(curr_val)
	_battery_submenu.visible = true


func _on_bat_custom_submitted(_txt: String) -> void:
	_on_bat_custom_apply_pressed()


func _on_bat_custom_apply_pressed() -> void:
	if _bat_voltage_input == null:
		return
	_apply_battery_voltage(_bat_voltage_input.text)


func _get_current_battery_voltage_float() -> float:
	if not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id):
		var comp: Dictionary = circuit.components[selected_comp_id]
		if comp["type"] == "battery":
			return CircuitData.parse_voltage(str(comp.get("value", active_battery_voltage)), 5.0)
	if _bat_voltage_input != null:
		var parsed := CircuitData.try_parse_voltage(_bat_voltage_input.text)
		if bool(parsed["ok"]):
			return float(parsed["value"])
	return CircuitData.parse_voltage(active_battery_voltage, 5.0)


func _nudge_battery_voltage(delta_v: float) -> void:
	var curr := _get_current_battery_voltage_float()
	_apply_battery_voltage(CircuitData.format_voltage(curr + delta_v))


func _invert_battery_voltage() -> void:
	var curr := _get_current_battery_voltage_float()
	_apply_battery_voltage(CircuitData.format_voltage(-curr))


func _apply_battery_voltage(val_input: String) -> void:
	var parsed := CircuitData.try_parse_voltage(val_input)
	if not bool(parsed["ok"]):
		if _bat_feedback_lbl:
			_bat_feedback_lbl.add_theme_color_override("font_color", Color(0.82, 0.16, 0.18))
			_bat_feedback_lbl.text = "Ingresa un número real válido (ej. -12, 1, 5, 3.3)"
		return
	var formatted := CircuitData.format_voltage(float(parsed["value"]))
	active_battery_voltage = formatted
	if proto_view:
		proto_view.default_battery_voltage = formatted
	if sch_view:
		sch_view.default_battery_voltage = formatted

	var edited_existing := false
	if not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id):
		var comp: Dictionary = circuit.components[selected_comp_id]
		if comp["type"] == "battery":
			comp["value"] = formatted
			if comp["meta"].get("is_vin", false):
				comp["meta"]["is_vin"] = false
			edited_existing = true
			_bat_title_lbl.text = "Fuente %s (%s)" % [selected_comp_id, formatted]
			_update_prop_button()
			proto_view.refresh_evaluation()
			sch_view.refresh_evaluation()
			_record_history_snapshot()
	if not edited_existing and _bat_title_lbl:
		_bat_title_lbl.text = "Nueva fuente (%s)" % formatted
	if _bat_voltage_input:
		_bat_voltage_input.text = _strip_voltage_unit(formatted)
	_sync_battery_preset_buttons(formatted)
	if _bat_feedback_lbl:
		_bat_feedback_lbl.add_theme_color_override("font_color", Color(0.14, 0.50, 0.25))
		_bat_feedback_lbl.text = "Voltaje aplicado: %s" % formatted


func _apply_resistor_value_from_ui() -> void:
	if _res_syncing:
		return
	var is_existing := not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id)
	if is_existing and circuit.components[selected_comp_id]["type"] != "resistor":
		return
	if not is_existing and current_tool != "resistor":
		return
	var txt := _res_val_input.text.strip_edges().replace(",", ".")
	var num := float(txt) if txt.is_valid_float() else 220.0
	num = maxf(num, 0.0)
	var unit_mults := [1e-6, 1e-3, 1.0, 1e3, 1e6, 1e9]
	var u_idx := clampi(_res_unit_opt.selected, 0, unit_mults.size() - 1)
	var ohms := num * float(unit_mults[u_idx])
	var formatted_ohms := CircuitData.format_resistor_ohms(ohms)
	var band_idxs := CircuitData.compute_resistor_band_indices(ohms)

	if is_existing:
		var comp: Dictionary = circuit.components[selected_comp_id]
		comp["value"] = formatted_ohms
		comp["meta"]["resistor_bands"] = Array(band_idxs)
	else:
		if proto_view:
			proto_view.default_resistor_value = formatted_ohms
			proto_view.default_resistor_bands = Array(band_idxs)
		if sch_view:
			sch_view.default_resistor_value = formatted_ohms
			sch_view.default_resistor_bands = Array(band_idxs)

	_res_syncing = true
	for bi in range(4):
		if bi < _res_band_opts.size():
			_res_band_opts[bi].selected = clampi(band_idxs[bi], 0, _res_band_opts[bi].item_count - 1)
	_res_syncing = false

	if is_existing:
		_update_prop_button()
		proto_view.refresh_evaluation()
		sch_view.refresh_evaluation()
		_record_history_snapshot()


func _apply_resistor_bands_from_ui() -> void:
	if _res_syncing:
		return
	var is_existing := not selected_comp_id.is_empty() and circuit != null and circuit.components.has(selected_comp_id)
	if is_existing and circuit.components[selected_comp_id]["type"] != "resistor":
		return
	if not is_existing and current_tool != "resistor":
		return
	var b1 := _res_band_opts[0].selected
	var b2 := _res_band_opts[1].selected
	var bm := _res_band_opts[2].selected
	var bt := _res_band_opts[3].selected
	var mult: float = CircuitData.RESISTOR_MULT_ITEMS[bm]["mult"]
	var ohms := float(b1 * 10 + b2) * mult
	var formatted := CircuitData.format_resistor_ohms(ohms)
	var bands_arr := [b1, b2, bm, bt]

	if is_existing:
		var comp: Dictionary = circuit.components[selected_comp_id]
		comp["value"] = formatted
		comp["meta"]["resistor_bands"] = bands_arr
	else:
		if proto_view:
			proto_view.default_resistor_value = formatted
			proto_view.default_resistor_bands = bands_arr.duplicate()
		if sch_view:
			sch_view.default_resistor_value = formatted
			sch_view.default_resistor_bands = bands_arr.duplicate()

	_res_syncing = true
	var parts := formatted.split(" ")
	_res_val_input.text = parts[0] if parts.size() >= 1 else "0"
	var unit := parts[1] if parts.size() >= 2 else "Ω"
	var units := ["µΩ", "mΩ", "Ω", "kΩ", "MΩ", "GΩ"]
	var u_idx := units.find(unit)
	_res_unit_opt.selected = u_idx if u_idx >= 0 else 2
	_res_syncing = false

	if is_existing:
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
	_auto_save_free_circuit()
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
	_auto_save_free_circuit()


func _on_sch_modified() -> void:
	CircuitConverter.schematic_to_proto(circuit)
	proto_view.set_circuit(circuit)
	sch_view.refresh_evaluation()
	_record_history_snapshot()
	_refresh_analog_bar_visibility()
	_refresh_status_bars()
	_check_feedback(false)
	_auto_save_free_circuit()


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


func _get_active_circuit_name() -> String:
	if _circuit_name_edit != null:
		var t := _circuit_name_edit.text.strip_edges()
		if not t.is_empty():
			return t
	return "Mi Circuito"


func _setup_auto_save() -> void:
	_auto_save_timer = Timer.new()
	_auto_save_timer.name = "AutoSaveTimer"
	_auto_save_timer.wait_time = 0.4
	_auto_save_timer.one_shot = true
	_auto_save_timer.timeout.connect(_auto_save_free_circuit)
	add_child(_auto_save_timer)


func _schedule_auto_save() -> void:
	if _app_mode == "lessons" or _auto_save_timer == null:
		return
	_auto_save_timer.start()


func _flush_auto_save() -> void:
	if _auto_save_timer != null and not _auto_save_timer.is_stopped():
		_auto_save_timer.stop()
	_auto_save_free_circuit()


func _auto_save_free_circuit() -> void:
	if _app_mode == "lessons" or circuit == null:
		return
	var is_empty_circuit := circuit.components.is_empty() and circuit.proto_wires.is_empty() and circuit.sch_wires.is_empty()
	if _current_saved_circuit_id.is_empty():
		if not has_node("/root/AppState"):
			return
		var app = get_node("/root/AppState")
		if is_empty_circuit:
			app.clear_autosave_circuit()
		else:
			app.save_autosave_circuit(circuit, _get_active_circuit_name())
		return
	_save_free_circuit_internal(false)


func _save_free_circuit_internal(announce: bool) -> void:
	if not has_node("/root/AppState"):
		if announce:
			_on_export_krk_pressed()
		return
	var app = get_node("/root/AppState")
	var cname := _get_active_circuit_name()
	var res: Dictionary = app.save_user_circuit(circuit, cname, _current_saved_circuit_id)
	if res.get("ok", false):
		_current_saved_circuit_id = str(res.get("id", _current_saved_circuit_id))
		_app_mode = "circuit_user"
		app.launch_mode = "circuit_user"
		app.launch_user_circuit_id = _current_saved_circuit_id
		app.launch_user_circuit_name = cname
		if announce:
			app.clear_autosave_circuit()
			_play_success()
			dialogue_box.say("[happy]¡Cambios guardados en [b]%s.krk[/b]! Ya aparece actualizado en tu carrusel de Circuitos." % cname, false)
	elif announce:
		_play_error()
		dialogue_box.say("[sad]No se pudo guardar el circuito: %s" % str(res.get("error", "Error desconocido.")), false)


func _on_save_circuit_pressed() -> void:
	if _auto_save_timer != null and not _auto_save_timer.is_stopped():
		_auto_save_timer.stop()
	_save_free_circuit_internal(true)


# --- Exportar / Importar Circuitos Kirk (.krk) ---
func _on_export_krk_pressed() -> void:
	var default_dir := CircuitIO.get_default_circuits_dir()
	var cname := _get_active_circuit_name()
	var safe := cname.to_lower().replace(" ", "_")
	if safe.is_empty():
		safe = "mi_circuito"
	var default_name := "%s%s" % [safe, CircuitIO.EXTENSION]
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
	var cname := _get_active_circuit_name()
	var res := CircuitIO.save_to_path(circuit, path, cname)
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
	_auto_save_free_circuit()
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
	list_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_box.alignment = BoxContainer.ALIGNMENT_CENTER
	list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(list_box)

	var files := CircuitIO.list_local_krk_files()
	if files.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No se encontraron archivos .krk en Documentos/Circuitea2.\nUsa 'Explorar...' para buscar en tu dispositivo."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list_box.add_child(empty_lbl)
	else:
		for item in files:
			var fpath: String = item["path"]
			var b := Button.new()
			b.text = item["name"]
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER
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
