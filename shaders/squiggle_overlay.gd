extends CanvasLayer

@onready var color_rect: ColorRect = $ColorRect

func _ready() -> void:
	layer = 100
	color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_squiggle_enabled(enabled: bool) -> void:
	visible = enabled

func is_squiggle_enabled() -> bool:
	return visible
