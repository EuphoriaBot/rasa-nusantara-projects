
class_name UpgradeSystem
extends Node

signal upgrade_purchased(new_level: int)

@export var cooking_system: CookingSystem
@export var production_data: ProductionUpgradeData

var _production_level: int = 1


func _ready() -> void:
	if cooking_system == null or production_data == null:
		push_error("UpgradeSystem dependencies are not assigned.")
		return

	_apply_production_upgrade()


# Public getters
func get_production_level() -> int:
	return _production_level


func get_next_cost() -> int:
	return production_data.get_cost(_production_level)


func is_max_level() -> bool:
	return _production_level >= production_data.max_level


func get_speed_multiplier() -> float:
	return production_data.get_speed_multiplier(
		_production_level
	)


func get_upgrade_name() -> String:
	return production_data.display_name


func get_current_duration() -> float:
	return cooking_system.get_configured_duration()


func get_next_duration() -> float:
	if is_max_level():
		return get_current_duration()

	var next_multiplier: float = (
		production_data.get_speed_multiplier(
			_production_level + 1
		)
	)

	return CookingSystem.BASE_COOKING_DURATION / next_multiplier

func can_purchase() -> bool:
	if cooking_system == null or production_data == null:
		return false

	if is_max_level():
		return false

	return GameState.can_afford(get_next_cost())


# Purchase operation
func try_purchase_production_upgrade() -> bool:
	if not can_purchase():
		return false

	var cost: int = get_next_cost()

	if not GameState.spend_money(cost):
		return false

	_production_level += 1

	_apply_production_upgrade()

	upgrade_purchased.emit(_production_level)

	return true


# Internal operations
func _apply_production_upgrade() -> void:
	cooking_system.set_production_speed_multiplier(
		get_speed_multiplier()
	)
