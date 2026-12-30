class_name CustomerSatisfactionSystem
extends Node

## Runtime-only service-speed satisfaction scoring for completed customer orders.
## It measures from order acceptance until the food is ready, then emits only
## after the coordinator confirms successful service and sale completion.
## It deliberately does not modify CustomerSystem orders or Save Schema v6.

signal satisfaction_calculated(result: Dictionary)

const MIN_EXPECTED_COOKING_SECONDS: float = 0.01
const MIN_SCORE: int = 20
const MAX_SCORE: int = 100
const MAX_FACILITY_SCORE_BONUS: int = 8

var _customer_system: CustomerSystem
var _production_order_coordinator: ProductionOrderCoordinator
var _pending_orders: Dictionary = {}
var _facility_score_bonus: int = 0
var _initialized: bool = false


func setup(
	customer_system: CustomerSystem,
	production_order_coordinator: ProductionOrderCoordinator
) -> bool:
	if _initialized:
		return false

	if not is_instance_valid(customer_system):
		return false
	if not is_instance_valid(production_order_coordinator):
		return false

	_customer_system = customer_system
	_production_order_coordinator = production_order_coordinator

	if not _customer_system.customer_order_accepted.is_connected(
		_on_customer_order_accepted
	):
		_customer_system.customer_order_accepted.connect(
			_on_customer_order_accepted
		)

	if not _production_order_coordinator.order_prepared.is_connected(
		_on_order_prepared
	):
		_production_order_coordinator.order_prepared.connect(
			_on_order_prepared
		)

	if not _production_order_coordinator.order_completed.is_connected(
		_on_order_completed
	):
		_production_order_coordinator.order_completed.connect(
			_on_order_completed
		)

	if not _production_order_coordinator.order_routing_failed.is_connected(
		_on_order_routing_failed
	):
		_production_order_coordinator.order_routing_failed.connect(
			_on_order_routing_failed
		)

	if not _production_order_coordinator.order_completion_failed.is_connected(
		_on_order_completion_failed
	):
		_production_order_coordinator.order_completion_failed.connect(
			_on_order_completion_failed
		)

	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


func get_pending_order_count() -> int:
	return _pending_orders.size()


func set_facility_score_bonus(bonus: int) -> bool:
	if not _initialized:
		return false
	if bonus < 0 or bonus > MAX_FACILITY_SCORE_BONUS:
		return false
	_facility_score_bonus = bonus
	return true


func get_facility_score_bonus() -> int:
	return _facility_score_bonus


static func apply_facility_score_bonus(base_score: int, bonus: int) -> int:
	if base_score < MIN_SCORE or base_score > MAX_SCORE:
		return -1
	if bonus < 0:
		return -1
	return clampi(base_score + bonus, MIN_SCORE, MAX_SCORE)


func has_pending_order(session_id: String, order_id: int) -> bool:
	if session_id.strip_edges().is_empty() or order_id <= 0:
		return false

	return _pending_orders.has(_make_order_key(session_id, order_id))


## Returns -1 when the supplied time values are invalid.
## A wait at or below the product's base cooking duration receives 100 points.
## Beyond that baseline, each additional full cooking-duration equivalent costs
## 30 points, down to a minimum score of 20.
static func calculate_satisfaction_score(
	service_wait_seconds: float,
	expected_cooking_seconds: float
) -> int:
	if not is_finite(service_wait_seconds):
		return -1
	if not is_finite(expected_cooking_seconds):
		return -1
	if service_wait_seconds < 0.0:
		return -1
	if expected_cooking_seconds < MIN_EXPECTED_COOKING_SECONDS:
		return -1

	var delay_ratio: float = (
		service_wait_seconds / expected_cooking_seconds
	)
	var raw_score: int = roundi(130.0 - delay_ratio * 30.0)
	return clampi(raw_score, MIN_SCORE, MAX_SCORE)


static func get_rating_for_score(score: int) -> String:
	if score < MIN_SCORE or score > MAX_SCORE:
		return "invalid"
	if score >= 90:
		return "excellent"
	if score >= 75:
		return "good"
	if score >= 55:
		return "average"
	return "poor"


func _on_customer_order_accepted(
	customer_id: int,
	order: Dictionary
) -> void:
	if not _initialized or not _is_valid_order_snapshot(customer_id, order):
		return

	var session_id: String = str(order["session_id"])
	var order_id: int = int(order["order_id"])
	var order_key: String = _make_order_key(session_id, order_id)

	# A repeated acceptance event must not reset the original wait timer.
	if _pending_orders.has(order_key):
		return

	_pending_orders[order_key] = {
		"session_id": session_id,
		"order_id": order_id,
		"customer_id": customer_id,
		"product_id": str(order["product_id"]),
		"product_name": str(order["product_name"]),
		"production_station_id": str(order["production_station_id"]),
		"expected_cooking_seconds": float(order["cooking_duration"]),
		"accepted_at_usec": Time.get_ticks_usec()
	}


func _on_order_prepared(
	station_id: String,
	prepared_order: Dictionary
) -> void:
	if not _initialized or prepared_order.is_empty():
		return

	var session_id_value: Variant = prepared_order.get("session_id")
	var order_id_value: Variant = prepared_order.get("order_id")
	var customer_id_value: Variant = prepared_order.get("customer_id")
	if typeof(session_id_value) != TYPE_STRING:
		return
	if str(session_id_value).strip_edges().is_empty():
		return
	if typeof(order_id_value) != TYPE_INT or int(order_id_value) <= 0:
		return
	if typeof(customer_id_value) != TYPE_INT or int(customer_id_value) <= 0:
		return

	var order_key: String = _make_order_key(
		str(session_id_value),
		int(order_id_value)
	)
	if not _pending_orders.has(order_key):
		return

	var pending_order: Dictionary = _pending_orders[order_key]
	if int(pending_order.get("customer_id", -1)) != int(customer_id_value):
		return
	if str(pending_order.get("production_station_id", "")) != station_id:
		return
	if str(prepared_order.get("production_station_id", "")) != station_id:
		return
	if str(pending_order.get("product_id", "")) != str(
		prepared_order.get("product_id", "")
	):
		return

	# Capture elapsed monotonic time only once. Using a monotonic clock avoids
	# frame-delta undercounting and keeps the score independent of render FPS.
	if pending_order.has("order_ready_wait_seconds"):
		return

	var accepted_at_usec: int = int(
		pending_order.get("accepted_at_usec", 0)
	)
	if accepted_at_usec <= 0:
		return

	var elapsed_usec: int = maxi(
		Time.get_ticks_usec() - accepted_at_usec,
		0
	)
	pending_order["order_ready_wait_seconds"] = (
		float(elapsed_usec) / 1000000.0
	)
	_pending_orders[order_key] = pending_order


func _on_order_completed(
	station_id: String,
	completed_order: Dictionary
) -> void:
	if not _initialized or completed_order.is_empty():
		return

	var session_id_value: Variant = completed_order.get("session_id")
	var order_id_value: Variant = completed_order.get("order_id")
	var customer_id_value: Variant = completed_order.get("customer_id")

	if typeof(session_id_value) != TYPE_STRING:
		return
	if str(session_id_value).strip_edges().is_empty():
		return
	if typeof(order_id_value) != TYPE_INT or int(order_id_value) <= 0:
		return
	if typeof(customer_id_value) != TYPE_INT or int(customer_id_value) <= 0:
		return

	var order_key: String = _make_order_key(
		str(session_id_value),
		int(order_id_value)
	)
	if not _pending_orders.has(order_key):
		return

	var pending_order: Dictionary = _pending_orders[order_key]
	if int(pending_order.get("customer_id", -1)) != int(customer_id_value):
		return
	if str(pending_order.get("production_station_id", "")) != station_id:
		return
	if str(completed_order.get("production_station_id", "")) != station_id:
		return
	if str(pending_order.get("product_id", "")) != str(
		completed_order.get("product_id", "")
	):
		return
	if not pending_order.has("order_ready_wait_seconds"):
		return

	var service_wait_seconds: float = maxf(
		float(pending_order.get("order_ready_wait_seconds", 0.0)),
		0.0
	)
	var expected_cooking_seconds: float = float(
		pending_order["expected_cooking_seconds"]
	)
	var base_score: int = calculate_satisfaction_score(
		service_wait_seconds,
		expected_cooking_seconds
	)
	var score: int = apply_facility_score_bonus(
		base_score,
		_facility_score_bonus
	)

	# Remove before emitting so listeners cannot accidentally cause a duplicate
	# completion event to produce a second satisfaction result.
	_remove_pending_order(order_key)

	if score < 0:
		return

	var result: Dictionary = {
		"session_id": str(pending_order["session_id"]),
		"order_id": int(pending_order["order_id"]),
		"customer_id": int(pending_order["customer_id"]),
		"product_id": str(pending_order["product_id"]),
		"product_name": str(pending_order["product_name"]),
		"production_station_id": str(pending_order["production_station_id"]),
		"service_wait_seconds": _round_to_two_decimals(service_wait_seconds),
		"expected_cooking_seconds": expected_cooking_seconds,
		"satisfaction_basis": "time_until_order_ready",
		"delay_ratio": _round_to_two_decimals(
			service_wait_seconds / expected_cooking_seconds
		),
		"base_score": base_score,
		"facility_score_bonus": _facility_score_bonus,
		"score": score,
		"rating": get_rating_for_score(score)
	}

	satisfaction_calculated.emit(result.duplicate(true))


func _on_order_routing_failed(
	station_id: String,
	failed_order: Dictionary,
	_reason: String
) -> void:
	_discard_pending_order(station_id, failed_order)


func _on_order_completion_failed(
	station_id: String,
	failed_order: Dictionary,
	_reason: String
) -> void:
	_discard_pending_order(station_id, failed_order)


func _discard_pending_order(
	station_id: String,
	failed_order: Dictionary
) -> void:
	if failed_order.is_empty():
		return

	var session_id_value: Variant = failed_order.get("session_id")
	var order_id_value: Variant = failed_order.get("order_id")
	var customer_id_value: Variant = failed_order.get("customer_id")
	if typeof(session_id_value) != TYPE_STRING:
		return
	if str(session_id_value).strip_edges().is_empty():
		return
	if typeof(order_id_value) != TYPE_INT or int(order_id_value) <= 0:
		return
	if typeof(customer_id_value) != TYPE_INT or int(customer_id_value) <= 0:
		return

	var order_key: String = _make_order_key(
		str(session_id_value),
		int(order_id_value)
	)
	if not _pending_orders.has(order_key):
		return

	var pending_order: Dictionary = _pending_orders[order_key]
	if int(pending_order.get("customer_id", -1)) != int(customer_id_value):
		return
	if str(pending_order.get("production_station_id", "")) != station_id:
		return

	# Failed routing or delivery has no successful service completion to score.
	_remove_pending_order(order_key)


func _remove_pending_order(order_key: String) -> void:
	_pending_orders.erase(order_key)


func _is_valid_order_snapshot(
	customer_id: int,
	order: Dictionary
) -> bool:
	if customer_id <= 0 or order.is_empty():
		return false

	var order_customer_id: Variant = order.get("customer_id")
	if typeof(order_customer_id) != TYPE_INT:
		return false
	if int(order_customer_id) != customer_id:
		return false

	var session_id: Variant = order.get("session_id")
	if typeof(session_id) != TYPE_STRING:
		return false
	if str(session_id).strip_edges().is_empty():
		return false

	var order_id: Variant = order.get("order_id")
	if typeof(order_id) != TYPE_INT or int(order_id) <= 0:
		return false

	var product_id: Variant = order.get("product_id")
	if typeof(product_id) != TYPE_STRING:
		return false
	if str(product_id).strip_edges().is_empty():
		return false

	var product_name: Variant = order.get("product_name")
	if typeof(product_name) != TYPE_STRING:
		return false
	if str(product_name).strip_edges().is_empty():
		return false

	var station_id: Variant = order.get("production_station_id")
	if typeof(station_id) != TYPE_STRING:
		return false
	if str(station_id).strip_edges().is_empty():
		return false

	var cooking_duration: Variant = order.get("cooking_duration")
	if typeof(cooking_duration) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	if not is_finite(float(cooking_duration)):
		return false
	if float(cooking_duration) < MIN_EXPECTED_COOKING_SECONDS:
		return false

	return true


func _make_order_key(session_id: String, order_id: int) -> String:
	return "%s:%d" % [session_id, order_id]


func _round_to_two_decimals(value: float) -> float:
	return roundf(value * 100.0) / 100.0
