extends Node

const SETTINGS_PATH := "user://settings.cfg"
const SAVED_CIRCUITS_DIR := "user://saved_circuits"
const BGM_STREAM_PATH := "res://assets/music/fnafie_cozy_goofy.ogg"
const CircuitIO = preload("res://scripts/core/circuit_io.gd")
const IRIS_SHADER: Shader = preload("res://shaders/sketchy_iris.gdshader")

const BUS_MASTER := "Master"
const BUS_MUSIC := "Música"
const BUS_SFX := "Efectos"

const DEFAULT_SQUIGGLE_INTENSITY := 0.06
const MAX_SQUIGGLE_INTENSITY := 0.30

signal settings_changed

# Persisted user settings
var squiggle_enabled: bool = true
var squiggle_intensity: float = DEFAULT_SQUIGGLE_INTENSITY
var volume_master: float = 1.0
var volume_music: float = 0.75
var volume_sfx: float = 1.0

# Launch state passed from MainMenu -> Main workspace
# Modes: "lessons", "circuit_preset", "circuit_user", "circuit_new"
var launch_mode: String = "lessons"
var launch_lesson_id: int = LessonManager.LessonId.LESSON_1_ANATOMY
var launch_preset_key: String = ""
var launch_user_circuit_id: String = ""
var launch_user_circuit_name: String = ""

# Global persistent BGM player (keeps music smooth between Menu & Workspace)
var _bgm_player: AudioStreamPlayer = null


func _ready() -> void:
	_ensure_audio_buses()
	_ensure_saved_circuits_dir()
	load_settings()
	apply_all_settings()
	_setup_global_bgm()


func _ensure_audio_buses() -> void:
	if AudioServer.get_bus_index(BUS_MUSIC) == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, BUS_MUSIC)
		AudioServer.set_bus_send(idx, BUS_MASTER)
	if AudioServer.get_bus_index(BUS_SFX) == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, BUS_SFX)
		AudioServer.set_bus_send(idx, BUS_MASTER)


func _setup_global_bgm() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "GlobalBgmPlayer"
	_bgm_player.bus = BUS_MUSIC
	var stream := load(BGM_STREAM_PATH)
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	_bgm_player.stream = stream
	_bgm_player.volume_db = -4.0
	_bgm_player.finished.connect(func():
		if _bgm_player != null and _bgm_player.stream != null:
			_bgm_player.play()
	)
	add_child(_bgm_player)


func ensure_bgm_playing() -> void:
	if _bgm_player != null and _bgm_player.stream != null and not _bgm_player.playing:
		_bgm_player.play()


func is_bgm_playing() -> bool:
	return _bgm_player != null and _bgm_player.playing


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	squiggle_enabled = bool(cfg.get_value("visual", "squiggle_enabled", true))
	squiggle_intensity = clampf(float(cfg.get_value("visual", "squiggle_intensity", DEFAULT_SQUIGGLE_INTENSITY)), 0.0, MAX_SQUIGGLE_INTENSITY)
	volume_master = clampf(float(cfg.get_value("audio", "master", 1.0)), 0.0, 1.0)
	volume_music = clampf(float(cfg.get_value("audio", "music", 0.75)), 0.0, 1.0)
	volume_sfx = clampf(float(cfg.get_value("audio", "sfx", 1.0)), 0.0, 1.0)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("visual", "squiggle_enabled", squiggle_enabled)
	cfg.set_value("visual", "squiggle_intensity", squiggle_intensity)
	cfg.set_value("audio", "master", volume_master)
	cfg.set_value("audio", "music", volume_music)
	cfg.set_value("audio", "sfx", volume_sfx)
	cfg.save(SETTINGS_PATH)


func apply_all_settings() -> void:
	_apply_bus_volume(BUS_MASTER, volume_master)
	_apply_bus_volume(BUS_MUSIC, volume_music)
	_apply_bus_volume(BUS_SFX, volume_sfx)
	_apply_squiggle_overlay()
	settings_changed.emit()


func set_squiggle_enabled(enabled: bool) -> void:
	squiggle_enabled = enabled
	_apply_squiggle_overlay()
	save_settings()
	settings_changed.emit()


func set_squiggle_intensity(intensity: float) -> void:
	squiggle_intensity = clampf(intensity, 0.0, MAX_SQUIGGLE_INTENSITY)
	_apply_squiggle_overlay()
	save_settings()
	settings_changed.emit()


func set_bus_volume(bus_name: String, linear_val: float) -> void:
	var clamped := clampf(linear_val, 0.0, 1.0)
	match bus_name:
		BUS_MASTER:
			volume_master = clamped
		BUS_MUSIC:
			volume_music = clamped
		BUS_SFX:
			volume_sfx = clamped
	_apply_bus_volume(bus_name, clamped)
	save_settings()
	settings_changed.emit()


func _apply_bus_volume(bus_name: String, linear_val: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	if linear_val <= 0.001:
		AudioServer.set_bus_mute(idx, true)
		AudioServer.set_bus_volume_db(idx, -80.0)
	else:
		AudioServer.set_bus_mute(idx, false)
		AudioServer.set_bus_volume_db(idx, linear_to_db(linear_val))


func _apply_squiggle_overlay() -> void:
	if has_node("/root/SquiggleOverlay"):
		var overlay := get_node("/root/SquiggleOverlay")
		if overlay.has_method("set_squiggle_enabled"):
			overlay.set_squiggle_enabled(squiggle_enabled)
		if overlay.has_method("set_squiggle_intensity"):
			overlay.set_squiggle_intensity(squiggle_intensity)


# --- Saved Circuits Library (user://saved_circuits/) ---

func _ensure_saved_circuits_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVED_CIRCUITS_DIR))


func get_saved_circuit_path(circuit_id: String) -> String:
	var clean_id := circuit_id
	if not clean_id.to_lower().ends_with(CircuitIO.EXTENSION):
		clean_id += CircuitIO.EXTENSION
	return SAVED_CIRCUITS_DIR.path_join(clean_id)


func _sanitize_id(raw_name: String) -> String:
	var s := raw_name.strip_edges().to_lower()
	var out := ""
	for i in range(s.length()):
		var ch := s[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
		elif ch == " ":
			out += "_"
	if out.is_empty():
		out = "circuito"
	return out


func list_saved_circuits() -> Array[Dictionary]:
	_ensure_saved_circuits_dir()
	var results: Array[Dictionary] = []
	var d := DirAccess.open(SAVED_CIRCUITS_DIR)
	if d == null:
		return results
	d.list_dir_begin()
	var fname := d.get_next()
	while not fname.is_empty():
		if not d.current_is_dir() and fname.to_lower().ends_with(CircuitIO.EXTENSION):
			var full_path := SAVED_CIRCUITS_DIR.path_join(fname)
			var f := FileAccess.open(full_path, FileAccess.READ)
			if f != null:
				var text := f.get_as_text()
				f.close()
				var parsed = JSON.parse_string(text)
				var display_name := fname.get_basename()
				var saved_at := ""
				var comp_count := 0
				var wire_count := 0
				if parsed is Dictionary:
					display_name = str(parsed.get("name", display_name))
					saved_at = str(parsed.get("saved_at", ""))
					var comps = parsed.get("components", {})
					if comps is Dictionary:
						comp_count = comps.size()
					var pw = parsed.get("proto_wires", [])
					if pw is Array:
						wire_count = pw.size()
				results.append({
					"id": fname.get_basename(),
					"name": display_name,
					"path": full_path,
					"saved_at": saved_at,
					"comp_count": comp_count,
					"wire_count": wire_count,
				})
		fname = d.get_next()
	d.list_dir_end()
	results.sort_custom(func(a, b): return str(a["saved_at"]) > str(b["saved_at"]))
	return results


func save_user_circuit(circuit: CircuitData, display_name: String, existing_id: String = "") -> Dictionary:
	_ensure_saved_circuits_dir()
	var cname := display_name.strip_edges()
	if cname.is_empty():
		cname = "Mi Circuito"
	var cid := existing_id.strip_edges()
	if cid.is_empty():
		var base := _sanitize_id(cname)
		var ts := str(Time.get_unix_time_from_system()).replace(".", "")
		cid = "%s_%s" % [base, ts.right(6)]
	var path := get_saved_circuit_path(cid)
	var res := CircuitIO.save_to_path(circuit, path, cname)
	if res.get("ok", false):
		return {"ok": true, "id": cid, "name": cname, "path": path, "error": ""}
	return {"ok": false, "id": cid, "name": cname, "path": path, "error": res.get("error", "Error al guardar.")}


func load_user_circuit(circuit_id: String) -> Dictionary:
	var path := get_saved_circuit_path(circuit_id)
	return CircuitIO.load_from_path(path)


func delete_user_circuit(circuit_id: String) -> bool:
	var path := get_saved_circuit_path(circuit_id)
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK


const AUTOSAVE_CIRCUIT_PATH := "user://autosave_circuit.krk"


func has_autosave_circuit() -> bool:
	return FileAccess.file_exists(AUTOSAVE_CIRCUIT_PATH)


func save_autosave_circuit(circuit: CircuitData, display_name: String) -> Dictionary:
	var cname := display_name.strip_edges()
	if cname.is_empty():
		cname = "Nuevo Circuito"
	return CircuitIO.save_to_path(circuit, AUTOSAVE_CIRCUIT_PATH, cname)


func load_autosave_circuit() -> Dictionary:
	if not has_autosave_circuit():
		return {"ok": false, "error": "No hay circuito auto-guardado."}
	return CircuitIO.load_from_path(AUTOSAVE_CIRCUIT_PATH)


func clear_autosave_circuit() -> void:
	if FileAccess.file_exists(AUTOSAVE_CIRCUIT_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(AUTOSAVE_CIRCUIT_PATH))


func import_external_circuit_to_library(external_path: String) -> Dictionary:
	var res := CircuitIO.load_from_path(external_path)
	if not res.get("ok", false) or res.get("circuit") == null:
		return {"ok": false, "error": res.get("error", "No se pudo leer el archivo .krk.")}
	var cname: String = str(res.get("name", external_path.get_file().get_basename()))
	var cd: CircuitData = res["circuit"]
	return save_user_circuit(cd, cname)


func build_builtin_circuit(preset_key: String) -> CircuitData:
	var lm := LessonManager.new()
	match preset_key:
		"voltmeter":
			var setup := lm.start_lesson(LessonManager.LessonId.LESSON_5_VOLTMETER)
			return setup["circuit"]
		"func_gen":
			var setup := lm.start_lesson(LessonManager.LessonId.LESSON_6_FUNC_GEN)
			return setup["circuit"]
	return CircuitData.new()


var _is_scene_transitioning: bool = false


## Transitions to `scene_path` by capturing the current viewport and tearing it apart while async-loading the next scene.
func transition_to_scene(scene_path: String) -> void:
	if _is_scene_transitioning:
		return
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	var vp_tex := tree.root.get_texture()
	var img: Image = vp_tex.get_image() if vp_tex != null else null
	if img == null or img.is_empty():
		tree.change_scene_to_file(scene_path)
		return
	_is_scene_transitioning = true

	ResourceLoader.load_threaded_request(scene_path)

	var layer := CanvasLayer.new()
	layer.layer = 100

	var rect := TextureRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.texture = ImageTexture.create_from_image(img)
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	var mat: ShaderMaterial = null
	var shader := load("res://shaders/eraser_wipe.gdshader") as Shader
	if shader != null:
		mat = ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("progress", 0.0)
		mat.set_shader_parameter("smudge_color", Color(0.97, 0.96, 0.94, 1.0))
		mat.set_shader_parameter("ink_color", Color(0.10, 0.12, 0.16, 1.0))
		rect.material = mat
	layer.add_child(rect)
	tree.root.add_child(layer)

	var sfx := get_node_or_null("/root/SketchySfx")
	if sfx != null and sfx.has_method("play_eraser"):
		sfx.play_eraser()

	if mat != null:
		# Fase inicial de arrugado mientras la escena carga en segundo plano
		var crumple_tween := layer.create_tween()
		crumple_tween.tween_property(mat, "shader_parameter/progress", 0.06, 0.10).from(0.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		await crumple_tween.finished

	while ResourceLoader.load_threaded_get_status(scene_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await tree.process_frame

	var loaded_res := ResourceLoader.load_threaded_get(scene_path) as PackedScene
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if loaded_res != null:
		tree.change_scene_to_packed(loaded_res)
	else:
		tree.change_scene_to_file(scene_path)

	if mat != null:
		var tear_tween := layer.create_tween()
		tear_tween.tween_property(mat, "shader_parameter/progress", 1.0, 0.50).from(0.06).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tear_tween.finished.connect(func() -> void:
			_is_scene_transitioning = false
			layer.queue_free()
		)
	else:
		var fade_in := layer.create_tween()
		fade_in.tween_property(rect, "modulate:a", 0.0, 0.30)
		fade_in.finished.connect(func() -> void:
			_is_scene_transitioning = false
			layer.queue_free()
		)
