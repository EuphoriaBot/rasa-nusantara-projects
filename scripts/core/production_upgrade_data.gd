
class_name ProductionUpgradeData
extends Resource

@export var display_name: String = "Peralatan Produksi"
@export var base_cost: int = 25000
@export var cost_growth: float = 1.15
@export var speed_bonus_per_level: float = 0.10
@export var max_level: int = 100


func get_cost(current_level: int) -> int:
	if current_level >= max_level:
		return 0

	return roundi(
		base_cost * pow(cost_growth, current_level - 1)
	)


func get_speed_multiplier(level: int) -> float:
	return 1.0 + (
		(level - 1) * speed_bonus_per_level
	)
