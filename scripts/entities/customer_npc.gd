
class_name CustomerNPC
extends Node2D

# Customer states
enum State {
	SPAWNING,
	WALKING_TO_QUEUE,
	QUEUEING,
	ORDERING,
	SERVED,
	LEAVING,
	DESPAWN
}

# Visual configuration
const SHIRT_COLORS: Array[Color] = [
	Color("#7195AA"),
	Color("#C27D58"),
	Color("#84A98C"),
	Color("#BFA45F"),
	Color("#9987AF")
]

# Runtime state
var _customer_id: int = 1
var _current_state: State = State.SPAWNING

# Node references
@onready var _shirt: Polygon2D = $Visual/Shirt


func _ready() -> void:
	_apply_appearance()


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


func get_state() -> State:
	return _current_state


# Internal operations
func _apply_appearance() -> void:
	var color_index: int = (
		(_customer_id - 1) % SHIRT_COLORS.size()
	)

	_shirt.color = SHIRT_COLORS[color_index]
