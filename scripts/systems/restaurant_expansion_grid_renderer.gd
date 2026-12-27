extends Node2D
class_name RestaurantExpansionGridRenderer

signal preview_chunk_selected(chunk_coordinate: Vector2i)

const PREVIEW_CHUNK_TYPE: String = "dining_area"
const NO_HOVER_COORDINATE: Vector2i = Vector2i(2147483647, 2147483647)

const CORE_CELL_COLOR: Color = Color(0.92, 0.82, 0.60, 0.34)
const CORE_CHUNK_COLOR: Color = Color(0.96, 0.78, 0.38, 0.82)
const CORE_BOUNDARY_COLOR: Color = Color(1.0, 0.84, 0.48, 1.0)
const EXPANSION_CELL_COLOR: Color = Color(0.55, 0.82, 0.63, 0.42)
const EXPANSION_BOUNDARY_COLOR: Color = Color(0.48, 0.88, 0.61, 0.95)
const PREVIEW_COLOR: Color = Color(0.65, 0.88, 0.69, 0.92)
const HOVER_FILL_COLOR: Color = Color(0.30, 0.78, 0.43, 0.24)
const HOVER_BORDER_COLOR: Color = Color(0.66, 1.0, 0.70, 1.0)
const NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i.LEFT,
	Vector2i.RIGHT,
	Vector2i.UP,
	Vector2i.DOWN
]

var _expansion_system: RestaurantExpansionSystem
var _grid_visible: bool = false
var _hovered_coordinate: Vector2i = NO_HOVER_COORDINATE


func setup(expansion_system: RestaurantExpansionSystem) -> bool:
	if is_instance_valid(_expansion_system):
		return false
	if not is_instance_valid(expansion_system):
		return false
	if not expansion_system.is_initialized():
		return false

	_expansion_system = expansion_system
	if not _expansion_system.expansion_chunk_claimed.is_connected(
		_on_expansion_data_changed
	):
		_expansion_system.expansion_chunk_claimed.connect(
			_on_expansion_data_changed
		)
	if not _expansion_system.expansion_snapshot_restored.is_connected(
		_on_expansion_snapshot_restored
	):
		_expansion_system.expansion_snapshot_restored.connect(
			_on_expansion_snapshot_restored
		)

	z_index = 15
	set_grid_visible(false)
	return true


func set_grid_visible(enabled: bool) -> void:
	_grid_visible = enabled
	visible = enabled
	set_process(enabled)
	if not enabled:
		_hovered_coordinate = NO_HOVER_COORDINATE
	queue_redraw()


func is_grid_visible() -> bool:
	return _grid_visible


func get_hovered_preview_coordinate() -> Vector2i:
	return _hovered_coordinate


func get_preview_candidate_coordinates() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not is_instance_valid(_expansion_system):
		return result
	var grid_data: RestaurantExpansionGridData = _expansion_system.get_grid_data()
	if grid_data == null:
		return result

	var candidate_lookup: Dictionary = {}
	var core_rect: Rect2i = grid_data.get_core_chunk_rect()
	for y in range(core_rect.position.y, core_rect.position.y + core_rect.size.y):
		for x in range(core_rect.position.x, core_rect.position.x + core_rect.size.x):
			_add_neighbor_candidates(candidate_lookup, Vector2i(x, y))

	for record in _expansion_system.get_owned_expansion_chunks():
		_add_neighbor_candidates(
			candidate_lookup,
			Vector2i(int(record.get("chunk_x", 0)), int(record.get("chunk_y", 0)))
		)

	for key in candidate_lookup.keys():
		var coordinate: Vector2i = candidate_lookup[key]
		if _expansion_system.can_claim_chunk(coordinate, PREVIEW_CHUNK_TYPE):
			result.append(coordinate)

	result.sort_custom(_sort_coordinates)
	return result


func _process(_delta: float) -> void:
	var next_hovered: Vector2i = NO_HOVER_COORDINATE
	if not _is_pointer_over_ui():
		var candidate: Vector2i = _expansion_system.world_to_chunk_coordinate(
			get_global_mouse_position()
		)
		if _expansion_system.can_claim_chunk(candidate, PREVIEW_CHUNK_TYPE):
			next_hovered = candidate
	if next_hovered != _hovered_coordinate:
		_hovered_coordinate = next_hovered
		queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not _grid_visible or not is_instance_valid(_expansion_system):
		return
	if not event is InputEventMouseButton:
		return
	var mouse_button: InputEventMouseButton = event as InputEventMouseButton
	if mouse_button.button_index != MOUSE_BUTTON_LEFT or not mouse_button.pressed:
		return
	if _is_pointer_over_ui():
		return
	var coordinate: Vector2i = _expansion_system.world_to_chunk_coordinate(
		get_global_mouse_position()
	)
	if not get_preview_candidate_coordinates().has(coordinate):
		return
	_hovered_coordinate = coordinate
	queue_redraw()
	preview_chunk_selected.emit(coordinate)
	get_viewport().set_input_as_handled()


func _draw() -> void:
	if not _grid_visible or not is_instance_valid(_expansion_system):
		return
	var grid_data: RestaurantExpansionGridData = _expansion_system.get_grid_data()
	if grid_data == null:
		return

	var core_rect: Rect2i = grid_data.get_core_chunk_rect()
	for y in range(core_rect.position.y, core_rect.position.y + core_rect.size.y):
		for x in range(core_rect.position.x, core_rect.position.x + core_rect.size.x):
			_draw_chunk_grid(
				Vector2i(x, y),
				grid_data,
				CORE_CELL_COLOR,
				CORE_CHUNK_COLOR
			)

	for record in _expansion_system.get_owned_expansion_chunks():
		var coordinate := Vector2i(
			int(record.get("chunk_x", 0)),
			int(record.get("chunk_y", 0))
		)
		_draw_chunk_grid(
			coordinate,
			grid_data,
			EXPANSION_CELL_COLOR,
			EXPANSION_BOUNDARY_COLOR
		)

	draw_rect(
		_expansion_system.get_core_bounds_local(),
		CORE_BOUNDARY_COLOR,
		false,
		4.0
	)

	for coordinate in get_preview_candidate_coordinates():
		_draw_dashed_chunk_outline(
			grid_data.get_chunk_local_rect(coordinate),
			PREVIEW_COLOR,
			2.0,
			12.0
		)

	if _hovered_coordinate != NO_HOVER_COORDINATE:
		var hovered_rect: Rect2 = grid_data.get_chunk_local_rect(_hovered_coordinate)
		draw_rect(hovered_rect, HOVER_FILL_COLOR, true)
		draw_rect(hovered_rect, HOVER_BORDER_COLOR, false, 4.0)
		var font: Font = ThemeDB.fallback_font
		if font != null:
			draw_string(
				font,
				hovered_rect.position + Vector2(18.0, 32.0),
				"PREVIEW AREA  (%d, %d)" % [
					_hovered_coordinate.x,
					_hovered_coordinate.y
				],
				HORIZONTAL_ALIGNMENT_LEFT,
				-1.0,
				14,
				Color(0.96, 0.94, 0.80, 1.0)
			)


func _draw_chunk_grid(
	coordinate: Vector2i,
	grid_data: RestaurantExpansionGridData,
	cell_color: Color,
	chunk_color: Color
) -> void:
	var rect: Rect2 = grid_data.get_chunk_local_rect(coordinate)
	var cell_size: Vector2 = Vector2(grid_data.cell_size)
	for column in range(1, grid_data.chunk_dimensions_cells.x):
		var x: float = rect.position.x + float(column) * cell_size.x
		draw_line(
			Vector2(x, rect.position.y),
			Vector2(x, rect.end.y),
			cell_color,
			1.0
		)
	for row in range(1, grid_data.chunk_dimensions_cells.y):
		var y: float = rect.position.y + float(row) * cell_size.y
		draw_line(
			Vector2(rect.position.x, y),
			Vector2(rect.end.x, y),
			cell_color,
			1.0
		)
	draw_rect(rect, chunk_color, false, 2.0)


func _draw_dashed_chunk_outline(
	rect: Rect2,
	color: Color,
	width: float,
	dash_length: float
) -> void:
	draw_dashed_line(rect.position, Vector2(rect.end.x, rect.position.y), color, width, dash_length)
	draw_dashed_line(Vector2(rect.end.x, rect.position.y), rect.end, color, width, dash_length)
	draw_dashed_line(rect.end, Vector2(rect.position.x, rect.end.y), color, width, dash_length)
	draw_dashed_line(Vector2(rect.position.x, rect.end.y), rect.position, color, width, dash_length)


func _add_neighbor_candidates(
	candidate_lookup: Dictionary,
	coordinate: Vector2i
) -> void:
	for offset in NEIGHBOR_OFFSETS:
		var candidate: Vector2i = coordinate + offset
		var key: String = "%d,%d" % [candidate.x, candidate.y]
		candidate_lookup[key] = candidate


func _is_pointer_over_ui() -> bool:
	var hovered_control: Control = get_viewport().gui_get_hovered_control()
	return (
		hovered_control != null
		and hovered_control.mouse_filter != Control.MOUSE_FILTER_IGNORE
	)


func _sort_coordinates(left: Vector2i, right: Vector2i) -> bool:
	if left.y == right.y:
		return left.x < right.x
	return left.y < right.y


func _on_expansion_data_changed(
	_chunk_coordinate: Vector2i,
	_chunk_id: String,
	_chunk_type: String
) -> void:
	queue_redraw()


func _on_expansion_snapshot_restored(_chunk_count: int) -> void:
	_hovered_coordinate = NO_HOVER_COORDINATE
	queue_redraw()
