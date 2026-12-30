extends Node

const EXPERIENCE_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/customer_experience_system.gd"
)
const MOCK_SOURCE_SCRIPT: Script = preload(
	"res://tests/customer_experience_mock_source.gd"
)


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	var invalid_system: CustomerExperienceSystem = EXPERIENCE_SYSTEM_SCRIPT.new() as CustomerExperienceSystem
	add_child(invalid_system)
	assert(not invalid_system.setup(null))
	assert(not invalid_system.is_initialized())
	invalid_system.queue_free()
	print("[PASS] Customer experience setup rejects missing dependencies")

	var customer_source: Node = MOCK_SOURCE_SCRIPT.new() as Node
	var satisfaction_source: Node = MOCK_SOURCE_SCRIPT.new() as Node
	var system: CustomerExperienceSystem = (
		EXPERIENCE_SYSTEM_SCRIPT.new() as CustomerExperienceSystem
	)
	add_child(customer_source)
	add_child(satisfaction_source)
	add_child(system)

	assert(system.setup(customer_source))
	assert(system.is_initialized())
	assert(not system.setup(customer_source))
	# The first customer can spawn after tracker setup but before satisfaction
	# scoring is attached, matching the main-scene startup order.
	customer_source.call("emit_customer_spawned", 1, "food_enthusiast", 40.0)
	await get_tree().create_timer(0.02).timeout
	customer_source.call("emit_customer_queue_joined", 1)
	await get_tree().create_timer(0.02).timeout
	assert(system.get_active_journey_count() == 1)
	assert(system.attach_satisfaction_system(satisfaction_source))
	assert(system.is_satisfaction_attached())
	assert(not system.attach_satisfaction_system(satisfaction_source))
	print("[PASS] Customer experience tracker captures the first customer before satisfaction attaches")

	# A normal journey tracks time from spawn through order acceptance and
	# successful service without changing the existing satisfaction score.
	customer_source.call("emit_customer_order_accepted", 1, _make_order(1, 11, true, true))
	await get_tree().create_timer(0.02).timeout
	satisfaction_source.call("emit_satisfaction_calculated", _make_result(1, 11, 92, 3.5))
	var snapshot: Dictionary = system.get_snapshot()
	assert(int(snapshot["customers_spawned"]) == 1)
	assert(int(snapshot["journeys_completed"]) == 1)
	assert(int(snapshot["active_journeys"]) == 0)
	assert(int(snapshot["queue_wait_samples"]) == 1)
	assert(float(snapshot["average_queue_wait_seconds"]) > 0.0)
	assert(float(snapshot["average_visit_duration_seconds"]) > float(snapshot["average_queue_wait_seconds"]))
	assert(float(snapshot["average_service_wait_seconds"]) == 3.5)
	assert(int(snapshot["preference_match_available_orders"]) == 1)
	assert(int(snapshot["preference_applied_orders"]) == 1)
	assert(is_equal_approx(float(snapshot["preference_match_rate_percent"]), 100.0))
	var recent_journeys: Array = snapshot["recent_journeys"]
	assert(recent_journeys.size() == 1)
	assert(str(recent_journeys[0]["outcome"]) == "completed")
	assert(int(recent_journeys[0]["satisfaction_score"]) == 92)
	print("[PASS] Completed customer journey records queue, service, visit, and preference metrics")

	# Duplicate satisfaction signals cannot count one customer journey twice.
	satisfaction_source.call("emit_satisfaction_calculated", _make_result(1, 11, 92, 3.5))
	snapshot = system.get_snapshot()
	assert(int(snapshot["journeys_completed"]) == 1)
	print("[PASS] Duplicate satisfaction events are ignored")

	# Abandonment is captured independently from successful orders.
	customer_source.call("emit_customer_spawned", 2, "impatient", 30.0)
	await get_tree().create_timer(0.02).timeout
	customer_source.call("emit_customer_queue_joined", 2)
	await get_tree().create_timer(0.02).timeout
	customer_source.call("emit_customer_abandoned", 2, "impatient")
	snapshot = system.get_snapshot()
	assert(int(snapshot["customers_abandoned"]) == 1)
	assert(int(snapshot["active_journeys"]) == 0)
	assert(int(snapshot["abandonment_wait_samples"]) == 1)
	assert(float(snapshot["average_abandonment_wait_seconds"]) > 0.0)
	assert(str(snapshot["recent_journeys"][0]["outcome"]) == "abandoned")
	print("[PASS] Abandoned customer journeys record patience and wait time")

	# Preference conversion is measured only when compatible menu candidates
	# were available, so customers without preferences do not lower the rate.
	customer_source.call("emit_customer_spawned", 3, "food_enthusiast", 40.0)
	customer_source.call("emit_customer_queue_joined", 3)
	customer_source.call("emit_customer_order_accepted", 3, _make_order(3, 12, true, false))
	satisfaction_source.call("emit_satisfaction_calculated", _make_result(3, 12, 74, 4.0))
	snapshot = system.get_snapshot()
	assert(int(snapshot["preference_match_available_orders"]) == 2)
	assert(int(snapshot["preference_applied_orders"]) == 1)
	assert(is_equal_approx(float(snapshot["preference_match_rate_percent"]), 50.0))
	assert(int(snapshot["journeys_completed"]) == 2)
	print("[PASS] Preference match rate excludes orders without matching candidates")

	# An accepted order with no matching journey can safely create a fallback
	# tracker; malformed and unrelated results are ignored.
	customer_source.call("emit_customer_order_accepted", 4, _make_order(4, 13, false, false))
	assert(int(system.get_snapshot()["fallback_journeys"]) == 1)
	satisfaction_source.call("emit_satisfaction_calculated", _make_result(99, 99, 80, 2.0))
	assert(int(system.get_snapshot()["journeys_completed"]) == 2)
	print("[PASS] Missing spawn records use a safe fallback and unrelated reviews are ignored")

	# Nested snapshots are returned as isolated copies.
	snapshot = system.get_snapshot()
	snapshot["recent_journeys"].clear()
	snapshot["behavior_metrics"].clear()
	var isolated_snapshot: Dictionary = system.get_snapshot()
	assert(not isolated_snapshot["recent_journeys"].is_empty())
	assert(not isolated_snapshot["behavior_metrics"].is_empty())
	print("[PASS] Customer experience snapshots are isolated copies")

	system.queue_free()
	customer_source.queue_free()
	satisfaction_source.queue_free()
	print("[SUCCESS] All CustomerExperienceSystem tests passed!")


func _make_order(
	customer_id: int,
	order_id: int,
	match_available: bool,
	preference_applied: bool
) -> Dictionary:
	return {
		"customer_id": customer_id,
		"session_id": "experience-test-session",
		"order_id": order_id,
		"customer_behavior_id": "food_enthusiast",
		"product_name": "Nasi Goreng",
		"preference_match_available": match_available,
		"preference_applied": preference_applied
	}


func _make_result(
	customer_id: int,
	order_id: int,
	score: int,
	service_wait_seconds: float
) -> Dictionary:
	return {
		"customer_id": customer_id,
		"session_id": "experience-test-session",
		"order_id": order_id,
		"score": score,
		"rating": "excellent" if score >= 90 else "good",
		"product_name": "Nasi Goreng",
		"service_wait_seconds": service_wait_seconds
	}
