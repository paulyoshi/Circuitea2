extends Node
## Checks GitHub Releases on startup and prompts the user when a newer version is available.

const GITHUB_LATEST_RELEASE_URL := "https://api.github.com/repos/paulyoshi/Circuitea2/releases/latest"
const INITIAL_DELAY_SEC := 1.8
const REQUEST_TIMEOUT_SEC := 10.0

var _overlay_layer: CanvasLayer = null
var _status_label: Label = null


func _ready() -> void:
	await get_tree().create_timer(INITIAL_DELAY_SEC).timeout
	_start_update_check()


func _start_update_check() -> void:
	var http := HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT_SEC
	add_child(http)
	http.request_completed.connect(_on_request_completed.bind(http))

	var headers := PackedStringArray([
		"User-Agent: Circuitea2-App",
		"Accept: application/vnd.github+json",
	])
	var err := http.request(GITHUB_LATEST_RELEASE_URL, headers)
	if err != OK:
		http.queue_free()


func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray,
	http: HTTPRequest
) -> void:
	http.queue_free()

	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return

	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		return

	var data: Dictionary = parsed
	var tag_name := str(data.get("tag_name", ""))
	var local_version := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	var remote_parts := _parse_version(tag_name)
	var local_parts := _parse_version(local_version)

	if remote_parts.is_empty() or local_parts.is_empty():
		return
	if not _is_newer_version(remote_parts, local_parts):
		return

	var download_url := _find_apk_url(data)
	if download_url.is_empty():
		return

	var remote_display := "%d.%d.%d" % [remote_parts[0], remote_parts[1], remote_parts[2]]
	var local_display := "%d.%d.%d" % [local_parts[0], local_parts[1], local_parts[2]]
	var notes := str(data.get("body", "")).strip_edges()

	await _wait_until_past_splash()
	_show_update_dialog(remote_display, local_display, download_url, notes)


func _parse_version(ver_str: String) -> Array[int]:
	var regex := RegEx.new()
	regex.compile("(\\d+)\\.(\\d+)(?:\\.(\\d+))?")
	var m := regex.search(ver_str)
	if m == null:
		return []
	var major := int(m.get_string(1))
	var minor := int(m.get_string(2))
	var patch := int(m.get_string(3)) if not m.get_string(3).is_empty() else 0
	return [major, minor, patch]


func _is_newer_version(remote: Array[int], local: Array[int]) -> bool:
	for i in range(3):
		if remote[i] > local[i]:
			return true
		if remote[i] < local[i]:
			return false
	return false


func _find_apk_url(data: Dictionary) -> String:
	var assets: Variant = data.get("assets", [])
	if assets is Array:
		for item in assets:
			if item is Dictionary:
				var asset_name := str(item.get("name", "")).to_lower()
				if asset_name.ends_with(".apk"):
					var url := str(item.get("browser_download_url", ""))
					if not url.is_empty():
						return url
	return str(data.get("html_url", ""))


func _wait_until_past_splash() -> void:
	for _i in range(30):
		var scene := get_tree().current_scene
		if scene != null and not scene.scene_file_path.ends_with("splash_screen.tscn"):
			return
		await get_tree().create_timer(0.3).timeout


func _show_update_dialog(
	remote_version: String,
	local_version: String,
	download_url: String,
	notes: String
) -> void:
	if _overlay_layer != null:
		return

	_overlay_layer = CanvasLayer.new()
	_overlay_layer.layer = 100
	add_child(_overlay_layer)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.08, 0.09, 0.12, 0.55)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay_layer.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.98, 0.96, 0.91)
	panel_style.border_color = Color(0.16, 0.17, 0.22)
	panel_style.set_border_width_all(3)
	panel_style.set_corner_radius_all(14)
	panel_style.set_content_margin_all(24)
	panel_style.shadow_color = Color(0, 0, 0, 0.28)
	panel_style.shadow_size = 10
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "¡Actualización disponible!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.14, 0.15, 0.2))
	vbox.add_child(title)

	var ver_label := Label.new()
	ver_label.text = "Versión actual: v%s  →  Nueva: v%s" % [local_version, remote_version]
	ver_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver_label.add_theme_font_size_override("font_size", 17)
	ver_label.add_theme_color_override("font_color", Color(0.22, 0.36, 0.26))
	vbox.add_child(ver_label)

	if not notes.is_empty():
		var trimmed := notes if notes.length() <= 220 else notes.substr(0, 217) + "..."
		var notes_label := Label.new()
		notes_label.text = trimmed
		notes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		notes_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		notes_label.add_theme_font_size_override("font_size", 14)
		notes_label.add_theme_color_override("font_color", Color(0.32, 0.34, 0.4))
		vbox.add_child(notes_label)

	_status_label = Label.new()
	_status_label.visible = false
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", Color(0.2, 0.45, 0.65))
	vbox.add_child(_status_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vbox.add_child(btn_row)

	var later_btn := _make_button("Más tarde", Color(0.88, 0.86, 0.8), Color(0.18, 0.19, 0.24))
	later_btn.pressed.connect(_close_dialog)
	btn_row.add_child(later_btn)

	var update_btn := _make_button("Actualizar ahora", Color(0.22, 0.56, 0.36), Color(0.98, 0.98, 0.96))
	update_btn.pressed.connect(func() -> void:
		OS.shell_open(download_url)
		if _status_label != null:
			_status_label.text = "Abriendo descarga del APK en el navegador..."
			_status_label.visible = true
	)
	btn_row.add_child(update_btn)


func _make_button(label_text: String, bg_color: Color, fg_color: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(160, 44)
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_color_override("font_color", fg_color)
	btn.add_theme_color_override("font_hover_color", fg_color)
	btn.add_theme_color_override("font_pressed_color", fg_color)

	var normal := StyleBoxFlat.new()
	normal.bg_color = bg_color
	normal.border_color = Color(0.16, 0.17, 0.22)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(10)
	normal.set_content_margin_all(10)
	btn.add_theme_stylebox_override("normal", normal)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg_color.lightened(0.08)
	btn.add_theme_stylebox_override("hover", hover)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg_color.darkened(0.1)
	btn.add_theme_stylebox_override("pressed", pressed)

	return btn


func _close_dialog() -> void:
	if _overlay_layer != null:
		_overlay_layer.queue_free()
		_overlay_layer = null
		_status_label = null
