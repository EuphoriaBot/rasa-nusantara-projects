
extends Node

var _test_directory: String


func _ready() -> void:
	_test_directory = "user://recovery_test_%s_%s" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]

	var error: Error = DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(_test_directory)
	)

	assert(error == OK)

	var path: String
	var result: Dictionary

	# Test 1: No existing save.
	path = _test_directory.path_join("missing.json")

	result = SaveRecovery.load_or_recover(path)

	assert(result["error"] == ERR_FILE_NOT_FOUND)

	print("[PASS] New game detection")

	# Test 2: Valid primary is authoritative.
	path = _test_directory.path_join("primary.json")

	_write_snapshot(path, 500000)
	_write_snapshot(path + ".bak", 475000)
	_write_snapshot(path + ".tmp", 510000)

	result = SaveRecovery.load_or_recover(path)

	assert(result["error"] == OK)
	assert(result["source"] == "primary")
	assert(not result["recovered"])
	assert(_get_money(result) == 500000)

	print("[PASS] Primary save priority")

	# Test 3: Corrupted primary recovery.
	_write_text(path, "{invalid json")

	var backup_hash: String = (
		FileAccess.get_sha256(path + ".bak")
	)

	result = SaveRecovery.load_or_recover(path)

	assert(result["error"] == OK)
	assert(result["recovered"])
	assert(result["source"] == "backup")
	assert(_get_money(result) == 475000)

	assert(
		_get_money(SaveManager.load_game(path))
		== 475000
	)

	print("[PASS] Corrupted primary recovery")

	# Test 4: Original data preservation.
	var archived: String = result["archived_path"]

	assert(FileAccess.file_exists(archived))

	assert(
		FileAccess.get_file_as_string(archived)
		== "{invalid json"
	)

	assert(
		FileAccess.get_sha256(path + ".bak")
		== backup_hash
	)

	assert(
		not FileAccess.file_exists(
			path + ".recover.tmp"
		)
	)

	print("[PASS] Corrupted file and backup preservation")

	# Test 5: Missing primary recovery.
	path = _test_directory.path_join("orphan.json")

	_write_snapshot(path + ".bak", 225000)

	result = SaveRecovery.load_or_recover(path)

	assert(result["error"] == OK)
	assert(result["source"] == "backup")
	assert(_get_money(result) == 225000)
	assert(FileAccess.file_exists(path))

	print("[PASS] Missing primary recovery")

	# Test 6: Temporary save recovery.
	path = _test_directory.path_join("temporary.json")

	_write_text(path, "{corrupt")
	_write_text(path + ".bak", "{}")
	_write_snapshot(path + ".tmp", 375000)

	result = SaveRecovery.load_or_recover(path)

	assert(result["error"] == OK)
	assert(result["source"] == "temporary")
	assert(_get_money(result) == 375000)

	assert(
		FileAccess.file_exists(path + ".tmp")
	)

	print("[PASS] Interrupted save recovery")

	# Test 7: No valid recovery candidate.
	path = _test_directory.path_join("invalid.json")

	_write_text(path, "{broken")
	_write_text(path + ".bak", "{}")
	_write_text(path + ".tmp", "[]")

	result = SaveRecovery.load_or_recover(path)

	assert(result["error"] == ERR_FILE_CORRUPT)

	assert(
		FileAccess.get_file_as_string(path)
		== "{broken"
	)

	assert(
		FileAccess.get_file_as_string(path + ".bak")
		== "{}"
	)

	assert(
		FileAccess.get_file_as_string(path + ".tmp")
		== "[]"
	)

	print("[PASS] Unrecoverable save protection")

	# Test 8: Unsupported version protection.
	path = _test_directory.path_join("future.json")

	var future: Dictionary = _make_snapshot(900000)

	future["schema_version"] = (
		SaveData.SCHEMA_VERSION + 1
	)

	_write_text(path, JSON.stringify(future))
	_write_snapshot(path + ".bak", 100000)

	var future_hash: String = (
		FileAccess.get_sha256(path)
	)

	result = SaveRecovery.load_or_recover(path)

	assert(result["error"] == ERR_FILE_UNRECOGNIZED)

	assert(
		FileAccess.get_sha256(path)
		== future_hash
	)

	print("[PASS] Unsupported version protection")

	# Test 9: Gameplay validation.
	path = _test_directory.path_join("gameplay.json")

	var invalid: Dictionary = _make_snapshot(600000)

	invalid["upgrades"]["production_equipment"] = 999

	_write_text(path, JSON.stringify(invalid))
	_write_snapshot(path + ".bak", 550000)

	result = SaveRecovery.load_or_recover(
		path,
		_validate_gameplay
	)

	assert(result["error"] == OK)
	assert(result["source"] == "backup")
	assert(_get_money(result) == 550000)

	print("[PASS] Gameplay-compatible recovery")

	# Test 10: Preserve unsupported fallback.
	path = _test_directory.path_join("future_backup.json")

	_write_text(
		path + ".bak",
		JSON.stringify(future)
	)

	_write_snapshot(path + ".tmp", 300000)

	result = SaveRecovery.load_or_recover(path)

	assert(result["error"] == ERR_FILE_UNRECOGNIZED)
	assert(not FileAccess.file_exists(path))

	print("[PASS] Unsupported fallback protection")

	# Test 11: Timestamp and continued saving.
	path = _test_directory.path_join("resume.json")

	_write_snapshot(path + ".tmp", 250000)

	result = SaveRecovery.load_or_recover(path)

	assert(result["error"] == OK)

	assert(
		int(result["data"]["saved_at_unix"])
		== 1796450000
	)

	var updated: Dictionary = result["data"]

	updated["economy"]["money"] = 300000

	updated["economy"]["total_earnings"] = 300000

	error = SaveManager.save_game(
		updated,
		path
	)

	assert(error == OK)

	result = SaveRecovery.load_or_recover(path)

	assert(result["error"] == OK)
	assert(result["source"] == "primary")
	assert(_get_money(result) == 300000)

	print("[PASS] Recovery timestamp and continued saving")

	# Test 12: Test storage cleanup.
	_cleanup()

	assert(
		not DirAccess.dir_exists_absolute(
			ProjectSettings.globalize_path(_test_directory)
		)
	)

	print("[PASS] Isolated recovery storage cleanup")

	print("[SUCCESS] All SaveRecovery tests passed!")


func _make_snapshot(money: int) -> Dictionary:
	var snapshot: Dictionary = SaveData.create_default()

	snapshot["economy"]["money"] = money
	snapshot["economy"]["total_earnings"] = money
	snapshot["saved_at_unix"] = 1796450000

	return snapshot


func _write_snapshot(
	path: String,
	money: int
) -> void:

	_write_text(
		path,
		JSON.stringify(_make_snapshot(money))
	)


func _write_text(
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

	var error: Error = file.get_error()

	file.close()

	assert(written)
	assert(error == OK)


func _get_money(result: Dictionary) -> int:
	return int(result["data"]["economy"]["money"])


func _validate_gameplay(
	snapshot: Dictionary
) -> bool:

	return (
		int(
			snapshot["upgrades"]["production_equipment"]
		) <= 10
	)


func _cleanup() -> void:
	var absolute: String = (
		ProjectSettings.globalize_path(_test_directory)
	)

	for filename in DirAccess.get_files_at(absolute):
		var error: Error = DirAccess.remove_absolute(
			absolute.path_join(filename)
		)

		assert(error == OK)

	var directory_error: Error = (
		DirAccess.remove_absolute(absolute)
	)

	assert(directory_error == OK)
