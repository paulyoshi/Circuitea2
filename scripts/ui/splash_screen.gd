extends Node

const MAIN_SCENE_PATH := "res://scenes/main_menu.tscn"

const INK_COLOR := Color(0.10, 0.12, 0.16, 1.0)
const ACCENT_BLUE := Color(0.22, 0.45, 0.78, 1.0)
const SUCCESS_GREEN := Color(0.18, 0.56, 0.34, 1.0)
const PAPER_FILL := Color(1.0, 1.0, 1.0, 0.96)
const BAR_TRACK := Color(0.91, 0.92, 0.95, 1.0)

const FAKE_STEPS := [
	{"target": 0.16, "speed": 0.48, "pause": 0.14, "text": "Desempolvando la protoboard..."},
	{"target": 0.34, "speed": 0.36, "pause": 0.22, "text": "Buscando cables que sí funcionen..."},
	{"target": 0.58, "speed": 0.55, "pause": 0.18, "text": "Verificando la Ley de Ohm..."},
	{"target": 0.79, "speed": 0.30, "pause": 0.28, "text": "Evitando cortocircuitos sospechosos..."},
	{"target": 0.93, "speed": 0.22, "pause": 0.20, "text": "Conectando LEDs sin quemarlos..."},
	{"target": 0.99, "speed": 0.12, "pause": 0.35, "text": "Apretando el último cablecito..."},
]

@onready var overlay_layer: CanvasLayer = $SplashLayer
@onready var bg_rect: ColorRect = $SplashLayer/BgRect
@onready var center_box: VBoxContainer = $SplashLayer/CenterWrap/ContentBox
@onready var title_label: Label = $SplashLayer/CenterWrap/ContentBox/TitleLabel
@onready var spinner_canvas: Control = $SplashLayer/CenterWrap/ContentBox/SpinnerCanvas
@onready var bar_canvas: Control = $SplashLayer/CenterWrap/ContentBox/BarCanvas
@onready var status_row: HBoxContainer = $SplashLayer/CenterWrap/ContentBox/StatusRow
@onready var status_label: Label = $SplashLayer/CenterWrap/ContentBox/StatusRow/StatusLabel
@onready var percent_label: Label = $SplashLayer/CenterWrap/ContentBox/StatusRow/PercentLabel
@onready var chime_player: AudioStreamPlayer = $ChimePlayer

var _elapsed: float = 0.0
var _boil_frame: int = 0
var _boil_timer: float = 0.0

var _spinner_angle: float = 0.0
var _spinner_arc_ratio: float = 0.74
var _spinner_completed: bool = false
var _spinner_check_alpha: float = 0.0
var _spinner_scale: float = 1.0

var _fake_progress: float = 0.0
var _step_index: int = 0
var _pause_remaining: float = 0.08
var _scene_loaded: bool = false
var _transition_started: bool = false


func _ready() -> void:
	center_box.modulate.a = 0.0
	center_box.scale = Vector2(0.95, 0.95)
	center_box.pivot_offset = Vector2(220.0, 140.0)

	spinner_canvas.draw.connect(_draw_sketchy_spinner)
	bar_canvas.draw.connect(_draw_fake_loading_bar)

	status_label.text = FAKE_STEPS[0]["text"]
	percent_label.text = "0%"

	ResourceLoader.load_threaded_request(MAIN_SCENE_PATH)

	var intro_tween := create_tween().set_parallel(true)
	intro_tween.tween_property(center_box, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	intro_tween.tween_property(center_box, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_elapsed += delta
	_boil_timer += delta
	if _boil_timer >= 0.11:
		_boil_timer = 0.0
		_boil_frame += 1

	# Giro del circulito incompleto con respiración sutil del arco
	if not _spinner_completed:
		_spinner_angle += delta * 4.2
		_spinner_arc_ratio = 0.72 + sin(_elapsed * 2.6) * 0.08
	else:
		_spinner_arc_ratio = lerpf(_spinner_arc_ratio, 1.0, clampf(delta * 10.0, 0.0, 1.0))

	# Verificar estado de carga real en segundo plano
	if not _scene_loaded:
		var load_status := ResourceLoader.load_threaded_get_status(MAIN_SCENE_PATH)
		if load_status == ResourceLoader.THREAD_LOAD_LOADED:
			_scene_loaded = true
		elif load_status == ResourceLoader.THREAD_LOAD_FAILED or load_status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_scene_loaded = true

	# Lógica de la barra de carga falsa estilo FNAFIE (ráfagas + pausas)
	if not _transition_started:
		_update_fake_bar(delta)

	spinner_canvas.queue_redraw()
	bar_canvas.queue_redraw()


func _update_fake_bar(delta: float) -> void:
	if _step_index < FAKE_STEPS.size():
		var step: Dictionary = FAKE_STEPS[_step_index]
		var target: float = step["target"]
		var speed: float = step["speed"]

		if _fake_progress < target:
			var jitter := 0.85 + 0.35 * sin(_elapsed * 17.0 + float(_step_index))
			_fake_progress = minf(target, _fake_progress + speed * jitter * delta)
			status_label.text = step["text"]
		else:
			if _pause_remaining <= 0.0:
				_pause_remaining = step["pause"]
			else:
				_pause_remaining -= delta
				if _pause_remaining <= 0.0:
					_step_index += 1
					if _step_index < FAKE_STEPS.size():
						status_label.text = FAKE_STEPS[_step_index]["text"]
	else:
		# Esperar a que el juego termine de cargar si aún no está listo
		if _scene_loaded:
			_fake_progress = 1.0
			_start_finish_transition()
		else:
			_fake_progress = 0.99
			status_label.text = "Casi listo..."

	percent_label.text = "%d%%" % int(round(_fake_progress * 100.0))


func _start_finish_transition() -> void:
	if _transition_started:
		return
	_transition_started = true
	_spinner_completed = true
	status_label.text = "¡Listo para armar circuitos!"
	percent_label.text = "100%"

	if chime_player != null and chime_player.stream != null:
		chime_player.play()

	# 1. Pequeño pop de confirmación: el arco cierra en círculo completo y aparece el check
	var pop_tween := create_tween().set_parallel(true)
	pop_tween.tween_method(func(v: float) -> void: _spinner_check_alpha = v, 0.0, 1.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	pop_tween.tween_method(func(v: float) -> void: _spinner_scale = v, 1.0, 1.14, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop_tween.chain().tween_method(func(v: float) -> void: _spinner_scale = v, 1.14, 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await pop_tween.finished

	await get_tree().create_timer(0.18).timeout

	# 2. Instanciar la escena principal debajo del overlay de la splash screen
	var packed: PackedScene = ResourceLoader.load_threaded_get(MAIN_SCENE_PATH) as PackedScene
	if packed == null:
		packed = load(MAIN_SCENE_PATH) as PackedScene
	if packed != null:
		var main_instance := packed.instantiate()
		get_tree().root.add_child(main_instance)
		get_tree().current_scene = main_instance

	# 3. Desvanecer suavemente la UI de carga hacia arriba
	center_box.pivot_offset = center_box.size * 0.5
	var ui_out := create_tween().set_parallel(true)
	ui_out.tween_property(center_box, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	ui_out.tween_property(center_box, "scale", Vector2(0.90, 0.90), 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	await ui_out.finished

	# 4. Transición circular sketchy (iris) revelando el juego ya cargado
	var mat := bg_rect.material as ShaderMaterial
	if mat != null:
		var iris_tween := create_tween()
		iris_tween.tween_method(
			func(p: float) -> void: mat.set_shader_parameter("progress", p),
			0.0,
			1.0,
			0.62
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		await iris_tween.finished
	else:
		var fade_tween := create_tween()
		fade_tween.tween_property(bg_rect, "modulate:a", 0.0, 0.45)
		await fade_tween.finished

	queue_free()


func _draw_sketchy_spinner() -> void:
	var center := spinner_canvas.size * 0.5
	var base_radius := 36.0 * _spinner_scale
	var segments := 36

	# Guía circular tenue hecha a lápiz
	var guide_pts := PackedVector2Array()
	for i in range(segments + 1):
		var a := TAU * float(i) / float(segments)
		var w := sin(a * 5.0 + float(_boil_frame) * 0.8) * 1.1
		guide_pts.append(center + Vector2(cos(a), sin(a)) * (base_radius + w))
	spinner_canvas.draw_polyline(guide_pts, Color(0.15, 0.18, 0.24, 0.14), 1.6, true)

	# Arco incompleto giratorio con 2 pasadas sketchy de tinta
	var arc_len := TAU * _spinner_arc_ratio
	var stroke_color := INK_COLOR.lerp(SUCCESS_GREEN, _spinner_check_alpha)
	var accent_color := ACCENT_BLUE.lerp(SUCCESS_GREEN, _spinner_check_alpha)
	accent_color.a = 0.38

	for pass_idx in range(2):
		var pts := PackedVector2Array()
		var sub_steps := 32
		var phase := float(_boil_frame) * 1.7 + float(pass_idx) * 2.3
		var radius_bias := 0.0 if pass_idx == 0 else 1.4
		for i in range(sub_steps + 1):
			var frac := float(i) / float(sub_steps)
			var a := _spinner_angle + frac * arc_len
			var jitter := sin(frac * 18.0 + phase) * 1.15 + cos(frac * 11.0 - phase * 0.7) * 0.7
			var r := base_radius + radius_bias + jitter
			pts.append(center + Vector2(cos(a), sin(a)) * r)

		var width := 4.4 if pass_idx == 0 else 2.0
		var col := stroke_color if pass_idx == 0 else accent_color
		spinner_canvas.draw_polyline(pts, col, width, true)

		# Puntas redondeadas sketchy en ambos extremos del arco
		if pass_idx == 0 and pts.size() >= 2:
			spinner_canvas.draw_circle(pts[0], 2.4, stroke_color)
			spinner_canvas.draw_circle(pts[pts.size() - 1], 2.4, stroke_color)

	# Pequeña palomita sketchy en el centro al terminar de cargar
	if _spinner_check_alpha > 0.01:
		var check_col := SUCCESS_GREEN
		check_col.a = _spinner_check_alpha
		var p1 := center + Vector2(-12.0, 1.0) * _spinner_scale
		var p2 := center + Vector2(-3.0, 10.0) * _spinner_scale
		var p3 := center + Vector2(14.0, -9.0) * _spinner_scale
		spinner_canvas.draw_polyline(PackedVector2Array([p1, p2, p3]), check_col, 4.2, true)
		spinner_canvas.draw_polyline(
			PackedVector2Array([p1 + Vector2(0.8, -0.8), p2 + Vector2(0.5, 0.7), p3 + Vector2(-0.8, 0.6)]),
			Color(check_col.r, check_col.g, check_col.b, check_col.a * 0.45),
			2.0,
			true
		)


func _draw_fake_loading_bar() -> void:
	var w := bar_canvas.size.x
	var h := bar_canvas.size.y
	var pad_x := 8.0
	var bar_h := 24.0
	var top_y := (h - bar_h) * 0.5
	var rect := Rect2(pad_x, top_y, w - pad_x * 2.0, bar_h)

	# Fondo interior de la barra
	bar_canvas.draw_rect(rect, BAR_TRACK, true)

	# Relleno recto y continuo de color entero
	var fill_w := rect.size.x * clampf(_fake_progress, 0.0, 1.0)
	if fill_w > 0.0:
		var fill_color := ACCENT_BLUE.lerp(SUCCESS_GREEN, _spinner_check_alpha)
		bar_canvas.draw_rect(Rect2(rect.position, Vector2(fill_w, rect.size.y)), fill_color, true)

	# Marco exterior recto
	bar_canvas.draw_rect(rect, INK_COLOR, false, 2.0)
