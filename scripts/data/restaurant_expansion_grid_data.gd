class_name RestaurantExpansionGridData
extends Resource

const MAX_CHUNK_COORDINATE: int = 1024
const MAX_CHUNK_CELLS: int = 4096

@export_group("Property Grid")
@export var cell_size: Vector2i = Vector2i(32, 32)
@export var chunk_dimensions_cells: Vector2i = Vector2i(16, 16)
@export var grid_origin: Vector2 = Vector2(-1024.0, -512.0)

@export_group("Existing Core Property")
@export var core_chunk_origin: Vector2i = Vector2i.ZERO
@export var core_chunk_dimensions: Vector2i = Vector2i(4, 2)

@export_group("Limits")
@export var max_expansion_chunks: int = 128


func validate() -> String:
	if cell_size.x <= 0 or cell_size.y <= 0:
		return "Expansion grid cell size must be positive."
	if cell_size.x > 256 or cell_size.y > 256:
		return "Expansion grid cell size exceeds the supported limit."
	if (
		chunk_dimensions_cells.x <= 0
		or chunk_dimensions_cells.y <= 0
		or chunk_dimensions_cells.x * chunk_dimensions_cells.y > MAX_CHUNK_CELLS
	):
		return "Expansion chunk cell dimensions are invalid."
	if not is_finite(grid_origin.x) or not is_finite(grid_origin.y):
		return "Expansion grid origin must contain finite coordinates."
	if core_chunk_dimensions.x <= 0 or core_chunk_dimensions.y <= 0:
		return "Core property chunk dimensions must be positive."
	if (
		core_chunk_dimensions.x * core_chunk_dimensions.y > MAX_CHUNK_CELLS
	):
		return "Core property region exceeds the supported chunk limit."
	if (
		abs(core_chunk_origin.x) > MAX_CHUNK_COORDINATE
		or abs(core_chunk_origin.y) > MAX_CHUNK_COORDINATE
	):
		return "Core property chunk origin is outside the supported coordinate range."
	if max_expansion_chunks < 1 or max_expansion_chunks > 4096:
		return "Maximum expansion chunk count is invalid."
	return ""


func is_valid() -> bool:
	return validate().is_empty()


func get_chunk_world_size() -> Vector2i:
	return Vector2i(
		cell_size.x * chunk_dimensions_cells.x,
		cell_size.y * chunk_dimensions_cells.y
	)


func get_chunk_local_origin(chunk_coordinate: Vector2i) -> Vector2:
	var chunk_size: Vector2i = get_chunk_world_size()
	return grid_origin + Vector2(
		chunk_coordinate.x * chunk_size.x,
		chunk_coordinate.y * chunk_size.y
	)


func get_chunk_local_rect(chunk_coordinate: Vector2i) -> Rect2:
	return Rect2(
		get_chunk_local_origin(chunk_coordinate),
		Vector2(get_chunk_world_size())
	)


func local_to_chunk_coordinate(local_position: Vector2) -> Vector2i:
	var chunk_size: Vector2i = get_chunk_world_size()
	if chunk_size.x <= 0 or chunk_size.y <= 0:
		return Vector2i(2147483647, 2147483647)
	return Vector2i(
		floori((local_position.x - grid_origin.x) / float(chunk_size.x)),
		floori((local_position.y - grid_origin.y) / float(chunk_size.y))
	)


func get_core_chunk_rect() -> Rect2i:
	return Rect2i(core_chunk_origin, core_chunk_dimensions)


func get_core_bounds_local() -> Rect2:
	var chunk_size: Vector2i = get_chunk_world_size()
	var core_origin: Vector2 = grid_origin + Vector2(
		core_chunk_origin.x * chunk_size.x,
		core_chunk_origin.y * chunk_size.y
	)
	return Rect2(
		core_origin,
		Vector2(
			core_chunk_dimensions.x * chunk_size.x,
			core_chunk_dimensions.y * chunk_size.y
		)
	)


func is_core_chunk(chunk_coordinate: Vector2i) -> bool:
	return get_core_chunk_rect().has_point(chunk_coordinate)


func is_valid_chunk_coordinate(chunk_coordinate: Vector2i) -> bool:
	return (
		abs(chunk_coordinate.x) <= MAX_CHUNK_COORDINATE
		and abs(chunk_coordinate.y) <= MAX_CHUNK_COORDINATE
	)
