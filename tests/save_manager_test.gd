
extends Node

# Isolated test storage
var _test_path: String


func _ready() -> void:
	_test_path = "user://save_manager_test_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]

	var backup_path: String = _test_path + ".bak"
	var temp_path: String = _test_path + ".tmp"

	# Test 1: Missing save detection
	assert(not SaveManager.has_save(_test_path))

	print("[PASS] Missing save detection")

	# Test 2: Missing save load
	var missing: Dictionary = (
		SaveManager.load_game(_test_path)
	)

	assert(missing["error"] == ERR_FILE_NOT_FOUND)
	assert(missing["data"].is_empty())

	print("[PASS] Missing save load handling")

	# Prepare test progression.
	var data: Dictionary = SaveData.create_default()

	data["economy"]["money"] = 250000
	data["economy"]["total_earnings"] = 475000
	data["business"]["level"] = 2
	data["upgrades"]["production_equipment"] = 4
	data["employees"]["hired_ids"] = ["mas_joko"]
	data["employees"]["employee_progress"] = {"mas_joko": {"total_experience": 0}}

	# Test 3: Initial save creation
	var save_error: Error = SaveManager.save_game(
		data,
		_test_path
	)

	assert(save_error == OK)
	assert(SaveManager.has_save(_test_path))

	print("[PASS] Initial save creation")

	# Test 4: Independent snapshot
	assert(data["saved_at_unix"] == 0)

	print("[PASS] Original data preserved")

	# Test 5: Load saved progression
	var loaded: Dictionary = (
		SaveManager.load_game(_test_path)
	)

	assert(loaded["error"] == OK)

	var snapshot: Dictionary = loaded["data"]

	assert(int(snapshot["economy"]["money"]) == 250000)

	assert(
		int(snapshot["economy"]["total_earnings"])
		== 475000
	)

	assert(int(snapshot["business"]["level"]) == 2)

	assert(
		int(snapshot["upgrades"]["production_equipment"])
		== 4
	)

	assert(
		snapshot["employees"]["hired_ids"]
		== ["mas_joko"]
	)

	print("[PASS] Saved progression restored")

	# Test 6: Save timestamp
	assert(int(snapshot["saved_at_unix"]) > 0)

	print("[PASS] Save timestamp generated")

	# Test 7: Temporary file cleanup
	assert(not FileAccess.file_exists(temp_path))

	print("[PASS] Temporary file promotion")

	# Test 8: Update existing save
	data["economy"]["money"] = 500000
	data["economy"]["total_earnings"] = 725000

	save_error = SaveManager.save_game(
		data,
		_test_path
	)

	assert(save_error == OK)

	loaded = SaveManager.load_game(_test_path)

	assert(loaded["error"] == OK)
	assert(int(loaded["data"]["economy"]["money"]) == 500000)

	print("[PASS] Existing save update")

	# Test 9: Previous save backup
	assert(FileAccess.file_exists(backup_path))

	var backup: Dictionary = (
		SaveManager.load_game(backup_path)
	)

	assert(backup["error"] == OK)

	assert(
		int(backup["data"]["economy"]["money"])
		== 250000
	)

	print("[PASS] Previous save backup")

	# Test 10: Invalid save rejection
	var invalid: Dictionary = data.duplicate(true)

	invalid["economy"]["money"] = -1000

	save_error = SaveManager.save_game(
		invalid,
		_test_path
	)

	assert(save_error == ERR_INVALID_DATA)

	print("[PASS] Invalid save rejection")

	# Test 11: Existing progress protection
	loaded = SaveManager.load_game(_test_path)

	assert(loaded["error"] == OK)
	assert(int(loaded["data"]["economy"]["money"]) == 500000)

	print("[PASS] Existing progress protection")

	# Test 12: Corrupted file detection
	var corrupt_text: String = "{invalid json"

	_write_test_file(_test_path, corrupt_text)

	loaded = SaveManager.load_game(_test_path)

	assert(loaded["error"] == ERR_FILE_CORRUPT)

	print("[PASS] Corrupted JSON detection")

	# Test 13: Protect corrupted save from overwrite
	save_error = SaveManager.save_game(
		data,
		_test_path
	)

	assert(save_error != OK)

	assert(
		FileAccess.get_file_as_string(_test_path)
		== corrupt_text
	)

	backup = SaveManager.load_game(backup_path)

	assert(backup["error"] == OK)

	assert(
		int(backup["data"]["economy"]["money"])
		== 250000
	)

	print("[PASS] Corrupted save and backup protection")

	# Test 14: Invalid save structure detection
	_write_test_file(_test_path, "{}")

	loaded = SaveManager.load_game(_test_path)

	assert(loaded["error"] == ERR_INVALID_DATA)

	print("[PASS] Invalid save structure detection")

	# Test 15: Interrupted save protection
	var remove_error: Error = DirAccess.remove_absolute(
		ProjectSettings.globalize_path(_test_path)
	)

	assert(remove_error == OK)

	save_error = SaveManager.save_game(
		data,
		_test_path
	)

	assert(save_error != OK)
	assert(not SaveManager.has_save(_test_path))
	assert(FileAccess.file_exists(backup_path))

	print("[PASS] Interrupted save protection")

	# Test 16: Test file cleanup
	_cleanup_test_files()

	assert(not FileAccess.file_exists(_test_path))
	assert(not FileAccess.file_exists(temp_path))
	assert(not FileAccess.file_exists(backup_path))

	print("[PASS] Test storage cleanup")

	print("[SUCCESS] All SaveManager tests passed!")


func _write_test_file(
	path: String,
	content: String
) -> void:

	var file := FileAccess.open(
		path,
		FileAccess.WRITE
	)

	assert(file != null)

	var written: bool = file.store_string(content)

	file.flush()

	var write_error: Error = file.get_error()

	file.close()

	assert(written)
	assert(write_error == OK)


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
