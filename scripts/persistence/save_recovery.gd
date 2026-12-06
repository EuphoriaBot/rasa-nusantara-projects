
class_name SaveRecovery
extends RefCounted


# Load the primary save or recover a valid fallback.
static func load_or_recover(
	path: String = SaveManager.SAVE_PATH,
	validator: Callable = Callable()
) -> Dictionary:

	var primary: Dictionary = _inspect(
		path,
		validator
	)

	# A valid primary save is authoritative.
	if primary["error"] == OK:
		primary["source"] = "primary"
		primary["recovered"] = false

		return primary

	# Do not overwrite unsupported saves or
	# files that cannot be accessed safely.
	if not _can_attempt_recovery(primary["error"]):
		return primary

	var backup_path: String = path + ".bak"
	var temp_path: String = path + ".tmp"

	var backup: Dictionary = _inspect(
		backup_path,
		validator
	)

	var temporary: Dictionary = _inspect(
		temp_path,
		validator
	)

	# Protect incompatible fallback data.
	for candidate in [backup, temporary]:
		if not _can_attempt_recovery(
			candidate["error"]
		) and candidate["error"] != OK:
			return candidate

	# Prefer the previous committed save.
	if backup["error"] == OK:
		return _recover_from(
			backup_path,
			path,
			"backup",
			validator
		)

	# Recover an interrupted save if necessary.
	if temporary["error"] == OK:
		return _recover_from(
			temp_path,
			path,
			"temporary",
			validator
		)

	# New game: no existing save artifacts.
	if (
		primary["error"] == ERR_FILE_NOT_FOUND
		and backup["error"] == ERR_FILE_NOT_FOUND
		and temporary["error"] == ERR_FILE_NOT_FOUND
	):
		return _failure(
			ERR_FILE_NOT_FOUND,
			"No existing save data."
		)

	# Existing data must never be reset automatically.
	return _failure(
		ERR_FILE_CORRUPT,
		"No valid recovery candidate found."
	)


# Validate storage and gameplay compatibility.
static func _inspect(
	path: String,
	validator: Callable
) -> Dictionary:

	var result: Dictionary = SaveManager.load_game(path)

	if result["error"] != OK:
		return result

	if not validator.is_null():

		if not validator.is_valid():
			return _failure(
				ERR_INVALID_PARAMETER,
				"Invalid gameplay validator."
			)

		if validator.call(result["data"]) != true:
			return _failure(
				ERR_INVALID_DATA,
				"Invalid gameplay progression."
			)

	return result


static func _can_attempt_recovery(
	error: int
) -> bool:

	return (
		error == ERR_FILE_NOT_FOUND
		or error == ERR_FILE_CORRUPT
		or error == ERR_INVALID_DATA
	)


# Recover without modifying the original fallback.
static func _recover_from(
	source_path: String,
	target_path: String,
	source_name: String,
	validator: Callable
) -> Dictionary:

	var staging_path: String = (
		target_path + ".recover.tmp"
	)

	var error: Error = _copy_file(
		source_path,
		staging_path
	)

	if error != OK:
		return _failure(
			error,
			"Unable to stage recovery data."
		)

	# Verify the staged data.
	var verified: Dictionary = _inspect(
		staging_path,
		validator
	)

	if verified["error"] != OK:
		_remove_staging(staging_path)

		return verified

	var archived_path: String = ""

	# Preserve the damaged primary save.
	if FileAccess.file_exists(target_path):
		archived_path = (
			target_path + ".corrupt.%s.%s" % [
				OS.get_process_id(),
				Time.get_ticks_usec()
			]
		)

		error = _copy_file(
			target_path,
			archived_path
		)

		if error != OK:
			_remove_staging(staging_path)

			return _failure(
				error,
				"Unable to archive damaged save."
			)

	# Promote the verified recovery file.
	error = DirAccess.rename_absolute(
		ProjectSettings.globalize_path(staging_path),
		ProjectSettings.globalize_path(target_path)
	)

	if error != OK:
		_remove_staging(staging_path)

		return _failure(
			error,
			"Unable to promote recovered save."
		)

	# Verify the restored primary save.
	var restored: Dictionary = _inspect(
		target_path,
		validator
	)

	if restored["error"] != OK:
		return restored

	restored["source"] = source_name
	restored["recovered"] = true
	restored["archived_path"] = archived_path

	restored["message"] = (
		"Progression recovered from " + source_name
	)

	return restored


static func _copy_file(
	source: String,
	target: String
) -> Error:

	var error: Error = DirAccess.copy_absolute(
		ProjectSettings.globalize_path(source),
		ProjectSettings.globalize_path(target)
	)

	if error != OK:
		return error

	var source_hash: String = (
		FileAccess.get_sha256(source)
	)

	var target_hash: String = (
		FileAccess.get_sha256(target)
	)

	if (
		source_hash.is_empty()
		or source_hash != target_hash
	):
		return ERR_FILE_CORRUPT

	return OK


static func _remove_staging(path: String) -> void:
	if not FileAccess.file_exists(path):
		return

	var error: Error = DirAccess.remove_absolute(
		ProjectSettings.globalize_path(path)
	)

	if error != OK:
		push_warning(
			"Unable to remove recovery staging file."
		)


static func _failure(
	error: Error,
	message: String
) -> Dictionary:

	return {
		"error": error,
		"data": {},
		"message": message,
		"source": "",
		"recovered": false,
		"archived_path": ""
	}
