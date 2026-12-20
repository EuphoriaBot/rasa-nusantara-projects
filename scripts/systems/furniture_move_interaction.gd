class_name FurnitureMoveInteraction
extends Node2D

signal setup_rejected(reason: String)
signal move_started(placement_id: String, furniture_id: String)
signal preview_changed(preview_state: Dictionary)
signal move_completed(placement_id: String, furniture_id: String, new_cell: Vector2i)
signal move_cancelled(placement_id: String)
signal move_failed(placement_id: String, reason: String)

const VALID_FILL: Color = Color(0.18, 0.78, 0.43, 0.30)
const VALID_OUTLINE: Color = Color(0.58, 1.0, 0.70, 0.95)
const INVALID_FILL: Color = Color(0.91, 0.25, 0.20, 0.28)
const INVALID_OUTLINE: Color = Color(1.0, 0.58, 0.48, 0.98)
const GRID_COLOR: Color = Color(1.0, 1.0, 1.0, 0.45)

var _controller: FurnitureGameplayController
var _placement_system: FurniturePlacementSystem
var _layout_system: RestaurantLayoutSystem
var _occupancy_system: RestaurantLayoutOccupancySystem
var _tracking_exclusion_control: Control

var _active: bool = false
var _input_enabled: bool = true
var _tracking_enabled: bool = true
var _target_locked: bool = false
var _touch_tracking: bool = false
var _placement_id: String = ""
var _furniture_id: String = ""
var _footprint: Vector2i = Vector2i.ZERO
var _base_footprint: Vector2i = Vector2i.ZERO
var _can_rotate: bool = false
var _rotation_degrees: int = 0
var _target_cell: Vector2i = Vector2i(-1, -1)
var _is_valid: bool = false
var _reason: String = ""
var _preview_rect: Rect2 = Rect2()
var _last_world_position: Vector2 = Vector2.ZERO
var _has_world_position: bool = false


func setup(
	controller: FurnitureGameplayController,
	placement_system: FurniturePlacementSystem,
	layout_system: RestaurantLayoutSystem,
	occupancy_system: RestaurantLayoutOccupancySystem
) -> bool:
	if is_initialized():
		return false
	if (
		controller == null
		or placement_system == null
		or layout_system == null
		or occupancy_system == null
	):
		return _reject_setup("Furniture move interaction dependencies cannot be null.")
	if (
		not controller.is_initialized()
		or not placement_system.is_initialized()
		or not layout_system.is_initialized()
		or not occupancy_system.is_initialized()
	):
		return _reject_setup("Furniture move interaction dependencies are not ready.")
	if (
		not controller.has_method("get_placement_details")
		or not controller.has_method("get_furniture_details")
		or not controller.has_method("transform_placement")
	):
		return _reject_setup("Gameplay controller lacks placement movement APIs.")
	if (
		not layout_system.has_method("world_to_cell")
		or not layout_system.has_method("cell_to_world")
		or not layout_system.has_method("get_cell_size")
		or not layout_system.has_method("is_cell_in_bounds")
		or not layout_system.has_method("is_cell_in_buildable_zone")
		or not layout_system.has_method("is_cell_reserved")
	):
		return _reject_setup("Restaurant layout lacks grid helpers.")
	if (
		not occupancy_system.has_method("can_move_with_footprint")
		or not occupancy_system.has_method("get_occupant_at_cell")
	):
		return _reject_setup("Restaurant occupancy lacks movement validation.")

	_controller = controller
	_placement_system = placement_system
	_layout_system = layout_system
	_occupancy_system = occupancy_system
	z_index = 110
	visible = false
	set_process(false)
	return true


func is_initialized() -> bool:
	return (
		is_instance_valid(_controller)
		and is_instance_valid(_placement_system)
		and is_instance_valid(_layout_system)
		and is_instance_valid(_occupancy_system)
	)


func is_active() -> bool:
	return _active


func is_input_enabled() -> bool:
	return _input_enabled


func get_state() -> Dictionary:
	return {
		"is_active": _active,
		"input_enabled": _input_enabled,
		"tracking_enabled": _tracking_enabled,
		"target_locked": _target_locked,
		"placement_id": _placement_id,
		"furniture_id": _furniture_id,
		"rotation_degrees": _rotation_degrees,
		"target_cell": _target_cell,
		"footprint_cells": _footprint,
		"can_rotate": _can_rotate,
		"is_valid": _is_valid,
		"reason": _reason
	}


func begin_move(placement_id: String) -> bool:
	if not is_initialized() or _active:
		return false
	var placement: Dictionary = _controller.get_placement_details(placement_id)
	if placement.is_empty():
		return _reject_move(placement_id, "unknown_placement_id")
	if not _layout_system.is_furniture_placement_enabled():
		return _reject_move(placement_id, "furniture_placement_disabled")

	var footprint: Vector2i = placement.get("footprint_cells", Vector2i.ZERO)
	if footprint.x <= 0 or footprint.y <= 0:
		return _reject_move(placement_id, "invalid_furniture_footprint")
	var furniture_id: String = str(placement.get("furniture_id", ""))
	var furniture_details: Dictionary = _controller.get_furniture_details(furniture_id)
	if furniture_details.is_empty():
		return _reject_move(placement_id, "unknown_furniture_id")
	var base_footprint: Vector2i = furniture_details.get(
		"footprint_cells",
		Vector2i.ZERO
	)
	if base_footprint.x <= 0 or base_footprint.y <= 0:
		return _reject_move(placement_id, "invalid_furniture_footprint")

	_placement_id = placement_id
	_furniture_id = furniture_id
	_footprint = footprint
	_base_footprint = base_footprint
	_can_rotate = bool(furniture_details.get("can_rotate", false))
	_rotation_degrees = int(placement.get("rotation_degrees", 0))
	_target_cell = placement.get("top_left_cell", Vector2i(-1, -1))
	_active = true
	_input_enabled = true
	_is_valid = false
	_target_locked = false
	_touch_tracking = false
	_reason = "move_preview_position_not_set"
	_has_world_position = false
	visible = true

	var current_cell: Vector2i = _target_cell
	if current_cell.x >= 0 and current_cell.y >= 0:
		update_preview_from_world_position(_layout_system.cell_to_world(current_cell))
	move_started.emit(_placement_id, _furniture_id)
	return true


func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled
	if _active:
		preview_changed.emit(get_state())


func set_tracking_enabled(enabled: bool) -> void:
	if _tracking_enabled == enabled:
		return
	_tracking_enabled = enabled
	if _active:
		# Pointer tracking is event-driven. The next unhandled mouse-motion
		# event from the world updates the preview; UI-consumed events do not.
		preview_changed.emit(get_state())


func set_tracking_exclusion_control(control: Control) -> bool:
	if control == null or not is_instance_valid(control):
		return false
	_tracking_exclusion_control = control
	return true


func is_viewport_position_over_tracking_exclusion(viewport_position: Vector2) -> bool:
	return _is_viewport_position_over_tracking_exclusion(viewport_position)


func _is_viewport_position_over_tracking_exclusion(viewport_position: Vector2) -> bool:
	if not is_instance_valid(_tracking_exclusion_control):
		return false
	if not _tracking_exclusion_control.is_visible_in_tree():
		return false

	var control_transform: Transform2D = (
		_tracking_exclusion_control.get_global_transform_with_canvas()
	)
	if absf(control_transform.determinant()) <= 0.0001:
		return false

	var local_position: Vector2 = control_transform.affine_inverse() * viewport_position
	var local_rect := Rect2(Vector2.ZERO, _tracking_exclusion_control.size)
	return local_rect.has_point(local_position)


func update_preview_from_viewport_position(viewport_position: Vector2) -> bool:
	if not _tracking_enabled or _target_locked:
		return false
	return _update_preview_from_viewport_position_unlocked(viewport_position)


func _update_preview_from_viewport_position_unlocked(viewport_position: Vector2) -> bool:
	if not is_initialized() or not _active or not _input_enabled:
		return false
	# A pointer over the toolbar is UI input, not a requested world-grid position.
	# Preserve the last validated target until the player chooses another world cell.
	if _is_viewport_position_over_tracking_exclusion(viewport_position):
		return false
	return update_preview_from_world_position(_screen_to_world(viewport_position))


func update_preview_from_world_position(world_position: Vector2) -> bool:
	if not is_initialized() or not _active:
		return false
	if not is_finite(world_position.x) or not is_finite(world_position.y):
		return false

	_last_world_position = world_position
	_has_world_position = true
	_target_cell = _layout_system.world_to_cell(world_position)
	_reason = _get_move_validation_reason(_target_cell)
	_is_valid = _reason.is_empty()
	_update_preview_transform(world_position)
	queue_redraw()
	preview_changed.emit(get_state())
	return _is_valid


func confirm_move() -> bool:
	if not is_initialized() or not _active:
		return false
	if not _input_enabled:
		return _reject_move(_placement_id, "furniture_move_input_blocked")
	if not _is_valid:
		return _reject_move(_placement_id, _reason)

	var placement_id: String = _placement_id
	var furniture_id: String = _furniture_id
	var target_cell: Vector2i = _target_cell
	var target_rotation: int = _rotation_degrees
	if not _controller.transform_placement(
		placement_id,
		target_cell,
		target_rotation
	):
		var reason: String = _controller.get_last_action_error()
		if reason.is_empty():
			reason = "furniture_move_rejected"
		return _reject_move(placement_id, reason)

	_reset_state()
	move_completed.emit(placement_id, furniture_id, target_cell)
	return true


func cancel_move() -> void:
	if not _active:
		return
	var placement_id: String = _placement_id
	_reset_state()
	move_cancelled.emit(placement_id)


func rotate_moving(clockwise: bool = true) -> bool:
	if not is_initialized() or not _active or not _input_enabled:
		return false
	if not _can_rotate:
		return _reject_move(_placement_id, "furniture_rotation_not_supported")

	var next_rotation: int = posmod(
		_rotation_degrees + (90 if clockwise else -90),
		360
	)
	var next_footprint: Vector2i = (
		Vector2i(_base_footprint.y, _base_footprint.x)
		if next_rotation in [90, 270]
		else _base_footprint
	)
	if next_footprint.x <= 0 or next_footprint.y <= 0:
		return _reject_move(_placement_id, "invalid_furniture_footprint")

	_rotation_degrees = next_rotation
	_footprint = next_footprint
	var pointer_world_position: Vector2 = (
		_last_world_position
		if _has_world_position
		else _layout_system.cell_to_world(_target_cell)
	)
	update_preview_from_world_position(pointer_world_position)
	return true




func _unhandled_input(event: InputEvent) -> void:
	if not _active or not _input_enabled:
		return

	# Mouse motion previews a destination until the player selects a grid cell.
	# Once selected, the target remains locked while the pointer moves to toolbar UI.
	if event is InputEventMouseMotion:
		if not _tracking_enabled or _target_locked:
			return
		var mouse_event: InputEventMouseMotion = event as InputEventMouseMotion
		update_preview_from_viewport_position(mouse_event.position)
		return

	# Left-click on the restaurant explicitly selects/locks the current destination.
	# A second world click can select a different cell before confirming in the toolbar.
	if event is InputEventMouseButton:
		var mouse_button_event: InputEventMouseButton = event as InputEventMouseButton
		if (
			mouse_button_event.button_index == MOUSE_BUTTON_LEFT
			and mouse_button_event.pressed
		):
			if _is_viewport_position_over_tracking_exclusion(mouse_button_event.position):
				return
			var target_is_valid: bool = _update_preview_from_viewport_position_unlocked(
				mouse_button_event.position
			)
			_target_locked = target_is_valid
			preview_changed.emit(get_state())
			get_viewport().set_input_as_handled()
			return

	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_R:
				rotate_moving(true)
				get_viewport().set_input_as_handled()
				return
			if key_event.keycode == KEY_Q:
				rotate_moving(false)
				get_viewport().set_input_as_handled()
				return
			if key_event.keycode == KEY_ESCAPE:
				cancel_move()
				get_viewport().set_input_as_handled()
				return

	if event is InputEventScreenTouch:
		var touch_event: InputEventScreenTouch = event as InputEventScreenTouch
		if touch_event.pressed:
			if not _tracking_enabled:
				return
			_touch_tracking = true
			_target_locked = false
			_update_preview_from_viewport_position_unlocked(touch_event.position)
			get_viewport().set_input_as_handled()
		else:
			_touch_tracking = false
			_target_locked = _is_valid
			preview_changed.emit(get_state())
			get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenDrag:
		if not _tracking_enabled or not _touch_tracking:
			return
		var drag_event: InputEventScreenDrag = event as InputEventScreenDrag
		_update_preview_from_viewport_position_unlocked(drag_event.position)
		get_viewport().set_input_as_handled()
		return


func _draw() -> void:
	if not _active or _footprint.x <= 0 or _footprint.y <= 0:
		return
	var fill: Color = VALID_FILL if _is_valid else INVALID_FILL
	var outline: Color = VALID_OUTLINE if _is_valid else INVALID_OUTLINE
	draw_rect(_preview_rect, fill, true)
	draw_rect(_preview_rect, outline, false, 0.075)

	for column in range(1, _footprint.x):
		var x: float = float(column) - 0.5
		draw_line(
			Vector2(x, _preview_rect.position.y),
			Vector2(x, _preview_rect.end.y),
			GRID_COLOR,
			0.035
		)
	for row in range(1, _footprint.y):
		var y: float = float(row) - 0.5
		draw_line(
			Vector2(_preview_rect.position.x, y),
			Vector2(_preview_rect.end.x, y),
			GRID_COLOR,
			0.035
		)
	if not _is_valid:
		draw_line(
			_preview_rect.position + Vector2(0.15, 0.15),
			_preview_rect.end - Vector2(0.15, 0.15),
			outline,
			0.08
		)
		draw_line(
			Vector2(_preview_rect.end.x - 0.15, _preview_rect.position.y + 0.15),
			Vector2(_preview_rect.position.x + 0.15, _preview_rect.end.y - 0.15),
			outline,
			0.08
		)


func _get_move_validation_reason(cell: Vector2i) -> String:
	if not _layout_system.is_furniture_placement_enabled():
		return "furniture_placement_disabled"
	if cell.x < 0 or cell.y < 0:
		return "footprint_outside_layout"

	var details: Dictionary = _controller.get_furniture_details(_furniture_id)
	if details.is_empty():
		return "unknown_furniture_id"
	if not bool(details.get("is_unlocked", false)):
		return "furniture_locked_at_current_business_level"

	for y in range(cell.y, cell.y + _footprint.y):
		for x in range(cell.x, cell.x + _footprint.x):
			var target: Vector2i = Vector2i(x, y)
			if not _layout_system.is_cell_in_bounds(target):
				return "footprint_outside_layout"
			if not _layout_system.is_cell_in_buildable_zone(target):
				return "footprint_not_in_buildable_area"
			if _layout_system.is_cell_reserved(target):
				return "footprint_overlaps_reserved_area"
			var occupant_id: String = _occupancy_system.get_occupant_at_cell(target)
			if not occupant_id.is_empty() and occupant_id != _placement_id:
				return "footprint_overlaps_existing_furniture"

	if not _occupancy_system.can_move_with_footprint(
		_placement_id,
		cell,
		_footprint
	):
		return "footprint_overlaps_existing_furniture"
	return ""


func _update_preview_transform(pointer_world_position: Vector2) -> void:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	var anchor_cell: Vector2i = _target_cell
	if not _layout_system.is_cell_in_bounds(anchor_cell):
		anchor_cell = Vector2i(
			clampi(anchor_cell.x, 0, maxi(0, dimensions.x - 1)),
			clampi(anchor_cell.y, 0, maxi(0, dimensions.y - 1))
		)
		if not _has_world_position:
			return

	var origin: Vector2
	if _layout_system.is_cell_in_bounds(_target_cell):
		origin = _layout_system.cell_to_world(_target_cell)
	else:
		origin = pointer_world_position

	var axis_x: Vector2 = _get_world_cell_axis(anchor_cell, Vector2i.RIGHT)
	var axis_y: Vector2 = _get_world_cell_axis(anchor_cell, Vector2i.DOWN)
	if axis_x.length_squared() <= 0.0001 or axis_y.length_squared() <= 0.0001:
		return
	global_transform = Transform2D(axis_x, axis_y, origin)
	_preview_rect = Rect2(Vector2(-0.5, -0.5), Vector2(_footprint))


func _get_world_cell_axis(cell: Vector2i, direction: Vector2i) -> Vector2:
	var next_cell: Vector2i = cell + direction
	if _layout_system.is_cell_in_bounds(next_cell):
		return (
			_layout_system.cell_to_world(next_cell)
			- _layout_system.cell_to_world(cell)
		)
	var previous_cell: Vector2i = cell - direction
	if _layout_system.is_cell_in_bounds(previous_cell):
		return (
			_layout_system.cell_to_world(cell)
			- _layout_system.cell_to_world(previous_cell)
		)
	var cell_size: Vector2i = _layout_system.get_cell_size()
	return Vector2(
		float(cell_size.x) if direction.x != 0 else 0.0,
		float(cell_size.y) if direction.y != 0 else 0.0
	)


func _screen_to_world(screen_position: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_position


func _reject_move(placement_id: String, reason: String) -> bool:
	move_failed.emit(placement_id, reason)
	return false


func _reset_state() -> void:
	_active = false
	_input_enabled = false
	_target_locked = false
	_touch_tracking = false
	_placement_id = ""
	_furniture_id = ""
	_footprint = Vector2i.ZERO
	_base_footprint = Vector2i.ZERO
	_can_rotate = false
	_rotation_degrees = 0
	_target_cell = Vector2i(-1, -1)
	_is_valid = false
	_reason = ""
	_preview_rect = Rect2()
	_has_world_position = false
	set_process(false)
	visible = false
	queue_redraw()


func _reject_setup(reason: String) -> bool:
	setup_rejected.emit(reason)
	return false
