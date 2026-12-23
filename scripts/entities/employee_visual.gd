class_name EmployeeVisual
extends Node2D

# Animation configuration
const WORK_ANIMATION_SPEED: float = 8.0
const ARM_ROTATION_AMOUNT: float = 0.35

# Runtime identity and presentation state
var _is_hired: bool = false
var _is_working: bool = false
var _animation_time: float = 0.0
var _assigned_station_id: String = ""
var _assigned_station_name: String = ""

# Node references
@onready var _left_arm: Node2D = $Visual/LeftArm
@onready var _right_arm: Node2D = $Visual/RightArm
@onready var _name_label: Label = $NameLabel
@onready var _status_label: Label = $StatusLabel
@onready var _station_label: Label = $StationLabel


func _ready() -> void:
	set_hired(false)
	_refresh_assignment_presentation()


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


# --------------------------------------------------
# Employee identity and station assignment
# --------------------------------------------------

func set_employee_name(employee_name: String) -> void:
	_name_label.text = employee_name


func set_station_assignment(
	station_id: String,
	station_display_name: String = ""
) -> void:
	_assigned_station_id = station_id.strip_edges()

	if _assigned_station_id.is_empty():
		_assigned_station_name = ""
	else:
		_assigned_station_name = station_display_name.strip_edges()
		if _assigned_station_name.is_empty():
			_assigned_station_name = _assigned_station_id.capitalize()

	# A station change resets the presentation until Main confirms whether
	# the newly assigned station is currently producing.
	set_working(false)
	_refresh_assignment_presentation()


func get_assigned_station_id() -> String:
	return _assigned_station_id


func get_assigned_station_name() -> String:
	return _assigned_station_name


func get_station_label_text() -> String:
	if not is_instance_valid(_station_label):
		return ""
	return _station_label.text


func get_status_label_text() -> String:
	if not is_instance_valid(_status_label):
		return ""
	return _status_label.text


func is_hired() -> bool:
	return _is_hired


func is_working() -> bool:
	return _is_working


# Move the worker to the configured stand point for its assigned station.
# Existing Level 1 FoodCart continues to use Main's EmployeeSpawn marker.
func set_station_anchor(
	anchor: Node2D,
	local_offset: Vector2 = Vector2.ZERO
) -> bool:
	if not is_instance_valid(anchor):
		return false

	global_position = anchor.global_position + local_offset
	return true


# --------------------------------------------------
# Visibility and work animation
# --------------------------------------------------

func set_hired(hired: bool) -> void:
	_is_hired = hired
	visible = hired

	set_working(false)
	_refresh_assignment_presentation()


func set_working(working: bool) -> void:
	_is_working = (
		working
		and _is_hired
		and not _assigned_station_id.is_empty()
	)

	_animation_time = 0.0
	_left_arm.rotation = 0.0
	_right_arm.rotation = 0.0
	set_process(_is_working)

	_refresh_assignment_presentation()


func _refresh_assignment_presentation() -> void:
	if is_instance_valid(_status_label):
		if not _is_hired:
			_status_label.text = "Belum direkrut"
		elif _assigned_station_id.is_empty():
			_status_label.text = "Belum ditugaskan"
		elif _is_working:
			_status_label.text = "Bekerja"
		else:
			_status_label.text = "Menunggu"

	if is_instance_valid(_station_label):
		var has_assignment: bool = not _assigned_station_id.is_empty()
		var should_show_assignment: bool = (
			_is_hired
			and has_assignment
		)
		_station_label.visible = should_show_assignment

		# Keep the assigned duty text available for inspection even while the
		# employee is not hired. Visibility still prevents it from appearing
		# in the restaurant until the employee is recruited.
		if has_assignment:
			_station_label.text = "Tugas: %s" % _assigned_station_name
		else:
			_station_label.text = ""
