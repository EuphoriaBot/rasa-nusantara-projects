
class_name CustomerNPC
extends Node2D

# Signals
signal route_completed

# Customer states
enum State {
	SPAWNING,
	WALKING_TO_QUEUE,
	QUEUEING,
	ORDERING,
	SERVED,
	LEAVING,
	DESPAWN,
	WALKING_TO_WAITING_AREA,
	WAITING_FOR_FOOD
}

# Visual configuration
const SHIRT_COLORS: Array[Color] = [
	Color("#7195AA"),
	Color("#C27D58"),
	Color("#84A98C"),
	Color("#BFA45F"),
	Color("#9987AF")
]

# Movement configuration
@export_range(1.0, 1000.0, 1.0)
var move_speed: float = 240.0

# Runtime state
var _customer_id: int = 1
var _current_state: State = State.SPAWNING

# Movement state
var _waypoints: PackedVector2Array = PackedVector2Array()
var _waypoint_index: int = 0

# Node references
@onready var _shirt: Polygon2D = $Visual/Shirt
@onready var _motion_visual: CustomerMotionVisual = $Visual
@onready var _order_feedback: CustomerOrderFeedback = $OrderFeedback


func _ready() -> void:
	_apply_appearance()
	set_process(false)


func _process(delta: float) -> void:
	_update_movement(delta)


# Public operations
func initialize(customer_id: int) -> void:
	if customer_id < 1:
		push_error("Customer ID must be greater than zero.")
		return

	_customer_id = customer_id

	if is_node_ready():
		_apply_appearance()


func get_customer_id() -> int:
	return _customer_id


func set_order_icon(icon: Texture2D) -> void:
	if not is_node_ready():
		return
	_order_feedback.set_product_icon(icon)


func get_state() -> State:
	return _current_state


func is_walking() -> bool:
	return (
		_current_state == State.WALKING_TO_QUEUE
		or _current_state == State.WALKING_TO_WAITING_AREA
		or _current_state == State.LEAVING
	)


func walk_to_queue(points: PackedVector2Array) -> bool:
	if not is_node_ready():
		return false

	if points.is_empty():
		return false

	if _current_state != State.SPAWNING \
	and _current_state != State.QUEUEING:
		return false

	_waypoints = points.duplicate()
	_waypoint_index = 0
	_current_state = State.WALKING_TO_QUEUE
	_order_feedback.set_feedback(
		CustomerOrderFeedback.Feedback.NONE
	)

	set_process(true)

	return true


# Internal operations
func _apply_appearance() -> void:
	var color_index: int = (
		(_customer_id - 1) % SHIRT_COLORS.size()
	)

	_shirt.color = SHIRT_COLORS[color_index]



func _update_movement(delta: float) -> void:
	if not is_walking():
		return

	var remaining_distance: float = (
		move_speed * delta
	)

	var movement_direction := Vector2.ZERO

	while remaining_distance > 0.0 \
	and _waypoint_index < _waypoints.size():

		var target: Vector2 = (
			_waypoints[_waypoint_index]
		)

		var distance: float = (
			global_position.distance_to(target)
		)

		if distance > 0.0:
			movement_direction = (
				target - global_position
			)

		if distance <= remaining_distance:
			global_position = target
			remaining_distance -= distance
			_waypoint_index += 1
		else:
			global_position = global_position.move_toward(
				target,
				remaining_distance
			)

			remaining_distance = 0.0

	# Update presentation independently.
	if not movement_direction.is_zero_approx():
		_motion_visual.update_motion(
			movement_direction,
			delta
		)

	if _waypoint_index >= _waypoints.size():
		_finish_route()




func _finish_route() -> void:
	_waypoints.clear()
	_waypoint_index = 0

	if _current_state == State.LEAVING:
		_current_state = State.DESPAWN

		_order_feedback.set_feedback(
			CustomerOrderFeedback.Feedback.NONE
		)
	elif _current_state == State.WALKING_TO_WAITING_AREA:
		_current_state = State.WAITING_FOR_FOOD

		_order_feedback.set_feedback(
			CustomerOrderFeedback.Feedback.WAITING
		)
	else:
		_current_state = State.QUEUEING

		_order_feedback.set_feedback(
			CustomerOrderFeedback.Feedback.WAITING
		)

	set_process(false)

	_motion_visual.reset_motion()

	route_completed.emit()



func begin_order() -> bool:
	if _current_state != State.QUEUEING:
		return false

	_current_state = State.ORDERING

	_order_feedback.set_feedback(
		CustomerOrderFeedback.Feedback.ORDER
	)

	return true


func cancel_order() -> bool:
	if _current_state != State.ORDERING:
		return false

	_current_state = State.QUEUEING
	_order_feedback.set_product_icon(null)

	_order_feedback.set_feedback(
		CustomerOrderFeedback.Feedback.WAITING
	)

	return true


# Move a customer who has placed an order away from the order line.
# This method is also used to compact waiting-area positions after another
# customer leaves. It deliberately does not complete or sell the order.
func move_to_waiting_area(points: PackedVector2Array) -> bool:
	if not is_node_ready() or points.is_empty():
		return false

	if _current_state not in [
		State.ORDERING,
		State.WAITING_FOR_FOOD,
		State.WALKING_TO_WAITING_AREA
	]:
		return false

	_waypoints = points.duplicate()
	_waypoint_index = 0
	_current_state = State.WALKING_TO_WAITING_AREA
	_order_feedback.set_feedback(
		CustomerOrderFeedback.Feedback.WAITING
	)
	set_process(true)
	return true


func mark_served() -> bool:
	if _current_state not in [State.ORDERING, State.WAITING_FOR_FOOD]:
		return false

	_current_state = State.SERVED

	_order_feedback.set_feedback(
		CustomerOrderFeedback.Feedback.SUCCESS
	)

	return true


func walk_to_exit(points: PackedVector2Array) -> bool:
	if not is_node_ready():
		return false

	if points.is_empty():
		return false

	if _current_state != State.SERVED:
		return false

	_waypoints = points.duplicate()
	_waypoint_index = 0

	_current_state = State.LEAVING

	set_process(true)

	return true
