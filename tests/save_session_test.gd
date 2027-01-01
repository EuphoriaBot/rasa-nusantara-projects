
extends Node

const CUSTOMER_SCENE = preload(
	"res://scenes/customers/customer_system.tscn"
)

const PRODUCTION_DATA = preload(
	"res://data/upgrades/production_equipment.tres"
)

const EMPLOYEE_DATA = preload(
	"res://data/employees/mas_joko.tres"
)

var _upgrade: UpgradeSystem
var _employee: EmployeeSystem
var _cooking: CookingSystem

var _session: SaveSession
var _reputation_satisfaction: CustomerSatisfactionSystem
var _reputation_system: RestaurantReputationSystem
var _test_path: String

func _ready() -> void:
	_test_path = "user://session_test_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]

	_setup_systems()

	var defaults: Dictionary = SaveData.create_default()

	var original: Dictionary = (
		GameState.capture_economy_progress(defaults)
	)

	var restored: bool = (
		GameState.restore_economy_progress(defaults)
	)

	assert(restored)

	# Test 1: New game initialization.
	_session = _create_session()

	var error: Error = _session.start_session(
		_upgrade,
		_employee,
		_test_path
	)

	assert(error == OK)
	assert(_session.is_active())
	assert(SaveManager.has_save(_test_path))

	# Reputation is attached after SaveSession has migrated and restored its
	# authoritative schema-v7 snapshot. A review must request an important save.
	_reputation_satisfaction = CustomerSatisfactionSystem.new()
	add_child(_reputation_satisfaction)
	_reputation_system = RestaurantReputationSystem.new()
	add_child(_reputation_system)
	assert(_reputation_system.setup(_reputation_satisfaction))
	assert(_session.attach_restaurant_reputation_system(_reputation_system) == OK)
	assert(_session.has_restaurant_reputation_system())
	_reputation_satisfaction.satisfaction_calculated.emit({
		"session_id": "save-session-reputation-test",
		"order_id": 1,
		"customer_id": 1,
		"score": 88,
		"rating": "good"
	})
	await get_tree().process_frame
	await get_tree().process_frame
	var reputation_disk_result: Dictionary = SaveManager.load_game(_test_path)
	assert(reputation_disk_result["error"] == OK)
	var persisted_reputation: Variant = reputation_disk_result["data"].get(
		"restaurant_reputation"
	)
	assert(typeof(persisted_reputation) == TYPE_DICTIONARY)
	assert(int(persisted_reputation.get("total_reviews", -1)) == 1)

	var persisted_scores: Variant = persisted_reputation.get("recent_scores")
	assert(typeof(persisted_scores) == TYPE_ARRAY)
	assert(persisted_scores.size() == 1)
	print(
		"[DEBUG] Persisted reputation score: %s (%s)" % [
			var_to_str(persisted_scores[0]),
			type_string(typeof(persisted_scores[0]))
		]
	)
	# JSON may materialize an integral score as either int or float. Validate
	# its numeric value instead of requiring identical Variant element types.
	assert(SaveData.is_valid_json_integer(persisted_scores[0], 88, 88))
	print("[PASS] Restaurant reputation changes are persisted by SaveSession")

	print("[PASS] New game initialization")

	# Test 2: Generate progression.
	var progression: Dictionary = (
		SaveData.create_default()
	)

	var target_level: int = mini(
		4,
		_upgrade.production_data.max_level
	)

	var employee_id: String = str(
		_employee.employee_data.employee_id
	)

	progression["upgrades"]["production_equipment"] = (
		target_level
	)

	progression["employees"]["hired_ids"] = [
		employee_id
	]
	progression["employees"]["employee_progress"] = {
		employee_id: {"total_experience": 0}
	}

	restored = _upgrade.restore_upgrade_progress(
		progression
	)

	assert(restored)

	restored = _employee.restore_employee_progress(
		progression
	)

	assert(restored)

	GameState.add_money(150000)

	var captured: Dictionary = (
		_session.capture_progress()
	)

	assert(SaveData.is_valid(captured))

	assert(captured["economy"]["money"] == 150000)

	assert(
		captured["upgrades"]["production_equipment"]
		== target_level
	)

	assert(
		captured["employees"]["hired_ids"]
		== [employee_id]
	)

	print("[PASS] Complete progression capture")

	# Test 3: Explicit session save.
	error = _session.save_now()

	assert(error == OK)

	var loaded: Dictionary = (
		SaveManager.load_game(_test_path)
	)

	assert(loaded["error"] == OK)

	assert(
		int(loaded["data"]["economy"]["money"])
		== 150000
	)

	print("[PASS] Complete session save")

	# Test 4: Deferred important event save.
	GameState.add_money(5000)

	# Simulate a completed gameplay event.
	_upgrade.upgrade_purchased.emit(target_level)
	_employee.employee_hired.emit()

	# Further state changes before the deferred save.
	GameState.add_money(5000)

	await get_tree().process_frame
	await get_tree().process_frame

	loaded = SaveManager.load_game(_test_path)

	assert(loaded["error"] == OK)

	assert(
		int(loaded["data"]["economy"]["money"])
		== 160000
	)

	print("[PASS] Deferred important event save")

	# Stop the original session.
	_session.queue_free()

	await get_tree().process_frame

	# Test 5: Simulate a fresh game session.
	restored = GameState.restore_economy_progress(
		defaults
	)

	assert(restored)

	restored = _upgrade.restore_upgrade_progress(
		defaults
	)

	assert(restored)

	restored = _employee.restore_employee_progress(
		defaults
	)

	assert(restored)

	assert(GameState.get_money() == 0)
	assert(_upgrade.get_production_level() == 1)
	assert(not _employee.is_hired())

	print("[PASS] Fresh runtime simulation")

	# Test 6: Automatic startup load.
	_session = _create_session(0.2)

	error = _session.start_session(
		_upgrade,
		_employee,
		_test_path
	)

	assert(error == OK)
	assert(GameState.get_money() == 160000)
	assert(GameState.get_total_earnings() == 160000)

	assert(
		_upgrade.get_production_level()
		== target_level
	)

	assert(_employee.is_hired())
	assert(_employee.is_auto_cooking_unlocked())

	var restored_satisfaction: CustomerSatisfactionSystem = CustomerSatisfactionSystem.new()
	add_child(restored_satisfaction)
	var restored_reputation: RestaurantReputationSystem = RestaurantReputationSystem.new()
	add_child(restored_reputation)
	assert(restored_reputation.setup(restored_satisfaction))
	assert(_session.attach_restaurant_reputation_system(restored_reputation) == OK)
	assert(restored_reputation.get_total_reviews() == 1)
	assert(restored_reputation.get_reputation_score() == 88)
	assert(restored_reputation.get_reputation_tier() == "good")
	print("[PASS] Restaurant reputation is restored by a fresh SaveSession")

	print("[PASS] Automatic startup restoration")

	# Test 7: Periodic autosave.
	GameState.add_money(5000)

	await get_tree().create_timer(0.7).timeout

	loaded = SaveManager.load_game(_test_path)

	assert(loaded["error"] == OK)

	assert(
		int(loaded["data"]["economy"]["money"])
		== 165000
	)

	print("[PASS] Periodic autosave")

	# Test 8: Backup availability.
	assert(
		FileAccess.file_exists(_test_path + ".bak")
	)

	print("[PASS] Backup availability")

	_session.queue_free()

	await get_tree().process_frame


	# Test 9: Corrupted save protection.
	var corrupt_text: String = "{invalid json"

	var file := FileAccess.open(
		_test_path,
		FileAccess.WRITE
	)

	assert(file != null)

	var written: bool = file.store_string(
		corrupt_text
	)

	file.close()

	assert(written)

	# Make the backup invalid as well.
	file = FileAccess.open(
		_test_path + ".bak",
		FileAccess.WRITE
	)

	assert(file != null)

	written = file.store_string(corrupt_text)

	file.close()

	assert(written)

	_session = _create_session()

	error = _session.start_session(
		_upgrade,
		_employee,
		_test_path
	)

	assert(error != OK)
	assert(not _session.is_active())

	error = _session.save_now()

	assert(error != OK)

	assert(
		FileAccess.get_file_as_string(_test_path)
		== corrupt_text
	)

	assert(GameState.get_money() == 165000)

	print("[PASS] Failed load protection")

	_session.queue_free()

	await get_tree().process_frame

	# Test 10: Orphan backup protection.
	error = DirAccess.remove_absolute(
		ProjectSettings.globalize_path(_test_path)
	)

	assert(error == OK)

	_session = _create_session()

	error = _session.start_session(
		_upgrade,
		_employee,
		_test_path
	)

	assert(error != OK)
	assert(not _session.is_active())

	assert(not SaveManager.has_save(_test_path))

	assert(
		FileAccess.file_exists(_test_path + ".bak")
	)

	print("[PASS] Unrecoverable orphan backup protection")

	_session.queue_free()

	await get_tree().process_frame

	# Test 11: Invalid gameplay progression.
	_cleanup_test_files()

	var invalid: Dictionary = defaults.duplicate(true)

	invalid["economy"]["money"] = 999999

	invalid["employees"]["hired_ids"] = [
		"unknown_employee"
	]
	invalid["employees"]["employee_progress"] = {
		"unknown_employee": {"total_experience": 0}
	}

	error = SaveManager.save_game(
		invalid,
		_test_path
	)

	assert(error == OK)

	_session = _create_session()

	error = _session.start_session(
		_upgrade,
		_employee,
		_test_path
	)

	assert(error != OK)
	assert(not _session.is_active())

	assert(GameState.get_money() == 165000)

	assert(
		_upgrade.get_production_level()
		== target_level
	)

	assert(_employee.is_hired())

	print("[PASS] Gameplay validation before restoration")

	_session.queue_free()

	await get_tree().process_frame

	# Test 12: Cleanup and runtime restoration.
	_cleanup_test_files()

	restored = GameState.restore_economy_progress(
		original
	)

	assert(restored)

	assert(not FileAccess.file_exists(_test_path))

	assert(
		not FileAccess.file_exists(_test_path + ".bak")
	)

	assert(
		not FileAccess.file_exists(_test_path + ".tmp")
	)

	print("[PASS] Isolated session cleanup")

	if is_instance_valid(_reputation_system):
		_reputation_system.queue_free()
	if is_instance_valid(_reputation_satisfaction):
		_reputation_satisfaction.queue_free()
	print("[SUCCESS] All SaveSession tests passed!")


func _setup_systems() -> void:
	var customer: CustomerSystem = (
		CUSTOMER_SCENE.instantiate()
		as CustomerSystem
	)

	add_child(customer)

	_cooking = CookingSystem.new()
	_cooking.customer_system = customer

	add_child(_cooking)

	_upgrade = UpgradeSystem.new()
	_upgrade.cooking_system = _cooking
	_upgrade.production_data = PRODUCTION_DATA

	add_child(_upgrade)

	_employee = EmployeeSystem.new()
	_employee.employee_data = EMPLOYEE_DATA

	add_child(_employee)


func _create_session(
	interval: float = 30.0
) -> SaveSession:

	var session := SaveSession.new()

	session.autosave_interval = interval

	add_child(session)

	return session


func _cleanup_test_files() -> void:
	var paths: Array[String] = [
		_test_path,
		_test_path + ".tmp",
		_test_path + ".bak"
	]

	for path in paths:
		if FileAccess.file_exists(path):
			var error: Error = (
				DirAccess.remove_absolute(
					ProjectSettings.globalize_path(path)
				)
			)

			assert(error == OK)
