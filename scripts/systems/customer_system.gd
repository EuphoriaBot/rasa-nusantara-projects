
class_name CustomerSystem
extends Node

signal customer_count_changed(waiting: int, capacity: int)

const SalesSystem = preload("res://scripts/systems/sales_system.gd")

const MAX_QUEUE_SIZE: int = 5
const ARRIVAL_INTERVAL: float = 3.0
const STARTING_CUSTOMERS: int = 1

var _waiting_customers: int = STARTING_CUSTOMERS

@onready var _arrival_timer: Timer = $ArrivalTimer


func _ready() -> void:
	_arrival_timer.timeout.connect(_on_arrival_timer_timeout)
	_arrival_timer.start(ARRIVAL_INTERVAL)


func get_waiting_customers() -> int:
	return _waiting_customers


func get_capacity() -> int:
	return MAX_QUEUE_SIZE


func has_customers() -> bool:
	return _waiting_customers > 0


func try_add_customer() -> bool:
	if _waiting_customers >= MAX_QUEUE_SIZE:
		return false

	_waiting_customers += 1
	_notify_queue_changed()

	return true


func try_serve_customer() -> bool:
	if not has_customers():
		return false

	_waiting_customers -= 1
	SalesSystem.sell_iced_tea()
	_notify_queue_changed()

	return true


func _on_arrival_timer_timeout() -> void:
	try_add_customer()


func _notify_queue_changed() -> void:
	customer_count_changed.emit(
		_waiting_customers,
		MAX_QUEUE_SIZE
	)
