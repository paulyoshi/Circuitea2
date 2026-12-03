extends Node
## Checks GitHub Releases on startup and downloads/installs updates directly on Android, Linux, and Windows.

const GITHUB_RELEASES_URL := "https://api.github.com/repos/paulyoshi/Circuitea2/releases?per_page=15"
const APK_USER_PATH := "user://Circuitea2_update.apk"
const ZIP_USER_PATH := "user://Circuitea2_update.zip"
const STAGING_DIR_PATH := "user://update_staging"
const INITIAL_DELAY_SEC := 1.8
const CHECK_TIMEOUT_SEC := 10.0
const DOWNLOAD_TIMEOUT_SEC := 180.0

var _overlay_layer: CanvasLayer = null
var _status_label: Label = null
var _progress_bar: ProgressBar = null
var _update_btn: Button = null
var _later_btn: Button = null
var _download_http: HTTPRequest = null
var _download_url: String = ""
var _apk_ready: bool = false
var _desktop_ready: bool = false
var _desktop_staging_dir: String = ""
var _desktop_exe_dir: String = ""
var _desktop_exe_name: String = ""
var _desktop_fallback_dir: String = ""


func _ready() -> void:
	set_process(false)
	await get_tree().create_timer(INITIAL_DELAY_SEC).timeout
	_start_update_check()


func _process(_delta: float) -> void:
	if _download_http == null or _progress_bar == null or _status_label == null:
		return
	var downloaded := _download_http.get_downloaded_bytes()
	var total := _download_http.get_body_size()
	var mb_done := float(downloaded) / 1048576.0
	if total > 0:
		var pct := clampf(float(downloaded) * 100.0 / float(total), 0.0, 100.0)
		var mb_total := float(total) / 1048576.0
		_progress_bar.value = pct
		_status_label.text = "Descargando: %.1f / %.1f MB (%d%%)" % [mb_done, mb_total, int(pct)]
	else:
		_status_label.text = "Descargando: %.1f MB..." % mb_done


func _start_update_check() -> void:
	var http := HTTPRequest.new()
	http.timeout = CHECK_TIMEOUT_SEC
	add_child(http)
	http.request_completed.connect(_on_check_completed.bind(http))

	var headers := PackedStringArray([
		"User-Agent: Circuitea2-App",
		"Accept: application/vnd.github+json",
	])
	var err := http.request(GITHUB_RELEASES_URL, headers)
	if err != OK:
		http.queue_free()


func _on_check_completed(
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
	var best_release := _pick_highest_release(parsed)
	if best_release.is_empty():
		return

	var tag_name := str(best_release.get("tag_name", ""))
	var local_version := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	var remote_parts := _parse_version(tag_name)
	var local_parts := _parse_version(local_version)

	if remote_parts.is_empty() or local_parts.is_empty():
		return
	if not _is_newer_version(remote_parts, local_parts):
		return

	var download_url := _find_platform_asset_url(best_release)
	if download_url.is_empty():
		return

	var remote_display := "%d.%d.%d" % [remote_parts[0], remote_parts[1], remote_parts[2]]
	var local_display := "%d.%d.%d" % [local_parts[0], local_parts[1], local_parts[2]]
	var notes := str(best_release.get("body", "")).strip_edges()

	await _wait_until_past_splash()
	_show_update_dialog(remote_display, local_display, download_url, notes)


func _pick_highest_release(parsed: Variant) -> Dictionary:
	if parsed is Dictionary:
		return parsed
	if not (parsed is Array):
		return {}
	var best: Dictionary = {}
	var best_parts: Array[int] = []
	for item in parsed:
		if not (item is Dictionary):
			continue
		if bool(item.get("draft", false)) or bool(item.get("prerelease", false)):
			continue
		var parts := _parse_version(str(item.get("tag_name", "")))
		if parts.is_empty():
			continue
		if best_parts.is_empty() or _is_newer_version(parts, best_parts):
			best_parts = parts
			best = item
	return best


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


func _find_platform_asset_url(data: Dictionary) -> String:
	var assets: Variant = data.get("assets", [])
	var os_name := OS.get_name()
	if assets is Array:
		for item in assets:
			if not (item is Dictionary):
				continue
			var asset_name := str(item.get("name", "")).to_lower()
			var url := str(item.get("browser_download_url", ""))
			if url.is_empty():
				continue
			if os_name == "Android" and asset_name.ends_with(".apk"):
				return url
			elif os_name == "Linux" and ("linux" in asset_name) and (asset_name.ends_with(".zip") or asset_name.ends_with(".x86_64")):
				return url
			elif os_name == "Windows" and ("windows" in asset_name or "win" in asset_name) and (asset_name.ends_with(".zip") or asset_name.ends_with(".exe")):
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

	_download_url = download_url
	_apk_ready = false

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
	panel.custom_minimum_size = Vector2(480, 0)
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

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.custom_minimum_size = Vector2(0, 22)
	_progress_bar.visible = false
	vbox.add_child(_progress_bar)

	_status_label = Label.new()
	_status_label.visible = false
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", Color(0.18, 0.45, 0.65))
	vbox.add_child(_status_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vbox.add_child(btn_row)

	_later_btn = _make_button("Más tarde", Color(0.88, 0.86, 0.8), Color(0.18, 0.19, 0.24))
	_later_btn.pressed.connect(_close_dialog)
	btn_row.add_child(_later_btn)

	_update_btn = _make_button("Actualizar ahora", Color(0.22, 0.56, 0.36), Color(0.98, 0.98, 0.96))
	_update_btn.pressed.connect(_on_update_pressed)
	btn_row.add_child(_update_btn)


func _on_update_pressed() -> void:
	if _apk_ready:
		_trigger_android_install()
		return
	if _desktop_ready:
		_apply_desktop_update()
		return

	var os_name := OS.get_name()
	if os_name == "Android" and Engine.has_singleton("ApkInstaller") and _download_url.to_lower().ends_with(".apk"):
		_start_direct_download(APK_USER_PATH, _on_apk_downloaded)
	elif os_name in ["Linux", "Windows"] and _download_url.to_lower().ends_with(".zip"):
		_start_direct_download(ZIP_USER_PATH, _on_desktop_zip_downloaded)
	else:
		OS.shell_open(_download_url)
		if _status_label != null:
			_status_label.text = "Abriendo descarga en el navegador..."
			_status_label.visible = true


func _start_direct_download(target_path: String, callback: Callable) -> void:
	if _download_http != null:
		return

	_update_btn.disabled = true
	_update_btn.text = "Descargando..."
	_progress_bar.value = 0.0
	_progress_bar.visible = true
	_status_label.text = "Conectando con GitHub..."
	_status_label.visible = true

	_download_http = HTTPRequest.new()
	_download_http.use_threads = true
	_download_http.timeout = DOWNLOAD_TIMEOUT_SEC
	_download_http.download_file = target_path
	add_child(_download_http)
	_download_http.request_completed.connect(callback)

	var err := _download_http.request(_download_url, PackedStringArray(["User-Agent: Circuitea2-App"]))
	if err != OK:
		_download_http.queue_free()
		_download_http = null
		set_process(false)
		_update_btn.disabled = false
		_update_btn.text = "Reintentar"
		_status_label.text = "No se pudo iniciar la descarga (código %d)." % err
		return

	set_process(true)


func _on_apk_downloaded(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	_body: PackedByteArray
) -> void:
	set_process(false)
	if _download_http != null:
		_download_http.queue_free()
		_download_http = null

	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_update_btn.disabled = false
		_update_btn.text = "Reintentar"
		_status_label.text = "Error al descargar (HTTP %d). Intenta de nuevo." % response_code
		return

	_progress_bar.value = 100.0
	_apk_ready = true
	_trigger_android_install()


func _on_desktop_zip_downloaded(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	_body: PackedByteArray
) -> void:
	set_process(false)
	if _download_http != null:
		_download_http.queue_free()
		_download_http = null

	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_update_btn.disabled = false
		_update_btn.text = "Reintentar"
		_status_label.text = "Error al descargar (HTTP %d). Intenta de nuevo." % response_code
		return

	_progress_bar.value = 100.0
	_status_label.text = "Extrayendo actualización..."

	var abs_zip := ProjectSettings.globalize_path(ZIP_USER_PATH)
	var staging_abs := ProjectSettings.globalize_path(STAGING_DIR_PATH)
	_clear_dir_recursive(staging_abs)
	DirAccess.make_dir_recursive_absolute(staging_abs)

	if not _extract_zip(abs_zip, staging_abs):
		_update_btn.disabled = false
		_update_btn.text = "Reintentar"
		_status_label.text = "No se pudo extraer el paquete de actualización."
		return

	_desktop_exe_dir = OS.get_executable_path().get_base_dir()
	_desktop_exe_name = OS.get_executable_path().get_file()
	_desktop_staging_dir = staging_abs
	_desktop_fallback_dir = ""

	if not _is_dir_writable(_desktop_exe_dir):
		var dl_dir := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
		var out_dir := dl_dir.path_join("Circuitea2_update")
		_clear_dir_recursive(out_dir)
		_copy_dir_recursive(staging_abs, out_dir)
		_desktop_fallback_dir = out_dir
		_desktop_ready = true
		_update_btn.disabled = false
		_update_btn.text = "Abrir carpeta"
		_status_label.text = "Descarga lista en Descargas/Circuitea2_update."
		return

	_desktop_ready = true
	_apply_desktop_update()


func _apply_desktop_update() -> void:
	if not _desktop_fallback_dir.is_empty():
		OS.shell_open(_desktop_fallback_dir)
		return

	var os_name := OS.get_name()
	if os_name == "Linux":
		var exe_path := OS.get_executable_path()
		var old_path := exe_path + ".old"
		if FileAccess.file_exists(old_path):
			DirAccess.remove_absolute(old_path)
		if FileAccess.file_exists(exe_path):
			DirAccess.rename_absolute(exe_path, old_path)

		_copy_dir_recursive(_desktop_staging_dir, _desktop_exe_dir)

		var target_exe := _desktop_exe_dir.path_join(_desktop_exe_name)
		if not FileAccess.file_exists(target_exe):
			target_exe = _find_first_file(_desktop_exe_dir, ".x86_64")
		if not target_exe.is_empty():
			OS.execute("chmod", ["+x", target_exe])
			OS.create_process(target_exe, [])
			get_tree().quit()
			return

		_status_label.text = "Actualización aplicada. Reinicia Circuitea2."
		_update_btn.disabled = false
		_update_btn.text = "Cerrar"
		_update_btn.pressed.disconnect(_on_update_pressed)
		_update_btn.pressed.connect(func(): get_tree().quit())

	elif os_name == "Windows":
		var ps1_path := ProjectSettings.globalize_path("user://apply_update.ps1")
		var src := _desktop_staging_dir.replace("/", "\\").replace("'", "''")
		var dst := _desktop_exe_dir.replace("/", "\\").replace("'", "''")
		var exe_name := _desktop_exe_name.replace("'", "''")
		var zip_abs := ProjectSettings.globalize_path(ZIP_USER_PATH).replace("/", "\\").replace("'", "''")
		var pid := OS.get_process_id()
		var ps1 := """$ErrorActionPreference = 'Stop'
$targetPid = %d
$src = '%s'
$dst = '%s'
$exeName = '%s'
$zipPath = '%s'
$selfPath = $MyInvocation.MyCommand.Path

for ($i = 0; $i -lt 30; $i++) {
	if (-not (Get-Process -Id $targetPid -ErrorAction SilentlyContinue)) { break }
	Start-Sleep -Milliseconds 500
}
Start-Sleep -Milliseconds 500

$backedUp = @()
try {
	Get-ChildItem -Path $src -Recurse -File | ForEach-Object {
		$rel = $_.FullName.Substring($src.Length).TrimStart('\\')
		$destFile = Join-Path $dst $rel
		$destDir = Split-Path -Parent $destFile
		if (-not (Test-Path $destDir)) {
			New-Item -ItemType Directory -Path $destDir -Force | Out-Null
		}
		if (Test-Path $destFile) {
			$bak = "$destFile.old"
			if (Test-Path $bak) { Remove-Item -Path $bak -Force -ErrorAction SilentlyContinue }
			Move-Item -Path $destFile -Destination $bak -Force
			$backedUp += @{ orig = $destFile; bak = $bak }
		}
		$copied = $false
		for ($r = 0; $r -lt 10; $r++) {
			try {
				Copy-Item -Path $_.FullName -Destination $destFile -Force
				$copied = $true
				break
			} catch {
				Start-Sleep -Milliseconds 500
			}
		}
		if (-not $copied) { throw "Failed to copy $destFile" }
	}
	foreach ($b in $backedUp) {
		Remove-Item -Path $b.bak -Force -ErrorAction SilentlyContinue
	}
	Remove-Item -Path $src -Recurse -Force -ErrorAction SilentlyContinue
	if (Test-Path $zipPath) { Remove-Item -Path $zipPath -Force -ErrorAction SilentlyContinue }
	$exePath = Join-Path $dst $exeName
	if (Test-Path $exePath) {
		Start-Process -FilePath $exePath -WorkingDirectory $dst
	}
} catch {
	foreach ($b in $backedUp) {
		if (Test-Path $b.bak) {
			Move-Item -Path $b.bak -Destination $b.orig -Force -ErrorAction SilentlyContinue
		}
	}
} finally {
	Remove-Item -Path $selfPath -Force -ErrorAction SilentlyContinue
}
""" % [pid, src, dst, exe_name, zip_abs]
		var f := FileAccess.open(ps1_path, FileAccess.WRITE)
		if f != null:
			f.store_string(ps1)
			f.close()
			var child_pid := OS.create_process(
				"powershell.exe",
				["-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-File", ps1_path.replace("/", "\\")]
			)
			if child_pid != -1:
				get_tree().quit()
				return
		_status_label.text = "No se pudo iniciar el instalador automático."
		_update_btn.disabled = false
		_update_btn.text = "Reintentar"


func _extract_zip(zip_path: String, dest_dir: String) -> bool:
	var reader := ZIPReader.new()
	if reader.open(zip_path) != OK:
		return false
	for file_path in reader.get_files():
		if file_path.ends_with("/"):
			DirAccess.make_dir_recursive_absolute(dest_dir.path_join(file_path))
			continue
		var out_path := dest_dir.path_join(file_path)
		DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
		var data := reader.read_file(file_path)
		var out := FileAccess.open(out_path, FileAccess.WRITE)
		if out == null:
			reader.close()
			return false
		out.store_buffer(data)
		out.close()
	reader.close()
	return true


func _is_dir_writable(dir_path: String) -> bool:
	var probe := dir_path.path_join(".circuitea2_write_test")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true


func _copy_dir_recursive(src_dir: String, dst_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst_dir)
	var da := DirAccess.open(src_dir)
	if da == null:
		return
	da.list_dir_begin()
	var entry := da.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var src_item := src_dir.path_join(entry)
			var dst_item := dst_dir.path_join(entry)
			if da.current_is_dir():
				_copy_dir_recursive(src_item, dst_item)
			else:
				DirAccess.copy_absolute(src_item, dst_item)
		entry = da.get_next()
	da.list_dir_end()


func _clear_dir_recursive(dir_path: String) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var entry := da.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var item := dir_path.path_join(entry)
			if da.current_is_dir():
				_clear_dir_recursive(item)
				DirAccess.remove_absolute(item)
			else:
				DirAccess.remove_absolute(item)
		entry = da.get_next()
	da.list_dir_end()


func _find_first_file(dir_path: String, ext: String) -> String:
	var da := DirAccess.open(dir_path)
	if da == null:
		return ""
	da.list_dir_begin()
	var entry := da.get_next()
	while not entry.is_empty():
		if not da.current_is_dir() and entry.ends_with(ext):
			da.list_dir_end()
			return dir_path.path_join(entry)
		entry = da.get_next()
	da.list_dir_end()
	return ""


func _trigger_android_install() -> void:
	if not Engine.has_singleton("ApkInstaller"):
		OS.shell_open(_download_url)
		return

	var installer := Engine.get_singleton("ApkInstaller")
	var abs_path := ProjectSettings.globalize_path(APK_USER_PATH)
	var launched: bool = installer.installApk(abs_path)
	_update_btn.disabled = false
	_update_btn.text = "Instalar ahora"
	if launched:
		_status_label.text = "Instalador abierto. Acepta la actualización en Android."
	else:
		_status_label.text = "Activa 'Permitir de esta fuente' y vuelve a pulsar Instalar ahora."


func _make_button(label_text: String, bg_color: Color, fg_color: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(165, 44)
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
	set_process(false)
	if _download_http != null:
		_download_http.cancel_request()
		_download_http.queue_free()
		_download_http = null
	if _overlay_layer != null:
		_overlay_layer.queue_free()
		_overlay_layer = null
		_status_label = null
		_progress_bar = null
		_update_btn = null
		_later_btn = null
