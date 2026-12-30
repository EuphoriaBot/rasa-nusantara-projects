class_name CustomerExperienceSystem
extends Node

## Session-only customer journey telemetry. It observes existing customer and
## satisfaction signals without changing queue, order, sale, reputation, or save
## ownership. All durations use the monotonic microsecond clock.

signal experience_updated(snapshot: Dictionary)
signal journey_completed(journey: Dictionary)
signal journey_abandoned(journey: Dictionary)

const MIN_VALID_SCORE: int = 20
const MAX_VALID_SCORE: int = 100
const MAX_ACTIVE_JOURNEYS: int = 128
const MAX_RECENT_JOURNEYS: int = 10
const KNOWN_BEHAVIOR_IDS: Array[String] = [
	"normal",
	"patient",
	"impatient",
	"food_enthusiast"
]

var _customer_system: Node
var _satisfaction_system: Node
var _active_journeys: Dictionary = {}
var _finalized_customer_ids: Dictionary = {}
var _behavior_metrics: Dictionary = {}
var _recent_journeys: Array[Dictionary] = []
var _customers_spawned: int = 0
var _customers_abandoned: int = 0
var _journeys_completed: int = 0
var _fallback_journeys: int = 0
var _queue_wait_total: float = 0.0
var _queue_wait_samples: int = 0
var _visit_duration_total: float = 0.0
var _visit_duration_samples: int = 0
var _service_wait_total: float = 0.0
var _service_wait_samples: int = 0
var _abandonment_wait_total: float = 0.0
var _abandonment_wait_samples: int = 0
var _preference_match_available_orders: int = 0
var _preference_applied_orders: int = 0
var _initialized: bool = false


func setup(customer_system: Node) -> bool:
	if _initialized:
		return false
	if not is_instance_valid(customer_system):
		return false
	for signal_name in [
		"customer_spawned",
		"customer_queue_joined",
		"customer_abandoned",
		"customer_order_accepted"
	]:
		if not customer_system.has_signal(signal_name):
			return false

	_customer_system = customer_system
	_customer_system.connect("customer_spawned", _on_customer_spawned)
	_customer_system.connect("customer_queue_joined", _on_customer_queue_joined)
	_customer_system.connect("customer_abandoned", _on_customer_abandoned)
	_customer_system.connect(
		"customer_order_accepted",
		_on_customer_order_accepted
	)
	_initialized = true
	return true


func attach_satisfaction_system(satisfaction_system: Node) -> bool:
	if not _initialized or is_instance_valid(_satisfaction_system):
		return false
	if not is_instance_valid(satisfaction_system):
		return false
	if not satisfaction_system.has_signal("satisfaction_calculated"):
		return false
	_satisfaction_system = satisfaction_system
	_satisfaction_system.connect(
		"satisfaction_calculated",
		_on_satisfaction_calculated
	)
	_emit_updated()
	return true


func is_initialized() -> bool:
	return _initialized


func is_satisfaction_attached() -> bool:
	return is_instance_valid(_satisfaction_system)


func get_active_journey_count() -> int:
	return _active_journeys.size()


func get_snapshot() -> Dictionary:
	var behavior_snapshot: Dictionary = {}
	for behavior_id in _behavior_metrics:
		var metric: Dictionary = _behavior_metrics[behavior_id].duplicate(true)
		var completed_count: int = int(metric.get("completed", 0))
		var score_total: int = int(metric.get("satisfaction_total", 0))
		metric["average_satisfaction"] = (
			roundi(float(score_total) / float(completed_count))
			if completed_count > 0 else -1
		)
		behavior_snapshot[str(behavior_id)] = metric

	return {
		"customers_spawned": _customers_spawned,
		"customers_abandoned": _customers_abandoned,
		"journeys_completed": _journeys_completed,
		"active_journeys": _active_journeys.size(),
		"fallback_journeys": _fallback_journeys,
		"average_queue_wait_seconds": _average(
			_queue_wait_total,
			_queue_wait_samples
		),
		"queue_wait_samples": _queue_wait_samples,
		"average_visit_duration_seconds": _average(
			_visit_duration_total,
			_visit_duration_samples
		),
		"visit_duration_samples": _visit_duration_samples,
		"average_service_wait_seconds": _average(
			_service_wait_total,
			_service_wait_samples
		),
		"service_wait_samples": _service_wait_samples,
		"average_abandonment_wait_seconds": _average(
			_abandonment_wait_total,
			_abandonment_wait_samples
		),
		"abandonment_wait_samples": _abandonment_wait_samples,
		"preference_match_available_orders": _preference_match_available_orders,
		"preference_applied_orders": _preference_applied_orders,
		"preference_match_rate_percent": _preference_match_rate(),
		"behavior_metrics": behavior_snapshot,
		"recent_journeys": _recent_journeys.duplicate(true)
	}


func _on_customer_spawned(
	customer_id: int,
	behavior_id: String,
	patience_seconds: float
) -> void:
	if not _initialized or customer_id <= 0:
		return
	if not is_finite(patience_seconds) or patience_seconds <= 0.0:
		return
	if _active_journeys.has(customer_id) or _finalized_customer_ids.has(customer_id):
		return
	if _active_journeys.size() >= MAX_ACTIVE_JOURNEYS:
		return

	var normalized_behavior: String = _normalize_behavior_id(behavior_id)
	_active_journeys[customer_id] = {
		"customer_id": customer_id,
		"behavior_id": normalized_behavior,
		"patience_seconds": patience_seconds,
		"spawned_at_usec": Time.get_ticks_usec(),
		"queue_joined_at_usec": 0,
		"spawn_observed": true,
		"accepted": false,
		"session_id": "",
		"order_id": -1,
		"product_name": "",
		"preference_match_available": false,
		"preference_applied": false
	}
	_customers_spawned += 1
	var behavior_metric: Dictionary = _get_behavior_metric(normalized_behavior)
	behavior_metric["spawned"] = int(behavior_metric["spawned"]) + 1
	_behavior_metrics[normalized_behavior] = behavior_metric
	_emit_updated()


func _on_customer_queue_joined(customer_id: int) -> void:
	if not _initialized or customer_id <= 0:
		return
	if not _active_journeys.has(customer_id):
		return
	var journey: Dictionary = _active_journeys[customer_id].duplicate(true)
	if bool(journey.get("accepted", false)):
		return
	if int(journey.get("queue_joined_at_usec", 0)) > 0:
		return
	journey["queue_joined_at_usec"] = Time.get_ticks_usec()
	_active_journeys[customer_id] = journey
	_emit_updated()


func _on_customer_order_accepted(
	customer_id: int,
	order: Dictionary
) -> void:
	if not _initialized or not _is_valid_order_identity(customer_id, order):
		return
	if _finalized_customer_ids.has(customer_id):
		return

	var journey: Dictionary
	if _active_journeys.has(customer_id):
		journey = _active_journeys[customer_id].duplicate(true)
	else:
		if _active_journeys.size() >= MAX_ACTIVE_JOURNEYS:
			return
		var behavior_id: String = _normalize_behavior_id(
			str(order.get("customer_behavior_id", "normal"))
		)
		journey = {
			"customer_id": customer_id,
			"behavior_id": behavior_id,
			"patience_seconds": 0.0,
			"spawned_at_usec": Time.get_ticks_usec(),
			"queue_joined_at_usec": 0,
			"spawn_observed": false,
			"accepted": false,
			"session_id": "",
			"order_id": -1,
			"product_name": "",
			"preference_match_available": false,
			"preference_applied": false
		}
		_fallback_journeys += 1

	if bool(journey.get("accepted", false)):
		return

	var now_usec: int = Time.get_ticks_usec()
	var queue_start_usec: int = int(journey.get("queue_joined_at_usec", 0))
	if queue_start_usec <= 0:
		queue_start_usec = int(journey.get("spawned_at_usec", now_usec))
	var queue_wait_seconds: float = _elapsed_seconds(queue_start_usec, now_usec)
	journey["accepted"] = true
	journey["accepted_at_usec"] = now_usec
	journey["queue_wait_seconds"] = queue_wait_seconds
	journey["session_id"] = str(order["session_id"])
	journey["order_id"] = int(order["order_id"])
	journey["product_name"] = str(order.get("product_name", "Menu"))
	journey["preference_match_available"] = bool(
		order.get("preference_match_available", false)
	)
	journey["preference_applied"] = bool(order.get("preference_applied", false))
	if journey["preference_applied"] and not journey["preference_match_available"]:
		journey["preference_applied"] = false

	_queue_wait_total += queue_wait_seconds
	_queue_wait_samples += 1
	if bool(journey["preference_match_available"]):
		_preference_match_available_orders += 1
		if bool(journey["preference_applied"]):
			_preference_applied_orders += 1

	_active_journeys[customer_id] = journey
	_emit_updated()


func _on_customer_abandoned(customer_id: int, behavior_id: String) -> void:
	if not _initialized or customer_id <= 0:
		return
	if _finalized_customer_ids.has(customer_id):
		return
	var journey: Dictionary
	if _active_journeys.has(customer_id):
		journey = _active_journeys[customer_id].duplicate(true)
	else:
		journey = {
			"customer_id": customer_id,
			"behavior_id": _normalize_behavior_id(behavior_id),
			"patience_seconds": 0.0,
			"spawned_at_usec": Time.get_ticks_usec(),
			"queue_joined_at_usec": 0,
			"spawn_observed": false,
			"accepted": false,
			"session_id": "",
			"order_id": -1,
			"product_name": "",
			"preference_match_available": false,
			"preference_applied": false
		}

	var resolved_behavior: String = _normalize_behavior_id(
		str(journey.get("behavior_id", behavior_id))
	)
	var abandonment_start_usec: int = int(journey.get("queue_joined_at_usec", 0))
	if abandonment_start_usec <= 0:
		abandonment_start_usec = int(journey.get("spawned_at_usec", Time.get_ticks_usec()))
	var abandonment_wait: float = _elapsed_seconds(
		abandonment_start_usec,
		Time.get_ticks_usec()
	)
	_customers_abandoned += 1
	_abandonment_wait_total += abandonment_wait
	_abandonment_wait_samples += 1
	var behavior_metric: Dictionary = _get_behavior_metric(resolved_behavior)
	behavior_metric["abandoned"] = int(behavior_metric["abandoned"]) + 1
	_behavior_metrics[resolved_behavior] = behavior_metric

	var summary: Dictionary = {
		"customer_id": customer_id,
		"behavior_id": resolved_behavior,
		"outcome": "abandoned",
		"queue_wait_seconds": _round_seconds(abandonment_wait),
		"patience_seconds": float(journey.get("patience_seconds", 0.0)),
		"product_name": "",
		"satisfaction_score": -1,
		"preference_applied": false
	}
	_active_journeys.erase(customer_id)
	_finalized_customer_ids[customer_id] = true
	_append_recent_journey(summary)
	journey_abandoned.emit(summary.duplicate(true))
	_emit_updated()


func _on_satisfaction_calculated(result: Dictionary) -> void:
	if not _initialized or not _is_valid_satisfaction_result(result):
		return

	var customer_id: int = int(result["customer_id"])
	if not _active_journeys.has(customer_id):
		return
	var journey: Dictionary = _active_journeys[customer_id].duplicate(true)
	if not bool(journey.get("accepted", false)):
		return
	if str(journey.get("session_id", "")) != str(result["session_id"]):
		return
	if int(journey.get("order_id", -1)) != int(result["order_id"]):
		return

	var now_usec: int = Time.get_ticks_usec()
	var visit_duration: float = _elapsed_seconds(
		int(journey.get("spawned_at_usec", now_usec)),
		now_usec
	)
	var queue_wait: float = float(journey.get("queue_wait_seconds", 0.0))
	var service_wait: float = float(result.get("service_wait_seconds", 0.0))
	var score: int = int(result["score"])
	var behavior_id: String = _normalize_behavior_id(
		str(journey.get("behavior_id", "normal"))
	)

	_journeys_completed += 1
	_visit_duration_total += visit_duration
	_visit_duration_samples += 1
	_service_wait_total += service_wait
	_service_wait_samples += 1
	var behavior_metric: Dictionary = _get_behavior_metric(behavior_id)
	behavior_metric["completed"] = int(behavior_metric["completed"]) + 1
	behavior_metric["satisfaction_total"] = (
		int(behavior_metric["satisfaction_total"]) + score
	)
	_behavior_metrics[behavior_id] = behavior_metric

	var summary: Dictionary = {
		"customer_id": customer_id,
		"session_id": str(result["session_id"]),
		"order_id": int(result["order_id"]),
		"behavior_id": behavior_id,
		"outcome": "completed",
		"product_name": str(result.get("product_name", journey.get("product_name", "Menu"))),
		"queue_wait_seconds": _round_seconds(queue_wait),
		"service_wait_seconds": _round_seconds(service_wait),
		"visit_duration_seconds": _round_seconds(visit_duration),
		"satisfaction_score": score,
		"preference_match_available": bool(journey.get("preference_match_available", false)),
		"preference_applied": bool(journey.get("preference_applied", false))
	}
	_active_journeys.erase(customer_id)
	_finalized_customer_ids[customer_id] = true
	_append_recent_journey(summary)
	journey_completed.emit(summary.duplicate(true))
	_emit_updated()


func _is_valid_order_identity(customer_id: int, order: Dictionary) -> bool:
	if customer_id <= 0 or order.is_empty():
		return false
	if typeof(order.get("customer_id")) != TYPE_INT:
		return false
	if int(order.get("customer_id", -1)) != customer_id:
		return false
	if typeof(order.get("session_id")) != TYPE_STRING:
		return false
	if str(order.get("session_id", "")).strip_edges().is_empty():
		return false
	if typeof(order.get("order_id")) != TYPE_INT or int(order.get("order_id", 0)) <= 0:
		return false
	return true


func _is_valid_satisfaction_result(result: Dictionary) -> bool:
	if result.is_empty():
		return false
	if typeof(result.get("customer_id")) != TYPE_INT or int(result.get("customer_id", 0)) <= 0:
		return false
	if typeof(result.get("session_id")) != TYPE_STRING or str(result.get("session_id", "")).strip_edges().is_empty():
		return false
	if typeof(result.get("order_id")) != TYPE_INT or int(result.get("order_id", 0)) <= 0:
		return false
	if typeof(result.get("score")) != TYPE_INT:
		return false
	if int(result["score"]) < MIN_VALID_SCORE or int(result["score"]) > MAX_VALID_SCORE:
		return false
	var wait_value: Variant = result.get("service_wait_seconds")
	if typeof(wait_value) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	var service_wait: float = float(wait_value)
	return is_finite(service_wait) and service_wait >= 0.0


func _get_behavior_metric(behavior_id: String) -> Dictionary:
	if not _behavior_metrics.has(behavior_id):
		_behavior_metrics[behavior_id] = {
			"spawned": 0,
			"completed": 0,
			"abandoned": 0,
			"satisfaction_total": 0
		}
	return _behavior_metrics[behavior_id].duplicate(true)


func _append_recent_journey(summary: Dictionary) -> void:
	_recent_journeys.push_front(summary.duplicate(true))
	while _recent_journeys.size() > MAX_RECENT_JOURNEYS:
		_recent_journeys.pop_back()


func _preference_match_rate() -> float:
	if _preference_match_available_orders <= 0:
		return -1.0
	return snappedf(
		float(_preference_applied_orders)
		/ float(_preference_match_available_orders)
		* 100.0,
		0.1
	)


func _average(total: float, samples: int) -> float:
	if samples <= 0:
		return -1.0
	return _round_seconds(total / float(samples))


func _elapsed_seconds(start_usec: int, end_usec: int) -> float:
	if start_usec <= 0 or end_usec < start_usec:
		return 0.0
	return float(end_usec - start_usec) / 1000000.0


func _round_seconds(value: float) -> float:
	return snappedf(maxf(value, 0.0), 0.01)


func _normalize_behavior_id(value: String) -> String:
	var normalized: String = value.strip_edges().to_lower()
	if normalized in KNOWN_BEHAVIOR_IDS:
		return normalized
	return "other"


func _emit_updated() -> void:
	experience_updated.emit(get_snapshot())
