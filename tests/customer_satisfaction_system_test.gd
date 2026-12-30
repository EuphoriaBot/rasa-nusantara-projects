extends Node

const CUSTOMER_SYSTEM_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_system.tscn"
)
const SATISFACTION_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/customer_satisfaction_system.gd"
)
const PRODUCTION_ORDER_COORDINATOR_SCRIPT: Script = preload(
	"res://scripts/systems/production_order_coordinator.gd"
)

var _results: Array[Dictionary] = []


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	var invalid_system = SATISFACTION_SYSTEM_SCRIPT.new()
	add_child(invalid_system)
	assert(not invalid_system.setup(null, null))
	assert(not invalid_system.is_initialized())
	invalid_system.queue_free()
	print("[PASS] Satisfaction setup rejects missing dependencies")

	var customer_system: CustomerSystem = (
		CUSTOMER_SYSTEM_SCENE.instantiate() as CustomerSystem
	)
	add_child(customer_system)
	(customer_system.get_node("ArrivalTimer") as Timer).stop()

	var coordinator: ProductionOrderCoordinator = (
		PRODUCTION_ORDER_COORDINATOR_SCRIPT.new() as ProductionOrderCoordinator
	)
	add_child(coordinator)

	var satisfaction_system: CustomerSatisfactionSystem = (
		SATISFACTION_SYSTEM_SCRIPT.new() as CustomerSatisfactionSystem
	)
	add_child(satisfaction_system)

	assert(satisfaction_system.setup(customer_system, coordinator))
	assert(satisfaction_system.is_initialized())
	assert(not satisfaction_system.setup(customer_system, coordinator))
	satisfaction_system.satisfaction_calculated.connect(_on_satisfaction_calculated)
	print("[PASS] Satisfaction system initializes once and connects to customer events")

	# Invalid order identity, mismatched customer ID, and invalid durations
	# must never create pending satisfaction records.
	var invalid_order: Dictionary = _make_order(1, 11, 4.0)
	customer_system.customer_order_accepted.emit(99, invalid_order)
	assert(satisfaction_system.get_pending_order_count() == 0)

	invalid_order = _make_order(1, 11, 0.0)
	customer_system.customer_order_accepted.emit(1, invalid_order)
	assert(satisfaction_system.get_pending_order_count() == 0)

	invalid_order = _make_order(1, 11, 4.0)
	invalid_order["session_id"] = ""
	customer_system.customer_order_accepted.emit(1, invalid_order)
	assert(satisfaction_system.get_pending_order_count() == 0)
	print("[PASS] Invalid customer order snapshots are rejected")

	# A rejected route must discard its timer because no production service
	# completed for that accepted order.
	var failed_route_order: Dictionary = _make_order(4, 10, 4.0)
	customer_system.customer_order_accepted.emit(4, failed_route_order)
	assert(satisfaction_system.get_pending_order_count() == 1)
	coordinator.order_routing_failed.emit(
		"drink_counter",
		failed_route_order,
		"station_unavailable"
	)
	assert(satisfaction_system.get_pending_order_count() == 0)

	var failed_completion_order: Dictionary = _make_order(5, 14, 4.0)
	customer_system.customer_order_accepted.emit(5, failed_completion_order)
	assert(satisfaction_system.get_pending_order_count() == 1)
	coordinator.order_completion_failed.emit(
		"drink_counter",
		failed_completion_order,
		"customer_service_or_sale_failed"
	)
	assert(satisfaction_system.get_pending_order_count() == 0)
	print("[PASS] Failed routing and delivery clear pending satisfaction records")

	# A valid acceptance records one monotonic start time. Repeated acceptance
	# must not create a second record or reset the original timer.
	var first_order: Dictionary = _make_order(1, 11, 4.0)
	var accepted_at_usec: int = Time.get_ticks_usec()
	customer_system.customer_order_accepted.emit(1, first_order)
	assert(satisfaction_system.get_pending_order_count() == 1)
	assert(satisfaction_system.has_pending_order("test-session", 11))
	await get_tree().create_timer(0.10).timeout
	customer_system.customer_order_accepted.emit(1, first_order)
	assert(satisfaction_system.get_pending_order_count() == 1)
	print("[PASS] Accepted order is tracked once by session and order identity")

	await get_tree().create_timer(0.05).timeout

	# A preparation event from the wrong station is ignored. The correct event
	# captures the customer wait as soon as the food is ready, before exit animation.
	coordinator.order_prepared.emit("wrong_station", first_order)
	coordinator.order_completed.emit("drink_counter", first_order)
	assert(satisfaction_system.get_pending_order_count() == 1)
	assert(_results.is_empty())
	coordinator.order_prepared.emit("drink_counter", first_order)
	var prepared_event_finished_usec: int = Time.get_ticks_usec()
	await get_tree().create_timer(0.10).timeout
	# A duplicate preparation callback must not reset the captured ready time.
	coordinator.order_prepared.emit("drink_counter", first_order)
	await get_tree().create_timer(0.05).timeout
	var elapsed_until_sale_completion: float = float(
		Time.get_ticks_usec() - accepted_at_usec
	) / 1000000.0
	coordinator.order_completed.emit("drink_counter", first_order)
	assert(satisfaction_system.get_pending_order_count() == 0)
	assert(_results.size() == 1)

	var first_result: Dictionary = _results[0]
	assert(first_result["session_id"] == "test-session")
	assert(first_result["order_id"] == 11)
	assert(first_result["customer_id"] == 1)
	assert(first_result["product_id"] == "es_teh")
	var measured_service_wait: float = float(
		first_result["service_wait_seconds"]
	)
	var maximum_wait_at_prepared_event: float = float(
		prepared_event_finished_usec - accepted_at_usec
	) / 1000000.0 + 0.01
	print(
		"[DEBUG] Satisfaction timing | ready wait %.2fs | sale wait %.2fs" % [
			measured_service_wait,
			elapsed_until_sale_completion
		]
	)
	assert(measured_service_wait > 0.0, "Prepared-order wait should be positive.")
	assert(
		measured_service_wait <= maximum_wait_at_prepared_event,
		"Satisfaction wait must be captured no later than the prepared event."
	)
	assert(
		measured_service_wait < elapsed_until_sale_completion - 0.08,
		"Satisfaction wait incorrectly includes post-preparation customer exit time."
	)
	assert(first_result["satisfaction_basis"] == "time_until_order_ready")
	assert(int(first_result["base_score"]) == int(first_result["score"]))
	assert(int(first_result["facility_score_bonus"]) == 0)
	assert(float(first_result["expected_cooking_seconds"]) == 4.0)
	assert(int(first_result["score"]) >= 20)
	assert(int(first_result["score"]) <= 100)
	assert(str(first_result["rating"]) == "excellent")
	print("[PASS] Successful order completion calculates a satisfaction result")

	# A repeated completion cannot emit a second satisfaction result.
	coordinator.order_completed.emit("drink_counter", first_order)
	assert(_results.size() == 1)
	print("[PASS] Duplicate completion cannot calculate satisfaction twice")

	# Two different orders may be pending simultaneously and are resolved
	# independently through their stable (session_id, order_id) identities.
	var second_order: Dictionary = _make_order(2, 12, 3.0)
	var third_order: Dictionary = _make_order(3, 13, 5.0)
	customer_system.customer_order_accepted.emit(2, second_order)
	customer_system.customer_order_accepted.emit(3, third_order)
	assert(satisfaction_system.get_pending_order_count() == 2)

	coordinator.order_prepared.emit("drink_counter", second_order)
	coordinator.order_prepared.emit("drink_counter", third_order)
	coordinator.order_completed.emit("drink_counter", third_order)
	assert(satisfaction_system.get_pending_order_count() == 1)
	coordinator.order_completed.emit("drink_counter", second_order)
	assert(satisfaction_system.get_pending_order_count() == 0)
	assert(_results.size() == 3)
	assert(int(_results[1]["customer_id"]) == 3)
	assert(int(_results[2]["customer_id"]) == 2)
	print("[PASS] Concurrent order records are evaluated independently")

	# Pure scoring boundaries keep the rubric deterministic and testable.
	assert(SATISFACTION_SYSTEM_SCRIPT.calculate_satisfaction_score(2.0, 4.0) == 100)
	assert(SATISFACTION_SYSTEM_SCRIPT.calculate_satisfaction_score(4.0, 4.0) == 100)
	assert(SATISFACTION_SYSTEM_SCRIPT.calculate_satisfaction_score(6.0, 4.0) == 85)
	assert(SATISFACTION_SYSTEM_SCRIPT.calculate_satisfaction_score(8.0, 4.0) == 70)
	assert(SATISFACTION_SYSTEM_SCRIPT.calculate_satisfaction_score(10.0, 4.0) == 55)
	assert(SATISFACTION_SYSTEM_SCRIPT.calculate_satisfaction_score(12.0, 4.0) == 40)
	assert(SATISFACTION_SYSTEM_SCRIPT.calculate_satisfaction_score(-1.0, 4.0) == -1)
	assert(SATISFACTION_SYSTEM_SCRIPT.calculate_satisfaction_score(1.0, 0.0) == -1)
	assert(SATISFACTION_SYSTEM_SCRIPT.get_rating_for_score(95) == "excellent")
	assert(SATISFACTION_SYSTEM_SCRIPT.get_rating_for_score(80) == "good")
	assert(SATISFACTION_SYSTEM_SCRIPT.get_rating_for_score(60) == "average")
	assert(SATISFACTION_SYSTEM_SCRIPT.get_rating_for_score(40) == "poor")
	assert(SATISFACTION_SYSTEM_SCRIPT.get_rating_for_score(10) == "invalid")
	print("[PASS] Satisfaction score and rating boundaries")

	# Facility bonuses are runtime-only, validated, and capped before they
	# influence the final customer satisfaction score.
	assert(satisfaction_system.get_facility_score_bonus() == 0)
	assert(not satisfaction_system.set_facility_score_bonus(-1))
	assert(not satisfaction_system.set_facility_score_bonus(9))
	assert(satisfaction_system.set_facility_score_bonus(5))
	assert(satisfaction_system.get_facility_score_bonus() == 5)
	assert(
		SATISFACTION_SYSTEM_SCRIPT.apply_facility_score_bonus(85, 5) == 90
	)
	assert(
		SATISFACTION_SYSTEM_SCRIPT.apply_facility_score_bonus(98, 5) == 100
	)
	assert(
		SATISFACTION_SYSTEM_SCRIPT.apply_facility_score_bonus(10, 5) == -1
	)
	assert(satisfaction_system.set_facility_score_bonus(0))
	print("[PASS] Facility satisfaction bonuses are validated and capped")

	satisfaction_system.queue_free()
	coordinator.queue_free()
	customer_system.queue_free()
	print("[SUCCESS] All CustomerSatisfactionSystem tests passed!")


func _make_order(
	customer_id: int,
	order_id: int,
	cooking_duration: float
) -> Dictionary:
	return {
		"session_id": "test-session",
		"order_id": order_id,
		"customer_id": customer_id,
		"product_id": "es_teh",
		"product_name": "Es Teh",
		"sale_price": 5000,
		"cooking_duration": cooking_duration,
		"production_station_id": "drink_counter",
		"status": "preparing"
	}


func _on_satisfaction_calculated(result: Dictionary) -> void:
	_results.append(result.duplicate(true))
