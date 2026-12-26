extends Node

const SATISFACTION_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/customer_satisfaction_system.gd"
)
const REPUTATION_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_reputation_system.gd"
)


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	var invalid_system: RestaurantReputationSystem = (
		REPUTATION_SYSTEM_SCRIPT.new() as RestaurantReputationSystem
	)
	add_child(invalid_system)
	assert(not invalid_system.setup(null))
	assert(not invalid_system.is_initialized())
	invalid_system.queue_free()
	print("[PASS] Reputation setup rejects missing satisfaction dependency")

	var satisfaction_system: CustomerSatisfactionSystem = (
		SATISFACTION_SYSTEM_SCRIPT.new() as CustomerSatisfactionSystem
	)
	add_child(satisfaction_system)

	var reputation_system: RestaurantReputationSystem = (
		REPUTATION_SYSTEM_SCRIPT.new() as RestaurantReputationSystem
	)
	add_child(reputation_system)
	assert(reputation_system.setup(satisfaction_system))
	assert(reputation_system.is_initialized())
	assert(not reputation_system.setup(satisfaction_system))
	assert(reputation_system.get_reputation_score() == 0)
	assert(reputation_system.get_reputation_tier() == "unrated")
	assert(reputation_system.get_total_reviews() == 0)
	print("[PASS] Reputation system initializes once and begins unrated")

	var invalid_review: Dictionary = _make_review(1, 101, 95)
	invalid_review["session_id"] = ""
	satisfaction_system.satisfaction_calculated.emit(invalid_review)
	invalid_review = _make_review(1, 102, 101)
	satisfaction_system.satisfaction_calculated.emit(invalid_review)
	invalid_review = _make_review(1, 103, 95)
	invalid_review["order_id"] = 0
	satisfaction_system.satisfaction_calculated.emit(invalid_review)
	assert(reputation_system.get_total_reviews() == 0)
	assert(reputation_system.get_recent_scores().is_empty())
	print("[PASS] Invalid satisfaction results are ignored")

	var first_review: Dictionary = _make_review(1, 1, 96)
	satisfaction_system.satisfaction_calculated.emit(first_review)
	assert(reputation_system.get_total_reviews() == 1)
	assert(reputation_system.get_reputation_score() == 96)
	assert(reputation_system.get_reputation_tier() == "excellent")
	print("[PASS] First valid review initializes reputation from its score")

	# A repeated event for the same (session_id, order_id) is idempotent.
	satisfaction_system.satisfaction_calculated.emit(first_review)
	assert(reputation_system.get_total_reviews() == 1)
	assert(reputation_system.get_recent_scores() == [96])
	print("[PASS] Duplicate order reviews are ignored")

	# A rolling window contains only the latest twenty successful reviews.
	for order_id in range(2, 22):
		satisfaction_system.satisfaction_calculated.emit(
			_make_review(1, order_id, 100)
		)
	assert(reputation_system.get_total_reviews() == 21)
	assert(reputation_system.get_recent_scores().size() == 20)
	assert(reputation_system.get_reputation_score() == 100)
	assert(reputation_system.get_reputation_tier() == "outstanding")
	print("[PASS] Reputation score uses a rolling window of twenty recent reviews")

	# Two poor new reviews replace two older perfect scores in the rolling window.
	satisfaction_system.satisfaction_calculated.emit(_make_review(1, 22, 20))
	satisfaction_system.satisfaction_calculated.emit(_make_review(1, 23, 20))
	assert(reputation_system.get_total_reviews() == 23)
	assert(reputation_system.get_reputation_score() == 92)
	assert(reputation_system.get_reputation_tier() == "excellent")
	print("[PASS] Recent poor reviews can gradually lower restaurant reputation")

	var saved_snapshot: Dictionary = reputation_system.get_snapshot()
	assert(RestaurantReputationSystem.is_valid_snapshot(saved_snapshot))
	var restored_system: RestaurantReputationSystem = (
		REPUTATION_SYSTEM_SCRIPT.new() as RestaurantReputationSystem
	)
	add_child(restored_system)
	var second_satisfaction_system: CustomerSatisfactionSystem = (
		SATISFACTION_SYSTEM_SCRIPT.new() as CustomerSatisfactionSystem
	)
	add_child(second_satisfaction_system)
	assert(restored_system.setup(second_satisfaction_system))
	assert(restored_system.restore_snapshot(saved_snapshot))
	assert(restored_system.get_reputation_score() == 92)
	assert(restored_system.get_reputation_tier() == "excellent")
	assert(restored_system.get_total_reviews() == 23)
	assert(restored_system.get_snapshot() == saved_snapshot)

	# Simulate the representation returned by parsing the JSON save file.
	var serialized_snapshot: String = JSON.stringify(saved_snapshot)
	var parsed_snapshot: Variant = JSON.parse_string(serialized_snapshot)
	assert(RestaurantReputationSystem.is_valid_snapshot(parsed_snapshot))
	var json_restored_system: RestaurantReputationSystem = (
		REPUTATION_SYSTEM_SCRIPT.new() as RestaurantReputationSystem
	)
	add_child(json_restored_system)
	var json_satisfaction_system: CustomerSatisfactionSystem = (
		SATISFACTION_SYSTEM_SCRIPT.new() as CustomerSatisfactionSystem
	)
	add_child(json_satisfaction_system)
	assert(json_restored_system.setup(json_satisfaction_system))
	assert(json_restored_system.restore_snapshot(parsed_snapshot))
	assert(json_restored_system.get_total_reviews() == 23)
	assert(json_restored_system.get_reputation_score() == 92)
	print("[PASS] JSON-parsed reputation snapshot restores integer-valued counters and scores")
	print("[PASS] Reputation snapshot restores score, review count, and deduplication history")

	var invalid_snapshot: Dictionary = saved_snapshot.duplicate(true)
	invalid_snapshot["recent_scores"] = [10]
	assert(not restored_system.restore_snapshot(invalid_snapshot))
	invalid_snapshot = saved_snapshot.duplicate(true)
	invalid_snapshot["processed_order_keys"] = ["session:1", "session:1"]
	assert(not restored_system.restore_snapshot(invalid_snapshot))
	print("[PASS] Invalid reputation snapshots are rejected without replacing active state")

	json_restored_system.queue_free()
	json_satisfaction_system.queue_free()
	restored_system.queue_free()
	second_satisfaction_system.queue_free()
	reputation_system.queue_free()
	satisfaction_system.queue_free()
	print("[SUCCESS] All RestaurantReputationSystem tests passed!")


func _make_review(
	customer_id: int,
	order_id: int,
	score: int
) -> Dictionary:
	return {
		"session_id": "reputation-test-session",
		"order_id": order_id,
		"customer_id": customer_id,
		"score": score,
		"rating": "test"
	}
