class_name RestaurantExpansionBuildingRenderer
extends Node2D

signal placement_succeeded(placement_record: Dictionary, remaining_balance: int)
signal placement_failed(building_id: String, reason: String)
signal preview_state_changed(preview_state: Dictionary)

const PREVIEW_VALID_FILL: Color = Color(0.22, 0.78, 0.42, 0.28)
const PREVIEW_VALID_OUTLINE: Color = Color(0.56, 1.0, 0.68, 0.95)
const PREVIEW_INVALID_FILL: Color = Color(0.88, 0.25, 0.20, 0.30)
const PREVIEW_INVALID_OUTLINE: Color = Color(1.0, 0.55, 0.48, 0.95)
const BUILDING_OUTLINE: Color = Color(0.20, 0.15, 0.11, 0.96)
const BUILDING_ROOF_LIGHT: Color = Color(0.88, 0.76, 0.57, 0.92)

var _building_system: RestaurantExpansionBuildingSystem
var _expansion_system: RestaurantExpansionSystem
var _save_session: SaveSession
var _active: bool = false
# Historical manual placements remain in SaveData for compatibility, but the
# connected automatic restaurant presentation hides their obsolete standalone art.
var _legacy_placements_visible: bool = false
var _last_mouse_world_position: Vector2 = Vector2(INF, INF)


func setup(
	building_system: RestaurantExpansionBuildingSystem,
	expansion_system: RestaurantExpansionSystem,
	save_session: SaveSession
) -> bool:
	if is_instance_valid(_building_system):
		return false
	if not is_instance_valid(building_system) or not building_system.is_initialized():
		return false
	if not is_instance_valid(expansion_system) or not expansion_system.is_initialized():
		return false
	if not is_instance_valid(save_session) or not save_session.is_active():
		return false
	if not expansion_system.has_method("get_chunk_local_rect"):
		return false

	_building_system = building_system
	_expansion_system = expansion_system
	_save_session = save_session
	z_index = 18
	var callbacks: Array[Dictionary] = [
		{
			"signal": "placement_added",
			"callback": Callable(self, "_on_placement_changed")
		},
		{
			"signal": "snapshot_restored",
			"callback": Callable(self, "_on_snapshot_restored")
		},
		{
			"signal": "preview_changed",
			"callback": Callable(self, "_on_preview_changed")
		},
		{
			"signal": "selection_changed",
			"callback": Callable(self, "_on_selection_changed")
		}
	]
	for connection in callbacks:
		var signal_name: String = str(connection["signal"])
		var callback: Callable = connection["callback"]
		if not _building_system.has_signal(signal_name):
			_building_system = null
			_expansion_system = null
			_save_session = null
			return false
		if not _building_system.is_connected(signal_name, callback):
			var connect_error: Error = _building_system.connect(signal_name, callback) as Error
			if connect_error != OK:
				_building_system = null
				_expansion_system = null
				_save_session = null
				return false
	set_process(true)
	queue_redraw()
	return true


func is_initialized() -> bool:
	return (
		is_instance_valid(_building_system)
		and _building_system.is_initialized()
		and is_instance_valid(_expansion_system)
		and _expansion_system.is_initialized()
		and is_instance_valid(_save_session)
		and _save_session.is_active()
	)


func set_active(active: bool) -> void:
	_active = active and is_initialized()
	_last_mouse_world_position = Vector2(INF, INF)
	if not _active and is_instance_valid(_building_system):
		_building_system.clear_selection()
	queue_redraw()


func is_active() -> bool:
	return _active


func set_legacy_placements_visible(should_be_visible: bool) -> void:
	_legacy_placements_visible = should_be_visible
	queue_redraw()


func are_legacy_placements_visible() -> bool:
	return _legacy_placements_visible


func get_preview_state() -> Dictionary:
	if not is_instance_valid(_building_system):
		return {}
	return _building_system.get_preview_state()


func _process(_delta: float) -> void:
	if not _active or not is_initialized() or not _building_system.has_selection():
		if _last_mouse_world_position != Vector2(INF, INF):
			_last_mouse_world_position = Vector2(INF, INF)
			queue_redraw()
		return
	var mouse_world_position: Vector2 = get_global_mouse_position()
	if mouse_world_position.distance_squared_to(_last_mouse_world_position) < 1.0:
		return
	_last_mouse_world_position = mouse_world_position
	_building_system.update_preview_world_position(mouse_world_position)


func _unhandled_input(event: InputEvent) -> void:
	if not _active or not is_initialized() or not _building_system.has_selection():
		return

	if event is InputEventKey:
		var key_event: InputEventKey = event
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_R:
				_building_system.rotate_selected(true)
				get_viewport().set_input_as_handled()
			elif key_event.keycode == KEY_ESCAPE:
				_building_system.clear_selection()
				get_viewport().set_input_as_handled()
		return

	if not event is InputEventMouseButton:
		return
	var mouse_event: InputEventMouseButton = event
	if not mouse_event.pressed:
		return

	if mouse_event.button_index == MOUSE_BUTTON_RIGHT:
		_building_system.clear_selection()
		get_viewport().set_input_as_handled()
		return
	if mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return

	var world_position: Vector2 = get_global_mouse_position()
	_building_system.update_preview_world_position(world_position)
	var preview_state: Dictionary = _building_system.get_preview_state()
	var building_id: String = str(preview_state.get("building_id", ""))
	if not bool(preview_state.get("is_valid", false)):
		placement_failed.emit(
			building_id,
			str(preview_state.get("reason", "invalid_building_preview"))
		)
		get_viewport().set_input_as_handled()
		return

	var placement_record: Dictionary = (
		_building_system.create_placement_record_at_world_position(world_position)
	)
	if placement_record.is_empty():
		placement_failed.emit(building_id, "could_not_create_placement_record")
		get_viewport().set_input_as_handled()
		return

	var commit_error: Error = _save_session.commit_restaurant_expansion_building_placement(
		placement_record,
		int(placement_record.get("purchase_cost", 0))
	)
	if commit_error != OK:
		placement_failed.emit(building_id, _map_commit_error(commit_error))
	else:
		placement_succeeded.emit(
			placement_record.duplicate(true),
			GameState.get_money()
		)
	get_viewport().set_input_as_handled()


func _draw() -> void:
	if not is_initialized():
		return
	var grid_data: RestaurantExpansionGridData = _expansion_system.get_grid_data()
	if grid_data == null:
		return
	var cell_size: Vector2 = Vector2(grid_data.cell_size)

	if _legacy_placements_visible:
		for record in _building_system.get_placed_buildings():
			_draw_placed_building(record, cell_size)

	if _active:
		_draw_preview(cell_size)


func _draw_placed_building(
	record: Dictionary,
	cell_size: Vector2
) -> void:
	var coordinate := Vector2i(
		int(record.get("chunk_x", 0)),
		int(record.get("chunk_y", 0))
	)
	var chunk_rect: Rect2 = _expansion_system.get_chunk_local_rect(coordinate)
	if chunk_rect.size == Vector2.ZERO:
		return
	var top_left := Vector2i(
		int(record.get("cell_x", 0)),
		int(record.get("cell_y", 0))
	)
	var footprint := Vector2i(
		int(record.get("footprint_x", 0)),
		int(record.get("footprint_y", 0))
	)
	var rect := Rect2(
		chunk_rect.position + Vector2(top_left.x * cell_size.x, top_left.y * cell_size.y),
		Vector2(footprint.x * cell_size.x, footprint.y * cell_size.y)
	)
	var building: RestaurantExpansionBuildingData = _building_system.get_building_data(
		str(record.get("building_id", ""))
	)
	if building == null:
		return

	var color: Color = building.visual_color
	draw_rect(rect, color.darkened(0.26), true)
	draw_rect(rect, BUILDING_OUTLINE, false, 3.0)

	var roof_margin: float = maxf(8.0, minf(rect.size.x, rect.size.y) * 0.09)
	var roof_rect := Rect2(
		rect.position + Vector2(roof_margin, roof_margin),
		rect.size - Vector2(roof_margin * 2.0, roof_margin * 2.0)
	)
	draw_rect(roof_rect, color, true)
	draw_rect(roof_rect, color.lightened(0.24), false, 2.0)

	if building.building_id == "tropical_garden":
		_draw_garden_details(roof_rect)
	elif building.building_id == "parking_lot":
		_draw_parking_details(roof_rect)
	else:
		_draw_building_details(roof_rect, color)

	var font: Font = ThemeDB.fallback_font
	var label_color: Color = Color("#FFF0D2")
	var font_size: int = 13 if rect.size.x >= 240.0 else 10
	var label_y: float = rect.position.y + rect.size.y * 0.57
	draw_string(
		font,
		Vector2(rect.position.x + 4.0, label_y),
		building.display_name,
		HORIZONTAL_ALIGNMENT_CENTER,
		rect.size.x - 8.0,
		font_size,
		label_color
	)


func _draw_building_details(rect: Rect2, color: Color) -> void:
	var window_color := Color("#E9D4A2")
	var door_width: float = minf(24.0, rect.size.x * 0.12)
	var door_height: float = minf(34.0, rect.size.y * 0.22)
	var door_rect := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.5 - door_width * 0.5, rect.end.y - door_height),
		Vector2(door_width, door_height)
	)
	draw_rect(door_rect, color.darkened(0.48), true)
	draw_rect(door_rect, BUILDING_OUTLINE, false, 2.0)

	var window_size := Vector2(18.0, 16.0)
	var window_y: float = rect.position.y + rect.size.y * 0.42
	for side in [-1.0, 1.0]:
		var window_position := Vector2(
			rect.position.x + rect.size.x * 0.5 + side * rect.size.x * 0.25 - window_size.x * 0.5,
			window_y
		)
		draw_rect(Rect2(window_position, window_size), window_color, true)
		draw_rect(Rect2(window_position, window_size), BUILDING_OUTLINE, false, 1.0)


func _draw_garden_details(rect: Rect2) -> void:
	var positions: Array[Vector2] = [
		Vector2(0.25, 0.28),
		Vector2(0.72, 0.30),
		Vector2(0.34, 0.68),
		Vector2(0.72, 0.70)
	]
	for normalized_position in positions:
		var center: Vector2 = rect.position + Vector2(
			rect.size.x * normalized_position.x,
			rect.size.y * normalized_position.y
		)
		draw_circle(center, 18.0, Color("#245B35"))
		draw_circle(center + Vector2(-4.0, -5.0), 10.0, Color("#63A45D"))
	draw_rect(
		Rect2(rect.position + rect.size * 0.43, rect.size * 0.14),
		Color("#D6BE87"),
		true
	)


func _draw_parking_details(rect: Rect2) -> void:
	var line_color := Color(0.94, 0.88, 0.70, 0.8)
	var slot_count: int = 4
	var slot_width: float = rect.size.x / float(slot_count)
	for index in range(slot_count + 1):
		var x_position: float = rect.position.x + slot_width * index
		draw_line(
			Vector2(x_position, rect.position.y + 10.0),
			Vector2(x_position, rect.end.y - 10.0),
			line_color,
			2.0
		)


func _draw_preview(cell_size: Vector2) -> void:
	var preview_state: Dictionary = _building_system.get_preview_state()
	if not bool(preview_state.get("has_position", false)):
		return
	var coordinate: Vector2i = preview_state.get("chunk_coordinate", Vector2i.ZERO)
	var cell: Vector2i = preview_state.get("cell_coordinate", Vector2i.ZERO)
	var footprint: Vector2i = preview_state.get("footprint_cells", Vector2i.ZERO)
	if footprint == Vector2i.ZERO:
		return

	var chunk_rect: Rect2 = _expansion_system.get_chunk_local_rect(coordinate)
	var rect := Rect2(
		chunk_rect.position + Vector2(cell.x * cell_size.x, cell.y * cell_size.y),
		Vector2(footprint.x * cell_size.x, footprint.y * cell_size.y)
	)
	var is_valid: bool = bool(preview_state.get("is_valid", false))
	draw_rect(
		rect,
		PREVIEW_VALID_FILL if is_valid else PREVIEW_INVALID_FILL,
		true
	)
	draw_rect(
		rect,
		PREVIEW_VALID_OUTLINE if is_valid else PREVIEW_INVALID_OUTLINE,
		false,
		3.0
	)
	for line_index in range(1, footprint.x):
		var x_position: float = rect.position.x + line_index * cell_size.x
		draw_line(
			Vector2(x_position, rect.position.y),
			Vector2(x_position, rect.end.y),
			Color(1.0, 1.0, 1.0, 0.22),
			1.0
		)
	for line_index in range(1, footprint.y):
		var y_position: float = rect.position.y + line_index * cell_size.y
		draw_line(
			Vector2(rect.position.x, y_position),
			Vector2(rect.end.x, y_position),
			Color(1.0, 1.0, 1.0, 0.22),
			1.0
		)


func _on_placement_changed(_record: Dictionary) -> void:
	_last_mouse_world_position = Vector2(INF, INF)
	queue_redraw()


func _on_snapshot_restored(_placement_count: int) -> void:
	_last_mouse_world_position = Vector2(INF, INF)
	queue_redraw()


func _on_selection_changed(
	_building_id: String,
	_rotation_degrees: int
) -> void:
	_last_mouse_world_position = Vector2(INF, INF)
	queue_redraw()


func _on_preview_changed(preview_state: Dictionary) -> void:
	preview_state_changed.emit(preview_state)
	queue_redraw()


func _map_commit_error(error: Error) -> String:
	match error:
		ERR_BUSY:
			return "transaction_busy"
		ERR_UNCONFIGURED:
			return "save_session_unavailable"
		ERR_INVALID_PARAMETER:
			return "placement_or_balance_changed"
		ERR_INVALID_DATA:
			return "placement_save_validation_failed"
		_:
			return "placement_transaction_failed"
