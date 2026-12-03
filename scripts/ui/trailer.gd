extends Control

## Escena de trailer para Circuitea 2.
## Paso 0: Cuadrícula de cuaderno en blanco.
## Paso 1 (Espacio): Aparece el logo "Circuitea 2" arriba al centro con efecto bouncy sketchy.
## Paso 2 (Espacio): Aparece "Disponible en GitHub" junto con Windows, Linux y Android, todo con efecto bouncy sketchy.
## Tecla R / Backspace: Reinicia al paso 0 para repetir tomas.

const FONT_TITLE: Font = preload("res://assets/fonts/CabinSketch-Bold.ttf")
const FONT_UI: Font = preload("res://assets/fonts/PatrickHand-Regular.ttf")

const PAPER_BG := Color(0.97, 0.97, 0.985, 1.0)
const GRID_LINE := Color(0.76, 0.84, 0.94, 0.34)
const MARGIN_RED := Color(0.92, 0.46, 0.48, 0.32)
const INK_COLOR := Color(0.11, 0.14, 0.20, 1.0)
const INK_MUTED := Color(0.32, 0.37, 0.46, 1.0)
const ACCENT_BLUE := Color(0.18, 0.52, 0.84, 1.0)
const FIECHAN_BLUE := Color(0.22, 0.71, 1.0, 1.0)
const GITHUB_DARK := Color(0.14, 0.16, 0.21, 1.0)
const WIN_BLUE := Color(0.15, 0.52, 0.88, 1.0)
const LINUX_AMBER := Color(0.88, 0.56, 0.14, 1.0)
const ANDROID_GREEN := Color(0.20, 0.64, 0.34, 1.0)

var _step: int = 0
var _boil_timer: float = 0.0
var _boil_phase: int = 0

var _logo_holder: Control = null
var _logo_card: Control = null
var _release_holder: Control = null
var _github_badge: Control = null
var _platform_cards: Array[Control] = []

@onready var pop_sfx: AudioStreamPlayer = $PopSfx
@onready var chime_sfx: AudioStreamPlayer = $ChimeSfx


func _ready() -> void:
	_build_ui()
	_reset_to_blank()
	resized.connect(_on_resized)


func _process(delta: float) -> void:
	# Subtle 8 FPS hand-drawn "boil" jitter on visible elements
	_boil_timer += delta
	if _boil_timer >= 0.125:
		_boil_timer = 0.0
		_boil_phase = (_boil_phase + 1) % 4
		if _logo_card != null and _step >= 1:
			_logo_card.queue_redraw()
		if _github_badge != null and _step >= 2:
			_github_badge.queue_redraw()
		for card in _platform_cards:
			if card != null and _step >= 2:
				card.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			_advance_step()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_R or event.keycode == KEY_BACKSPACE:
			_reset_to_blank()
			get_viewport().set_input_as_handled()


func _draw() -> void:
	# Notebook graph paper background (matches main_menu.gd)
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
	var margin_x := maxf(56.0, size.x * 0.065)
	draw_line(Vector2(margin_x, 0.0), Vector2(margin_x, size.y), MARGIN_RED, 2.0)


func _on_resized() -> void:
	queue_redraw()
	_layout_holders()


func _build_ui() -> void:
	# 1. Logo holder (upper-middle)
	_logo_holder = Control.new()
	_logo_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_logo_holder)

	_logo_card = _SketchyLogo.new()
	_logo_card.owner_trailer = self
	_logo_holder.add_child(_logo_card)

	# 2. Release holder (GitHub + Platforms, center-lower)
	_release_holder = Control.new()
	_release_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_release_holder)

	_github_badge = _SketchyGitHubBadge.new()
	_github_badge.owner_trailer = self
	_release_holder.add_child(_github_badge)

	var platforms := [
		{"id": "windows", "title": "Windows", "color": WIN_BLUE, "tilt": -0.035},
		{"id": "linux", "title": "Linux", "color": LINUX_AMBER, "tilt": 0.025},
		{"id": "android", "title": "Android", "color": ANDROID_GREEN, "tilt": -0.025},
	]
	for p in platforms:
		var card := _SketchyPlatformCard.new()
		card.owner_trailer = self
		card.platform_id = p["id"]
		card.platform_title = p["title"]
		card.accent_color = p["color"]
		card.base_tilt = p["tilt"]
		_release_holder.add_child(card)
		_platform_cards.append(card)

	_layout_holders()


func _layout_holders() -> void:
	if _logo_holder == null or _release_holder == null:
		return

	var w := size.x
	var h := size.y

	# Logo upper-middle ("en medio arriba")
	var logo_w := minf(680.0, w * 0.78)
	var logo_h := 190.0
	_logo_holder.size = Vector2(logo_w, logo_h)
	_logo_holder.position = Vector2((w - logo_w) * 0.5, h * 0.13)
	_logo_card.size = Vector2(logo_w, logo_h)
	_logo_card.pivot_offset = Vector2(logo_w * 0.5, logo_h * 0.5)

	# Release area lower-middle
	var rel_w := minf(820.0, w * 0.88)
	var rel_h := 320.0
	_release_holder.size = Vector2(rel_w, rel_h)
	_release_holder.position = Vector2((w - rel_w) * 0.5, h * 0.45)

	# GitHub badge at top of release holder
	var gh_w := minf(470.0, rel_w * 0.86)
	var gh_h := 96.0
	_github_badge.size = Vector2(gh_w, gh_h)
	_github_badge.position = Vector2((rel_w - gh_w) * 0.5, 0.0)
	_github_badge.pivot_offset = Vector2(gh_w * 0.5, gh_h * 0.5)

	# Three platform cards side by side below GitHub badge
	var gap := 26.0
	var card_w := minf(210.0, (rel_w - gap * 2.0) / 3.0)
	var card_h := 165.0
	var total_cards_w := card_w * 3.0 + gap * 2.0
	var start_x := (rel_w - total_cards_w) * 0.5
	var cards_y := gh_h + 44.0

	for i in range(_platform_cards.size()):
		var card := _platform_cards[i]
		card.size = Vector2(card_w, card_h)
		card.position = Vector2(start_x + float(i) * (card_w + gap), cards_y)
		card.pivot_offset = Vector2(card_w * 0.5, card_h * 0.5)


func _reset_to_blank() -> void:
	_step = 0
	if _logo_card != null:
		_logo_card.visible = false
		_logo_card.scale = Vector2.ZERO
		_logo_card.modulate.a = 0.0
		_logo_card.rotation = 0.0
	if _github_badge != null:
		_github_badge.visible = false
		_github_badge.scale = Vector2.ZERO
		_github_badge.modulate.a = 0.0
		_github_badge.rotation = 0.0
	for card in _platform_cards:
		card.visible = false
		card.scale = Vector2.ZERO
		card.modulate.a = 0.0
		card.rotation = 0.0


func _advance_step() -> void:
	if _step == 0:
		_step = 1
		_play_bouncy_pop(_logo_card, -0.02, 0.0)
		if pop_sfx != null and pop_sfx.stream != null:
			pop_sfx.play()
	elif _step == 1:
		_step = 2
		_play_bouncy_pop(_github_badge, 0.015, 0.0)
		for i in range(_platform_cards.size()):
			var card := _platform_cards[i]
			_play_bouncy_pop(card, card.base_tilt, 0.08 + float(i) * 0.09)
		if chime_sfx != null and chime_sfx.stream != null:
			chime_sfx.play()


func _play_bouncy_pop(target: Control, rest_rot: float, delay: float) -> void:
	if target == null:
		return
	target.visible = true
	target.scale = Vector2(0.18, 0.18)
	target.modulate.a = 0.0
	target.rotation = rest_rot + (0.14 if rest_rot >= 0.0 else -0.14)

	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.set_parallel(true)
	tw.tween_property(target, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(target, "scale", Vector2.ONE, 0.62).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(target, "rotation", rest_rot, 0.55).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


# --- Sketchy helper drawing functions ---

static func draw_sketchy_box(canvas: CanvasItem, rect: Rect2, fill: Color, border: Color, phase: int, radius: float = 14.0) -> void:
	# Paper shadow
	var sh_rect := Rect2(rect.position + Vector2(5.0, 6.0), rect.size)
	var sb_sh := StyleBoxFlat.new()
	sb_sh.bg_color = Color(0.10, 0.14, 0.22, 0.14)
	sb_sh.set_corner_radius_all(int(radius))
	canvas.draw_style_box(sb_sh, sh_rect)

	# Main card fill + primary ink border
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(int(radius))
	canvas.draw_style_box(sb, rect)

	# Second hand-drawn sketchy outline pass with subtle phase offset
	var j := Vector2(
		float((phase % 2) * 2 - 1) * 1.1,
		float(((phase + 1) % 2) * 2 - 1) * 0.9
	)
	var sb2 := StyleBoxFlat.new()
	sb2.bg_color = Color(0, 0, 0, 0)
	sb2.border_color = Color(border.r, border.g, border.b, 0.45)
	sb2.set_border_width_all(2)
	sb2.set_corner_radius_all(int(radius))
	canvas.draw_style_box(sb2, Rect2(rect.position + j, rect.size))


# --- Inner sketchy visual nodes ---

class _SketchyLogo extends Control:
	var owner_trailer = null

	func _draw() -> void:
		var phase: int = owner_trailer._boil_phase if owner_trailer != null else 0
		var r := Rect2(Vector2(8, 8), size - Vector2(16, 16))
		owner_trailer.draw_sketchy_box(self, r, Color(1.0, 1.0, 1.0, 0.97), INK_COLOR, phase, 18.0)

		# Decorative sketchy copper/blue wire accent along top corners
		var wire_pts := PackedVector2Array([
			Vector2(28, 22),
			Vector2(66, 22),
			Vector2(78, 32)
		])
		SketchyFx.draw_styled_wire(self, wire_pts, FIECHAN_BLUE, INK_COLOR, 0.9, true)

		var wire_pts2 := PackedVector2Array([
			Vector2(size.x - 28, size.y - 22),
			Vector2(size.x - 72, size.y - 22),
			Vector2(size.x - 84, size.y - 32)
		])
		SketchyFx.draw_styled_wire(self, wire_pts2, Color(0.92, 0.52, 0.18, 1.0), INK_COLOR, 0.9, true)

		# Title "Circuitea 2" in CabinSketch-Bold
		var title_text := "Circuitea 2"
		var font_size := 86
		var str_size := FONT_TITLE.get_string_size(title_text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		var text_pos := Vector2(
			(size.x - str_size.x) * 0.5,
			(size.y + str_size.y * 0.48) * 0.5 - 6.0
		)
		# Soft ink shadow
		draw_string(FONT_TITLE, text_pos + Vector2(3.0, 4.0), title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.18, 0.52, 0.84, 0.25))
		draw_string(FONT_TITLE, text_pos, title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK_COLOR)

		# Hand-drawn sketchy underline beneath "Circuitea 2"
		var uy := text_pos.y + 16.0
		var u_start := text_pos.x + 12.0
		var u_end := text_pos.x + str_size.x - 12.0
		var jitter := float(phase % 2) * 1.4 - 0.7
		var u_pts := PackedVector2Array([
			Vector2(u_start, uy + jitter),
			Vector2(lerpf(u_start, u_end, 0.35), uy - 3.0 - jitter),
			Vector2(lerpf(u_start, u_end, 0.7), uy + 2.0 + jitter),
			Vector2(u_end, uy - 1.5 - jitter),
		])
		draw_polyline(u_pts, FIECHAN_BLUE, 4.5, true)


class _SketchyGitHubBadge extends Control:
	var owner_trailer = null

	func _draw() -> void:
		var phase: int = owner_trailer._boil_phase if owner_trailer != null else 0
		var r := Rect2(Vector2(6, 6), size - Vector2(12, 12))
		owner_trailer.draw_sketchy_box(self, r, Color(1.0, 1.0, 1.0, 0.98), INK_COLOR, phase, 16.0)

		# Draw sketchy GitHub-style octocat/repo circle icon on the left
		var icon_center := Vector2(54.0, size.y * 0.5)
		var icon_r := 24.0
		draw_circle(icon_center, icon_r, GITHUB_DARK)
		draw_arc(icon_center, icon_r, 0.0, TAU, 28, INK_COLOR, 2.5, true)
		# Cat ears
		var ear_l := PackedVector2Array([
			icon_center + Vector2(-13, -8),
			icon_center + Vector2(-15, -20),
			icon_center + Vector2(-5, -13),
		])
		var ear_r := PackedVector2Array([
			icon_center + Vector2(13, -8),
			icon_center + Vector2(15, -20),
			icon_center + Vector2(5, -13),
		])
		draw_colored_polygon(ear_l, Color(1.0, 1.0, 1.0, 0.96))
		draw_colored_polygon(ear_r, Color(1.0, 1.0, 1.0, 0.96))
		# Head silhouette
		draw_circle(icon_center + Vector2(0, 1), 12.5, Color(1.0, 1.0, 1.0, 0.96))
		# Shoulders / body
		draw_arc(icon_center + Vector2(0, 22), 13.0, PI * 1.15, PI * 1.85, 16, Color(1.0, 1.0, 1.0, 0.96), 8.0, true)

		# Label "Disponible en GitHub"
		var msg := "Disponible en GitHub"
		var fsize := 34
		var tsize := FONT_TITLE.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
		var tx := 96.0 + maxf(0.0, (size.x - 116.0 - tsize.x) * 0.5)
		var ty := (size.y + tsize.y * 0.45) * 0.5
		draw_string(FONT_TITLE, Vector2(tx, ty), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, INK_COLOR)


class _SketchyPlatformCard extends Control:
	var owner_trailer = null
	var platform_id: String = "windows"
	var platform_title: String = "Windows"
	var accent_color: Color = WIN_BLUE
	var base_tilt: float = 0.0

	func _draw() -> void:
		var phase: int = owner_trailer._boil_phase if owner_trailer != null else 0
		var r := Rect2(Vector2(6, 6), size - Vector2(12, 12))
		owner_trailer.draw_sketchy_box(self, r, Color(1.0, 1.0, 1.0, 0.97), INK_COLOR, phase, 14.0)

		# Top accent strip
		var strip := Rect2(Vector2(14, 14), Vector2(size.x - 28, 8))
		draw_rect(strip, Color(accent_color.r, accent_color.g, accent_color.b, 0.28), true)

		var cx := size.x * 0.5
		var cy := size.y * 0.44
		_draw_platform_icon(Vector2(cx, cy), phase)

		# Platform name
		var fsize := 30
		var tsize := FONT_TITLE.get_string_size(platform_title, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		var tx := (size.x - tsize.x) * 0.5
		var ty := size.y - 26.0
		draw_string(FONT_TITLE, Vector2(tx, ty), platform_title, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, INK_COLOR)

	func _draw_platform_icon(c: Vector2, phase: int) -> void:
		var j := float(phase % 2) * 0.8 - 0.4
		if platform_id == "windows":
			# Sketchy 4-pane Windows logo
			var s := 17.0
			var gap := 4.0
			var panes := [
				Rect2(c + Vector2(-s - gap * 0.5, -s - gap * 0.5 + j), Vector2(s, s)),
				Rect2(c + Vector2(gap * 0.5, -s - gap * 0.5 - j), Vector2(s, s)),
				Rect2(c + Vector2(-s - gap * 0.5, gap * 0.5 - j), Vector2(s, s)),
				Rect2(c + Vector2(gap * 0.5, gap * 0.5 + j), Vector2(s, s)),
			]
			for p in panes:
				draw_rect(p, accent_color, true)
				draw_rect(p, INK_COLOR, false, 2.2)
		elif platform_id == "linux":
			# Sketchy Tux-inspired penguin + terminal spirit
			# Body
			draw_circle(c + Vector2(0, 6), 20.0, INK_COLOR)
			draw_circle(c + Vector2(0, 7), 13.0, Color(1.0, 1.0, 1.0, 0.98))
			# Head
			draw_circle(c + Vector2(0, -14), 13.0, INK_COLOR)
			# Eyes
			draw_circle(c + Vector2(-4.5, -16), 3.2, Color.WHITE)
			draw_circle(c + Vector2(4.5, -16), 3.2, Color.WHITE)
			draw_circle(c + Vector2(-4.0, -16), 1.4, INK_COLOR)
			draw_circle(c + Vector2(4.0, -16), 1.4, INK_COLOR)
			# Beak
			var beak := PackedVector2Array([
				c + Vector2(-5, -11),
				c + Vector2(5, -11),
				c + Vector2(0, -5 + j),
			])
			draw_colored_polygon(beak, accent_color)
			draw_polyline(beak, INK_COLOR, 1.8, true)
			# Feet
			draw_circle(c + Vector2(-10, 24), 5.0, accent_color)
			draw_circle(c + Vector2(10, 24), 5.0, accent_color)
		elif platform_id == "android":
			# Sketchy Android head + antennae
			var head_c := c + Vector2(0, 8)
			# Antennae
			draw_line(head_c + Vector2(-11, -18), head_c + Vector2(-18, -30 + j), accent_color, 3.8, true)
			draw_line(head_c + Vector2(11, -18), head_c + Vector2(18, -30 - j), accent_color, 3.8, true)
			draw_line(head_c + Vector2(-11, -18), head_c + Vector2(-18, -30 + j), INK_COLOR, 1.6, true)
			draw_line(head_c + Vector2(11, -18), head_c + Vector2(18, -30 - j), INK_COLOR, 1.6, true)
			# Dome head (semicircle polygon)
			var dome := PackedVector2Array()
			var r_head := 24.0
			for i in range(17):
				var ang := PI + float(i) / 16.0 * PI
				dome.append(head_c + Vector2(cos(ang) * r_head, sin(ang) * r_head))
			draw_colored_polygon(dome, accent_color)
			draw_polyline(dome, INK_COLOR, 2.4, true)
			draw_line(head_c + Vector2(-r_head, 0), head_c + Vector2(r_head, 0), INK_COLOR, 2.4, true)
			# Eyes
			draw_circle(head_c + Vector2(-9, -9), 3.0, Color.WHITE)
			draw_circle(head_c + Vector2(9, -9), 3.0, Color.WHITE)
			draw_circle(head_c + Vector2(-9, -9), 1.0, INK_COLOR)
			draw_circle(head_c + Vector2(9, -9), 1.0, INK_COLOR)
