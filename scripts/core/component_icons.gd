extends RefCounted

static var _cache: Dictionary = {}


static func get_icon(icon_id: String, icon_size: int = 24) -> ImageTexture:
	var key := "%s_%d" % [icon_id, icon_size]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(icon_size, icon_size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match icon_id:
		"select":
			_draw_select(img)
		"wire":
			_draw_wire(img)
		"battery":
			_draw_battery(img)
		"gnd":
			_draw_gnd(img)
		"resistor":
			_draw_resistor(img)
		"led":
			_draw_led(img)
		"diode":
			_draw_diode(img)
		"capacitor":
			_draw_capacitor(img)
		"electrolytic_cap":
			_draw_electrolytic_cap(img)
		"seven_seg":
			_draw_seven_seg(img)
		"potentiometer":
			_draw_potentiometer(img)
		"lm324":
			_draw_ic(img, 7, Color(0.22, 0.71, 1.0, 1.0))
		"lm741":
			_draw_ic(img, 4, Color(0.95, 0.62, 0.16, 1.0))
		"delete":
			_draw_delete(img)
		"export_krk":
			_draw_export(img)
		"import_krk":
			_draw_import(img)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


static func _rect(img: Image, x0: int, y0: int, w: int, h: int, c: Color) -> void:
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			_px(img, x, y, c)


static func _rect_outline(img: Image, x0: int, y0: int, w: int, h: int, c: Color) -> void:
	for x in range(x0, x0 + w):
		_px(img, x, y0, c)
		_px(img, x, y0 + h - 1, c)
	for y in range(y0, y0 + h):
		_px(img, x0, y, c)
		_px(img, x0 + w - 1, y, c)


static func _line(img: Image, x0: int, y0: int, x1: int, y1: int, c: Color, thick: int = 1) -> void:
	var dx := absi(x1 - x0)
	var dy := absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx - dy
	var cx := x0
	var cy := y0
	while true:
		if thick <= 1:
			_px(img, cx, cy, c)
		else:
			_rect(img, cx - int(thick / 2), cy - int(thick / 2), thick, thick, c)
		if cx == x1 and cy == y1:
			break
		var e2 := err * 2
		if e2 > -dy:
			err -= dy
			cx += sx
		if e2 < dx:
			err += dx
			cy += sy


static func _circle(img: Image, cx: int, cy: int, r: int, c: Color) -> void:
	var r2 := r * r
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			if (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r2:
				_px(img, x, y, c)


static func _draw_select(img: Image) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var fill := Color(0.22, 0.71, 1.0)
	for i in range(14):
		_line(img, 5, 4 + i, 5 + int(i * 0.65), 4 + i, fill)
	_line(img, 5, 4, 5, 18, ink, 2)
	_line(img, 5, 4, 15, 14, ink, 2)
	_line(img, 5, 18, 9, 14, ink, 2)
	_line(img, 9, 14, 14, 20, ink, 2)


static func _draw_wire(img: Image) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var blue := Color(0.20, 0.62, 0.96)
	_line(img, 4, 18, 10, 18, blue, 3)
	_line(img, 10, 18, 10, 6, blue, 3)
	_line(img, 10, 6, 19, 6, blue, 3)
	_circle(img, 4, 18, 3, ink)
	_circle(img, 4, 18, 1, Color.WHITE)
	_circle(img, 19, 6, 3, ink)
	_circle(img, 19, 6, 1, Color.WHITE)


static func _draw_battery(img: Image) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var red := Color(0.88, 0.22, 0.22)
	var gold := Color(0.88, 0.58, 0.16)
	_rect(img, 5, 4, 14, 17, Color(0.20, 0.24, 0.32))
	_rect(img, 5, 4, 14, 5, gold)
	_rect_outline(img, 5, 4, 14, 17, ink)
	_rect(img, 9, 2, 6, 2, ink)
	# Plus sign
	_line(img, 12, 11, 12, 15, red, 1)
	_line(img, 10, 13, 14, 13, red, 1)
	# Minus sign
	_line(img, 10, 18, 14, 18, Color(0.65, 0.82, 1.0), 1)


static func _draw_gnd(img: Image) -> void:
	var ink := Color(0.15, 0.18, 0.24)
	_line(img, 12, 3, 12, 11, ink, 2)
	_line(img, 4, 11, 20, 11, ink, 2)
	_line(img, 7, 15, 17, 15, ink, 2)
	_line(img, 10, 19, 14, 19, ink, 2)


static func _draw_resistor(img: Image) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var lead := Color(0.55, 0.58, 0.64)
	var body := Color(0.91, 0.80, 0.60)
	_line(img, 1, 12, 22, 12, lead, 2)
	_rect(img, 5, 8, 14, 9, body)
	_rect_outline(img, 5, 8, 14, 9, ink)
	# Color bands
	_rect(img, 7, 9, 2, 7, Color(0.88, 0.16, 0.16))
	_rect(img, 10, 9, 2, 7, Color(0.88, 0.16, 0.16))
	_rect(img, 13, 9, 2, 7, Color(0.48, 0.24, 0.10))
	_rect(img, 16, 9, 1, 7, Color(0.84, 0.68, 0.16))


static func _draw_led(img: Image) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var red := Color(0.95, 0.24, 0.24)
	# Leads
	_line(img, 9, 14, 9, 22, Color(0.55, 0.58, 0.64), 2)
	_line(img, 15, 14, 15, 20, Color(0.55, 0.58, 0.64), 2)
	# Dome
	_circle(img, 12, 9, 6, ink)
	_circle(img, 12, 9, 5, red)
	_rect(img, 6, 12, 13, 3, ink)
	_rect(img, 7, 11, 11, 3, red)
	# Specular highlight
	_rect(img, 9, 6, 2, 2, Color(1, 1, 1, 0.85))


static func _draw_seven_seg(img: Image) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var red := Color(0.98, 0.26, 0.26)
	_rect(img, 5, 3, 14, 18, Color(0.16, 0.18, 0.22))
	_rect_outline(img, 5, 3, 14, 18, ink)
	# Digit 8 segments
	_line(img, 8, 6, 14, 6, red, 1)
	_line(img, 8, 12, 14, 12, red, 1)
	_line(img, 8, 18, 14, 18, red, 1)
	_line(img, 8, 7, 8, 11, red, 1)
	_line(img, 15, 7, 15, 11, red, 1)
	_line(img, 8, 13, 8, 17, red, 1)
	_line(img, 15, 13, 15, 17, red, 1)
	_px(img, 17, 18, red)


static func _draw_potentiometer(img: Image) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var blue := Color(0.16, 0.46, 0.82)
	var pin := Color(0.60, 0.63, 0.68)
	# 3 pins at bottom
	_line(img, 6, 16, 6, 22, pin, 2)
	_line(img, 12, 16, 12, 22, pin, 2)
	_line(img, 18, 16, 18, 22, pin, 2)
	# Blue square body
	_rect(img, 4, 3, 16, 14, blue)
	_rect_outline(img, 4, 3, 16, 14, ink)
	# Dial knob
	_circle(img, 12, 10, 4, Color(0.95, 0.97, 1.0))
	_line(img, 12, 10, 15, 7, ink, 2)


static func _draw_diode(img: Image) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var pin := Color(0.68, 0.72, 0.78)
	_line(img, 2, 12, 6, 12, pin, 2)
	_line(img, 18, 12, 22, 12, pin, 2)
	_rect(img, 6, 7, 12, 10, Color(0.16, 0.18, 0.22))
	_rect(img, 14, 7, 3, 10, Color(0.86, 0.88, 0.92))
	_rect_outline(img, 6, 7, 12, 10, ink)


static func _draw_capacitor(img: Image) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var pin := Color(0.68, 0.72, 0.78)
	_line(img, 8, 15, 8, 21, pin, 2)
	_line(img, 16, 15, 16, 21, pin, 2)
	_circle(img, 12, 10, 6, Color(0.94, 0.58, 0.16))
	_circle(img, 10, 8, 2, Color(1.0, 0.92, 0.75))
	_line(img, 6, 10, 6, 10, ink, 1)


static func _draw_electrolytic_cap(img: Image) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var pin := Color(0.68, 0.72, 0.78)
	_line(img, 9, 17, 9, 22, pin, 2)
	_line(img, 15, 17, 15, 21, pin, 2)
	_rect(img, 6, 4, 12, 14, Color(0.14, 0.34, 0.68))
	_rect(img, 14, 4, 4, 14, Color(0.88, 0.91, 0.96))
	_rect(img, 7, 3, 10, 2, Color(0.75, 0.78, 0.84))
	_rect_outline(img, 6, 4, 12, 14, ink)


static func _draw_ic(img: Image, pins_per_side: int, accent: Color) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var pin := Color(0.68, 0.72, 0.78)
	# Top and bottom pins
	var x_start := 4 if pins_per_side >= 7 else 5
	var x_end := 19 if pins_per_side >= 7 else 18
	for i in range(pins_per_side):
		var t := float(i) / float(max(1, pins_per_side - 1))
		var px := int(roundf(lerpf(float(x_start), float(x_end), t)))
		_line(img, px, 2, px, 6, pin, 1)
		_line(img, px, 17, px, 21, pin, 1)
	# IC black body
	_rect(img, 2, 6, 20, 12, Color(0.14, 0.16, 0.20))
	_rect_outline(img, 2, 6, 20, 12, ink)
	# Notch on left
	_rect(img, 2, 10, 2, 4, Color(0.35, 0.38, 0.44))
	# Pin 1 dot
	_rect(img, 5, 14, 2, 2, accent)
	# Mini op-amp triangle mark in center
	_line(img, 9, 9, 9, 15, accent, 1)
	_line(img, 9, 9, 16, 12, accent, 1)
	_line(img, 9, 15, 16, 12, accent, 1)


static func _draw_delete(img: Image) -> void:
	var red := Color(0.84, 0.22, 0.22)
	_line(img, 5, 5, 18, 18, red, 3)
	_line(img, 18, 5, 5, 18, red, 3)


static func _draw_export(img: Image) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var accent := Color(0.16, 0.62, 0.36)
	# Tray
	_line(img, 4, 15, 4, 20, ink, 2)
	_line(img, 4, 20, 19, 20, ink, 2)
	_line(img, 19, 20, 19, 15, ink, 2)
	# Up arrow
	_line(img, 12, 15, 12, 4, accent, 2)
	_line(img, 12, 4, 7, 9, accent, 2)
	_line(img, 12, 4, 17, 9, accent, 2)


static func _draw_import(img: Image) -> void:
	var ink := Color(0.12, 0.15, 0.22)
	var accent := Color(0.18, 0.56, 0.92)
	# Tray
	_line(img, 4, 15, 4, 20, ink, 2)
	_line(img, 4, 20, 19, 20, ink, 2)
	_line(img, 19, 20, 19, 15, ink, 2)
	# Down arrow
	_line(img, 12, 4, 12, 15, accent, 2)
	_line(img, 12, 15, 7, 10, accent, 2)
	_line(img, 12, 15, 17, 10, accent, 2)
