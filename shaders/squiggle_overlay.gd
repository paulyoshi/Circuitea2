extends CanvasLayer

@onready var color_rect: ColorRect = $ColorRect

var _intensity: float = 0.09


func _ready() -> void:
	layer = 100
	color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if has_node("/root/AppState"):
		var app := get_node("/root/AppState")
		set_squiggle_enabled(app.squiggle_enabled)
		set_squiggle_intensity(app.squiggle_intensity)


func set_squiggle_enabled(enabled: bool) -> void:
	visible = enabled


func is_squiggle_enabled() -> bool:
	return visible


func set_squiggle_intensity(intensity: float) -> void:
	_intensity = clampf(intensity, 0.0, 0.35)
	if color_rect != null and color_rect.material is ShaderMaterial:
		(color_rect.material as ShaderMaterial).set_shader_parameter("strength", _intensity)


func get_squiggle_intensity() -> float:
	return _intensity
