class_name UpgradeSystem
extends Node

# Legacy signal retained for older systems and tests. The value represents the
# station that was upgraded, mirrored through get_production_level().
signal upgrade_purchased(new_level: int)
signal station_upgrade_purchased(station_id: String, new_level: int)

const PRIMARY_STATION_ID: String = "drink_counter"
const SUPPORTED_STATION_IDS: Array[String] = [
	"drink_counter",
	"fryer",
	"stove",
	"boiling_pot",
	"grill"
]
const STATION_DISPLAY_NAMES: Dictionary = {
	"drink_counter": "Drink Counter",
	"fryer": "Fryer",
	"stove": "Stove",
	"boiling_pot": "Boiling Pot",
	"grill": "Grill"
}

@export var cooking_system: CookingSystem
@export var production_data: ProductionUpgradeData

var _production_level: int = 1
var _station_levels: Dictionary = {}
var _station_manager: ProductionStationManager


func _ready() -> void:
	if cooking_system == null or production_data == null:
		push_error("UpgradeSystem dependencies are not assigned.")
		return
	_initialize_station_levels(_production_level)
	_apply_legacy_primary_upgrade()


# --------------------------------------------------
# Station manager and independent station progression
# --------------------------------------------------

func configure_station_manager(manager: ProductionStationManager) -> bool:
	if not is_instance_valid(manager) or not manager.is_initialized():
		return false
	if is_instance_valid(_station_manager):
		return _station_manager == manager

	for station_id in SUPPORTED_STATION_IDS:
		if not manager.has_station(station_id):
			return false

	_station_manager = manager
	if _station_levels.is_empty():
		_initialize_station_levels(_production_level)
	_apply_all_station_upgrades()
	return true


func has_station_upgrade(station_id: String) -> bool:
	return SUPPORTED_STATION_IDS.has(station_id)


func get_station_upgrade_level(station_id: String) -> int:
	if not has_station_upgrade(station_id):
		return 0
	return int(_station_levels.get(station_id, _production_level))


func get_station_next_cost(station_id: String) -> int:
	if production_data == null or not has_station_upgrade(station_id):
		return 0
	return production_data.get_cost(get_station_upgrade_level(station_id))


func is_station_max_level(station_id: String) -> bool:
	if production_data == null or not has_station_upgrade(station_id):
		return true
	return get_station_upgrade_level(station_id) >= production_data.max_level


func get_station_speed_multiplier(station_id: String) -> float:
	if production_data == null or not has_station_upgrade(station_id):
		return 1.0
	return production_data.get_speed_multiplier(
		get_station_upgrade_level(station_id)
	)


func get_station_display_name(station_id: String) -> String:
	if is_instance_valid(_station_manager):
		var station_data: ProductionStationData = (
			_station_manager.get_station_data(station_id)
		)
		if station_data != null and not station_data.display_name.strip_edges().is_empty():
			return station_data.display_name
	return str(STATION_DISPLAY_NAMES.get(station_id, "Peralatan Produksi"))


func can_purchase_station_upgrade(station_id: String) -> bool:
	if cooking_system == null or production_data == null:
		return false
	if not has_station_upgrade(station_id) or is_station_max_level(station_id):
		return false
	if is_instance_valid(_station_manager):
		if not _station_manager.is_station_unlocked(station_id):
			return false
	return GameState.can_afford(get_station_next_cost(station_id))


func try_purchase_station_upgrade(station_id: String) -> bool:
	if not can_purchase_station_upgrade(station_id):
		return false

	var cost: int = get_station_next_cost(station_id)
	if not GameState.spend_money(
		cost,
		"Upgrade peralatan %s" % get_station_display_name(station_id)
	):
		return false

	var new_level: int = get_station_upgrade_level(station_id) + 1
	_station_levels[station_id] = new_level
	if station_id == PRIMARY_STATION_ID:
		_production_level = new_level
		_apply_legacy_primary_upgrade()
	_apply_station_upgrade(station_id)

	station_upgrade_purchased.emit(station_id, new_level)
	# Keep the old one-argument signal alive so existing save/session listeners
	# continue to queue a save. New UI and runtime logic use the station signal.
	upgrade_purchased.emit(new_level)
	return true


func _initialize_station_levels(level: int) -> void:
	_station_levels.clear()
	var maximum_level: int = 100
	if production_data != null:
		maximum_level = production_data.max_level
	for station_id in SUPPORTED_STATION_IDS:
		_station_levels[station_id] = clampi(level, 1, maximum_level)
	_production_level = get_station_upgrade_level(PRIMARY_STATION_ID)


func _apply_all_station_upgrades() -> void:
	if not is_instance_valid(_station_manager):
		_apply_legacy_primary_upgrade()
		return
	for station_id in _station_manager.get_station_ids():
		_apply_station_upgrade(station_id)


func _apply_station_upgrade(station_id: String) -> void:
	if not has_station_upgrade(station_id):
		return
	if is_instance_valid(_station_manager):
		_station_manager.set_station_production_speed_multiplier(
			station_id,
			get_station_speed_multiplier(station_id)
		)
	if station_id == PRIMARY_STATION_ID:
		_apply_legacy_primary_upgrade()


func _apply_legacy_primary_upgrade() -> void:
	if cooking_system == null or production_data == null:
		return
	if not _station_levels.is_empty():
		_production_level = get_station_upgrade_level(PRIMARY_STATION_ID)
	cooking_system.set_production_speed_multiplier(
		production_data.get_speed_multiplier(_production_level)
	)


# --------------------------------------------------
# Backward-compatible Drink Counter API
# --------------------------------------------------

func get_production_level() -> int:
	return get_station_upgrade_level(PRIMARY_STATION_ID)


func get_next_cost() -> int:
	return get_station_next_cost(PRIMARY_STATION_ID)


func is_max_level() -> bool:
	return is_station_max_level(PRIMARY_STATION_ID)


func get_speed_multiplier() -> float:
	return get_station_speed_multiplier(PRIMARY_STATION_ID)


func get_upgrade_name() -> String:
	return production_data.display_name if production_data != null else "Peralatan Produksi"


func get_current_duration() -> float:
	if cooking_system == null:
		return 0.0
	return cooking_system.get_configured_duration()


func get_next_duration() -> float:
	if is_max_level() or cooking_system == null or production_data == null:
		return get_current_duration()
	var next_multiplier: float = production_data.get_speed_multiplier(
		get_production_level() + 1
	)
	return CookingSystem.BASE_COOKING_DURATION / next_multiplier


func can_purchase() -> bool:
	return can_purchase_station_upgrade(PRIMARY_STATION_ID)


func try_purchase_production_upgrade() -> bool:
	return try_purchase_station_upgrade(PRIMARY_STATION_ID)


# --------------------------------------------------
# Persistence operations
# --------------------------------------------------

func capture_upgrade_progress(base_snapshot: Dictionary) -> Dictionary:
	if not SaveData.is_valid(base_snapshot):
		return {}

	var snapshot: Dictionary = base_snapshot.duplicate(true)
	var upgrades: Dictionary = snapshot.get("upgrades", {}).duplicate(true)
	upgrades["production_equipment"] = get_production_level()
	upgrades["production_stations"] = _get_station_levels_snapshot()
	snapshot["upgrades"] = upgrades

	if not SaveData.is_valid(snapshot):
		return {}
	return snapshot


func can_restore_upgrade_progress(data: Variant) -> bool:
	if not SaveData.is_valid(data):
		return false
	if production_data == null or cooking_system == null:
		return false
	if cooking_system.is_cooking():
		return false

	var upgrades: Dictionary = data.get("upgrades", {})
	var legacy_level: int = int(upgrades.get("production_equipment", 0))
	if legacy_level < 1 or legacy_level > production_data.max_level:
		return false

	var levels_value: Variant = upgrades.get("production_stations", null)
	if levels_value == null:
		return true
	if typeof(levels_value) != TYPE_DICTIONARY:
		return false
	var levels: Dictionary = levels_value
	if levels.size() != SUPPORTED_STATION_IDS.size():
		return false
	for station_id in SUPPORTED_STATION_IDS:
		var value: Variant = levels.get(station_id)
		if not SaveData.is_valid_json_integer(value, 1, production_data.max_level):
			return false
	return true


func restore_upgrade_progress(data: Variant) -> bool:
	if not can_restore_upgrade_progress(data):
		return false

	var upgrades: Dictionary = data.get("upgrades", {})
	var legacy_level: int = int(upgrades.get("production_equipment", 1))
	var levels_value: Variant = upgrades.get("production_stations", null)

	if typeof(levels_value) == TYPE_DICTIONARY:
		var restored_levels: Dictionary = levels_value.duplicate(true)
		# Compatibility for older tests/tools that edit only the legacy scalar
		# after starting from a new default snapshot. A valid real v14 purchase
		# always changes the Drink Counter entry as well, so this condition cannot
		# overwrite a legitimately divergent station map.
		var all_default: bool = true
		for station_id in SUPPORTED_STATION_IDS:
			if int(restored_levels.get(station_id, 1)) != 1:
				all_default = false
				break
		if all_default and legacy_level > 1:
			for station_id in SUPPORTED_STATION_IDS:
				restored_levels[station_id] = legacy_level
		_station_levels = restored_levels
	else:
		_initialize_station_levels(legacy_level)

	_production_level = get_station_upgrade_level(PRIMARY_STATION_ID)
	_apply_all_station_upgrades()
	return true


func get_station_levels_snapshot() -> Dictionary:
	return _get_station_levels_snapshot()


func _get_station_levels_snapshot() -> Dictionary:
	var snapshot: Dictionary = {}
	for station_id in SUPPORTED_STATION_IDS:
		snapshot[station_id] = get_station_upgrade_level(station_id)
	return snapshot
