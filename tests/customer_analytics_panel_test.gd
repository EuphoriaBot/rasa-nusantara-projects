extends Node

const PANEL_SCENE: PackedScene = preload(
	"res://scenes/ui/customer_analytics_panel.tscn"
)
const MOCK_SOURCE_SCRIPT: Script = preload(
	"res://tests/customer_analytics_mock_source.gd"
)

var _panel: CustomerAnalyticsPanel
var _source: Node
var _close_requests: int = 0


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	_panel = PANEL_SCENE.instantiate() as CustomerAnalyticsPanel
	add_child(_panel)
	_source = MOCK_SOURCE_SCRIPT.new() as Node
	add_child(_source)
	await get_tree().process_frame

	assert(not _panel.visible)
	assert(not _panel.is_configured())
	assert(not _panel.setup(null, _source, _source))
	print("[PASS] Customer analytics panel rejects missing dependencies")

	assert(_panel.setup(_source, _source, _source))
	assert(_panel.is_configured())
	assert(not _panel.setup(_source, _source, _source))
	print("[PASS] Customer analytics panel initializes once and connects data sources")

	var snapshot: Dictionary = _panel.get_analytics_snapshot()
	assert(int(snapshot["waiting_customers"]) == 2)
	assert(int(snapshot["queue_capacity"]) == 5)
	assert(str(snapshot["reputation_tier"]) == "unrated")
	assert(int(snapshot["total_reviews"]) == 0)
	print("[PASS] Initial queue and reputation state are displayed")

	_source.call("emit_customer_spawned", 1, "normal", 45.0)
	_source.call("emit_customer_spawned", 2, "patient", 75.0)
	_source.call("emit_customer_spawned", 3, "impatient", 30.0)
	_source.call("emit_customer_spawned", 4, "food_enthusiast", 40.0)
	_source.call("emit_customer_spawned", 5, "future_profile", 50.0)
	snapshot = _panel.get_analytics_snapshot()
	assert(int(snapshot["customers_spawned"]) == 5)
	var behavior_counts: Dictionary = snapshot["behavior_counts"]
	assert(int(behavior_counts["normal"]) == 1)
	assert(int(behavior_counts["patient"]) == 1)
	assert(int(behavior_counts["impatient"]) == 1)
	assert(int(behavior_counts["food_enthusiast"]) == 1)
	assert(int(behavior_counts["other"]) == 1)
	print("[PASS] Spawn totals and behavior profile distribution update correctly")

	_source.call("emit_customer_count_changed", 4, 5)
	_source.call("emit_customer_abandoned", 3, "impatient")
	snapshot = _panel.get_analytics_snapshot()
	assert(int(snapshot["waiting_customers"]) == 4)
	assert(int(snapshot["queue_capacity"]) == 5)
	assert(int(snapshot["customers_abandoned"]) == 1)
	var recent_events: Array = snapshot["recent_events"]
	assert(recent_events.size() == 1)
	print("[PASS] Queue occupancy and abandonment statistics update correctly")

	_source.call("emit_satisfaction_calculated", {
		"customer_id": 1,
		"product_name": "Mie Ayam",
		"score": 90,
		"rating": "excellent"
	})
	_source.call("emit_satisfaction_calculated", {
		"customer_id": 2,
		"product_name": "Es Teh",
		"score": 80,
		"rating": "good"
	})
	snapshot = _panel.get_analytics_snapshot()
	assert(int(snapshot["session_review_count"]) == 2)
	assert(int(snapshot["session_average_satisfaction"]) == 85)
	assert(str(snapshot["latest_mood"]) == "Puas")
	_source.call("emit_satisfaction_calculated", {
		"customer_id": 3,
		"product_name": "Invalid score",
		"score": 101,
		"rating": "invalid"
	})
	snapshot = _panel.get_analytics_snapshot()
	assert(int(snapshot["session_review_count"]) == 2)
	print("[PASS] Session satisfaction average, mood, and invalid score filtering work correctly")

	_source.set("reputation_score", 85)
	_source.set("reputation_tier", "good")
	_source.set("total_reviews", 12)
	_source.call(
		"emit_reputation_updated",
		{
			"recent_scores": [90, 80],
			"total_reviews": 12,
			"processed_order_keys": []
		},
		{
			"reputation_score": 85,
			"reputation_tier": "good",
			"total_reviews": 12
		}
	)
	snapshot = _panel.get_analytics_snapshot()
	assert(int(snapshot["reputation_score"]) == 85)
	assert(str(snapshot["reputation_tier"]) == "good")
	assert(int(snapshot["total_reviews"]) == 12)
	print("[PASS] Persistent restaurant reputation updates independently from session statistics")

	_panel.close_requested.connect(_on_close_requested)
	assert(_panel.open_panel())
	assert(_panel.visible)
	assert(not _panel.open_panel())
	_panel.close_panel()
	assert(not _panel.visible)
	assert(_close_requests == 1)
	print("[PASS] Analytics panel open, duplicate-open protection, and close interaction")

	for event_index in range(7):
		_source.call("emit_customer_abandoned", 100 + event_index, "normal")
	snapshot = _panel.get_analytics_snapshot()
	recent_events = snapshot["recent_events"]
	assert(recent_events.size() == 5)
	print("[PASS] Recent activity history remains within its configured limit")

	_panel.queue_free()
	_source.queue_free()
	print("[SUCCESS] All CustomerAnalyticsPanel tests passed!")


func _on_close_requested() -> void:
	_close_requests += 1
