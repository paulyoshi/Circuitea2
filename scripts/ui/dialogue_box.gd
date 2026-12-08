class_name DialogueBox
extends Control

signal line_finished(line_index: int)
signal sequence_finished

const CHARS_PER_SEC: float = 30.0
const MOUTH_TOGGLE_INTERVAL: float = 0.095
const BLIP_MIN_INTERVAL: float = 0.078

const EMOTIONS := ["neutral", "happy", "sad", "think"]
const SPRITE_HOLA_CLOSED_PATH := "res://assets/sprites/fie-chan-damian/hola_closed.png"
const SPRITE_HOLA_OPEN_PATH := "res://assets/sprites/fie-chan-damian/hola_open.png"
const SPRITE_AYNO_CLOSED_PATH := "res://assets/sprites/fie-chan-damian/ayno_closed.png"
const SPRITE_AYNO_OPEN_PATH := "res://assets/sprites/fie-chan-damian/ayno_open.png"
const SPRITE_TSUNDERE_CLOSED_PATH := "res://assets/sprites/fie-chan-damian/tsundere_closed.png"
const SPRITE_TSUNDERE_OPEN_PATH := "res://assets/sprites/fie-chan-damian/tsundere_open.png"

@export_group("Nodes")
@export var fiechan: TextureRect

@onready var box_panel: PanelContainer = $BoxPanel
@onready var speaker_label: Label = $BoxPanel/HBox/LeftCol/HeaderRow/NamePanel/SpeakerLabel
@onready var emotion_badge: Label = $BoxPanel/HBox/LeftCol/HeaderRow/EmotionBadge
@onready var text_label: RichTextLabel = $BoxPanel/HBox/LeftCol/TextLabel
@onready var continue_hint: Label = $BoxPanel/HBox/LeftCol/FooterRow/ContinueHint
@onready var next_button: Button = $BoxPanel/HBox/LeftCol/FooterRow/NextButton
@onready var portrait_rect: TextureRect = fiechan if fiechan != null else (get_node_or_null("Fiechan") as TextureRect if has_node("Fiechan") else get_node_or_null("PortraitRect") as TextureRect)
@onready var blip_player: AudioStreamPlayer = $BlipPlayer

var _tex_hola_closed: Texture2D = null
var _tex_hola_open: Texture2D = null
var _tex_ayno_closed: Texture2D = null
var _tex_ayno_open: Texture2D = null
var _tex_tsundere_closed: Texture2D = null
var _tex_tsundere_open: Texture2D = null
var _queue: Array[String] = []
var _current_idx: int = -1
var _emotion_events: Array[Dictionary] = []
var _next_event_ptr: int = 0
var _current_expr: String = "neutral"
var _mouth_open: bool = false
var _mouth_timer: float = 0.0
var _char_accum: float = 0.0
var _total_visible_chars: int = 0
var _btn_hide: Button = null
var _is_typing: bool = false
var _blip_timer: float = 0.0
var _pause_timer: float = 0.0
var _wait_for_advance: bool = true
var _idle_pose_timer: float = 0.0


func _ready() -> void:
	if fiechan == null:
		if has_node("Fiechan"):
			fiechan = $Fiechan as TextureRect
		elif has_node("PortraitRect"):
			fiechan = $PortraitRect as TextureRect
	portrait_rect = fiechan
	_load_textures()
	_set_portrait("neutral", false)
	if next_button:
		next_button.pressed.connect(_on_advance_pressed)
		if OS.get_name() == "Android" or DisplayServer.is_touchscreen_available():
			next_button.custom_minimum_size = Vector2(maxf(next_button.custom_minimum_size.x, 136.0), maxf(next_button.custom_minimum_size.y, 40.0))
	if box_panel:
		box_panel.gui_input.connect(_on_box_panel_gui_input)
	_add_hide_button()
	visibility_changed.connect(_on_visibility_changed)
	set_process(true)


func _on_box_panel_gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch and event.pressed:
		_on_advance_pressed()
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_advance_pressed()
		accept_event()


func _add_hide_button() -> void:
	var header_row := get_node_or_null("BoxPanel/HBox/LeftCol/HeaderRow") as HBoxContainer
	if header_row == null:
		return
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(spacer)

	var btn_hide := Button.new()
	btn_hide.name = "BtnHideFiechan"
	btn_hide.text = "✕"
	btn_hide.tooltip_text = "Ocultar a Fie-chan"
	var is_touch := OS.get_name() == "Android" or DisplayServer.is_touchscreen_available()
	btn_hide.custom_minimum_size = Vector2(44, 40) if is_touch else Vector2(36, 32)
	btn_hide.pressed.connect(func():
		visible = false
	)
	header_row.add_child(btn_hide)
	_btn_hide = btn_hide


func set_can_hide(can_hide: bool) -> void:
	if _btn_hide != null:
		_btn_hide.visible = can_hide
	if not can_hide:
		visible = true


func _load_textures() -> void:
	_tex_hola_closed = load(SPRITE_HOLA_CLOSED_PATH)
	_tex_hola_open = load(SPRITE_HOLA_OPEN_PATH)
	_tex_ayno_closed = load(SPRITE_AYNO_CLOSED_PATH)
	_tex_ayno_open = load(SPRITE_AYNO_OPEN_PATH)
	_tex_tsundere_closed = load(SPRITE_TSUNDERE_CLOSED_PATH)
	_tex_tsundere_open = load(SPRITE_TSUNDERE_OPEN_PATH)

	if _tex_hola_open == null:
		_tex_hola_open = _tex_hola_closed
	if _tex_ayno_closed == null:
		_tex_ayno_closed = _tex_hola_closed
	if _tex_ayno_open == null:
		_tex_ayno_open = _tex_ayno_closed
	if _tex_tsundere_closed == null:
		_tex_tsundere_closed = _tex_hola_closed
	if _tex_tsundere_open == null:
		_tex_tsundere_open = _tex_tsundere_closed


func _set_portrait(expr: String, mouth_is_open: bool) -> void:
	_current_expr = expr if expr in EMOTIONS else "neutral"
	_mouth_open = mouth_is_open
	if portrait_rect:
		match _current_expr:
			"sad":
				portrait_rect.texture = _tex_ayno_open if mouth_is_open else _tex_ayno_closed
			"think":
				portrait_rect.texture = _tex_tsundere_open if mouth_is_open else _tex_tsundere_closed
			_:
				portrait_rect.texture = _tex_hola_open if mouth_is_open else _tex_hola_closed
	if emotion_badge:
		match _current_expr:
			"happy":
				emotion_badge.text = "[Feliz ★]"
				emotion_badge.add_theme_color_override("font_color", Color(0.05, 0.50, 0.85, 1.0))
			"sad":
				emotion_badge.text = "[Preocupada]"
				emotion_badge.add_theme_color_override("font_color", Color(0.75, 0.22, 0.22, 1.0))
			"think":
				emotion_badge.text = "[Pensando ?]"
				emotion_badge.add_theme_color_override("font_color", Color(0.55, 0.36, 0.05, 1.0))
			_:
				emotion_badge.text = "[Tutora]"
				emotion_badge.add_theme_color_override("font_color", Color(0.28, 0.34, 0.44, 1.0))


func say(raw_text: String, wait_for_advance: bool = false) -> void:
	show_lines([raw_text], wait_for_advance)


func show_lines(lines: Array, wait_for_advance: bool = true) -> void:
	_queue.clear()
	for l in lines:
		_queue.append(str(l))
	_wait_for_advance = wait_for_advance
	_current_idx = -1
	_idle_pose_timer = 0.0
	_advance_to_next_line()


func is_typing() -> bool:
	return _is_typing


func has_more_lines() -> bool:
	return _current_idx + 1 < _queue.size()


func _advance_to_next_line() -> void:
	_current_idx += 1
	if _current_idx >= _queue.size():
		_is_typing = false
		_set_portrait(_current_expr, false)
		if continue_hint:
			continue_hint.text = ""
		if next_button:
			next_button.visible = false
		sequence_finished.emit()
		return

	var parsed := _parse_emotion_tags(_queue[_current_idx])
	_emotion_events = parsed["events"]
	_next_event_ptr = 0
	text_label.text = parsed["clean_bbcode"]
	text_label.visible_characters = 0
	_total_visible_chars = text_label.get_parsed_text().length()
	_char_accum = 0.0
	_mouth_timer = 0.0
	_pause_timer = 0.0
	_idle_pose_timer = 0.0
	_blip_timer = 0.0
	_is_typing = _total_visible_chars > 0

	var start_expr := "neutral"
	if not _emotion_events.is_empty() and _emotion_events[0]["char_idx"] == 0:
		start_expr = _emotion_events[0]["expr"]
		_next_event_ptr = 1
	_set_portrait(start_expr, false)

	if continue_hint:
		continue_hint.text = "Clic o Espacio para acelerar..." if _is_typing else ""
	if next_button:
		next_button.visible = _is_typing or has_more_lines() or _wait_for_advance
		next_button.text = "Saltar >>" if _is_typing else ("Siguiente ▼" if has_more_lines() else "Continuar")

	if not _is_typing:
		_finish_current_line()


func _parse_emotion_tags(raw: String) -> Dictionary:
	var events: Array[Dictionary] = []
	var out_bbcode := ""
	var visible_count := 0
	var i := 0
	var n := raw.length()

	while i < n:
		if raw[i] == "[":
			var close_idx := raw.find("]", i)
			if close_idx != -1:
				var tag_content := raw.substr(i + 1, close_idx - i - 1).strip_edges().to_lower()
				if tag_content in EMOTIONS:
					events.append({"char_idx": visible_count, "expr": tag_content})
					i = close_idx + 1
					continue
				else:
					out_bbcode += raw.substr(i, close_idx - i + 1)
					i = close_idx + 1
					continue
		out_bbcode += raw[i]
		visible_count += 1
		i += 1

	return {"clean_bbcode": out_bbcode, "events": events}


func _process(delta: float) -> void:
	if not _is_typing:
		# Transition smoothly to waiting arms-crossed pose when waiting for the student to act
		if portrait_rect and _tex_tsundere_closed != null and _current_expr != "sad":
			_idle_pose_timer += delta
			if _idle_pose_timer >= 1.2 and portrait_rect.texture != _tex_tsundere_closed:
				portrait_rect.texture = _tex_tsundere_closed
		return

	if _pause_timer > 0.0:
		_pause_timer -= delta
		if _mouth_open:
			_set_portrait(_current_expr, false)
		return

	if _blip_timer > 0.0:
		_blip_timer -= delta

	_char_accum += delta * CHARS_PER_SEC
	var target_chars := mini(int(_char_accum), _total_visible_chars)

	if target_chars > text_label.visible_characters:
		var plain := text_label.get_parsed_text()
		var prev := text_label.visible_characters
		text_label.visible_characters = target_chars

		while _next_event_ptr < _emotion_events.size() and int(_emotion_events[_next_event_ptr]["char_idx"]) <= target_chars:
			var next_expr: String = _emotion_events[_next_event_ptr]["expr"]
			_set_portrait(next_expr, _mouth_open)
			_next_event_ptr += 1

		for idx in range(prev, target_chars):
			if idx < plain.length():
				var ch := plain[idx]
				if ch != " " and ch != "\n" and ch != "\t":
					if _blip_timer <= 0.0:
						_play_blip(ch)
						_blip_timer = BLIP_MIN_INTERVAL + randf_range(-0.006, 0.010)
				if ch in [".", "!", "?"]:
					_pause_timer = 0.20
				elif ch in [",", ";", ":"]:
					_pause_timer = 0.09

	_mouth_timer += delta
	if _mouth_timer >= MOUTH_TOGGLE_INTERVAL:
		_mouth_timer = 0.0
		_set_portrait(_current_expr, not _mouth_open)

	if text_label.visible_characters >= _total_visible_chars:
		_finish_current_line()


func _finish_current_line() -> void:
	_is_typing = false
	text_label.visible_characters = -1
	while _next_event_ptr < _emotion_events.size():
		_current_expr = _emotion_events[_next_event_ptr]["expr"]
		_next_event_ptr += 1
	_set_portrait(_current_expr, false)

	if has_more_lines():
		if continue_hint:
			continue_hint.text = "Presiona Espacio / Siguiente ▼"
		if next_button:
			next_button.visible = true
			next_button.text = "Siguiente ▼"
	else:
		if continue_hint:
			continue_hint.text = ""
		if next_button:
			next_button.visible = _wait_for_advance
			next_button.text = "Listo ✓"
	line_finished.emit(_current_idx)


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		if blip_player and blip_player.playing:
			blip_player.stop()


func _play_blip(ch: String = "") -> void:
	if not is_visible_in_tree():
		return
	if blip_player and blip_player.stream:
		var c := ch.to_lower()
		var pitch: float = 1.0
		if c in ["a", "e", "i", "o", "u", "á", "é", "í", "ó", "ú"]:
			pitch = randf_range(1.02, 1.07)
		elif c != "":
			pitch = randf_range(0.96, 1.01)
		else:
			pitch = randf_range(0.97, 1.04)
		blip_player.pitch_scale = pitch
		blip_player.play()


func _on_advance_pressed() -> void:
	if _is_typing:
		_finish_current_line()
	elif has_more_lines() or _wait_for_advance:
		_advance_to_next_line()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
			if _is_typing or has_more_lines():
				_on_advance_pressed()
				get_viewport().set_input_as_handled()
