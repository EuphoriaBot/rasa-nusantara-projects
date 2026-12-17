class_name FurniturePlacementInteraction
extends Node

signal setup_rejected(reason: String)
signal interaction_started(furniture_id: String)
signal interaction_cancelled(furniture_id: String, reason: String)
signal rotation_changed(furniture_id: String, rotation_degrees: int)
signal placement_committed(
	placement_id: String,
	furniture_id: String,
	remaining_owned_count: int
)
signal placement_failed(furniture_id: String, reason: String)

const REASON_NOT_INITIALIZED: String = "placement_interaction_not_initialized"
const REASON_NOT_ACTIVE: String = "placement_interaction_not_active"
const REASON_INVALID_DEPENDENCIES: String = "invalid_placement_interaction_dependencies"
const REASON_CANCELLED_BY_PLAYER: String = "cancelled_by_player"
const REASON_STOCK_EXHAUSTED: String = "owned_furniture_stock_exhausted"
const REASON_INVALID_PREVIEW: String = "placement_preview_invalid"

var _placement_system: FurniturePlacementSystem
var _preview: FurniturePlacementPreview
var _initialized: bool = false
var _interaction_active: bool = false
var _input_enabled: bool = true
var _preview_tracking_requested: bool = true
var _touch_input_active: bool = false
var _last_failure_reason: String = ""
var _last_selection_rejection_reason: String = ""


func setup(
	placement_system: FurniturePlacementSystem,
	preview: FurniturePlacementPreview
) -> bool:
	if _initialized:
		return _reject_setup("Furniture placement interaction is already initialized.")
	if placement_system == null or preview == null:
		return _reject_setup("Placement system and preview cannot be null.")
	if not placement_system.is_initialized() or not preview.is_initialized():
		return _reject_setup("Placement system and preview must be initialized first.")
	if not placement_system.has_signal("selection_changed"):
		return _reject_setup("Placement system lacks selection_changed signal.")
	if not placement_system.has_signal("selection_rejected"):
		return _reject_setup("Placement system lacks selection_rejected signal.")
	if not placement_system.has_method("select_furniture"):
		return _reject_setup("Placement system lacks furniture selection.")
	if not placement_system.has_method("place_selected"):
		return _reject_setup("Placement system lacks placement confirmation.")
	if not placement_system.has_method("rotate_selected"):
		return _reject_setup("Placement system lacks furniture rotation.")
	if not placement_system.has_method("clear_selection"):
		return _reject_setup("Placement system lacks selection cancellation.")
	if not preview.has_method("set_mouse_tracking_enabled"):
		return _reject_setup("Placement preview lacks mouse tracking control.")
	if not preview.has_method("update_preview_from_world_position"):
		return _reject_setup("Placement preview lacks world-position updates.")
	if not preview.has_method("clear_preview"):
		return _reject_setup("Placement preview lacks visual clearing.")

	_placement_system = placement_system
	_preview = preview
	_placement_system.selection_changed.connect(_on_selection_changed)
	_placement_system.selection_rejected.connect(_on_selection_rejected)
	_initialized = true

	if _placement_system.has_selection():
		_activate_interaction(_placement_system.get_selected_furniture_id())
	return true


func is_initialized() -> bool:
	return (
		_initialized
		and is_instance_valid(_placement_system)
		and is_instance_valid(_preview)
	)


func begin_placement(furniture_id: String) -> bool:
	if not is_initialized():
		return _reject_action(furniture_id, REASON_NOT_INITIALIZED)
	_last_selection_rejection_reason = ""
	if not _placement_system.select_furniture(furniture_id):
		var reason: String = _get_selection_failure_reason(furniture_id)
		return _reject_action(furniture_id, reason)

	# selection_changed activates the interaction synchronously. Keep this
	# explicit fallback so the controller remains safe if signal timing changes.
	if not _interaction_active:
		_activate_interaction(furniture_id)
	return true


func confirm_placement() -> String:
	if not is_initialized():
		_reject_action("", REASON_NOT_INITIALIZED)
		return ""
	if not _interaction_active:
		_reject_action("", REASON_NOT_ACTIVE)
		return ""
	return _confirm_current_preview()


func confirm_placement_at_world_position(world_position: Vector2) -> String:
	if not is_initialized() or not _interaction_active:
		_reject_action(
			_placement_system.get_selected_furniture_id() if is_initialized() else "",
			REASON_NOT_ACTIVE
		)
		return ""
	# A false result can mean an invalid footprint, not a missing preview.
	# The placement system retains the precise validation reason.
	_preview.update_preview_from_world_position(world_position)
	return _confirm_current_preview()


func rotate_selected(clockwise: bool = true) -> bool:
	if not is_initialized() or not _interaction_active:
		return false
	if not _placement_system.rotate_selected(clockwise):
		return false

	rotation_changed.emit(
		_placement_system.get_selected_furniture_id(),
		_placement_system.get_selected_rotation_degrees()
	)
	return true


func cancel_placement(reason: String = REASON_CANCELLED_BY_PLAYER) -> void:
	if not is_initialized():
		return
	var furniture_id: String = _placement_system.get_selected_furniture_id()
	var was_active: bool = _interaction_active
	_interaction_active = false
	_preview.set_mouse_tracking_enabled(false)
	_preview_tracking_requested = true
	_touch_input_active = false
	_preview.clear_preview()
	if _placement_system.has_selection():
		_placement_system.clear_selection()
	if was_active:
		interaction_cancelled.emit(furniture_id, reason)


func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled
	if is_initialized() and _interaction_active:
		_preview.set_mouse_tracking_enabled(
			_input_enabled
			and _preview_tracking_requested
			and not _touch_input_active
		)


func set_preview_tracking_enabled(enabled: bool) -> void:
	_preview_tracking_requested = enabled
	if is_initialized() and _interaction_active:
		_preview.set_mouse_tracking_enabled(
			_input_enabled
			and _preview_tracking_requested
			and not _touch_input_active
		)


func is_input_enabled() -> bool:
	return _input_enabled


func is_interaction_active() -> bool:
	return is_initialized() and _interaction_active


func get_last_failure_reason() -> String:
	return _last_failure_reason


func get_interaction_state() -> Dictionary:
	if not is_initialized():
		return {
			"is_active": false,
			"input_enabled": _input_enabled,
			"furniture_id": "",
			"rotation_degrees": 0,
			"preview": {},
			"last_failure_reason": _last_failure_reason
		}
	return {
		"is_active": _interaction_active,
		"input_enabled": _input_enabled,
		"furniture_id": _placement_system.get_selected_furniture_id(),
		"rotation_degrees": _placement_system.get_selected_rotation_degrees(),
		"preview": _placement_system.get_preview_data(),
		"last_failure_reason": _last_failure_reason
	}


func _unhandled_input(event: InputEvent) -> void:
	if not is_initialized() or not _interaction_active or not _input_enabled:
		return

	if event is InputEventScreenDrag:
		_touch_input_active = true
		_preview.set_mouse_tracking_enabled(false)
		_preview.update_preview_from_world_position(
			_get_world_position_from_screen(event.position)
		)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenTouch:
		var touch_event: InputEventScreenTouch = event as InputEventScreenTouch
		if not touch_event.pressed:
			return
		_touch_input_active = true
		_preview.set_mouse_tracking_enabled(false)
		_preview.update_preview_from_world_position(
			_get_world_position_from_screen(touch_event.position)
		)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		_touch_input_active = false
		_preview.set_mouse_tracking_enabled(
			_input_enabled and _preview_tracking_requested
		)
		_preview.update_preview_from_world_position(
			_preview.get_global_mouse_position()
		)
		return

	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if not mouse_event.pressed:
			return
		match mouse_event.button_index:
			MOUSE_BUTTON_LEFT:
				_preview.update_preview_from_world_position(
					_preview.get_global_mouse_position()
				)
				confirm_placement()
				get_viewport().set_input_as_handled()
				return
			MOUSE_BUTTON_RIGHT:
				cancel_placement(REASON_CANCELLED_BY_PLAYER)
				get_viewport().set_input_as_handled()
				return

	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		match key_event.keycode:
			KEY_R:
				rotate_selected(true)
				get_viewport().set_input_as_handled()
			KEY_Q:
				rotate_selected(false)
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				cancel_placement(REASON_CANCELLED_BY_PLAYER)
				get_viewport().set_input_as_handled()


func _get_world_position_from_screen(screen_position: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_position


func _confirm_current_preview() -> String:
	var furniture_id: String = _placement_system.get_selected_furniture_id()
	if furniture_id.is_empty():
		_reject_action("", REASON_NOT_ACTIVE)
		return ""

	var placement_id: String = _placement_system.place_selected()
	if placement_id.is_empty():
		var preview_data: Dictionary = _placement_system.get_preview_data()
		var reason: String = str(preview_data.get("reason", REASON_INVALID_PREVIEW))
		if reason.is_empty():
			reason = REASON_INVALID_PREVIEW
		_reject_action(furniture_id, reason)
		return ""

	_last_failure_reason = ""
	var remaining_count: int = _placement_system.get_available_owned_count(furniture_id)
	placement_committed.emit(placement_id, furniture_id, remaining_count)

	if remaining_count <= 0:
		cancel_placement(REASON_STOCK_EXHAUSTED)
	elif _input_enabled and _preview_tracking_requested and not _touch_input_active:
		# The just-occupied footprint is re-evaluated so the next ghost cannot
		# appear valid on top of the furniture that was just placed. When the
		# pointer is over the toolbar, keep the last grid position until it exits.
		_preview.update_preview_from_world_position(
			_preview.get_global_mouse_position()
		)
	return placement_id


func _activate_interaction(furniture_id: String) -> void:
	if not is_initialized():
		return
	var was_active: bool = _interaction_active
	_interaction_active = true
	_preview_tracking_requested = true
	_touch_input_active = false
	_preview.set_mouse_tracking_enabled(_input_enabled)
	if not was_active:
		interaction_started.emit(furniture_id)


func _on_selection_changed(
	furniture_id: String,
	_rotation_degrees: int,
	_available_owned_count: int
) -> void:
	if not is_initialized():
		return
	if furniture_id.is_empty():
		_interaction_active = false
		_preview.set_mouse_tracking_enabled(false)
		_preview.clear_preview()
		return
	_activate_interaction(furniture_id)


func _get_selection_failure_reason(furniture_id: String) -> String:
	if not is_initialized():
		return REASON_NOT_INITIALIZED
	if not _last_selection_rejection_reason.is_empty():
		return _last_selection_rejection_reason
	var preview_data: Dictionary = _placement_system.get_preview_data()
	var reason: String = str(preview_data.get("reason", ""))
	if not reason.is_empty():
		return reason
	if _placement_system.get_available_owned_count(furniture_id) <= 0:
		return FurniturePlacementSystem.REASON_NO_OWNED_COPY
	return "furniture_selection_rejected"


func _on_selection_rejected(_furniture_id: String, reason: String) -> void:
	_last_selection_rejection_reason = reason


func _reject_action(furniture_id: String, reason: String) -> bool:
	_last_failure_reason = reason
	placement_failed.emit(furniture_id, reason)
	return false


func _reject_setup(reason: String) -> bool:
	setup_rejected.emit(reason)
	return false
