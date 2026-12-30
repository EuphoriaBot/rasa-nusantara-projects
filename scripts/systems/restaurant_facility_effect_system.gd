class_name RestaurantFacilityEffectSystem
extends Node

## Deterministic gameplay bonuses derived from the player's current business level.
## This runtime-only system does not write to Save Schema and can safely rebuild
## its state whenever a saved session is loaded.

const MIN_BUSINESS_LEVEL: int = 1
const FIRST_AUTOMATIC_FACILITY_LEVEL: int = 11
const MAX_BUSINESS_LEVEL: int = 50
const MAX_PRODUCTION_SPEED_BONUS: float = 0.15
const MAX_CUSTOMER_SATISFACTION_BONUS: int = 8

const PRODUCTION_MILESTONES: Array[Dictionary] = [
	{"level": 12, "id": "additional_kitchen", "bonus": 0.03},
	{"level": 21, "id": "central_prep_kitchen", "bonus": 0.04},
	{"level": 40, "id": "chefs_table_kitchen", "bonus": 0.02},
	{"level": 41, "id": "main_production_kitchen", "bonus": 0.04},
	{"level": 42, "id": "restaurant_logistics_hub", "bonus": 0.02}
]

const GUEST_EXPERIENCE_MILESTONES: Array[Dictionary] = [
	{"level": 14, "id": "tropical_garden", "bonus": 1},
	{"level": 16, "id": "vip_dining", "bonus": 1},
	{"level": 23, "id": "regional_pavilion", "bonus": 1},
	{"level": 31, "id": "culinary_festival", "bonus": 1},
	{"level": 35, "id": "botanical_garden", "bonus": 1},
	{"level": 36, "id": "rooftop_dining", "bonus": 1},
	{"level": 39, "id": "fine_dining", "bonus": 2},
	{"level": 43, "id": "private_dining", "bonus": 1},
	{"level": 44, "id": "grand_event_hall", "bonus": 1},
	{"level": 46, "id": "poolside_garden", "bonus": 1},
	{"level": 48, "id": "outdoor_dining", "bonus": 1},
	{"level": 50, "id": "grand_culinary_estate", "bonus": 2}
]

var _initialized: bool = false
var _effect_snapshot: Dictionary = {}


func setup(initial_business_level: int) -> bool:
	if _initialized:
		return false
	var snapshot: Dictionary = calculate_effects_for_level(initial_business_level)
	if snapshot.is_empty():
		return false
	_effect_snapshot = snapshot
	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


func refresh_for_business_level(business_level: int) -> bool:
	if not _initialized:
		return false
	if business_level < get_current_business_level():
		return false
	var snapshot: Dictionary = calculate_effects_for_level(business_level)
	if snapshot.is_empty():
		return false
	_effect_snapshot = snapshot
	return true


func get_current_business_level() -> int:
	return int(_effect_snapshot.get("business_level", 0))


func get_production_speed_multiplier() -> float:
	return float(_effect_snapshot.get("production_speed_multiplier", 1.0))


func get_production_speed_bonus_percent() -> int:
	return roundi(float(_effect_snapshot.get("production_speed_bonus", 0.0)) * 100.0)


func get_customer_satisfaction_bonus() -> int:
	return int(_effect_snapshot.get("customer_satisfaction_bonus", 0))


func get_effect_snapshot() -> Dictionary:
	return _effect_snapshot.duplicate(true)


static func get_milestone_effect_for_level(business_level: int) -> Dictionary:
	if business_level < FIRST_AUTOMATIC_FACILITY_LEVEL or business_level > MAX_BUSINESS_LEVEL:
		return {
			"production_bonus_percent": 0,
			"customer_satisfaction_bonus": 0
		}

	var production_bonus: float = 0.0
	for milestone in PRODUCTION_MILESTONES:
		if int(milestone.get("level", 0)) == business_level:
			production_bonus += float(milestone.get("bonus", 0.0))

	var satisfaction_bonus: int = 0
	for milestone in GUEST_EXPERIENCE_MILESTONES:
		if int(milestone.get("level", 0)) == business_level:
			satisfaction_bonus += int(milestone.get("bonus", 0))

	return {
		"production_bonus_percent": roundi(production_bonus * 100.0),
		"customer_satisfaction_bonus": satisfaction_bonus
	}


static func calculate_effects_for_level(business_level: int) -> Dictionary:
	if business_level < MIN_BUSINESS_LEVEL or business_level > MAX_BUSINESS_LEVEL:
		return {}

	var production_bonus: float = 0.0
	var production_sources: Array[String] = []
	for milestone in PRODUCTION_MILESTONES:
		var milestone_level: int = int(milestone.get("level", 0))
		if business_level < milestone_level:
			continue
		production_bonus += float(milestone.get("bonus", 0.0))
		production_sources.append(str(milestone.get("id", "")))

	var satisfaction_bonus: int = 0
	var guest_experience_sources: Array[String] = []
	for milestone in GUEST_EXPERIENCE_MILESTONES:
		var milestone_level: int = int(milestone.get("level", 0))
		if business_level < milestone_level:
			continue
		satisfaction_bonus += int(milestone.get("bonus", 0))
		guest_experience_sources.append(str(milestone.get("id", "")))

	production_bonus = minf(production_bonus, MAX_PRODUCTION_SPEED_BONUS)
	satisfaction_bonus = mini(
		satisfaction_bonus,
		MAX_CUSTOMER_SATISFACTION_BONUS
	)

	return {
		"business_level": business_level,
		"production_speed_bonus": production_bonus,
		"production_speed_multiplier": 1.0 + production_bonus,
		"production_speed_sources": production_sources,
		"customer_satisfaction_bonus": satisfaction_bonus,
		"guest_experience_sources": guest_experience_sources
	}
