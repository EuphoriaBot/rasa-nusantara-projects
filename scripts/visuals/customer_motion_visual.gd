
class_name CustomerMotionVisual
extends Node2D

enum Facing {
	DOWN,
	UP,
	LEFT,
	RIGHT
}

# Animation configuration
@export_range(0.0, 20.0, 0.5)
var bob_height: float = 4.0

@export_range(0.1, 10.0, 0.1)
var walk_frequency: float = 4.0

@export_range(0.0, 10.0, 0.5)
var sway_degrees: float = 2.0

@export_range(0.0, 10.0, 0.5)
var foot_stride: float = 3.0

# Optional foot references
@export var left_foot: Node2D
@export var right_foot: Node2D

# Runtime state
var _facing: Facing = Facing.DOWN
var _motion_active: bool = false
var _phase: float = 0.0

# Rest transforms
var _rest_position: Vector2
var _rest_rotation: float
var _left_foot_rest: Vector2
var _right_foot_rest: Vector2


func _ready() -> void:
	_rest_position = position
	_rest_rotation = rotation

	if is_instance_valid(left_foot):
		_left_foot_rest = left_foot.position

	if is_instance_valid(right_foot):
		_right_foot_rest = right_foot.position


# Public queries
func get_facing_direction() -> Facing:
	return _facing


func is_motion_active() -> bool:
	return _motion_active


# Animation operations
func update_motion(
	direction: Vector2,
	delta: float
) -> void:

	if direction.is_zero_approx():
		reset_motion()
		return

	_motion_active = true

	_update_facing(direction)

	_phase = fposmod(
		_phase + delta * TAU * walk_frequency,
		TAU
	)

	var wave: float = sin(_phase)

	var bob: float = (
		(1.0 - cos(_phase)) * 0.5 * bob_height
	)

	position = _rest_position + Vector2(
		0.0,
		-bob
	)

	rotation = (
		_rest_rotation
		+ deg_to_rad(sway_degrees) * wave
	)

	if is_instance_valid(left_foot):
		left_foot.position = (
			_left_foot_rest
			+ Vector2(0.0, wave * foot_stride)
		)

	if is_instance_valid(right_foot):
		right_foot.position = (
			_right_foot_rest
			+ Vector2(0.0, -wave * foot_stride)
		)


func reset_motion() -> void:
	_motion_active = false
	_phase = 0.0

	position = _rest_position
	rotation = _rest_rotation

	if is_instance_valid(left_foot):
		left_foot.position = _left_foot_rest

	if is_instance_valid(right_foot):
		right_foot.position = _right_foot_rest


# Direction detection
func _update_facing(direction: Vector2) -> void:
	if absf(direction.x) > absf(direction.y):
		if direction.x > 0.0:
			_facing = Facing.RIGHT
		else:
			_facing = Facing.LEFT
	else:
		if direction.y > 0.0:
			_facing = Facing.DOWN
		else:
			_facing = Facing.UP
