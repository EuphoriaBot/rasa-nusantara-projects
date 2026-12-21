class_name ProductionStationUnlockSystem
extends Node

signal station_purchased(station_id: String, price: int, remaining_balance: int)
signal purchase_rejected(station_id: String, reason: String)

const REASON_NONE: String = ""
const REASON_NOT_INITIALIZED: String = "system_not_initialized"
const REASON_STATION_NOT_FOUND: String = "station_not_found"
const REASON_ALREADY_UNLOCKED: String = "station_already_unlocked"
const REASON_BUSINESS_LEVEL: String = "business_level_requirement_not_met"
const REASON_BUSINESS_FEATURE: String = "business_feature_not_unlocked"
const REASON_INSUFFICIENT_FUNDS: String = "insufficient_funds"
const REASON_SAVE_SESSION: String = "save_session_inactive"
const REASON_TRANSACTION_BUSY: String = "transaction_busy"
const REASON_SAVE_FAILED: String = "station_unlock_save_failed"

var _station_manager: ProductionStationManager
var _business_catalog: BusinessLevelCatalog
var _save_session: SaveSession
var _initialized: bool = false
var _transaction_in_progress: bool = false
var _last_rejection_reason: String = REASON_NONE


func setup(
	station_manager: ProductionStationManager,
	business_catalog: BusinessLevelCatalog,
	save_session: SaveSession
) -> bool:
	if _initialized:
		return false
	if not is_instance_valid(station_manager) or not station_manager.is_initialized():
		return false
	if business_catalog == null or not business_catalog.is_valid():
		return false
	if not is_instance_valid(save_session) or not save_session.is_active():
		return false

	_station_manager = station_manager
	_business_catalog = business_catalog
	_save_session = save_session
	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


func get_station_ids() -> Array[String]:
	if not _initialized:
		return []
	return _station_manager.get_station_ids()


func get_station_preview(station_id: String) -> Dictionary:
	var result: Dictionary = {
		"station_id": station_id,
		"display_name": "",
		"description": "",
		"unlock_cost": 0,
		"required_business_level": 0,
		"current_business_level": GameState.get_warung_level(),
		"current_balance": GameState.get_money(),
		"required_feature_id": "",
		"is_unlocked": false,
		"can_purchase": false,
		"reason": REASON_NONE
	}

	if not _initialized:
		result["reason"] = REASON_NOT_INITIALIZED
		return result

	var station: ProductionStation = _station_manager.get_station(station_id)
	if station == null:
		result["reason"] = REASON_STATION_NOT_FOUND
		return result

	var data: ProductionStationData = station.get_station_data()
	if data == null or not data.is_valid():
		result["reason"] = REASON_STATION_NOT_FOUND
		return result

	result["display_name"] = data.display_name
	result["description"] = data.description
	result["unlock_cost"] = data.unlock_cost
	result["required_business_level"] = data.required_business_level
	result["is_unlocked"] = station.is_unlocked()
	result["required_feature_id"] = _get_required_feature_id(station_id)

	if station.is_unlocked():
		result["reason"] = REASON_ALREADY_UNLOCKED
		return result
	if not _save_session.is_active():
		result["reason"] = REASON_SAVE_SESSION
		return result
	if _transaction_in_progress:
		result["reason"] = REASON_TRANSACTION_BUSY
		return result
	if GameState.get_warung_level() < data.required_business_level:
		result["reason"] = REASON_BUSINESS_LEVEL
		return result

	var current_level_data: BusinessLevelData = (
		_business_catalog.get_level_data(GameState.get_warung_level())
	)
	var feature_id: String = _get_required_feature_id(station_id)
	if (
		current_level_data == null
		or feature_id.is_empty()
		or not current_level_data.unlocked_feature_ids.has(feature_id)
	):
		result["reason"] = REASON_BUSINESS_FEATURE
		return result

	if not GameState.can_afford(data.unlock_cost):
		result["reason"] = REASON_INSUFFICIENT_FUNDS
		return result

	result["can_purchase"] = true
	return result


func can_purchase_station(station_id: String) -> bool:
	return bool(get_station_preview(station_id).get("can_purchase", false))


func try_purchase_station(station_id: String) -> bool:
	if _transaction_in_progress:
		return _reject_purchase(station_id, REASON_TRANSACTION_BUSY)

	var preview: Dictionary = get_station_preview(station_id)
	if not bool(preview.get("can_purchase", false)):
		return _reject_purchase(
			station_id,
			str(preview.get("reason", REASON_NOT_INITIALIZED))
		)

	_transaction_in_progress = true
	var save_error: Error = _save_session.commit_station_unlock(station_id)
	_transaction_in_progress = false
	if save_error != OK:
		var reason: String = REASON_SAVE_FAILED
		if save_error == ERR_BUSY:
			reason = REASON_TRANSACTION_BUSY
		return _reject_purchase(station_id, reason)

	_last_rejection_reason = REASON_NONE
	station_purchased.emit(
		station_id,
		int(preview.get("unlock_cost", 0)),
		GameState.get_money()
	)
	return true


func get_last_rejection_reason() -> String:
	return _last_rejection_reason


func _get_required_feature_id(station_id: String) -> String:
	if station_id == "drink_counter":
		return ""
	return station_id + "_access"


func _reject_purchase(station_id: String, reason: String) -> bool:
	_last_rejection_reason = reason
	purchase_rejected.emit(station_id, reason)
	return false
