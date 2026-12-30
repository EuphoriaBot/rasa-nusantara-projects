extends Node

signal customer_spawned(customer_id: int, behavior_id: String, patience_seconds: float)
signal customer_abandoned(customer_id: int, behavior_id: String)
signal customer_count_changed(waiting: int, capacity: int)
signal satisfaction_calculated(result: Dictionary)
signal reputation_updated(snapshot: Dictionary, latest_review: Dictionary)
signal experience_updated(snapshot: Dictionary)

var waiting_customers: int = 2
var queue_capacity: int = 5
var reputation_score: int = 0
var reputation_tier: String = "unrated"
var total_reviews: int = 0
var experience_snapshot: Dictionary = {
	"journeys_completed": 0,
	"customers_abandoned": 0,
	"active_journeys": 0,
	"queue_wait_samples": 0,
	"visit_duration_samples": 0,
	"average_queue_wait_seconds": -1.0,
	"average_visit_duration_seconds": -1.0,
	"preference_match_rate_percent": -1.0,
	"behavior_metrics": {},
	"recent_journeys": []
}


func get_waiting_customers() -> int:
	return waiting_customers


func get_capacity() -> int:
	return queue_capacity


func get_reputation_score() -> int:
	return reputation_score


func get_reputation_tier() -> String:
	return reputation_tier


func get_total_reviews() -> int:
	return total_reviews


# Explicit emit helpers keep the mock's signals visible to the GDScript analyzer.
func emit_customer_spawned(
	customer_id: int,
	behavior_id: String,
	patience_seconds: float
) -> void:
	customer_spawned.emit(customer_id, behavior_id, patience_seconds)


func emit_customer_abandoned(customer_id: int, behavior_id: String) -> void:
	customer_abandoned.emit(customer_id, behavior_id)


func emit_customer_count_changed(waiting: int, capacity: int) -> void:
	customer_count_changed.emit(waiting, capacity)


func emit_satisfaction_calculated(result: Dictionary) -> void:
	satisfaction_calculated.emit(result)


func emit_reputation_updated(snapshot: Dictionary, latest_review: Dictionary) -> void:
	reputation_updated.emit(snapshot, latest_review)


func get_snapshot() -> Dictionary:
	return experience_snapshot.duplicate(true)


func emit_experience_updated(snapshot: Dictionary) -> void:
	experience_snapshot = snapshot.duplicate(true)
	experience_updated.emit(experience_snapshot.duplicate(true))
