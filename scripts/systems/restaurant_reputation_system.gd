class_name RestaurantReputationSystem
extends Node

## Persistent restaurant reputation derived from the latest successful customer
## satisfaction results. The visible score is the average of a rolling window.

signal reputation_updated(snapshot: Dictionary, latest_review: Dictionary)

const RECENT_SCORE_LIMIT: int = 20
const PROCESSED_ORDER_LIMIT: int = 100
const MIN_VALID_SCORE: int = 20
const MAX_VALID_SCORE: int = 100

var _satisfaction_system: CustomerSatisfactionSystem
var _recent_scores: Array[int] = []
var _processed_order_keys: Array[String] = []
var _total_reviews: int = 0
var _initialized: bool = false


func setup(satisfaction_system: CustomerSatisfactionSystem) -> bool:
	if _initialized:
		return false
	if not is_instance_valid(satisfaction_system):
		return false

	_satisfaction_system = satisfaction_system
	if not _satisfaction_system.satisfaction_calculated.is_connected(
		_on_satisfaction_calculated
	):
		_satisfaction_system.satisfaction_calculated.connect(
			_on_satisfaction_calculated
		)

	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


func restore_snapshot(snapshot: Variant) -> bool:
	if not _initialized or not is_valid_snapshot(snapshot):
		return false

	var source: Dictionary = snapshot
	var restored_scores: Array[int] = []
	for score_variant in source["recent_scores"]:
		restored_scores.append(int(score_variant))

	var restored_keys: Array[String] = []
	for key_variant in source["processed_order_keys"]:
		restored_keys.append(str(key_variant))

	_recent_scores = restored_scores
	_processed_order_keys = restored_keys
	_total_reviews = int(source["total_reviews"])
	return true


static func is_valid_snapshot(snapshot: Variant) -> bool:
	if typeof(snapshot) != TYPE_DICTIONARY:
		return false

	var data: Dictionary = snapshot
	var scores_value: Variant = data.get("recent_scores")
	var reviews_value: Variant = data.get("total_reviews")
	var keys_value: Variant = data.get("processed_order_keys")
	if typeof(scores_value) != TYPE_ARRAY:
		return false
	if not SaveData.is_valid_json_integer(reviews_value, 0):
		return false
	if typeof(keys_value) != TYPE_ARRAY:
		return false

	var scores: Array = scores_value
	var keys: Array = keys_value
	if scores.size() > RECENT_SCORE_LIMIT:
		return false
	if int(reviews_value) < scores.size():
		return false
	if scores.size() != mini(int(reviews_value), RECENT_SCORE_LIMIT):
		return false
	if keys.size() > PROCESSED_ORDER_LIMIT:
		return false
	if keys.size() != mini(int(reviews_value), PROCESSED_ORDER_LIMIT):
		return false

	for score_variant in scores:
		if not SaveData.is_valid_json_integer(
			score_variant,
			MIN_VALID_SCORE,
			MAX_VALID_SCORE
		):
			return false

	var seen_keys: Dictionary = {}
	for key_variant in keys:
		if typeof(key_variant) != TYPE_STRING:
			return false
		var order_key: String = str(key_variant)
		if order_key.strip_edges().is_empty() or order_key.length() > 320:
			return false
		if seen_keys.has(order_key):
			return false
		seen_keys[order_key] = true

	return true


func get_reputation_score() -> int:
	if _recent_scores.is_empty():
		return 0

	var total_score: int = 0
	for score in _recent_scores:
		total_score += score
	return roundi(float(total_score) / float(_recent_scores.size()))


func get_reputation_tier() -> String:
	if _total_reviews <= 0:
		return "unrated"

	var score: int = get_reputation_score()
	if score >= 97:
		return "outstanding"
	if score >= 90:
		return "excellent"
	if score >= 75:
		return "good"
	if score >= 55:
		return "average"
	return "poor"


func get_total_reviews() -> int:
	return _total_reviews


func get_recent_scores() -> Array[int]:
	return _recent_scores.duplicate()


func get_snapshot() -> Dictionary:
	return {
		"recent_scores": _recent_scores.duplicate(),
		"total_reviews": _total_reviews,
		"processed_order_keys": _processed_order_keys.duplicate()
	}


func _on_satisfaction_calculated(result: Dictionary) -> void:
	if not _initialized or not _is_valid_review(result):
		return

	var order_key: String = _make_order_key(
		str(result["session_id"]),
		int(result["order_id"])
	)
	if _processed_order_keys.has(order_key):
		return
	if _total_reviews >= SaveData.MAX_SAFE_INTEGER:
		push_warning("Restaurant reputation review counter reached its safe integer limit.")
		return

	var score: int = int(result["score"])
	_recent_scores.append(score)
	if _recent_scores.size() > RECENT_SCORE_LIMIT:
		_recent_scores.pop_front()

	_processed_order_keys.append(order_key)
	if _processed_order_keys.size() > PROCESSED_ORDER_LIMIT:
		_processed_order_keys.pop_front()

	_total_reviews += 1

	var updated_review: Dictionary = result.duplicate(true)
	updated_review["reputation_score"] = get_reputation_score()
	updated_review["reputation_tier"] = get_reputation_tier()
	updated_review["total_reviews"] = _total_reviews

	reputation_updated.emit(
		get_snapshot(),
		updated_review
	)


func _is_valid_review(result: Dictionary) -> bool:
	if result.is_empty():
		return false

	var session_id: Variant = result.get("session_id")
	var order_id: Variant = result.get("order_id")
	var customer_id: Variant = result.get("customer_id")
	var score: Variant = result.get("score")
	if typeof(session_id) != TYPE_STRING or str(session_id).strip_edges().is_empty():
		return false
	if typeof(order_id) != TYPE_INT or int(order_id) <= 0:
		return false
	if typeof(customer_id) != TYPE_INT or int(customer_id) <= 0:
		return false
	if typeof(score) != TYPE_INT:
		return false
	return int(score) >= MIN_VALID_SCORE and int(score) <= MAX_VALID_SCORE


func _make_order_key(session_id: String, order_id: int) -> String:
	return "%s:%d" % [session_id, order_id]
