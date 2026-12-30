extends Node

signal customer_spawned(customer_id: int, behavior_id: String, patience_seconds: float)
signal customer_queue_joined(customer_id: int)
signal customer_abandoned(customer_id: int, behavior_id: String)
signal customer_order_accepted(customer_id: int, order: Dictionary)
signal satisfaction_calculated(result: Dictionary)


func emit_customer_spawned(customer_id: int, behavior_id: String, patience_seconds: float) -> void:
	customer_spawned.emit(customer_id, behavior_id, patience_seconds)


func emit_customer_queue_joined(customer_id: int) -> void:
	customer_queue_joined.emit(customer_id)


func emit_customer_abandoned(customer_id: int, behavior_id: String) -> void:
	customer_abandoned.emit(customer_id, behavior_id)


func emit_customer_order_accepted(customer_id: int, order: Dictionary) -> void:
	customer_order_accepted.emit(customer_id, order.duplicate(true))


func emit_satisfaction_calculated(result: Dictionary) -> void:
	satisfaction_calculated.emit(result.duplicate(true))
