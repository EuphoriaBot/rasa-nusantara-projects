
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

# Runtime state
var _save_path: String = SaveManager.SAVE_PATH
var _base_snapshot: Dictionary = {}

var _started: bool = false
var _active: bool = false
var _important_save_queued: bool = false

var _last_error: Error = OK
var _autosave_timer: Timer


# Public queries
func is_active() -> bool:
	return _active



func start_session(
	upgrade_system: UpgradeSystem,
	employee_system: EmployeeSystem,
	path: String = SaveManager.SAVE_PATH
) -> Error:

	if _started:
		return ERR_ALREADY_IN_USE

	_started = true

	if (
		upgrade_system == null
		or employee_system == null
	):
		return ERR_UNCONFIGURED

	_upgrade_system = upgrade_system
	_employee_system = employee_system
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


# Progress restoration
func _restore_progress(
	snapshot: Dictionary
) -> bool:

	if not SaveData.is_valid(snapshot):
		return false

	# Validate every gameplay section before restoring.
	if not _upgrade_system.can_restore_upgrade_progress(
		snapshot
	):
		return false

	if not _employee_system.can_restore_employee_progress(
		snapshot
	):
		return false

	# Restore progression without purchase transactions.
	if not _upgrade_system.restore_upgrade_progress(
		snapshot
	):
		return false

	if not _employee_system.restore_employee_progress(
		snapshot
	):
		return false

	# Restore economy after progression is ready.
	if not GameState.restore_economy_progress(snapshot):
		return false

	return true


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
		return {}

	snapshot = _upgrade_system.capture_upgrade_progress(
		snapshot
	)

	if snapshot.is_empty():
		return {}

	snapshot = _employee_system.capture_employee_progress(
		snapshot
	)

	if not SaveData.is_valid(snapshot):
		return {}

	return snapshot


# Save operation
func save_now() -> Error:
	if not _active:
		return ERR_UNCONFIGURED

	_important_save_queued = false

	var snapshot: Dictionary = capture_progress()

	if snapshot.is_empty():
		return _report_save_error(ERR_INVALID_DATA)

	var save_error: Error = SaveManager.save_game(
		snapshot,
		_save_path
	)

	if save_error != OK:
		return _report_save_error(save_error)

	_base_snapshot = snapshot.duplicate(true)
	_last_error = OK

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
	_upgrade_system.upgrade_purchased.connect(
		_on_upgrade_purchased
	)

	_employee_system.employee_hired.connect(
		_on_employee_hired
	)


func _on_upgrade_purchased(
	_new_level: int
) -> void:

	_queue_important_save()


func _on_employee_hired() -> void:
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


func _can_restore_progress(
	snapshot: Dictionary
) -> bool:

	if not SaveData.is_valid(snapshot):
		return false

	if not _upgrade_system.can_restore_upgrade_progress(
		snapshot
	):
		return false

	if not _employee_system.can_restore_employee_progress(
		snapshot
	):
		return false

	return true
