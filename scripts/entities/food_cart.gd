
class_name FoodCart
extends Area2D

signal interaction_requested

@onready var _cooking_progress_bar: ProgressBar = $CookingProgressBar


func _ready() -> void:
	set_cooking_active(false)
	set_cooking_progress(0.0)


func _input_event(
	_viewport: Viewport,
	event: InputEvent,
	_shape_idx: int
) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			interaction_requested.emit()


func set_cooking_progress(progress: float) -> void:
	_cooking_progress_bar.value = clampf(
		progress,
		0.0,
		1.0
	)


func set_cooking_active(active: bool) -> void:
	_cooking_progress_bar.visible = active
