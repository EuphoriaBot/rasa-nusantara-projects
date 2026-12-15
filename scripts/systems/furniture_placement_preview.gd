class_name FurniturePlacementPreview
extends Node2D

signal preview_visibility_changed(is_visible: bool)
signal preview_visual_updated(preview_state: Dictionary)

const VALID_FILL: Color = Color(0.18, 0.78, 0.43, 0.30)
const VALID_OUTLINE: Color = Color(0.58, 1.0, 0.70, 0.95)
const INVALID_FILL: Color = Color(0.91, 0.25, 0.20, 0.28)
const INVALID_OUTLINE: Color = Color(1.0, 0.58, 0.48, 0.98)
const INTERNAL_GRID_COLOR: Color = Color(1.0, 1.0, 1.0, 0.48)

var _placement_system: FurniturePlacementSystem
var _layout_system: RestaurantLayoutSystem
var _preview_visible: bool = false
var _mouse_tracking_enabled: bool = false
var _has_cursor_position: bool = false
var _manual_hidden: bool = false
var _last_world_cursor_position: Vector2 = Vector2.ZERO
var _preview_state: Dictionary = {}
var _preview_rect_local: Rect2 = Rect2()


func setup(
	placement_system: FurniturePlacementSystem,
	layout_system: RestaurantLayoutSystem
) -> bool:
	if is_initialized():
		return false
	if placement_system == null or layout_system == null:
		return false
	if not placement_system.is_initialized() or not layout_system.is_initialized():
		return false
	if not placement_system.has_signal("selection_changed"):
		return false
	if not placement_system.has_signal("preview_changed"):
		return false
	if not layout_system.has_signal("layout_changed"):
		return false
	if not layout_system.has_method("world_to_cell"):
		return false
	if not layout_system.has_method("cell_to_world"):
		return false
	if not layout_system.has_method("get_cell_size"):
		return false

	_placement_system = placement_system
	_layout_system = layout_system
	z_index = 100
	set_process(false)

	_placement_system.selection_changed.connect(_on_selection_changed)
	_placement_system.preview_changed.connect(_on_preview_changed)
	_layout_system.layout_changed.connect(_on_layout_changed)
	if _placement_system.has_selection():
		_apply_preview_data(_placement_system.get_preview_data())
	else:
		_set_preview_visible(false)
	return true


func is_initialized() -> bool:
	return (
		is_instance_valid(_placement_system)
		and is_instance_valid(_layout_system)
	)


## Receives a cursor position in world coordinates and snaps the ghost to the
## corresponding restaurant grid cell. Invalid positions remain visible in red.
func update_preview_from_world_position(world_position: Vector2) -> bool:
	if not is_initialized() or not _placement_system.has_selection():
		_hide_preview()
		return false
	if not is_finite(world_position.x) or not is_finite(world_position.y):
		return false

	_manual_hidden = false
	_has_cursor_position = true
	_last_world_cursor_position = world_position
	var target_cell: Vector2i = _layout_system.world_to_cell(world_position)
	return _placement_system.set_preview_cell(target_cell)


func set_mouse_tracking_enabled(enabled: bool) -> void:
	_mouse_tracking_enabled = enabled
	set_process(enabled)
	if enabled and is_initialized() and _placement_system.has_selection():
		update_preview_from_world_position(get_global_mouse_position())


func is_mouse_tracking_enabled() -> bool:
	return _mouse_tracking_enabled


func is_preview_visible() -> bool:
	return _preview_visible


func get_preview_state() -> Dictionary:
	return _preview_state.duplicate(true)


func get_preview_rect_local() -> Rect2:
	return _preview_rect_local


## Hides the ghost without cancelling the furniture selection.
func clear_preview() -> void:
	_manual_hidden = true
	_has_cursor_position = false
	_hide_preview()


func _process(_delta: float) -> void:
	if not _mouse_tracking_enabled or not is_initialized():
		return
	if not _placement_system.has_selection():
		_hide_preview()
		return
	update_preview_from_world_position(get_global_mouse_position())


func _draw() -> void:
	if not _preview_visible:
		return

	var footprint: Vector2i = _preview_state.get(
		"footprint_cells",
		Vector2i.ZERO
	)
	if footprint.x <= 0 or footprint.y <= 0:
		return

	var bounds: Rect2 = _preview_rect_local
	var is_valid: bool = bool(_preview_state.get("is_valid", false))
	var fill_color: Color = VALID_FILL if is_valid else INVALID_FILL
	var outline_color: Color = VALID_OUTLINE if is_valid else INVALID_OUTLINE

	draw_rect(bounds, fill_color, true)
	draw_rect(bounds, outline_color, false, 0.075)

	for column in range(1, footprint.x):
		var x: float = float(column) - 0.5
		draw_line(
			Vector2(x, bounds.position.y),
			Vector2(x, bounds.end.y),
			INTERNAL_GRID_COLOR,
			0.035
		)

	for row in range(1, footprint.y):
		var y: float = float(row) - 0.5
		draw_line(
			Vector2(bounds.position.x, y),
			Vector2(bounds.end.x, y),
			INTERNAL_GRID_COLOR,
			0.035
		)

	# A small center marker makes the snapped first cell easy to read.
	draw_rect(
		Rect2(Vector2(-0.09, -0.09), Vector2(0.18, 0.18)),
		outline_color,
		true
	)

	if not is_valid:
		draw_line(
			bounds.position + Vector2(0.18, 0.18),
			bounds.end - Vector2(0.18, 0.18),
			outline_color,
			0.075
		)
		draw_line(
			Vector2(bounds.end.x - 0.18, bounds.position.y + 0.18),
			Vector2(bounds.position.x + 0.18, bounds.end.y - 0.18),
			outline_color,
			0.075
		)


func _on_selection_changed(
	_furniture_id: String,
	_rotation_degrees: int,
	_available_owned_count: int
) -> void:
	if not is_initialized() or not _placement_system.has_selection():
		_hide_preview()
		return
	if _manual_hidden:
		return
	if _has_cursor_position:
		update_preview_from_world_position(_last_world_cursor_position)
	else:
		_apply_preview_data(_placement_system.get_preview_data())


func _on_preview_changed(
	_top_left_cell: Vector2i,
	_footprint_cells: Vector2i,
	_is_valid: bool,
	_reason: String
) -> void:
	if not is_initialized() or not _placement_system.has_selection():
		_hide_preview()
		return
	if _manual_hidden:
		return
	_apply_preview_data(_placement_system.get_preview_data())


func _on_layout_changed(
	_business_level: int,
	_layout_id: String,
	_display_name: String
) -> void:
	if not is_initialized() or not _placement_system.has_selection():
		_hide_preview()
		return
	if _manual_hidden:
		return
	if _has_cursor_position:
		update_preview_from_world_position(_last_world_cursor_position)
	else:
		_apply_preview_data(_placement_system.get_preview_data())


func _apply_preview_data(preview_data: Dictionary) -> void:
	if not is_initialized() or _manual_hidden:
		_hide_preview()
		return
	if str(preview_data.get("furniture_id", "")).is_empty():
		_hide_preview()
		return

	var footprint: Vector2i = preview_data.get(
		"footprint_cells",
		Vector2i.ZERO
	)
	if footprint.x <= 0 or footprint.y <= 0:
		_hide_preview()
		return

	var top_left_cell: Vector2i = preview_data.get(
		"top_left_cell",
		Vector2i(-1, -1)
	)
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	if dimensions.x <= 0 or dimensions.y <= 0:
		_hide_preview()
		return

	var clamped_cell: Vector2i = Vector2i(
		clampi(top_left_cell.x, 0, dimensions.x - 1),
		clampi(top_left_cell.y, 0, dimensions.y - 1)
	)
	var preview_origin: Vector2
	if _layout_system.is_cell_in_bounds(top_left_cell):
		preview_origin = _layout_system.cell_to_world(top_left_cell)
	elif _has_cursor_position:
		# Outside the grid, keep the invalid ghost under the pointer instead of
		# jumping it to world origin. The cell basis still follows the stage.
		preview_origin = _last_world_cursor_position
	else:
		_hide_preview()
		return

	var axis_x: Vector2 = _get_world_cell_axis(clamped_cell, Vector2i.RIGHT)
	var axis_y: Vector2 = _get_world_cell_axis(clamped_cell, Vector2i.DOWN)
	if axis_x.length_squared() <= 0.0001 or axis_y.length_squared() <= 0.0001:
		_hide_preview()
		return

	global_transform = Transform2D(axis_x, axis_y, preview_origin)
	_preview_rect_local = Rect2(Vector2(-0.5, -0.5), Vector2(footprint))
	_preview_state = preview_data.duplicate(true)
	_set_preview_visible(true)
	queue_redraw()
	preview_visual_updated.emit(get_preview_state())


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


func _set_preview_visible(value: bool) -> void:
	if _preview_visible == value:
		visible = value
		return
	_preview_visible = value
	visible = value
	preview_visibility_changed.emit(value)


func _hide_preview() -> void:
	_preview_state = {}
	_preview_rect_local = Rect2()
	_set_preview_visible(false)
	queue_redraw()
