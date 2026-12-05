extends Node

## Goofy & Sketchy procedural sound effects manager.
## Strictly routes all SFX through the "Efectos" audio bus.

const SFX_BUS_NAME := &"Efectos"
const SAMPLE_RATE := 22050
const POOL_SIZE := 10

var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _last_spark_ms: int = 0
var _last_step_ms: int = 0
var _last_hover_ms: int = 0
var _step_combo: int = 0


func _ready() -> void:
	var target_bus := _resolve_sfx_bus()
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SketchySfxPlayer_%d" % i
		p.bus = target_bus
		add_child(p)
		_players.append(p)
	_build_all_streams()


func _resolve_sfx_bus() -> StringName:
	if AudioServer.get_bus_index(SFX_BUS_NAME) != -1:
		return SFX_BUS_NAME
	return &"Master"


func _play(key: String, volume_db: float = -4.0, pitch_min: float = 0.94, pitch_max: float = 1.07) -> void:
	if not _streams.has(key):
		return
	var player: AudioStreamPlayer = null
	for p in _players:
		if not p.playing:
			player = p
			break
	if player == null:
		player = _players[0]
	player.bus = _resolve_sfx_bus()
	player.stream = _streams[key]
	player.volume_db = volume_db
	player.pitch_scale = randf_range(pitch_min, pitch_max)
	player.play()


func play_grab() -> void:
	_play("grab", -3.0, 0.94, 1.08)


func play_drop() -> void:
	_play("drop", -2.5, 0.92, 1.06)


func play_rotate() -> void:
	_play("rotate", -3.0, 0.93, 1.08)


func play_select() -> void:
	_play("select", -5.0, 0.95, 1.10)


func play_wire_start() -> void:
	_step_combo = 0
	_play("wire_start", -4.0, 0.96, 1.06)


func play_wire_step() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_step_ms < 55:
		return
	_last_step_ms = now
	_step_combo = mini(_step_combo + 1, 10)
	var base_pitch := 0.92 + float(_step_combo) * 0.035
	_play("wire_step", -9.0, base_pitch - 0.03, base_pitch + 0.03)


func play_wire_snap() -> void:
	_step_combo = 0
	_play("wire_snap", -2.0, 0.95, 1.06)


func play_delete() -> void:
	_play("delete", -3.5, 0.92, 1.06)


func play_spark() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_spark_ms < 240:
		return
	_last_spark_ms = now
	_play("spark", -12.0, 0.88, 1.24)


func play_ui_click() -> void:
	_play("ui_click", -6.0, 0.96, 1.08)


func play_ui_hover() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_hover_ms < 70:
		return
	_last_hover_ms = now
	_play("ui_hover", -15.0, 0.95, 1.12)


func play_cancel() -> void:
	_play("cancel", -6.0, 0.94, 1.04)


func play_eraser() -> void:
	_play("eraser", -3.0, 0.94, 1.06)


func _build_all_streams() -> void:
	_streams["grab"] = _synth_grab()
	_streams["drop"] = _synth_drop()
	_streams["rotate"] = _synth_rotate()
	_streams["select"] = _synth_select()
	_streams["wire_start"] = _synth_wire_start()
	_streams["wire_step"] = _synth_wire_step()
	_streams["wire_snap"] = _synth_wire_snap()
	_streams["delete"] = _synth_delete()
	_streams["spark"] = _synth_spark()
	_streams["ui_click"] = _synth_ui_click()
	_streams["ui_hover"] = _synth_ui_hover()
	_streams["cancel"] = _synth_cancel()
	_streams["eraser"] = _synth_eraser()


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var s := clampi(int(clampf(samples[i], -1.0, 1.0) * 32767.0), -32768, 32767)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav


## Crisp paper crumple + rip sound for torn-paper transition
func _synth_eraser() -> AudioStreamWAV:
	var dur := 0.58
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 94217
	var hp_prev_in := 0.0
	var hp := 0.0
	var lp := 0.0
	var crinkle_env := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		# Phase 1 (0.00 - 0.18s): quick paper crumple snaps
		var env := 0.0
		if t < 0.22:
			if rng.randf() < 0.035:
				crinkle_env = rng.randf_range(0.55, 1.0)
			crinkle_env *= 0.985
			env = crinkle_env * smoothstep(0.0, 0.02, t)
		# Phase 2 (0.14 - 0.54s): crisp tearing "RRRIP!" bursts
		var rip_env := 0.0
		if t >= 0.12:
			var rt := (t - 0.12) / 0.44
			if rt < 1.0:
				var pulse := 0.55 + 0.45 * sin(rt * TAU * 7.5)
				rip_env = sin(rt * PI) * pulse
		var total_env := maxf(env * 0.75, rip_env)
		var noise := rng.randf_range(-1.0, 1.0)
		# Crisp high-mid paper fiber snap
		hp = 0.82 * (hp + noise - hp_prev_in)
		hp_prev_in = noise
		lp = lerpf(lp, hp, 0.45)
		buf[i] = clampf(lp * total_env * 0.85, -1.0, 1.0)
	return _make_wav(buf)


## Goofy upward rubbery "bloop-pop!" when grabbing an object
func _synth_grab() -> AudioStreamWAV:
	var dur := 0.13
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var phase2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		var freq := 240.0 + 520.0 * pow(u, 0.65) + 45.0 * sin(u * TAU * 3.0)
		phase += TAU * freq / SAMPLE_RATE
		phase2 += TAU * (freq * 1.5) / SAMPLE_RATE
		var env := sin(minf(u / 0.15, 1.0) * PI * 0.5) * pow(1.0 - u, 1.45)
		var tap := (rng.randf() * 2.0 - 1.0) * exp(-t * 140.0) * 0.25
		buf[i] = (sin(phase) * 0.65 + sin(phase2) * 0.22 + tap) * env * 0.85
	return _make_wav(buf)


## Tactile downward "plop-tok!" when dropping/placing an object
func _synth_drop() -> AudioStreamWAV:
	var dur := 0.14
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 202
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		var freq := 490.0 * exp(-u * 2.4) + 155.0 + 28.0 * sin(u * TAU * 2.5)
		phase += TAU * freq / SAMPLE_RATE
		var env := minf(u * 18.0, 1.0) * exp(-u * 4.2)
		var click := (rng.randf() * 2.0 - 1.0) * exp(-t * 190.0) * 0.35
		buf[i] = (sin(phase) * 0.72 + sin(phase * 2.0) * 0.14 + click) * env * 0.9
	return _make_wav(buf)


## Cartoon springy "woosh-boing!" matching overshoot rotation
func _synth_rotate() -> AudioStreamWAV:
	var dur := 0.22
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 303
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		# Pitch rises quickly, overshoots, then wobbles like a spring!
		var overshoot := exp(-u * 5.0) * sin(u * TAU * 3.8)
		var freq := 310.0 + 360.0 * (1.0 - exp(-u * 10.0)) + 150.0 * overshoot
		phase += TAU * freq / SAMPLE_RATE
		var env := minf(u * 20.0, 1.0) * pow(1.0 - u, 1.25)
		var whoosh := (rng.randf() * 2.0 - 1.0) * exp(-absf(u - 0.18) * 14.0) * 0.18
		var body := (sin(phase) * 0.62 + sin(phase * 2.0) * 0.18) * env
		buf[i] = (body + whoosh) * 0.85
	return _make_wav(buf)


## Cute sketchy pencil "tock-blip" on selection
func _synth_select() -> AudioStreamWAV:
	var dur := 0.085
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		var freq := 440.0 + 210.0 * u
		phase += TAU * freq / SAMPLE_RATE
		var env := minf(u * 24.0, 1.0) * pow(1.0 - u, 1.8)
		var scratch := (rng.randf() * 2.0 - 1.0) * exp(-t * 110.0) * 0.22
		buf[i] = (sin(phase) * 0.65 + scratch) * env * 0.8
	return _make_wav(buf)


## Metallic copper "snick-zzip!" when starting a wire
func _synth_wire_start() -> AudioStreamWAV:
	var dur := 0.11
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 505
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		var freq := 680.0 + 460.0 * u
		phase += TAU * freq / SAMPLE_RATE
		var env := minf(u * 25.0, 1.0) * exp(-u * 4.5)
		var crackle := (rng.randf() * 2.0 - 1.0) * (0.35 if (i % 19 < 5) else 0.08) * exp(-u * 5.0)
		buf[i] = (sin(phase) * 0.5 + sin(phase * 2.7) * 0.2 + crackle) * env * 0.85
	return _make_wav(buf)


## Subtle sketchy graphite/wire corner tick while tracing a staircase
func _synth_wire_step() -> AudioStreamWAV:
	var dur := 0.048
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 606
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		var freq := 540.0 + 180.0 * u
		phase += TAU * freq / SAMPLE_RATE
		var env := minf(u * 30.0, 1.0) * pow(1.0 - u, 2.0)
		var grit := (rng.randf() * 2.0 - 1.0) * 0.25 * exp(-u * 6.0)
		buf[i] = (sin(phase) * 0.55 + grit) * env * 0.7
	return _make_wav(buf)


## Satisfying "zzt-POP!" electric snap + bright harmonic chime when connecting wire
func _synth_wire_snap() -> AudioStreamWAV:
	var dur := 0.18
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 707
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		var f1 := 520.0 + 420.0 * minf(u * 4.0, 1.0)
		var f2 := f1 * 1.5
		p1 += TAU * f1 / SAMPLE_RATE
		p2 += TAU * f2 / SAMPLE_RATE
		var pop_env := minf(u * 30.0, 1.0) * exp(-u * 5.0)
		var zzt := (rng.randf() * 2.0 - 1.0) * exp(-t * 55.0) * (0.55 if (i % 13 < 4) else 0.12)
		buf[i] = (sin(p1) * 0.55 + sin(p2) * 0.30) * pop_env + zzt * 0.65
	return _make_wav(buf)


## Goofy cartoon "bwoop-poof!" when erasing/deleting
func _synth_delete() -> AudioStreamWAV:
	var dur := 0.19
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		var freq := 580.0 * pow(1.0 - u * 0.78, 1.6) + 95.0
		phase += TAU * freq / SAMPLE_RATE
		var env := minf(u * 20.0, 1.0) * pow(1.0 - u, 1.2)
		var poof := (rng.randf() * 2.0 - 1.0) * exp(-absf(u - 0.55) * 8.0) * 0.25
		buf[i] = (sin(phase) * 0.62 + poof) * env * 0.85
	return _make_wav(buf)


## Tiny playful electric crackle for copper tip sparks
func _synth_spark() -> AudioStreamWAV:
	var dur := 0.065
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		phase += TAU * (1800.0 + 900.0 * sin(u * TAU * 5.0)) / SAMPLE_RATE
		var burst := 1.0 if (i % 23 < 7) else 0.15
		var env := pow(1.0 - u, 1.5) * burst
		var nz := (rng.randf() * 2.0 - 1.0) * 0.65
		buf[i] = (nz + sin(phase) * 0.35) * env * 0.65
	return _make_wav(buf)


## Bubbly wooden tap for UI button clicks
func _synth_ui_click() -> AudioStreamWAV:
	var dur := 0.075
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / SAMPLE_RATE
		var u := t / dur
		var freq := 520.0 + 280.0 * (1.0 - u)
		phase += TAU * freq / SAMPLE_RATE
		var env := minf(u * 35.0, 1.0) * exp(-u * 6.5)
		buf[i] = sin(phase) * env * 0.75
	return _make_wav(buf)


## Tiny paper brush tick for UI hover
func _synth_ui_hover() -> AudioStreamWAV:
	var dur := 0.035
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var u := float(i) / float(n)
		phase += TAU * 720.0 / SAMPLE_RATE
		var env := sin(u * PI)
		buf[i] = sin(phase) * env * 0.45
	return _make_wav(buf)


## Gentle downward "blup" for cancel/right-click
func _synth_cancel() -> AudioStreamWAV:
	var dur := 0.10
	var n := int(dur * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var u := float(i) / float(n)
		var freq := 380.0 - 160.0 * u
		phase += TAU * freq / SAMPLE_RATE
		var env := minf(u * 25.0, 1.0) * pow(1.0 - u, 1.5)
		buf[i] = sin(phase) * env * 0.7
	return _make_wav(buf)
