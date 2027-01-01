
class_name SaveSession
extends Node

# Signals
signal save_failed(error: int)

# Configuration
const AUTOSAVE_INTERVAL: float = 30.0

var autosave_interval: float = AUTOSAVE_INTERVAL

# Dependencies
var _upgrade_system: UpgradeSystem
var _employee_system: EmployeeSystem
var _product_unlock_system: ProductUnlockSystem
var _product_menu_system: ProductMenuSystem
var _furniture_inventory_system: FurnitureInventorySystem
var _furniture_placement_system: FurniturePlacementSystem
var _production_station_manager: ProductionStationManager
var _restaurant_reputation_system: RestaurantReputationSystem
var _restaurant_expansion_system: RestaurantExpansionSystem
var _restaurant_expansion_building_system: RestaurantExpansionBuildingSystem

# Runtime state
var _save_path: String = SaveManager.SAVE_PATH
var _base_snapshot: Dictionary = {}

var _started: bool = false
var _active: bool = false
var _important_save_queued: bool = false

var _transaction_in_progress: bool = false
var _suppress_furniture_saves: bool = false
var _suppress_station_saves: bool = false

var _last_error: Error = OK
var _autosave_timer: Timer


# Public queries
func is_active() -> bool:
	return _active


func get_pending_offline_reward() -> Dictionary:
	if not _active:
		return {}

	var data: Dictionary = (
		OfflineRewardPersistence.read(
			_base_snapshot
		)
	)

	if data["error"] != OK:
		return {}

	var pending: Dictionary = data["pending"]

	return pending.duplicate(true)


func has_pending_offline_reward() -> bool:
	return not get_pending_offline_reward().is_empty()


# Furniture inventory depends on the active restaurant layout, which is only
# available after the saved business level has been restored. Main gameplay can
# attach it after the runtime layout and placement systems are initialized.
func attach_furniture_inventory_system(
	furniture_inventory_system: FurnitureInventorySystem
) -> Error:
	if not _active:
		return ERR_UNCONFIGURED
	if _furniture_inventory_system != null:
		return ERR_ALREADY_IN_USE
	if (
		furniture_inventory_system == null
		or not furniture_inventory_system.is_initialized()
	):
		return ERR_UNCONFIGURED

	var furniture_data: Variant = _base_snapshot.get("furniture", {})
	if typeof(furniture_data) != TYPE_DICTIONARY:
		return ERR_INVALID_DATA
	var owned_counts: Variant = furniture_data.get("owned_counts", {})
	if not furniture_inventory_system.can_restore_owned_counts(owned_counts):
		push_error(
			"[SAVE] Furniture inventory snapshot was rejected: "
			+ furniture_inventory_system.get_last_rejection_reason()
		)
		return ERR_INVALID_DATA
	if not furniture_inventory_system.restore_owned_counts(owned_counts):
		push_error(
			"[SAVE] Furniture inventory restoration failed: "
			+ furniture_inventory_system.get_last_rejection_reason()
		)
		return ERR_INVALID_DATA

	_furniture_inventory_system = furniture_inventory_system
	var ownership_callback: Callable = Callable(
		self,
		"_on_furniture_ownership_changed"
	)
	if not _furniture_inventory_system.ownership_changed.is_connected(
		ownership_callback
	):
		var connect_error: Error = (
			_furniture_inventory_system.ownership_changed.connect(
				ownership_callback
			) as Error
		)
		if connect_error != OK:
			_furniture_inventory_system = null
			return connect_error

	# Normalize the save to include every current catalog ID and ensure the
	# newly attached runtime inventory is represented in the authoritative file.
	var save_error: Error = save_now()
	if save_error != OK:
		if _furniture_inventory_system.ownership_changed.is_connected(
			ownership_callback
		):
			_furniture_inventory_system.ownership_changed.disconnect(
				ownership_callback
			)
		_furniture_inventory_system = null
		return save_error

	print("[SAVE] Furniture inventory attached to the active session.")
	return OK


func has_furniture_inventory_system() -> bool:
	return (
		_active
		and is_instance_valid(_furniture_inventory_system)
		and _furniture_inventory_system.is_initialized()
	)


# Attach reputation after CustomerSatisfactionSystem is initialized. The save
# schema is already migrated by start_session, so restoration is validated
# before the runtime service becomes authoritative.
func attach_restaurant_reputation_system(
	reputation_system: RestaurantReputationSystem
) -> Error:
	if not _active:
		return ERR_UNCONFIGURED
	if is_instance_valid(_restaurant_reputation_system):
		return ERR_ALREADY_IN_USE
	if (
		not is_instance_valid(reputation_system)
		or not reputation_system.is_initialized()
	):
		return ERR_UNCONFIGURED

	var reputation_snapshot: Variant = _base_snapshot.get(
		"restaurant_reputation",
		{}
	)
	if not reputation_system.restore_snapshot(reputation_snapshot):
		push_error("[SAVE] Restaurant reputation snapshot was rejected.")
		return ERR_INVALID_DATA

	_restaurant_reputation_system = reputation_system
	var callback: Callable = Callable(
		self,
		"_on_restaurant_reputation_updated"
	)
	if not _restaurant_reputation_system.reputation_updated.is_connected(callback):
		var connect_error: Error = (
			_restaurant_reputation_system.reputation_updated.connect(callback) as Error
		)
		if connect_error != OK:
			_restaurant_reputation_system = null
			return connect_error

	# Persist the migrated schema and restored reputation state immediately, just
	# as other late-attached progression systems do. Roll back the attachment if
	# the authoritative snapshot cannot be committed.
	var save_error: Error = save_now()
	if save_error != OK:
		if _restaurant_reputation_system.reputation_updated.is_connected(callback):
			_restaurant_reputation_system.reputation_updated.disconnect(callback)
		_restaurant_reputation_system = null
		return save_error

	print("[SAVE] Restaurant reputation attached to the active session.")
	return OK


func has_restaurant_reputation_system() -> bool:
	return (
		_active
		and is_instance_valid(_restaurant_reputation_system)
		and _restaurant_reputation_system.is_initialized()
	)


# Attach expansion ownership after the property root and runtime expansion system
# exist. The schema-v8 snapshot is restored before purchases are enabled.
func attach_restaurant_expansion_system(
	expansion_system: RestaurantExpansionSystem
) -> Error:
	if not _active:
		return ERR_UNCONFIGURED
	if is_instance_valid(_restaurant_expansion_system):
		return ERR_ALREADY_IN_USE
	if (
		not is_instance_valid(expansion_system)
		or not expansion_system.is_initialized()
	):
		return ERR_UNCONFIGURED

	var expansion_snapshot: Variant = _base_snapshot.get(
		"restaurant_expansion",
		SaveData.create_default().get("restaurant_expansion", {})
	)
	var initial_snapshot: Dictionary = expansion_system.create_snapshot()
	if not expansion_system.restore_snapshot(expansion_snapshot):
		push_error("[SAVE] Restaurant expansion snapshot was rejected.")
		return ERR_INVALID_DATA

	_restaurant_expansion_system = expansion_system
	var callback: Callable = Callable(self, "_on_expansion_chunk_claimed")
	if not _restaurant_expansion_system.expansion_chunk_claimed.is_connected(callback):
		var connect_error: Error = (
			_restaurant_expansion_system.expansion_chunk_claimed.connect(callback) as Error
		)
		if connect_error != OK:
			_restaurant_expansion_system.restore_snapshot(initial_snapshot)
			_restaurant_expansion_system = null
			return connect_error

	var save_error: Error = save_now()
	if save_error != OK:
		if _restaurant_expansion_system.expansion_chunk_claimed.is_connected(callback):
			_restaurant_expansion_system.expansion_chunk_claimed.disconnect(callback)
		_restaurant_expansion_system.restore_snapshot(initial_snapshot)
		_restaurant_expansion_system = null
		return save_error

	print("[SAVE] Restaurant expansion attached to the active session.")
	return OK


func has_restaurant_expansion_system() -> bool:
	return (
		_active
		and is_instance_valid(_restaurant_expansion_system)
		and _restaurant_expansion_system.is_initialized()
	)


# Attach expansion building placements after expansion ownership is restored.
# This keeps building validation anchored to already-owned chunks.
func attach_restaurant_expansion_building_system(
	building_system: RestaurantExpansionBuildingSystem
) -> Error:
	if not _active or not has_restaurant_expansion_system():
		return ERR_UNCONFIGURED
	if is_instance_valid(_restaurant_expansion_building_system):
		return ERR_ALREADY_IN_USE
	if (
		not is_instance_valid(building_system)
		or not building_system.is_initialized()
		or not building_system.has_method("restore_snapshot")
		or not building_system.has_method("create_snapshot")
	):
		return ERR_UNCONFIGURED

	var buildings_snapshot: Variant = _base_snapshot.get(
		"restaurant_expansion_buildings",
		SaveData.create_default().get("restaurant_expansion_buildings", {})
	)
	var initial_snapshot: Dictionary = building_system.create_snapshot()
	if not building_system.restore_snapshot(buildings_snapshot):
		push_error("[SAVE] Restaurant expansion building snapshot was rejected.")
		return ERR_INVALID_DATA

	_restaurant_expansion_building_system = building_system
	var callback: Callable = Callable(
		self,
		"_on_expansion_building_placement_added"
	)
	if not _restaurant_expansion_building_system.placement_added.is_connected(callback):
		var connect_error: Error = (
			_restaurant_expansion_building_system.placement_added.connect(callback) as Error
		)
		if connect_error != OK:
			_restaurant_expansion_building_system.restore_snapshot(initial_snapshot)
			_restaurant_expansion_building_system = null
			return connect_error

	var save_error: Error = save_now()
	if save_error != OK:
		if _restaurant_expansion_building_system.placement_added.is_connected(callback):
			_restaurant_expansion_building_system.placement_added.disconnect(callback)
		_restaurant_expansion_building_system.restore_snapshot(initial_snapshot)
		_restaurant_expansion_building_system = null
		return save_error

	print("[SAVE] Restaurant expansion building placements attached to the active session.")
	return OK


func has_restaurant_expansion_building_system() -> bool:
	return (
		_active
		and is_instance_valid(_restaurant_expansion_building_system)
		and _restaurant_expansion_building_system.is_initialized()
	)


# Attach placements only after the furniture visual manager is initialized.
# Restoring placements emits the normal placement signals so occupancy,
# inventory stock, and the visual manager all rebuild through their existing APIs.
func attach_furniture_placement_system(
	furniture_placement_system: FurniturePlacementSystem
) -> Error:
	if not _active:
		return ERR_UNCONFIGURED
	if _furniture_placement_system != null:
		return ERR_ALREADY_IN_USE
	if not has_furniture_inventory_system():
		return ERR_UNCONFIGURED
	if (
		furniture_placement_system == null
		or not furniture_placement_system.is_initialized()
		or not furniture_placement_system.has_method("restore_placements")
		or not furniture_placement_system.has_method("get_placement_snapshot")
	):
		return ERR_UNCONFIGURED

	var furniture_data: Variant = _base_snapshot.get("furniture", {})
	if typeof(furniture_data) != TYPE_DICTIONARY:
		return ERR_INVALID_DATA
	var placements: Variant = furniture_data.get("placements", [])
	if typeof(placements) != TYPE_ARRAY:
		return ERR_INVALID_DATA

	_suppress_furniture_saves = true
	var restored: bool = furniture_placement_system.restore_placements(placements)
	_suppress_furniture_saves = false
	if not restored:
		push_error("[SAVE] Furniture placement snapshot was rejected by the runtime placement system.")
		return ERR_INVALID_DATA

	_furniture_placement_system = furniture_placement_system
	var placed_callback: Callable = Callable(self, "_on_furniture_placement_placed")
	var moved_callback: Callable = Callable(self, "_on_furniture_placement_moved")
	var removed_callback: Callable = Callable(self, "_on_furniture_placement_removed")
	var connected_callbacks: Array[Dictionary] = []
	var connections: Array[Dictionary] = [
		{"signal": "furniture_placed", "callback": placed_callback},
		{"signal": "furniture_moved", "callback": moved_callback},
		{"signal": "furniture_removed", "callback": removed_callback}
	]
	for connection in connections:
		var signal_name: String = str(connection["signal"])
		var callback: Callable = connection["callback"]
		if not _furniture_placement_system.has_signal(signal_name):
			_disconnect_furniture_placement_callbacks(connected_callbacks)
			_furniture_placement_system = null
			_suppress_furniture_saves = true
			for placement_id in furniture_placement_system.get_placement_ids():
				furniture_placement_system.remove_placement(placement_id)
			_suppress_furniture_saves = false
			return ERR_UNCONFIGURED
		if not _furniture_placement_system.is_connected(signal_name, callback):
			var connect_error: Error = (
				_furniture_placement_system.connect(signal_name, callback) as Error
			)
			if connect_error != OK:
				_disconnect_furniture_placement_callbacks(connected_callbacks)
				_furniture_placement_system = null
				_suppress_furniture_saves = true
				for placement_id in furniture_placement_system.get_placement_ids():
					furniture_placement_system.remove_placement(placement_id)
				_suppress_furniture_saves = false
				return connect_error
			connected_callbacks.append(connection)

	var save_error: Error = save_now()
	if save_error != OK:
		_disconnect_furniture_placement_callbacks(connected_callbacks)
		_furniture_placement_system = null
		_suppress_furniture_saves = true
		for placement_id in furniture_placement_system.get_placement_ids():
			furniture_placement_system.remove_placement(placement_id)
		_suppress_furniture_saves = false
		return save_error

	print("[SAVE] Furniture placements attached to the active session.")
	return OK


func has_furniture_placement_system() -> bool:
	return (
		_active
		and is_instance_valid(_furniture_placement_system)
		and _furniture_placement_system.is_initialized()
	)


func _disconnect_furniture_placement_callbacks(
	connections: Array[Dictionary]
) -> void:
	if not is_instance_valid(_furniture_placement_system):
		return
	for connection in connections:
		var signal_name: String = str(connection.get("signal", ""))
		var callback: Callable = connection.get("callback", Callable())
		if not signal_name.is_empty() and _furniture_placement_system.is_connected(signal_name, callback):
			_furniture_placement_system.disconnect(signal_name, callback)


# Session initialization
func start_session(
	upgrade_system: UpgradeSystem,
	employee_system: EmployeeSystem,
	path: String = SaveManager.SAVE_PATH,
	cooking_system: CookingSystem = null,
	product_unlock_system: ProductUnlockSystem = null,
	product_menu_system: ProductMenuSystem = null,
	furniture_inventory_system: FurnitureInventorySystem = null,
	production_station_manager: ProductionStationManager = null
) -> Error:

	if _started:
		return ERR_ALREADY_IN_USE

	_started = true

	if (
		upgrade_system == null
		or employee_system == null
	):
		return ERR_UNCONFIGURED

	# Product persistence is optional for legacy/test callers, but both
	# systems must be supplied together and initialized before the session.
	if (
		(product_unlock_system == null)
		!= (product_menu_system == null)
	):
		return ERR_INVALID_PARAMETER

	if product_unlock_system != null:
		if (
			not product_unlock_system.is_initialized()
			or not product_menu_system.is_initialized()
		):
			return ERR_UNCONFIGURED

	if (
		furniture_inventory_system != null
		and not furniture_inventory_system.is_initialized()
	):
		return ERR_UNCONFIGURED

	if (
		production_station_manager != null
		and not production_station_manager.is_initialized()
	):
		return ERR_UNCONFIGURED

	_upgrade_system = upgrade_system
	_employee_system = employee_system
	_product_unlock_system = product_unlock_system
	_product_menu_system = product_menu_system
	_furniture_inventory_system = furniture_inventory_system
	_production_station_manager = production_station_manager
	_save_path = path

	# Load or recover existing progression.
	var loaded: Dictionary = (
		SaveRecovery.load_or_recover(
			_save_path,
			_can_restore_progress
		)
	)

	if loaded["error"] == OK:

		var snapshot: Dictionary = loaded["data"]

		if not _restore_progress(snapshot):
			return ERR_INVALID_DATA

		_base_snapshot = snapshot.duplicate(true)

		_active = true

		if loaded.get("recovered", false):
			print(
				"[SAVE] Progress recovered from ",
				loaded["source"],
				"."
			)
		else:
			print(
				"[SAVE] Existing progression loaded."
			)

		# Offline processing is optional until
		# main gameplay integration.
		if cooking_system != null:
			var offline_error: Error = OK

			if loaded.get("recovered", false):
				# Avoid generating new earnings from
				# a potentially outdated recovery point.
				offline_error = save_now()
			else:
				offline_error = _stage_offline_reward(
					cooking_system
				)

			if offline_error != OK:
				_active = false
				return offline_error

	elif loaded["error"] == ERR_FILE_NOT_FOUND:

		# No existing save artifacts.
		_base_snapshot = SaveData.create_default()
		_active = true

		var initial_error: Error = save_now()

		if initial_error != OK:
			_active = false
			return initial_error

		print("[SAVE] New game initialized.")

	else:
		# Recovery failed. Keep autosave disabled.
		return loaded["error"]

	_connect_gameplay_signals()
	_start_autosave_timer()

	return OK


func _restore_progress(snapshot: Dictionary) -> bool:
	var validation_error: String = _get_restore_validation_error(snapshot)

	if not validation_error.is_empty():
		push_error(
			"[SAVE][RESTORE] Validation failed: " + validation_error
		)
		return false

	if not _upgrade_system.restore_upgrade_progress(snapshot):
		push_error("[SAVE][RESTORE] Upgrade restoration failed.")
		return false

	# Restore station ownership before employees so saved assignments can be
	# validated against the facilities available in this save. EmployeeSystem
	# may not be linked to the manager yet; it keeps the target until Main wires it.
	if _production_station_manager != null:
		var station_data: Dictionary = snapshot.get("stations", {})
		var unlocked_station_ids: Variant = station_data.get("unlocked_ids", [])
		if not _production_station_manager.restore_unlocked_station_ids(
			unlocked_station_ids
		):
			push_error("[SAVE][RESTORE] Production station progression restoration failed.")
			return false

	if not _employee_system.restore_employee_progress(snapshot):
		push_error("[SAVE][RESTORE] Employee restoration failed.")
		return false

	if _product_unlock_system != null:
		if not _product_unlock_system.restore_product_progress(snapshot):
			push_error("[SAVE][RESTORE] Product unlock restoration failed.")
			return false

	if _product_menu_system != null:
		if not _product_menu_system.restore_menu_progress(snapshot):
			push_error("[SAVE][RESTORE] Product menu restoration failed.")
			return false

	if _furniture_inventory_system != null:
		var furniture_data: Dictionary = snapshot.get("furniture", {})
		var owned_counts: Dictionary = furniture_data.get("owned_counts", {})
		if not _furniture_inventory_system.restore_owned_counts(owned_counts):
			push_error(
				"[SAVE][RESTORE] Furniture inventory restoration failed. Reason: "
				+ _furniture_inventory_system.get_last_rejection_reason()
			)
			return false

	if not GameState.restore_economy_progress(snapshot):
		push_error("[SAVE][RESTORE] Economy restoration failed.")
		return false

	return true


func _get_restore_validation_error(snapshot: Dictionary) -> String:
	var save_error: String = SaveData.validate(snapshot)

	if not save_error.is_empty():
		return "SaveData: " + save_error

	var offline_data: Dictionary = OfflineRewardPersistence.read(snapshot)

	if offline_data["error"] != OK:
		return "Offline reward data: " + error_string(offline_data["error"])

	if _upgrade_system == null:
		return "UpgradeSystem dependency is missing."

	if not _upgrade_system.can_restore_upgrade_progress(snapshot):
		return "Upgrade progression rejected. Check whether cooking is active."

	if _employee_system == null:
		return "EmployeeSystem dependency is missing."

	if not _employee_system.can_restore_employee_progress(snapshot):
		return "Employee progression rejected."

	if _production_station_manager != null:
		var station_data: Dictionary = snapshot.get("stations", {})
		if not _production_station_manager.can_restore_unlocked_station_ids(
			station_data.get("unlocked_ids", [])
		):
			return "Production station progression rejected."

	if _product_unlock_system != null:
		if not _product_unlock_system.can_restore_product_progress(snapshot):
			return "Product unlock progression rejected."

	if _product_menu_system != null:
		if not _product_menu_system.can_restore_menu_progress(snapshot):
			return "Product menu progression rejected."

	if _furniture_inventory_system != null:
		var furniture_data: Dictionary = snapshot.get("furniture", {})
		var owned_counts: Dictionary = furniture_data.get("owned_counts", {})
		if not _furniture_inventory_system.can_restore_owned_counts(owned_counts):
			return (
				"Furniture inventory rejected: "
				+ _furniture_inventory_system.get_last_rejection_reason()
			)

	return ""


# Progress capture
func capture_progress() -> Dictionary:
	if not _active:
		return {}

	var snapshot: Dictionary = (
		GameState.capture_economy_progress(
			_base_snapshot
		)
	)

	if snapshot.is_empty():
		push_error(
			"[SAVE][CAPTURE] GameState returned an empty economy snapshot. "
			+ SaveData.validate(_base_snapshot)
		)
		return {}

	# Refresh station ownership before employee capture. Employee assignment
	# validation must see the runtime's current unlocked facilities, including
	# a station that was just purchased or locked in this frame.
	var station_snapshot: Dictionary = snapshot.get("stations", {}).duplicate(true)
	if _production_station_manager != null:
		station_snapshot["unlocked_ids"] = (
			_production_station_manager.get_unlocked_station_ids()
		)
	if not station_snapshot.has("unlocked_ids"):
		station_snapshot["unlocked_ids"] = ["drink_counter"]
	snapshot["stations"] = station_snapshot

	var employee_base_error: String = SaveData.validate(snapshot)
	snapshot = _employee_system.capture_employee_progress(
		snapshot
	)

	if snapshot.is_empty():
		push_error(
			"[SAVE][CAPTURE] EmployeeSystem returned an empty snapshot. "
			+ "Input validation: " + employee_base_error
		)
		return {}

	var upgrade_base_error: String = SaveData.validate(snapshot)
	snapshot = _upgrade_system.capture_upgrade_progress(
		snapshot
	)

	if snapshot.is_empty():
		push_error(
			"[SAVE][CAPTURE] UpgradeSystem returned an empty snapshot. "
			+ "Input validation: " + upgrade_base_error
		)
		return {}

	if _product_unlock_system != null:
		snapshot = _product_unlock_system.capture_product_progress(
			snapshot
		)

		if snapshot.is_empty():
			return {}

	if _product_menu_system != null:
		snapshot = _product_menu_system.capture_menu_progress(
			snapshot
		)

		if snapshot.is_empty():
			return {}

	var furniture_snapshot: Dictionary = snapshot.get("furniture", {}).duplicate(true)
	if _furniture_inventory_system != null:
		var owned_counts: Dictionary = (
			_furniture_inventory_system.get_owned_counts_snapshot()
		)
		if owned_counts.is_empty():
			return {}
		furniture_snapshot["owned_counts"] = owned_counts
	if _furniture_placement_system != null:
		furniture_snapshot["placements"] = (
			_furniture_placement_system.get_placement_snapshot()
		)
	if not furniture_snapshot.has("placements"):
		furniture_snapshot["placements"] = []
	snapshot["furniture"] = furniture_snapshot

	if is_instance_valid(_restaurant_reputation_system):
		snapshot["restaurant_reputation"] = (
			_restaurant_reputation_system.get_snapshot()
		)
	else:
		# SaveSession starts before CustomerSatisfactionSystem and
		# RestaurantReputationSystem are attached in Main. Keep the persisted
		# schema-v7 section intact during this bootstrap window instead of
		# producing an invalid snapshot. Never replace an existing save record
		# with a fresh default when a valid authoritative record is available.
		var base_reputation: Variant = _base_snapshot.get(
			"restaurant_reputation"
		)
		if typeof(base_reputation) != TYPE_DICTIONARY:
			var default_snapshot: Dictionary = SaveData.create_default()
			base_reputation = default_snapshot.get(
				"restaurant_reputation",
				{}
			)
		snapshot["restaurant_reputation"] = (
			base_reputation.duplicate(true)
		)

	if is_instance_valid(_restaurant_expansion_system):
		snapshot["restaurant_expansion"] = (
			_restaurant_expansion_system.create_snapshot()
		)
	else:
		# SaveSession starts before the expansion root is created. Preserve the
		# authoritative schema-v8 ownership until Main attaches the runtime system.
		var base_expansion: Variant = _base_snapshot.get("restaurant_expansion")
		if typeof(base_expansion) != TYPE_DICTIONARY:
			base_expansion = SaveData.create_default().get("restaurant_expansion", {})
		snapshot["restaurant_expansion"] = base_expansion.duplicate(true)

	if is_instance_valid(_restaurant_expansion_building_system):
		snapshot["restaurant_expansion_buildings"] = (
			_restaurant_expansion_building_system.create_snapshot()
		)
	else:
		# Preserve authoritative schema-v9 building placements during startup
		# before Main has attached the runtime expansion building system.
		var base_buildings: Variant = _base_snapshot.get(
			"restaurant_expansion_buildings"
		)
		if typeof(base_buildings) != TYPE_DICTIONARY:
			base_buildings = SaveData.create_default().get(
				"restaurant_expansion_buildings",
				{}
			)
		snapshot["restaurant_expansion_buildings"] = base_buildings.duplicate(true)

	var snapshot_validation_error: String = SaveData.validate(snapshot)
	if not snapshot_validation_error.is_empty():
		push_error(
			"[SAVE][CAPTURE] Snapshot validation failed: "
			+ snapshot_validation_error
		)
		return {}

	# Preserve authoritative offline reward data.
	var combined: Dictionary = (
		OfflineRewardPersistence.carry_forward(
			snapshot,
			_base_snapshot
		)
	)

	if combined["error"] != OK:
		push_error(
			"[SAVE][CAPTURE] Offline reward carry-forward failed: "
			+ error_string(int(combined["error"]))
		)
		return {}

	return combined["snapshot"]


# Offline reward preparation
func _get_saved_reputation_demand_context() -> Dictionary:
	var reputation_value: Variant = _base_snapshot.get("restaurant_reputation", {})
	if typeof(reputation_value) != TYPE_DICTIONARY:
		return {"score": 0, "review_count": 0}
	var reputation: Dictionary = reputation_value
	var scores_value: Variant = reputation.get("recent_scores", [])
	var review_count: int = int(reputation.get("total_reviews", 0))
	if typeof(scores_value) != TYPE_ARRAY or review_count <= 0:
		return {"score": 0, "review_count": 0}
	var scores: Array = scores_value
	if scores.is_empty():
		return {"score": 0, "review_count": 0}
	var score_total: int = 0
	for score_value in scores:
		if not SaveData.is_valid_json_integer(
			score_value,
			RestaurantReputationSystem.MIN_VALID_SCORE,
			RestaurantReputationSystem.MAX_VALID_SCORE
		):
			return {"score": 0, "review_count": 0}
		score_total += int(score_value)
	return {
		"score": roundi(float(score_total) / float(scores.size())),
		"review_count": review_count
	}


func _stage_offline_reward(
	cooking_system: CookingSystem
) -> Error:

	if not _active:
		return ERR_UNCONFIGURED

	# Preserve any existing unclaimed reward.
	if has_pending_offline_reward():
		return OK

	var saved_timestamp: int = int(
		_base_snapshot["saved_at_unix"]
	)

	var current_timestamp: int = int(
		Time.get_unix_time_from_system()
	)

	var baseline: int = (
		OfflineRewardPersistence.get_baseline(
			_base_snapshot,
			saved_timestamp
		)
	)

	if baseline < 0:
		return _report_save_error(ERR_INVALID_DATA)

	# Use the restored menu, unlocked stations, employee roster, equipment
	# upgrade, and business-level facility bonuses when the full gameplay
	# dependencies are available. Legacy/test callers without those systems
	# continue through the conservative fixed-product calculator.
	var estimate: Dictionary
	if _product_menu_system != null and _production_station_manager != null:
		var business_data: Dictionary = _base_snapshot.get("business", {})
		var saved_business_level: int = int(business_data.get("level", 1))
		var reputation_context: Dictionary = _get_saved_reputation_demand_context()
		estimate = OfflineEarningsSystem.estimate_from_gameplay(
			baseline,
			current_timestamp,
			_employee_system,
			_product_menu_system,
			_production_station_manager,
			_upgrade_system,
			saved_business_level,
			int(reputation_context.get("score", 0)),
			int(reputation_context.get("review_count", 0))
		)
	else:
		estimate = OfflineEarningsSystem.estimate(
			baseline,
			current_timestamp,
			_employee_system,
			cooking_system
		)

	if estimate["error"] != OK:
		return _report_save_error(
			estimate["error"]
		)

	var staged: Dictionary = (
		OfflineRewardPersistence.stage_reward(
			_base_snapshot,
			saved_timestamp,
			current_timestamp,
			estimate
		)
	)

	if staged["error"] != OK:
		return _report_save_error(
			staged["error"]
		)

	# Persist the reward before exposing it to the UI.
	var save_error: Error = _commit_snapshot(
		staged["snapshot"]
	)

	if save_error != OK:
		return _report_save_error(save_error)

	if has_pending_offline_reward():
		var pending_reward: Dictionary = get_pending_offline_reward()
		if str(pending_reward.get("accounting_mode", "")) == "offline_sales":
			print(
				"[OFFLINE] Sales simulation staged | Orders ",
				pending_reward.get("completed_orders", 0),
				" | Gross Rp ", pending_reward.get("gross_revenue", 0),
				" | Ingredients Rp ", pending_reward.get("ingredient_cost", 0),
				" | Net Rp ", pending_reward.get("net_profit", 0),
				" | Staff ", pending_reward.get("automation_employee_count", 0),
				" | Active menu ", pending_reward.get("active_product_count", 0)
			)
		else:
			print("[OFFLINE] Legacy pending reward saved.")

	return OK


# Offline reward claim transaction
func try_claim_offline_reward() -> Error:
	if not _active:
		return ERR_UNCONFIGURED

	if _transaction_in_progress:
		return ERR_BUSY

	if not has_pending_offline_reward():
		return ERR_UNAVAILABLE

	_transaction_in_progress = true

	var error: Error = _execute_offline_claim()

	_transaction_in_progress = false

	if error != OK:
		return _report_save_error(error)

	return OK


func _execute_offline_claim() -> Error:
	# Capture the latest economy and progression.
	var snapshot: Dictionary = capture_progress()

	if snapshot.is_empty():
		return ERR_INVALID_DATA

	# Clear the reward only in the transaction candidate.
	var prepared: Dictionary = (
		OfflineRewardPersistence.prepare_claim(
			snapshot
		)
	)

	if prepared["error"] != OK:
		return prepared["error"]

	# Employee offline experience is part of the exact same candidate snapshot
	# as the cash reward. Failed claims therefore cannot award XP independently.
	var employee_snapshot: Dictionary = _employee_system.apply_offline_experience_to_snapshot(
		prepared["snapshot"],
		prepared["estimate"]
	)
	if employee_snapshot.is_empty():
		return ERR_INVALID_DATA
	prepared["snapshot"] = employee_snapshot

	var claim := OfflineRewardClaim.new()

	var configure_error: Error = claim.configure(
		prepared["estimate"]
	)

	if configure_error != OK:
		return configure_error

	# Credit the economy and clear the reward
	# in the same persisted snapshot.
	var result: Dictionary = claim.try_claim(
		prepared["snapshot"],
		_commit_snapshot
	)

	if result["error"] != OK:
		return result["error"]

	# The disk transaction has committed. Mirror the XP committed above into
	# the live employee roster without replaying assignments or awarding twice.
	if not _employee_system.restore_employee_development_snapshot(_base_snapshot):
		_active = false
		if is_instance_valid(_autosave_timer):
			_autosave_timer.stop()
		push_error(
			"Committed offline reward could not restore employee development. Restart the game."
		)
		return ERR_INVALID_DATA

	# Synchronize runtime economy without adding money twice.
	if not GameState.restore_economy_progress(
		_base_snapshot
	):
		# Fail closed rather than overwriting committed data.
		_active = false

		if is_instance_valid(_autosave_timer):
			_autosave_timer.stop()

		push_error(
			"Committed offline reward could not be "
			+ "restored. Restart the game."
		)

		return ERR_INVALID_DATA

	# Refresh the backup with the committed claim.
	var backup_error: Error = (
		SaveManager.refresh_backup(_save_path)
	)

	if backup_error != OK:
		# The primary transaction already succeeded.
		# Do not allow another claim.
		push_warning(
			"Offline claim committed, but backup "
			+ "refresh failed: "
			+ error_string(backup_error)
		)

	print(
		"[OFFLINE] Reward claimed: Rp ",
		result["credited_amount"]
	)

	return OK


# Shared snapshot commit
func _commit_snapshot(
	candidate: Dictionary
) -> Error:

	if not _active:
		return ERR_UNCONFIGURED

	var candidate_validation_error: String = SaveData.validate(candidate)
	if not candidate_validation_error.is_empty():
		push_error(
			"[SAVE][COMMIT] Candidate validation failed: "
			+ candidate_validation_error
		)
		return ERR_INVALID_DATA

	var snapshot: Dictionary = (
		candidate.duplicate(true)
	)

	# Keep the save timestamp consistent in memory
	# and on disk. Do not move it backwards.
	var previous_timestamp: int = int(
		_base_snapshot.get("saved_at_unix", 0)
	)

	var current_timestamp: int = int(
		Time.get_unix_time_from_system()
	)

	snapshot["saved_at_unix"] = maxi(
		previous_timestamp,
		current_timestamp
	)

	var validated: Dictionary = (
		OfflineRewardPersistence.read(snapshot)
	)

	if validated["error"] != OK:
		push_error(
			"[SAVE][COMMIT] Offline reward snapshot validation failed: "
			+ error_string(int(validated["error"]))
		)
		return validated["error"]

	var save_error: Error = SaveManager.save_game(
		snapshot,
		_save_path,
		true
	)

	if save_error != OK:
		push_error(
			"[SAVE][COMMIT] SaveManager rejected the validated snapshot: "
			+ error_string(save_error)
		)
		return save_error

	# Replace the authoritative snapshot only
	# after the save has succeeded.
	_base_snapshot = snapshot.duplicate(true)
	_important_save_queued = false
	_last_error = OK

	return OK


# Commit a business-level purchase as one persisted economy transaction.
# Runtime money and level are rolled back if the save cannot be committed.
func commit_business_level_upgrade(
	expected_current_level: int,
	target_level: int,
	cost: int,
	required_total_earnings: int
) -> Error:
	if not _active:
		return ERR_UNCONFIGURED
	if _transaction_in_progress:
		return ERR_BUSY
	if (
		expected_current_level != GameState.get_warung_level()
		or target_level != expected_current_level + 1
		or cost <= 0
		or required_total_earnings <= 0
	):
		return ERR_INVALID_PARAMETER
	if GameState.get_total_earnings() < required_total_earnings:
		return ERR_INVALID_PARAMETER
	if not GameState.can_afford(cost):
		return ERR_INVALID_PARAMETER

	var previous_snapshot: Dictionary = capture_progress()
	if previous_snapshot.is_empty():
		return ERR_INVALID_DATA

	_transaction_in_progress = true

	if not GameState.spend_money(cost):
		_transaction_in_progress = false
		return ERR_INVALID_PARAMETER

	if not GameState.try_advance_business_level(
		expected_current_level,
		target_level
	):
		GameState.restore_economy_progress(previous_snapshot)
		_transaction_in_progress = false
		return ERR_INVALID_PARAMETER

	var candidate: Dictionary = capture_progress()
	if candidate.is_empty():
		GameState.restore_economy_progress(previous_snapshot)
		_transaction_in_progress = false
		return ERR_INVALID_DATA

	var save_error: Error = _commit_snapshot(candidate)
	if save_error != OK:
		GameState.restore_economy_progress(previous_snapshot)

	_transaction_in_progress = false

	if save_error != OK:
		return _report_save_error(save_error)

	print(
		"[BUSINESS] Business upgraded to level ",
		target_level,
		". Remaining balance: Rp ",
		GameState.get_money()
	)
	return OK


# Read the last automatically expanded business level from the authoritative snapshot.
func get_automatic_expansion_level() -> int:
	if not _active:
		return 0
	var business: Dictionary = _base_snapshot.get("business", {})
	return int(business.get("automatic_expansion_level", 10))


# Add one progression-owned property chunk without charging the player.
# The expansion ownership and watermark are committed together; either both
# persist, or the runtime chunk and watermark are rolled back.
func commit_automatic_restaurant_expansion(
	target_business_level: int,
	chunk_coordinate: Vector2i,
	chunk_type: String
) -> Error:
	if not _active or not has_restaurant_expansion_system():
		return ERR_UNCONFIGURED
	if _transaction_in_progress:
		return ERR_BUSY
	if (
		target_business_level > GameState.get_warung_level()
		or target_business_level < SaveData.FIRST_AUTOMATIC_EXPANSION_LEVEL
		or target_business_level > SaveData.MAX_BUSINESS_LEVEL
		or target_business_level != get_automatic_expansion_level() + 1
	):
		return ERR_INVALID_PARAMETER
	if not _restaurant_expansion_system.can_claim_chunk(chunk_coordinate, chunk_type):
		return ERR_INVALID_PARAMETER

	var previous_expansion: Dictionary = _restaurant_expansion_system.create_snapshot()
	var previous_business: Dictionary = _base_snapshot.get("business", {}).duplicate(true)
	_transaction_in_progress = true

	if not _restaurant_expansion_system.claim_chunk(
		chunk_coordinate,
		chunk_type,
		0,
		"automatic",
		target_business_level
	):
		_transaction_in_progress = false
		return ERR_INVALID_PARAMETER

	var business: Dictionary = _base_snapshot.get("business", {}).duplicate(true)
	business["automatic_expansion_level"] = target_business_level
	_base_snapshot["business"] = business
	var candidate: Dictionary = capture_progress()
	if candidate.is_empty():
		_restaurant_expansion_system.restore_snapshot(previous_expansion)
		_base_snapshot["business"] = previous_business
		_transaction_in_progress = false
		return ERR_INVALID_DATA

	var save_error: Error = _commit_snapshot(candidate)
	if save_error != OK:
		_restaurant_expansion_system.restore_snapshot(previous_expansion)
		_base_snapshot["business"] = previous_business
	_transaction_in_progress = false
	if save_error != OK:
		return _report_save_error(save_error)

	print(
		"[EXPANSION][AUTO] Level ", target_business_level,
		" added ", chunk_type, " at chunk ", chunk_coordinate,
		" without a land purchase."
	)
	return OK


# Unlock a production station and charge its cost as one persisted transaction.
# Runtime station state and money are rolled back if persistence fails.
func commit_station_unlock(station_id: String) -> Error:
	if not _active or _production_station_manager == null:
		return ERR_UNCONFIGURED
	if _transaction_in_progress:
		return ERR_BUSY

	var station: ProductionStation = _production_station_manager.get_station(station_id)
	if station == null:
		return ERR_INVALID_PARAMETER
	if station.is_unlocked():
		return ERR_ALREADY_IN_USE

	var station_data: ProductionStationData = station.get_station_data()
	if station_data == null or not station_data.is_valid():
		return ERR_INVALID_DATA
	if station_data.starts_unlocked:
		return ERR_INVALID_PARAMETER
	if GameState.get_warung_level() < station_data.required_business_level:
		return ERR_INVALID_PARAMETER
	if not GameState.can_afford(station_data.unlock_cost):
		return ERR_INVALID_PARAMETER

	var previous_snapshot: Dictionary = capture_progress()
	if previous_snapshot.is_empty():
		return ERR_INVALID_DATA

	_transaction_in_progress = true
	_suppress_station_saves = true
	var unlocked: bool = _production_station_manager.set_station_unlocked(
		station_id,
		true
	)
	_suppress_station_saves = false
	if not unlocked:
		_transaction_in_progress = false
		return ERR_INVALID_PARAMETER

	if not GameState.spend_money(station_data.unlock_cost):
		_suppress_station_saves = true
		_production_station_manager.set_station_unlocked(station_id, false)
		_suppress_station_saves = false
		_transaction_in_progress = false
		return ERR_INVALID_PARAMETER

	var candidate: Dictionary = capture_progress()
	if candidate.is_empty():
		GameState.restore_economy_progress(previous_snapshot)
		_suppress_station_saves = true
		_production_station_manager.set_station_unlocked(station_id, false)
		_suppress_station_saves = false
		_transaction_in_progress = false
		return ERR_INVALID_DATA

	var save_error: Error = _commit_snapshot(candidate)
	if save_error != OK:
		GameState.restore_economy_progress(previous_snapshot)
		_suppress_station_saves = true
		_production_station_manager.set_station_unlocked(station_id, false)
		_suppress_station_saves = false

	_transaction_in_progress = false
	if save_error != OK:
		return _report_save_error(save_error)

	print(
		"[PRODUCTION] Station unlocked: ",
		station_data.display_name,
		". Remaining balance: Rp ",
		GameState.get_money()
	)
	return OK


# Purchase a property chunk as one atomic economy + ownership + save transaction.
# Both runtime balance and chunk ownership roll back if persistence fails.
func commit_expansion_chunk_purchase(
	chunk_coordinate: Vector2i,
	chunk_type: String,
	cost: int
) -> Error:
	if not _active or not has_restaurant_expansion_system():
		return ERR_UNCONFIGURED
	if _transaction_in_progress:
		return ERR_BUSY
	if cost <= 0 or cost > SaveData.MAX_SAFE_INTEGER:
		return ERR_INVALID_PARAMETER
	if not _restaurant_expansion_system.can_claim_chunk(chunk_coordinate, chunk_type):
		return ERR_INVALID_PARAMETER
	if not GameState.can_afford(cost):
		return ERR_INVALID_PARAMETER

	var previous_progress: Dictionary = capture_progress()
	if previous_progress.is_empty():
		return ERR_INVALID_DATA
	var previous_expansion: Dictionary = _restaurant_expansion_system.create_snapshot()

	_transaction_in_progress = true
	if not GameState.spend_money(cost):
		_transaction_in_progress = false
		return ERR_INVALID_PARAMETER

	if not _restaurant_expansion_system.claim_chunk(
		chunk_coordinate,
		chunk_type,
		cost
	):
		GameState.restore_economy_progress(previous_progress)
		_transaction_in_progress = false
		return ERR_INVALID_PARAMETER

	var candidate: Dictionary = capture_progress()
	if candidate.is_empty():
		GameState.restore_economy_progress(previous_progress)
		_restaurant_expansion_system.restore_snapshot(previous_expansion)
		_transaction_in_progress = false
		return ERR_INVALID_DATA

	var save_error: Error = _commit_snapshot(candidate)
	if save_error != OK:
		GameState.restore_economy_progress(previous_progress)
		_restaurant_expansion_system.restore_snapshot(previous_expansion)
	_transaction_in_progress = false

	if save_error != OK:
		return _report_save_error(save_error)

	print(
		"[EXPANSION] Land purchased: ",
		_restaurant_expansion_system.get_expansion_chunk(chunk_coordinate).get("chunk_id", ""),
		" (", chunk_type, ") | Cost Rp ", cost,
		" | Remaining balance Rp ", GameState.get_money()
	)
	return OK


# Purchase and place one expansion building in a single economy + ownership + save
# transaction. Balance and occupancy both roll back when persistence fails.
func commit_restaurant_expansion_building_placement(
	placement_record: Dictionary,
	cost: int
) -> Error:
	if not _active or not has_restaurant_expansion_building_system():
		return ERR_UNCONFIGURED
	if _transaction_in_progress:
		return ERR_BUSY
	if cost <= 0 or cost > SaveData.MAX_SAFE_INTEGER:
		return ERR_INVALID_PARAMETER
	if int(placement_record.get("purchase_cost", -1)) != cost:
		return ERR_INVALID_PARAMETER
	if not _restaurant_expansion_building_system.can_register_placement(
		placement_record
	):
		return ERR_INVALID_PARAMETER
	if not GameState.can_afford(cost):
		return ERR_INVALID_PARAMETER

	var previous_progress: Dictionary = capture_progress()
	if previous_progress.is_empty():
		return ERR_INVALID_DATA
	var previous_buildings: Dictionary = (
		_restaurant_expansion_building_system.create_snapshot()
	)

	_transaction_in_progress = true
	if not GameState.spend_money(cost):
		_transaction_in_progress = false
		return ERR_INVALID_PARAMETER

	if not _restaurant_expansion_building_system.register_placement(placement_record):
		GameState.restore_economy_progress(previous_progress)
		_transaction_in_progress = false
		return ERR_INVALID_PARAMETER

	var candidate: Dictionary = capture_progress()
	if candidate.is_empty():
		GameState.restore_economy_progress(previous_progress)
		_restaurant_expansion_building_system.restore_snapshot(previous_buildings)
		_transaction_in_progress = false
		return ERR_INVALID_DATA

	var save_error: Error = _commit_snapshot(candidate)
	if save_error != OK:
		GameState.restore_economy_progress(previous_progress)
		_restaurant_expansion_building_system.restore_snapshot(previous_buildings)
	_transaction_in_progress = false

	if save_error != OK:
		return _report_save_error(save_error)

	print(
		"[EXPANSION] Building placed: ",
		placement_record.get("building_id", ""),
		" at chunk (",
		placement_record.get("chunk_x", 0),
		", ",
		placement_record.get("chunk_y", 0),
		") | Cost Rp ",
		cost,
		" | Remaining balance Rp ",
		GameState.get_money()
	)
	return OK


# Save operation
func save_now() -> Error:
	if not _active:
		return ERR_UNCONFIGURED

	if _transaction_in_progress:
		return ERR_BUSY

	_important_save_queued = false

	var snapshot: Dictionary = capture_progress()

	if snapshot.is_empty():
		return _report_save_error(ERR_INVALID_DATA)

	var save_error: Error = _commit_snapshot(
		snapshot
	)

	if save_error != OK:
		return _report_save_error(save_error)

	print("[SAVE] Progress saved successfully.")

	return OK


# Autosave
func _start_autosave_timer() -> void:
	_autosave_timer = Timer.new()
	_autosave_timer.name = "AutosaveTimer"

	_autosave_timer.one_shot = false
	_autosave_timer.ignore_time_scale = true

	add_child(_autosave_timer)

	_autosave_timer.timeout.connect(
		_on_autosave_timeout
	)

	_autosave_timer.start(
		maxf(autosave_interval, 0.1)
	)


func _on_autosave_timeout() -> void:
	save_now()


# Important gameplay events
func _connect_gameplay_signals() -> void:
	if not GameState.financial_accounting_changed.is_connected(
		_on_financial_accounting_changed
	):
		GameState.financial_accounting_changed.connect(
			_on_financial_accounting_changed
		)

	if not _upgrade_system.upgrade_purchased.is_connected(
		_on_upgrade_purchased
	):
		_upgrade_system.upgrade_purchased.connect(
			_on_upgrade_purchased
		)

	if not _employee_system.employee_hired.is_connected(
		_on_employee_hired
	):
		_employee_system.employee_hired.connect(
			_on_employee_hired
		)

	if not _employee_system.employee_assignment_changed.is_connected(
		_on_employee_assignment_changed
	):
		_employee_system.employee_assignment_changed.connect(
			_on_employee_assignment_changed
		)

	if not _employee_system.employee_progress_changed.is_connected(
		_on_employee_progress_changed
	):
		_employee_system.employee_progress_changed.connect(
			_on_employee_progress_changed
		)

	if _product_unlock_system != null:
		if not _product_unlock_system.product_unlocked.is_connected(
			_on_product_unlocked
		):
			_product_unlock_system.product_unlocked.connect(
				_on_product_unlocked
			)

	if _product_menu_system != null:
		if not _product_menu_system.menu_changed.is_connected(
			_on_menu_changed
		):
			_product_menu_system.menu_changed.connect(
				_on_menu_changed
			)

	if _production_station_manager != null:
		if not _production_station_manager.station_availability_changed.is_connected(
			_on_production_station_availability_changed
		):
			_production_station_manager.station_availability_changed.connect(
				_on_production_station_availability_changed
			)

	if _furniture_inventory_system != null:
		if not _furniture_inventory_system.ownership_changed.is_connected(
			_on_furniture_ownership_changed
		):
			_furniture_inventory_system.ownership_changed.connect(
				_on_furniture_ownership_changed
			)


func _on_financial_accounting_changed(_summary: Dictionary) -> void:
	# Completed sales and non-transactional income must be persisted promptly.
	# Transactional purchases also emit this signal; their own commit remains
	# authoritative and a deferred save is harmless/idempotent.
	_queue_important_save()


func _on_upgrade_purchased(
	_new_level: int
) -> void:

	_queue_important_save()


func _on_employee_hired() -> void:
	_queue_important_save()


func _on_employee_assignment_changed(
	_employee_id: String,
	_previous_station_id: String,
	_new_station_id: String
) -> void:
	_queue_important_save()


func _on_employee_progress_changed(
	_employee_id: String,
	_new_level: int,
	_total_experience: int
) -> void:
	_queue_important_save()


func _on_product_unlocked(
	_product_id: String,
	_remaining_balance: int
) -> void:
	_queue_important_save()


func _on_menu_changed(
	_active_product_ids: Array[String]
) -> void:
	# Station availability refreshes orderable menu state synchronously during
	# a station purchase. The station transaction persists the combined snapshot.
	if _suppress_station_saves:
		return
	_queue_important_save()


func _on_production_station_availability_changed(
	_station_id: String,
	_is_unlocked: bool
) -> void:
	if _suppress_station_saves:
		return
	_queue_important_save()


func _on_furniture_ownership_changed(
	_furniture_id: String,
	_total_owned_count: int,
	_available_owned_count: int
) -> void:
	if _suppress_furniture_saves:
		return
	_queue_important_save()


func _on_furniture_placement_placed(
	_placement_id: String,
	_furniture_id: String,
	_top_left_cell: Vector2i,
	_footprint_cells: Vector2i,
	_rotation_degrees: int
) -> void:
	_queue_important_save()


func _on_furniture_placement_moved(
	_placement_id: String,
	_furniture_id: String,
	_previous_top_left_cell: Vector2i,
	_new_top_left_cell: Vector2i
) -> void:
	_queue_important_save()


func _on_furniture_placement_removed(
	_placement_id: String,
	_furniture_id: String
) -> void:
	_queue_important_save()


func _on_restaurant_reputation_updated(
	_reputation_snapshot: Dictionary,
	_latest_review: Dictionary
) -> void:
	_queue_important_save()


func _on_expansion_chunk_claimed(
	_chunk_coordinate: Vector2i,
	_chunk_id: String,
	_chunk_type: String
) -> void:
	# The transactional purchase commits the combined economy + ownership
	# snapshot itself; avoid scheduling a redundant deferred save mid-transaction.
	if _transaction_in_progress:
		return
	_queue_important_save()


func _on_expansion_building_placement_added(
	_placement_record: Dictionary
) -> void:
	# Transactional placement already commits its combined snapshot.
	if _transaction_in_progress:
		return
	_queue_important_save()


func _queue_important_save() -> void:
	if not _active:
		return

	if _important_save_queued:
		return

	_important_save_queued = true

	call_deferred("_flush_important_save")


func _flush_important_save() -> void:
	if not _important_save_queued:
		return

	save_now()


# Error handling
func _report_save_error(
	error: Error
) -> Error:

	if error != _last_error:
		_last_error = error

		push_warning(
			"Unable to save progression: "
			+ error_string(error)
		)

		save_failed.emit(error)

	return error

func _can_restore_progress(snapshot: Dictionary) -> bool:
	return _get_restore_validation_error(snapshot).is_empty()


# Process offline earnings when the application
# returns from a suspended state.
func process_offline_resume(
	cooking_system: CookingSystem
) -> Error:

	if not _active:
		return ERR_UNCONFIGURED

	if _transaction_in_progress:
		return ERR_BUSY

	if not is_instance_valid(cooking_system):
		return ERR_INVALID_PARAMETER

	return _stage_offline_reward(
		cooking_system
	)
