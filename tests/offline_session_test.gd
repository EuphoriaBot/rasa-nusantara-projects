
extends Node

# Resources
const CUSTOMER_SCENE = preload(
	"res://scenes/customers/customer_system.tscn"
)

const PRODUCTION_DATA = preload(
	"res://data/upgrades/production_equipment.tres"
)

const EMPLOYEE_DATA = preload(
	"res://data/employees/mas_joko.tres"
)

# Test configuration
const STARTING_MONEY: int = 75000
const STARTING_EARNINGS: int = 100000
const OFFLINE_SECONDS: int = 7200

var _test_directory: String
var _save_path: String


func _ready() -> void:
	# Preserve the original runtime economy.
	var original_economy: Dictionary = (
		GameState.capture_economy_progress(
			SaveData.create_default()
		)
	)

	_setup_test_storage()

	# Test 1: Create an isolated historical save.
	var seed: Dictionary = _make_seed(true)

	var error: Error = SaveManager.save_game(
		seed,
		_save_path,
		true
	)

	assert(error == OK)

	var stored: Dictionary = SaveManager.load_game(
		_save_path
	)

	assert(stored["error"] == OK)

	assert(
		stored["data"]["saved_at_unix"]
		== seed["saved_at_unix"]
	)

	print("[PASS] Historical save initialization")

	# Test 2: Start session and stage an offline reward.
	var fixture: Dictionary = _create_session(
		_save_path
	)

	assert(fixture["error"] == OK)

	var session: SaveSession = fixture["session"]

	assert(session.is_active())
	assert(session.has_pending_offline_reward())

	var pending: Dictionary = (
		session.get_pending_offline_reward()
	)

	var expected_reward: int = pending["earnings"]

	assert(expected_reward > 0)
	assert(pending["completed_orders"] > 0)

	assert(GameState.get_money() == STARTING_MONEY)

	print("[PASS] Automatic offline reward staging")

	# Test 3: Verify pending reward on disk.
	stored = SaveManager.load_game(_save_path)

	assert(stored["error"] == OK)

	var persisted: Dictionary = (
		OfflineRewardPersistence.read(
			stored["data"]
		)
	)

	assert(persisted["error"] == OK)

	assert(
		persisted["pending"]["earnings"]
		== expected_reward
	)

	assert(
		stored["data"]["economy"]["money"]
		== STARTING_MONEY
	)

	print("[PASS] Pending reward disk persistence")

	# Test 4: Preserve pending reward during saving.
	GameState.add_money(25000)

	error = session.save_now()

	assert(error == OK)

	stored = SaveManager.load_game(_save_path)

	assert(stored["error"] == OK)

	persisted = OfflineRewardPersistence.read(
		stored["data"]
	)

	assert(
		persisted["pending"]["earnings"]
		== expected_reward
	)

	assert(
		stored["data"]["economy"]["money"]
		== 100000
	)

	assert(
		stored["data"]["economy"]["total_earnings"]
		== 125000
	)

	print("[PASS] Pending reward autosave integration")

	# Test 5: Timestamp consistency.
	var captured: Dictionary = (
		session.capture_progress()
	)

	assert(
		captured["saved_at_unix"]
		== stored["data"]["saved_at_unix"]
	)

	print("[PASS] Save timestamp synchronization")

	# Test 6: Simulate restarting before claiming.
	_close_fixture(fixture)

	fixture = _create_session(_save_path)

	assert(fixture["error"] == OK)

	session = fixture["session"]

	assert(session.has_pending_offline_reward())

	pending = session.get_pending_offline_reward()

	assert(pending["earnings"] == expected_reward)
	assert(GameState.get_money() == 100000)

	print("[PASS] Pending reward survives restart")

	# Test 7: Simulate a real storage write failure.
	# A directory at the temporary file path prevents
	# SaveManager from opening it as a writable file.
	var blocked_path: String = (
		_save_path + SaveManager.TEMP_SUFFIX
	)

	error = DirAccess.make_dir_absolute(
		ProjectSettings.globalize_path(blocked_path)
	)

	assert(error == OK)

	error = session.try_claim_offline_reward()

	assert(error != OK)
	assert(session.has_pending_offline_reward())
	assert(GameState.get_money() == 100000)

	assert(
		GameState.get_total_earnings()
		== 125000
	)

	stored = SaveManager.load_game(_save_path)

	assert(stored["error"] == OK)

	persisted = OfflineRewardPersistence.read(
		stored["data"]
	)

	assert(
		persisted["pending"]["earnings"]
		== expected_reward
	)

	assert(
		stored["data"]["economy"]["money"]
		== 100000
	)

	error = DirAccess.remove_absolute(
		ProjectSettings.globalize_path(blocked_path)
	)

	assert(error == OK)

	print("[PASS] Failed disk transaction protection")

	# Test 8: Retry the real claim.
	error = session.try_claim_offline_reward()

	assert(error == OK)
	assert(not session.has_pending_offline_reward())

	var expected_money: int = (
		100000 + expected_reward
	)

	var expected_earnings: int = (
		125000 + expected_reward
	)

	assert(GameState.get_money() == expected_money)

	assert(
		GameState.get_total_earnings()
		== expected_earnings
	)

	print("[PASS] Successful atomic offline claim")

	# Test 9: Verify the committed primary snapshot.
	stored = SaveManager.load_game(_save_path)

	assert(stored["error"] == OK)

	persisted = OfflineRewardPersistence.read(
		stored["data"]
	)

	assert(persisted["error"] == OK)
	assert(persisted["pending"].is_empty())

	assert(
		stored["data"]["economy"]["money"]
		== expected_money
	)

	assert(
		stored["data"]["economy"]["total_earnings"]
		== expected_earnings
	)

	print("[PASS] Atomic transaction disk consistency")

	# Test 10: Duplicate claim prevention.
	for _attempt in range(10):
		error = session.try_claim_offline_reward()

		assert(error == ERR_UNAVAILABLE)

	assert(GameState.get_money() == expected_money)

	print("[PASS] Duplicate session claim prevention")

	# Test 11: Verify the post-claim backup checkpoint.
	var backup: Dictionary = SaveManager.load_game(
		_save_path + SaveManager.BACKUP_SUFFIX
	)

	assert(backup["error"] == OK)

	var backup_reward: Dictionary = (
		OfflineRewardPersistence.read(
			backup["data"]
		)
	)

	assert(backup_reward["error"] == OK)
	assert(backup_reward["pending"].is_empty())

	assert(
		backup["data"]["economy"]["money"]
		== expected_money
	)

	print("[PASS] Post-claim backup checkpoint")

	# Test 12: Restart without offline processing.
	# The same committed reward must not reappear.
	_close_fixture(fixture)

	fixture = _create_session(
		_save_path,
		false
	)

	assert(fixture["error"] == OK)

	session = fixture["session"]

	assert(not session.has_pending_offline_reward())
	assert(GameState.get_money() == expected_money)

	error = session.try_claim_offline_reward()

	assert(error == ERR_UNAVAILABLE)

	print("[PASS] Restart duplicate claim prevention")

	# Test 13: Recover a corrupted primary save.
	_close_fixture(fixture)

	var corrupted_file := FileAccess.open(
		_save_path,
		FileAccess.WRITE
	)

	assert(corrupted_file != null)

	var written: bool = corrupted_file.store_string(
		"{invalid_json"
	)

	corrupted_file.close()

	assert(written)

	fixture = _create_session(_save_path)

	assert(fixture["error"] == OK)

	session = fixture["session"]

	assert(session.is_active())
	assert(not session.has_pending_offline_reward())
	assert(GameState.get_money() == expected_money)

	error = session.try_claim_offline_reward()

	assert(error == ERR_UNAVAILABLE)

	print("[PASS] Post-claim backup recovery")

	# Test 14: Player without employee automation.
	_close_fixture(fixture)

	var manual_path: String = (
		_test_directory.path_join("manual_save.json")
	)

	seed = _make_seed(false)

	error = SaveManager.save_game(
		seed,
		manual_path,
		true
	)

	assert(error == OK)

	fixture = _create_session(manual_path)

	assert(fixture["error"] == OK)

	session = fixture["session"]

	assert(not session.has_pending_offline_reward())
	assert(GameState.get_money() == STARTING_MONEY)

	stored = SaveManager.load_game(manual_path)

	assert(stored["error"] == OK)

	persisted = OfflineRewardPersistence.read(
		stored["data"]
	)

	assert(persisted["error"] == OK)
	assert(persisted["pending"].is_empty())

	assert(
		persisted["accounted_until_unix"]
		>= int(seed["saved_at_unix"])
	)

	print("[PASS] No employee reward prevention")

	# Test 15: Restore runtime economy and cleanup.
	_close_fixture(fixture)

	var restored: bool = (
		GameState.restore_economy_progress(
			original_economy
		)
	)

	assert(restored)

	assert(
		GameState.get_money()
		== original_economy["economy"]["money"]
	)

	assert(
		GameState.get_total_earnings()
		== original_economy["economy"]["total_earnings"]
	)

	_cleanup_test_storage()

	print("[PASS] Isolated session storage cleanup")

	print(
		"[SUCCESS] All OfflineSession tests passed!"
	)


# Create unique test storage.
func _setup_test_storage() -> void:
	_test_directory = (
		"user://offline_session_test_%s_%s" % [
			OS.get_process_id(),
			Time.get_ticks_usec()
		]
	)

	var error: Error = (
		DirAccess.make_dir_recursive_absolute(
			ProjectSettings.globalize_path(
				_test_directory
			)
		)
	)

	assert(error == OK)

	_save_path = _test_directory.path_join(
		"save_game.json"
	)


# Create a historical gameplay snapshot.
func _make_seed(
	has_employee: bool
) -> Dictionary:

	var snapshot: Dictionary = (
		SaveData.create_default()
	)

	snapshot["economy"]["money"] = STARTING_MONEY

	snapshot["economy"]["total_earnings"] = (
		STARTING_EARNINGS
	)

	snapshot["saved_at_unix"] = (
		int(Time.get_unix_time_from_system())
		- OFFLINE_SECONDS
	)

	if has_employee:
		snapshot["employees"]["hired_ids"] = [
			str(EMPLOYEE_DATA.employee_id)
		]
		snapshot["employees"]["employee_progress"] = {
			str(EMPLOYEE_DATA.employee_id): {"total_experience": 0}
		}

	return snapshot


# Create fresh gameplay systems for each session.
func _create_session(
	path: String,
	enable_offline: bool = true
) -> Dictionary:

	var root := Node.new()

	add_child(root)

	var customer: CustomerSystem = (
		CUSTOMER_SCENE.instantiate()
		as CustomerSystem
	)

	root.add_child(customer)

	var cooking := CookingSystem.new()

	cooking.customer_system = customer

	root.add_child(cooking)

	var upgrade := UpgradeSystem.new()

	upgrade.cooking_system = cooking
	upgrade.production_data = PRODUCTION_DATA

	root.add_child(upgrade)

	var employee := EmployeeSystem.new()

	employee.employee_data = EMPLOYEE_DATA

	root.add_child(employee)

	var session := SaveSession.new()

	session.autosave_interval = 3600.0

	root.add_child(session)

	var error: Error

	if enable_offline:
		error = session.start_session(
			upgrade,
			employee,
			path,
			cooking
		)
	else:
		error = session.start_session(
			upgrade,
			employee,
			path
		)

	return {
		"root": root,
		"session": session,
		"error": error
	}


func _close_fixture(fixture: Dictionary) -> void:
	var root: Node = fixture["root"]

	root.free()


# Remove only the isolated test directory.
func _cleanup_test_storage() -> void:
	var absolute_directory: String = (
		ProjectSettings.globalize_path(
			_test_directory
		)
	)

	for file_name in DirAccess.get_files_at(
		absolute_directory
	):
		var error: Error = DirAccess.remove_absolute(
			absolute_directory.path_join(file_name)
		)

		assert(error == OK)

	var remove_error: Error = (
		DirAccess.remove_absolute(
			absolute_directory
		)
	)

	assert(remove_error == OK)
