class_name BusinessProgressionSystem
extends Node

signal business_level_upgraded(
	previous_level: int,
	new_level: int,
	remaining_balance: int
)
signal upgrade_rejected(
	current_level: int,
	target_level: int,
	reason: String
)

const REASON_NONE: String = ""
const REASON_NOT_INITIALIZED: String = "system_not_initialized"
const REASON_SAVE_SESSION_INACTIVE: String = "save_session_inactive"
const REASON_INVALID_CURRENT_LEVEL: String = "invalid_current_business_level"
const REASON_MAX_LEVEL: String = "maximum_business_level_reached"
const REASON_EARNINGS_REQUIREMENT: String = "total_earnings_requirement_not_met"
const REASON_INSUFFICIENT_FUNDS: String = "insufficient_funds"
const REASON_TRANSACTION_BUSY: String = "transaction_busy"
const REASON_SAVE_FAILED: String = "business_upgrade_save_failed"

var _catalog: BusinessLevelCatalog
var _save_session: SaveSession
var _initialized: bool = false
var _transaction_in_progress: bool = false


func setup(
	catalog: BusinessLevelCatalog,
	save_session: SaveSession
) -> bool:
	if _initialized:
		return false
	if catalog == null or not catalog.is_valid():
		return false
	if not is_instance_valid(save_session):
		return false
	if not save_session.is_active():
		return false
	if catalog.get_level_data(GameState.get_warung_level()) == null:
		return false

	_catalog = catalog
	_save_session = save_session
	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


func get_current_level_data() -> BusinessLevelData:
	if not _initialized:
		return null
	return _catalog.get_level_data(GameState.get_warung_level())


func get_next_level_data() -> BusinessLevelData:
	if not _initialized:
		return null
	return _catalog.get_next_level_data(GameState.get_warung_level())


func is_max_level() -> bool:
	return _initialized and get_next_level_data() == null


func get_upgrade_preview() -> Dictionary:
	var current_level: int = GameState.get_warung_level()
	var current_data: BusinessLevelData = get_current_level_data()
	var next_data: BusinessLevelData = get_next_level_data()
	var reason: String = _get_upgrade_block_reason()

	var current_name: String = ""
	if current_data != null:
		current_name = current_data.display_name

	var target_level: int = current_level
	var target_name: String = "Maksimum"
	var upgrade_cost: int = 0
	var required_earnings: int = 0
	if next_data != null:
		target_level = next_data.level
		target_name = next_data.display_name
		upgrade_cost = next_data.upgrade_cost
		required_earnings = next_data.required_total_earnings

	var current_balance: int = GameState.get_money()
	var total_earnings: int = GameState.get_total_earnings()

	return {
		"current_level": current_level,
		"current_name": current_name,
		"target_level": target_level,
		"target_name": target_name,
		"upgrade_cost": upgrade_cost,
		"required_total_earnings": required_earnings,
		"current_balance": current_balance,
		"total_earnings": total_earnings,
		"missing_funds": maxi(0, upgrade_cost - current_balance),
		"missing_earnings": maxi(0, required_earnings - total_earnings),
		"can_upgrade": reason.is_empty(),
		"reason": reason,
		"is_max_level": next_data == null
	}


func can_upgrade() -> bool:
	return _get_upgrade_block_reason().is_empty()


func get_upgrade_block_reason() -> String:
	return _get_upgrade_block_reason()


func try_upgrade() -> bool:
	if _transaction_in_progress:
		upgrade_rejected.emit(
			GameState.get_warung_level(),
			GameState.get_warung_level() + 1,
			REASON_TRANSACTION_BUSY
		)
		return false

	var current_level: int = GameState.get_warung_level()
	var next_data: BusinessLevelData = get_next_level_data()
	var reason: String = _get_upgrade_block_reason()
	if not reason.is_empty():
		var target_level: int = current_level
		if next_data != null:
			target_level = next_data.level
		upgrade_rejected.emit(current_level, target_level, reason)
		return false

	if next_data == null:
		upgrade_rejected.emit(current_level, current_level, REASON_MAX_LEVEL)
		return false

	_transaction_in_progress = true
	var save_error: Error = _save_session.commit_business_level_upgrade(
		current_level,
		next_data.level,
		next_data.upgrade_cost,
		next_data.required_total_earnings
	)
	_transaction_in_progress = false

	if save_error != OK:
		var failure_reason: String = REASON_SAVE_FAILED
		if save_error == ERR_BUSY:
			failure_reason = REASON_TRANSACTION_BUSY
		upgrade_rejected.emit(
			current_level,
			next_data.level,
			failure_reason
		)
		return false

	business_level_upgraded.emit(
		current_level,
		next_data.level,
		GameState.get_money()
	)
	return true


func _get_upgrade_block_reason() -> String:
	if not _initialized:
		return REASON_NOT_INITIALIZED
	if not is_instance_valid(_save_session) or not _save_session.is_active():
		return REASON_SAVE_SESSION_INACTIVE
	if _transaction_in_progress:
		return REASON_TRANSACTION_BUSY

	var current_level: int = GameState.get_warung_level()
	var current_data: BusinessLevelData = _catalog.get_level_data(current_level)
	if current_data == null:
		return REASON_INVALID_CURRENT_LEVEL

	var next_data: BusinessLevelData = _catalog.get_next_level_data(current_level)
	if next_data == null:
		return REASON_MAX_LEVEL

	if GameState.get_total_earnings() < next_data.required_total_earnings:
		return REASON_EARNINGS_REQUIREMENT
	if not GameState.can_afford(next_data.upgrade_cost):
		return REASON_INSUFFICIENT_FUNDS

	return REASON_NONE
