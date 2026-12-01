
class_name FoodCart
extends Area2D

# Signals
signal interaction_requested
signal upgrade_requested

# Node references
@onready var _cooking_progress_bar: ProgressBar = $CookingProgressBar
@onready var _upgrade_button: Button = $UpgradeButton
@onready var _level_label: Label = $LevelLabel


func _ready() -> void:
	set_cooking_active(false)
	set_cooking_progress(0.0)

	_upgrade_button.pressed.connect(
		_on_upgrade_button_pressed
	)


# Player interaction
func _input_event(
	_viewport: Viewport,
	event: InputEvent,
	_shape_idx: int
) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			interaction_requested.emit()


# Cooking visual
func set_cooking_progress(progress: float) -> void:
	_cooking_progress_bar.value = clampf(
		progress,
		0.0,
		1.0
	)


func set_cooking_active(active: bool) -> void:
	_cooking_progress_bar.visible = active


# Upgrade visual
func set_production_level(level: int) -> void:
	_level_label.text = "Peralatan Lv. %d" % level


func _on_upgrade_button_pressed() -> void:
	upgrade_requested.emit()
