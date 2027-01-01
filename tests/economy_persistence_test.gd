
extends Node

var _test_path: String

var _balance_notifications: Array[int] = []

var _observed_earnings: int = 0
var _observed_level: int = 0


func _ready() -> void:
	_test_path = "user://economy_test_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]

	# Preserve the original runtime state.
	var original: Dictionary = (
		GameState.capture_economy_progress(
			SaveData.create_default()
		)
	)

	assert(not original.is_empty())

	# Test 1: Restore default progression.
	var defaults: Dictionary = SaveData.create_default()

	var restored: bool = (
		GameState.restore_economy_progress(defaults)
	)

	assert(restored)
	assert(GameState.get_money() == 0)
	assert(GameState.get_total_earnings() == 0)
	assert(GameState.get_warung_level() == 1)

	print("[PASS] Default economy restoration")

	# Test 2: Generate real economy progression.
	GameState.add_money(475000)

	var spent: bool = GameState.spend_money(225000)

	assert(spent)
	assert(GameState.get_money() == 250000)
	assert(GameState.get_total_earnings() == 475000)

	print("[PASS] Economy progression generated")

	# Test 3: Capture current runtime values.
	var snapshot: Dictionary = (
		GameState.capture_economy_progress(defaults)
	)

	assert(SaveData.is_valid(snapshot))

	assert(
		snapshot["economy"]["money"] == 250000
	)

	assert(
		snapshot["economy"]["total_earnings"] == 475000
	)

	assert(snapshot["business"]["level"] == 1)

	print("[PASS] Economy snapshot capture")

	# Test 4: Preserve unrelated save data.
	var extended: Dictionary = (
		SaveData.create_default()
	)

	extended["upgrades"]["production_equipment"] = 4
	extended["employees"]["hired_ids"] = ["mas_joko"]
	extended["employees"]["employee_progress"] = {"mas_joko": {"total_experience": 0}}

	extended["furniture"]["custom_extension"] = {
		"legacy_label": "wooden_table"
	}

	var captured: Dictionary = (
		GameState.capture_economy_progress(extended)
	)

	assert(
		captured["upgrades"]["production_equipment"] == 4
	)

	assert(
		captured["employees"]["hired_ids"]
		== ["mas_joko"]
	)

	assert(
		captured["furniture"]["custom_extension"]["legacy_label"]
		== "wooden_table"
	)
	assert(captured["furniture"]["placements"].is_empty())

	assert(extended["economy"]["money"] == 0)

	print("[PASS] Independent and extensible snapshot")

	# Prepare business progression.
	snapshot["business"]["level"] = 2

	# Test 5: Save actual economy progression.
	var save_error: Error = SaveManager.save_game(
		snapshot,
		_test_path
	)

	assert(save_error == OK)
	assert(SaveManager.has_save(_test_path))

	print("[PASS] Economy file saved")

	# Test 6: Simulate fresh runtime state.
	restored = GameState.restore_economy_progress(
		defaults
	)

	assert(restored)
	assert(GameState.get_money() == 0)
	assert(GameState.get_total_earnings() == 0)

	print("[PASS] Fresh runtime simulation")

	# Test 7: Read the saved progression.
	var loaded: Dictionary = (
		SaveManager.load_game(_test_path)
	)

	assert(loaded["error"] == OK)

	print("[PASS] Economy file loaded")

	# Listen for UI balance notifications.
	GameState.money_changed.connect(
		_on_money_changed
	)

	# Test 8: Restore saved values.
	restored = GameState.restore_economy_progress(
		loaded["data"]
	)

	assert(restored)

	assert(GameState.get_money() == 250000)

	assert(
		GameState.get_total_earnings() == 475000
	)

	assert(GameState.get_warung_level() == 2)

	print("[PASS] Saved economy and business restored")

	# Test 9: Validate synchronized notification.
	assert(_balance_notifications.size() == 1)
	assert(_balance_notifications[0] == 250000)

	assert(_observed_earnings == 475000)
	assert(_observed_level == 2)

	print("[PASS] Synchronized balance notification")

	# Test 10: Restore repeatedly without duplication.
	restored = GameState.restore_economy_progress(
		loaded["data"]
	)

	assert(restored)
	assert(GameState.get_money() == 250000)
	assert(GameState.get_total_earnings() == 475000)

	assert(_balance_notifications.size() == 1)

	print("[PASS] Duplicate restoration prevention")

	# Test 11: Invalid data must not alter progression.
	var invalid: Dictionary = (
		snapshot.duplicate(true)
	)

	invalid["economy"]["money"] = 999999
	invalid["economy"]["total_earnings"] = -1

	restored = GameState.restore_economy_progress(
		invalid
	)

	assert(not restored)

	assert(GameState.get_money() == 250000)
	assert(GameState.get_total_earnings() == 475000)
	assert(GameState.get_warung_level() == 2)

	assert(_balance_notifications.size() == 1)

	print("[PASS] Invalid restoration protection")

	# Test 12: Resume normal economy operations.
	GameState.add_money(5000)

	assert(GameState.get_money() == 255000)

	assert(
		GameState.get_total_earnings() == 480000
	)

	spent = GameState.spend_money(25000)

	assert(spent)
	assert(GameState.get_money() == 230000)
	assert(GameState.get_total_earnings() == 480000)

	print("[PASS] Economy operations after restoration")

	# Disconnect test listeners.
	GameState.money_changed.disconnect(
		_on_money_changed
	)

	# Test 13: Restore original runtime state.
	restored = GameState.restore_economy_progress(
		original
	)

	assert(restored)

	assert(
		GameState.get_money()
		== original["economy"]["money"]
	)

	assert(
		GameState.get_total_earnings()
		== original["economy"]["total_earnings"]
	)

	assert(
		GameState.get_warung_level()
		== original["business"]["level"]
	)

	print("[PASS] Original runtime state restored")

	# Test 14: Clean isolated test files.
	_cleanup_test_files()

	assert(not FileAccess.file_exists(_test_path))

	assert(
		not FileAccess.file_exists(_test_path + ".tmp")
	)

	assert(
		not FileAccess.file_exists(_test_path + ".bak")
	)

	print("[PASS] Isolated test storage cleanup")

	print(
		"[SUCCESS] All EconomyPersistence tests passed!"
	)


func _on_money_changed(new_balance: int) -> void:
	_balance_notifications.append(new_balance)

	_observed_earnings = (
		GameState.get_total_earnings()
	)

	_observed_level = GameState.get_warung_level()


func _cleanup_test_files() -> void:
	var paths: Array[String] = [
		_test_path,
		_test_path + ".tmp",
		_test_path + ".bak"
	]

	for path in paths:
		if FileAccess.file_exists(path):
			var error: Error = DirAccess.remove_absolute(
				ProjectSettings.globalize_path(path)
			)

			assert(error == OK)
