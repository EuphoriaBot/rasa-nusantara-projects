
class_name EmployeeVisual
extends Node2D

# Animation configuration
const WORK_ANIMATION_SPEED: float = 8.0
const ARM_ROTATION_AMOUNT: float = 0.35

# Runtime state
var _is_hired: bool = false
var _is_working: bool = false
var _animation_time: float = 0.0

# Node references
@onready var _left_arm: Node2D = $Visual/LeftArm
@onready var _right_arm: Node2D = $Visual/RightArm
@onready var _name_label: Label = $NameLabel
@onready var _status_label: Label = $StatusLabel


func _ready() -> void:
	set_hired(false)


func _process(delta: float) -> void:
	if not _is_working:
		return

	_animation_time += delta * WORK_ANIMATION_SPEED

	_left_arm.rotation = (
		sin(_animation_time) * ARM_ROTATION_AMOUNT
	)

	_right_arm.rotation = (
		-sin(_animation_time) * ARM_ROTATION_AMOUNT
	)


# Public visual operations
func set_employee_name(employee_name: String) -> void:
	_name_label.text = employee_name


func set_hired(hired: bool) -> void:
	_is_hired = hired
	visible = hired

	set_working(false)


func set_working(working: bool) -> void:
	_is_working = working and _is_hired

	_animation_time = 0.0

	_left_arm.rotation = 0.0
	_right_arm.rotation = 0.0

	set_process(_is_working)

	if _is_working:
		_status_label.text = "Bekerja"
	else:
		_status_label.text = "Menunggu"
