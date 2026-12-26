
class_name SaveManager
extends RefCounted

# Storage configuration
const SAVE_PATH: String = "user://save_game.json"
const TEMP_SUFFIX: String = ".tmp"
const BACKUP_SUFFIX: String = ".bak"


# Public storage queries
static func has_save(path: String = SAVE_PATH) -> bool:
	return FileAccess.file_exists(path)


static func get_save_location() -> String:
	return ProjectSettings.globalize_path(SAVE_PATH)


# Save operation
static func save_game(
	data: Dictionary,
	path: String = SAVE_PATH,
	preserve_timestamp: bool = false
) -> Error:

	# Reject invalid data before touching any file. Keep the validator's
	# concrete reason in the log so a failed bootstrap save is diagnosable.
	var input_validation_error: String = SaveData.validate(data)
	if not input_validation_error.is_empty():
		push_error(
			"[SAVE][MANAGER][INPUT] Rejected save data: "
			+ input_validation_error
		)
		return ERR_INVALID_DATA

	var temp_path: String = path + TEMP_SUFFIX
	var backup_path: String = path + BACKUP_SUFFIX

	var absolute_path: String = (
		ProjectSettings.globalize_path(path)
	)

	var absolute_temp: String = (
		ProjectSettings.globalize_path(temp_path)
	)

	var absolute_backup: String = (
		ProjectSettings.globalize_path(backup_path)
	)

	# Protect existing save data.
	var existing_save: bool = has_save(path)

	if existing_save:
		var current: Dictionary = load_game(path)

		if current["error"] != OK:
			push_error(
				"[SAVE][MANAGER][EXISTING] Existing save could not be loaded: "
				+ str(current.get("message", "Unknown load error."))
			)
			return current["error"]

	elif (
		FileAccess.file_exists(backup_path)
		or FileAccess.file_exists(temp_path)
	):
		# Interrupted save requires recovery.
		return ERR_FILE_CORRUPT

	# Create an independent snapshot.
	var snapshot: Dictionary = data.duplicate(true)

	if not preserve_timestamp:
		snapshot["saved_at_unix"] = int(
			Time.get_unix_time_from_system()
		)

	var snapshot_validation_error: String = SaveData.validate(snapshot)
	if not snapshot_validation_error.is_empty():
		push_error(
			"[SAVE][MANAGER][SNAPSHOT] Rejected copied save snapshot: "
			+ snapshot_validation_error
		)
		return ERR_INVALID_DATA

	# Serialize with full numeric precision.
	var json_text: String = JSON.stringify(
		snapshot,
		"\t",
		true,
		true
	)

	# Write temporary save.
	var file := FileAccess.open(
		temp_path,
		FileAccess.WRITE
	)

	if file == null:
		return FileAccess.get_open_error()

	var written: bool = file.store_string(json_text)

	file.flush()

	var write_error: Error = file.get_error()

	file.close()

	if not written:
		return ERR_FILE_CANT_WRITE

	if write_error != OK:
		return write_error

	# Verify the temporary file.
	var verification: Dictionary = load_game(temp_path)

	if verification["error"] != OK:
		push_error(
			"[SAVE][MANAGER][VERIFY] Temporary save failed to reload: "
			+ str(verification.get("message", "Unknown verification error."))
		)
		return verification["error"]

	# Ensure the complete file was written.
	if FileAccess.get_file_as_string(temp_path) != json_text:
		push_error(
			"[SAVE][MANAGER][VERIFY] Temporary save content differs from the serialized snapshot."
		)
		return ERR_FILE_CORRUPT

	# Preserve the previous valid save.
	if existing_save:
		var backup_error: Error = (
			DirAccess.copy_absolute(
				absolute_path,
				absolute_backup
			)
		)

		if backup_error != OK:
			return backup_error

		var backup_check: Dictionary = (
			load_game(backup_path)
		)

		if backup_check["error"] != OK:
			return backup_check["error"]

	# Promote the verified temporary file.
	var replace_error: Error = (
		DirAccess.rename_absolute(
			absolute_temp,
			absolute_path
		)
	)

	if replace_error != OK:
		return replace_error

	return OK



# Load operation
static func load_game(
	path: String = SAVE_PATH
) -> Dictionary:

	if not FileAccess.file_exists(path):
		return _make_result(
			ERR_FILE_NOT_FOUND,
			{},
			"Save file not found."
		)

	var file := FileAccess.open(
		path,
		FileAccess.READ
	)

	if file == null:
		return _make_result(
			FileAccess.get_open_error(),
			{},
			"Unable to open save file."
		)

	var json_text: String = file.get_as_text()

	file.close()

	# Parse JSON.
	var parser := JSON.new()

	var parse_error: Error = parser.parse(json_text)

	if parse_error != OK:
		return _make_result(
			ERR_FILE_CORRUPT,
			{},
			"Invalid JSON: " + parser.get_error_message()
		)

	# Migrate supported legacy saves before exposing progression.
	# SaveData.migrate returns an independent, validated snapshot.
	var migration: Dictionary = SaveData.migrate(parser.data)

	if migration["error"] != OK:
		return _make_result(
			migration["error"],
			{},
			str(migration["message"])
		)

	var snapshot: Dictionary = migration["data"]
	var message: String = "Save loaded successfully."

	if migration.get("migrated", false):
		message = (
			"Legacy save migrated in memory. "
			+ "The current schema will be written on the next save."
		)

	return _make_result(
		OK,
		snapshot,
		message
	)


# Standard operation result
static func _make_result(
	error: Error,
	data: Dictionary,
	message: String
) -> Dictionary:

	return {
		"error": error,
		"data": data,
		"message": message
	}


# Refresh the backup after an important transaction.
# The primary save remains authoritative.
static func refresh_backup(
	path: String = SAVE_PATH
) -> Error:

	var primary: Dictionary = load_game(path)

	if primary["error"] != OK:
		return primary["error"]

	var backup_path: String = (
		path + BACKUP_SUFFIX
	)

	var staging_path: String = (
		backup_path + ".refresh.tmp"
	)

	var copy_error: Error = DirAccess.copy_absolute(
		ProjectSettings.globalize_path(path),
		ProjectSettings.globalize_path(staging_path)
	)

	if copy_error != OK:
		return copy_error

	var verified: Dictionary = load_game(
		staging_path
	)

	if verified["error"] != OK:
		return verified["error"]

	var primary_hash: String = (
		FileAccess.get_sha256(path)
	)

	var staging_hash: String = (
		FileAccess.get_sha256(staging_path)
	)

	if (
		primary_hash.is_empty()
		or primary_hash != staging_hash
	):
		return ERR_FILE_CORRUPT

	return DirAccess.rename_absolute(
		ProjectSettings.globalize_path(staging_path),
		ProjectSettings.globalize_path(backup_path)
	)
