extends Node

signal money_changed(new_balance: int)
signal business_level_changed(new_level: int)

const STARTING_MONEY: int = 0
const STARTING_LEVEL: int = 1

var _money: int = STARTING_MONEY
var _total_earnings: int = 0
var _warung_level: int = STARTING_LEVEL


func get_money() -> int: return _money


func get_total_earnings() -> int:return _total_earnings


func get_warung_level() -> int:return _warung_level

# Advance the business by exactly one catalog level.
# Purchases must be committed through BusinessProgressionSystem.
func try_advance_business_level(
	expected_current_level: int,
	new_level: int
) -> bool:
	if expected_current_level != _warung_level:
		return false
	if new_level != _warung_level + 1:
		return false

	_warung_level = new_level
	business_level_changed.emit(_warung_level)
	return true


func add_money(amount: int) -> void:
	if amount <= 0:
		return

	_money += amount
	_total_earnings += amount

	money_changed.emit(_money)


func can_afford(amount: int) -> bool:
	return amount > 0 and _money >= amount


func spend_money(amount: int) -> bool:
	if not can_afford(amount):
		return false

	_money -= amount

	money_changed.emit(_money)

	return true


# Persistence operations
func capture_economy_progress(
	base_snapshot: Dictionary
) -> Dictionary:

	if not SaveData.is_valid(base_snapshot):
		return {}

	var snapshot: Dictionary = (
		base_snapshot.duplicate(true)
	)

	snapshot["economy"]["money"] = _money

	snapshot["economy"]["total_earnings"] = (
		_total_earnings
	)

	snapshot["business"]["level"] = _warung_level

	if not SaveData.is_valid(snapshot):
		return {}

	return snapshot


func restore_economy_progress(
	data: Variant
) -> bool:

	# Validate before modifying runtime state.
	if not SaveData.is_valid(data):
		return false

	var snapshot: Dictionary = data

	var restored_money: int = int(
		snapshot["economy"]["money"]
	)

	var restored_earnings: int = int(
		snapshot["economy"]["total_earnings"]
	)

	var restored_level: int = int(
		snapshot["business"]["level"]
	)

	var previous_money: int = _money
	var previous_level: int = _warung_level

	# Restore runtime state directly.
	_money = restored_money
	_total_earnings = restored_earnings
	_warung_level = restored_level

	# Notify UI after all values are restored.
	if previous_money != _money:
		money_changed.emit(_money)
	if previous_level != _warung_level:
		business_level_changed.emit(_warung_level)

	return true
