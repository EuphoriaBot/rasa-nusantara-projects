class_name RestaurantExpansionSystem
extends Node

signal expansion_chunk_claimed(
	chunk_coordinate: Vector2i,
	chunk_id: String,
	chunk_type: String
)
signal expansion_chunk_rejected(
	chunk_coordinate: Vector2i,
	reason: String
)
signal expansion_snapshot_restored(chunk_count: int)
signal expansion_snapshot_rejected(reason: String)

const SNAPSHOT_VERSION: int = 1
const SUPPORTED_CHUNK_TYPES: Array[String] = [
	"dining_area",
	"kitchen",
	"regional_pavilion",
	"garden",
	"warehouse",
	"parking",
	"service_area",
	"decorative_area"
]
const NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i.LEFT,
	Vector2i.RIGHT,
	Vector2i.UP,
	Vector2i.DOWN
]

var _grid_data: RestaurantExpansionGridData
var _property_root: Node2D
var _expansion_chunks: Dictionary = {}
var _initialized: bool = false


func setup(
	grid_data: RestaurantExpansionGridData,
	property_root: Node2D
) -> bool:
	if _initialized:
		return false
	if grid_data == null or not grid_data.is_valid():
		return false
	if not is_instance_valid(property_root):
		return false

	_grid_data = grid_data.duplicate(true) as RestaurantExpansionGridData
	_property_root = property_root
	_expansion_chunks.clear()
	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


func get_grid_data() -> RestaurantExpansionGridData:
	if not _initialized or _grid_data == null:
		return null
	return _grid_data.duplicate(true) as RestaurantExpansionGridData


func get_chunk_cell_dimensions() -> Vector2i:
	if not _initialized:
		return Vector2i.ZERO
	return _grid_data.chunk_dimensions_cells


func get_chunk_world_size() -> Vector2i:
	if not _initialized:
		return Vector2i.ZERO
	return _grid_data.get_chunk_world_size()


func get_core_chunk_count() -> int:
	if not _initialized:
		return 0
	return (
		_grid_data.core_chunk_dimensions.x
		* _grid_data.core_chunk_dimensions.y
	)


func get_core_bounds_local() -> Rect2:
	if not _initialized:
		return Rect2()
	return _grid_data.get_core_bounds_local()


func get_property_world_bounds(preview_margin_chunks: int = 0) -> Rect2:
	if not _initialized or _grid_data == null or not is_instance_valid(_property_root):
		return Rect2()
	if preview_margin_chunks < 0 or preview_margin_chunks > 4:
		return Rect2()

	var core_rect: Rect2i = _grid_data.get_core_chunk_rect()
	var min_x: int = core_rect.position.x
	var min_y: int = core_rect.position.y
	var max_x: int = core_rect.position.x + core_rect.size.x - 1
	var max_y: int = core_rect.position.y + core_rect.size.y - 1

	for record in get_owned_expansion_chunks():
		var coordinate := Vector2i(
			int(record.get("chunk_x", 0)),
			int(record.get("chunk_y", 0))
		)
		min_x = mini(min_x, coordinate.x)
		min_y = mini(min_y, coordinate.y)
		max_x = maxi(max_x, coordinate.x)
		max_y = maxi(max_y, coordinate.y)

	min_x -= preview_margin_chunks
	min_y -= preview_margin_chunks
	max_x += preview_margin_chunks
	max_y += preview_margin_chunks

	var first_local: Vector2 = _grid_data.get_chunk_local_origin(Vector2i(min_x, min_y))
	var last_rect: Rect2 = _grid_data.get_chunk_local_rect(Vector2i(max_x, max_y))
	var local_rect := Rect2(first_local, last_rect.end - first_local)
	var local_corners: Array[Vector2] = [
		local_rect.position,
		Vector2(local_rect.end.x, local_rect.position.y),
		local_rect.end,
		Vector2(local_rect.position.x, local_rect.end.y)
	]
	var first_world: Vector2 = _property_root.to_global(local_corners[0])
	var min_world: Vector2 = first_world
	var max_world: Vector2 = first_world
	for index in range(1, local_corners.size()):
		var world_corner: Vector2 = _property_root.to_global(local_corners[index])
		min_world.x = minf(min_world.x, world_corner.x)
		min_world.y = minf(min_world.y, world_corner.y)
		max_world.x = maxf(max_world.x, world_corner.x)
		max_world.y = maxf(max_world.y, world_corner.y)
	return Rect2(min_world, max_world - min_world)


func is_core_chunk(chunk_coordinate: Vector2i) -> bool:
	if not _initialized:
		return false
	return _grid_data.is_core_chunk(chunk_coordinate)


func world_to_chunk_coordinate(world_position: Vector2) -> Vector2i:
	if not _initialized or not is_finite(world_position.x) or not is_finite(world_position.y):
		return Vector2i(2147483647, 2147483647)
	var property_local_position: Vector2 = _property_root.to_local(world_position)
	return _grid_data.local_to_chunk_coordinate(property_local_position)


func world_to_chunk_cell(world_position: Vector2) -> Dictionary:
	if (
		not _initialized
		or not is_instance_valid(_property_root)
		or not is_finite(world_position.x)
		or not is_finite(world_position.y)
	):
		return {}

	var property_local_position: Vector2 = _property_root.to_local(world_position)
	var chunk_coordinate: Vector2i = _grid_data.local_to_chunk_coordinate(
		property_local_position
	)
	if not _grid_data.is_valid_chunk_coordinate(chunk_coordinate):
		return {}

	var chunk_rect: Rect2 = _grid_data.get_chunk_local_rect(chunk_coordinate)
	var relative_position: Vector2 = property_local_position - chunk_rect.position
	var cell_coordinate := Vector2i(
		floori(relative_position.x / float(_grid_data.cell_size.x)),
		floori(relative_position.y / float(_grid_data.cell_size.y))
	)
	if (
		cell_coordinate.x < 0
		or cell_coordinate.y < 0
		or cell_coordinate.x >= _grid_data.chunk_dimensions_cells.x
		or cell_coordinate.y >= _grid_data.chunk_dimensions_cells.y
	):
		return {}

	return {
		"chunk_coordinate": chunk_coordinate,
		"cell_coordinate": cell_coordinate,
		"property_local_position": property_local_position
	}


func chunk_cell_to_world(
	chunk_coordinate: Vector2i,
	cell_coordinate: Vector2i,
	use_cell_center: bool = true
) -> Vector2:
	if not _initialized or not _grid_data.is_valid_chunk_coordinate(chunk_coordinate):
		return Vector2.ZERO
	if (
		cell_coordinate.x < 0
		or cell_coordinate.y < 0
		or cell_coordinate.x >= _grid_data.chunk_dimensions_cells.x
		or cell_coordinate.y >= _grid_data.chunk_dimensions_cells.y
	):
		return Vector2.ZERO

	var local_position: Vector2 = _grid_data.get_chunk_local_origin(chunk_coordinate)
	local_position += Vector2(
		cell_coordinate.x * _grid_data.cell_size.x,
		cell_coordinate.y * _grid_data.cell_size.y
	)
	if use_cell_center:
		local_position += Vector2(_grid_data.cell_size) * 0.5
	return _property_root.to_global(local_position)


func get_chunk_local_rect(chunk_coordinate: Vector2i) -> Rect2:
	if not _initialized or not _grid_data.is_valid_chunk_coordinate(chunk_coordinate):
		return Rect2()
	return _grid_data.get_chunk_local_rect(chunk_coordinate)


func get_chunk_world_origin(chunk_coordinate: Vector2i) -> Vector2:
	if not _initialized or not _grid_data.is_valid_chunk_coordinate(chunk_coordinate):
		return Vector2.ZERO
	return _property_root.to_global(
		_grid_data.get_chunk_local_origin(chunk_coordinate)
	)


func get_chunk_world_polygon(chunk_coordinate: Vector2i) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	if not _initialized or not _grid_data.is_valid_chunk_coordinate(chunk_coordinate):
		return polygon
	var local_rect: Rect2 = _grid_data.get_chunk_local_rect(chunk_coordinate)
	var local_end: Vector2 = local_rect.end
	polygon.append(_property_root.to_global(local_rect.position))
	polygon.append(_property_root.to_global(Vector2(local_end.x, local_rect.position.y)))
	polygon.append(_property_root.to_global(local_end))
	polygon.append(_property_root.to_global(Vector2(local_rect.position.x, local_end.y)))
	return polygon


func can_claim_chunk(
	chunk_coordinate: Vector2i,
	chunk_type: String
) -> bool:
	return get_claim_rejection_reason(chunk_coordinate, chunk_type).is_empty()


func get_claim_rejection_reason(
	chunk_coordinate: Vector2i,
	chunk_type: String
) -> String:
	return _get_claim_rejection_reason(chunk_coordinate, chunk_type)


func get_chunk_distance_from_core(chunk_coordinate: Vector2i) -> int:
	if not _initialized or not _grid_data.is_valid_chunk_coordinate(chunk_coordinate):
		return -1
	var core_rect: Rect2i = _grid_data.get_core_chunk_rect()
	var nearest_x: int = clampi(
		chunk_coordinate.x,
		core_rect.position.x,
		core_rect.position.x + core_rect.size.x - 1
	)
	var nearest_y: int = clampi(
		chunk_coordinate.y,
		core_rect.position.y,
		core_rect.position.y + core_rect.size.y - 1
	)
	return absi(chunk_coordinate.x - nearest_x) + absi(chunk_coordinate.y - nearest_y)


func claim_chunk(
	chunk_coordinate: Vector2i,
	chunk_type: String,
	purchase_cost: int = 0,
	ownership_source: String = "manual",
	business_level: int = 0
) -> bool:
	var rejection_reason: String = _get_claim_rejection_reason(
		chunk_coordinate,
		chunk_type
	)
	if purchase_cost < 0 or purchase_cost > 9007199254740991:
		rejection_reason = "invalid_purchase_cost"
	elif ownership_source not in ["manual", "automatic"]:
		rejection_reason = "invalid_ownership_source"
	elif ownership_source == "automatic":
		if business_level < 11 or business_level > 50 or purchase_cost != 0:
			rejection_reason = "invalid_automatic_expansion_record"
	elif business_level != 0:
		rejection_reason = "manual_expansion_cannot_have_automatic_level"
	if not rejection_reason.is_empty():
		expansion_chunk_rejected.emit(chunk_coordinate, rejection_reason)
		return false

	var record: Dictionary = {
		"chunk_id": _make_chunk_id(chunk_coordinate),
		"chunk_x": chunk_coordinate.x,
		"chunk_y": chunk_coordinate.y,
		"chunk_type": chunk_type,
		"purchase_cost": purchase_cost,
		"ownership_source": ownership_source,
		"business_level": business_level
	}
	_expansion_chunks[_coordinate_key(chunk_coordinate)] = record
	expansion_chunk_claimed.emit(
		chunk_coordinate,
		str(record["chunk_id"]),
		chunk_type
	)
	return true


func has_expansion_chunk(chunk_coordinate: Vector2i) -> bool:
	return _initialized and _expansion_chunks.has(_coordinate_key(chunk_coordinate))


func get_expansion_chunk_count() -> int:
	if not _initialized:
		return 0
	return _expansion_chunks.size()


func get_total_property_chunk_count() -> int:
	if not _initialized:
		return 0
	return get_core_chunk_count() + _expansion_chunks.size()


func get_expansion_chunk(chunk_coordinate: Vector2i) -> Dictionary:
	if not _initialized:
		return {}
	var record_value: Variant = _expansion_chunks.get(_coordinate_key(chunk_coordinate))
	if typeof(record_value) != TYPE_DICTIONARY:
		return {}
	var record: Dictionary = record_value
	return record.duplicate(true)


func get_owned_expansion_chunks() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not _initialized:
		return result

	var coordinates: Array[Vector2i] = []
	for record_variant in _expansion_chunks.values():
		if typeof(record_variant) != TYPE_DICTIONARY:
			continue
		var record: Dictionary = record_variant
		coordinates.append(
			Vector2i(int(record.get("chunk_x", 0)), int(record.get("chunk_y", 0)))
		)
	coordinates.sort_custom(_sort_coordinates)

	for coordinate in coordinates:
		var record: Dictionary = _expansion_chunks[_coordinate_key(coordinate)]
		result.append(record.duplicate(true))
	return result


# Runtime ownership snapshot persisted by SaveData schema v8 and SaveSession.
# The snapshot remains independently versioned for safe expansion-record evolution.
func create_snapshot() -> Dictionary:
	return {
		"version": SNAPSHOT_VERSION,
		"records": get_owned_expansion_chunks()
	}


func restore_snapshot(snapshot: Variant) -> bool:
	if not _initialized:
		return _reject_snapshot("Expansion system is not initialized.")
	if typeof(snapshot) != TYPE_DICTIONARY:
		return _reject_snapshot("Expansion snapshot must be a Dictionary.")

	var snapshot_dictionary: Dictionary = snapshot
	var version_value: Variant = snapshot_dictionary.get("version")
	if not _is_integer_value(version_value) or int(version_value) != SNAPSHOT_VERSION:
		return _reject_snapshot("Expansion snapshot version is unsupported.")

	var records_value: Variant = snapshot_dictionary.get("records")
	if typeof(records_value) != TYPE_ARRAY:
		return _reject_snapshot("Expansion snapshot records must be an Array.")

	var records: Array = records_value
	if records.size() > _grid_data.max_expansion_chunks:
		return _reject_snapshot("Expansion snapshot exceeds the configured chunk limit.")

	var candidate: Dictionary = {}
	for record_variant in records:
		if typeof(record_variant) != TYPE_DICTIONARY:
			return _reject_snapshot("Expansion snapshot contains an invalid chunk record.")
		var record: Dictionary = record_variant
		var chunk_x_value: Variant = record.get("chunk_x")
		var chunk_y_value: Variant = record.get("chunk_y")
		if not _is_integer_value(chunk_x_value) or not _is_integer_value(chunk_y_value):
			return _reject_snapshot("Expansion chunk coordinates must be whole numbers.")

		var coordinate := Vector2i(int(chunk_x_value), int(chunk_y_value))
		if not _grid_data.is_valid_chunk_coordinate(coordinate):
			return _reject_snapshot("Expansion chunk coordinate is outside the supported range.")
		if _grid_data.is_core_chunk(coordinate):
			return _reject_snapshot("Expansion snapshot cannot redefine a core property chunk.")

		var chunk_type_value: Variant = record.get("chunk_type")
		if typeof(chunk_type_value) != TYPE_STRING:
			return _reject_snapshot("Expansion chunk type must be a String.")
		var chunk_type: String = str(chunk_type_value)
		if not SUPPORTED_CHUNK_TYPES.has(chunk_type):
			return _reject_snapshot("Expansion snapshot contains an unsupported chunk type.")

		var key: String = _coordinate_key(coordinate)
		if candidate.has(key):
			return _reject_snapshot("Expansion snapshot contains duplicate chunk coordinates.")
		var purchase_cost_value: Variant = record.get("purchase_cost", 0)
		if not _is_integer_value(purchase_cost_value) or int(purchase_cost_value) < 0:
			return _reject_snapshot("Expansion snapshot contains an invalid purchase cost.")
		var ownership_source_value: Variant = record.get("ownership_source", "manual")
		if typeof(ownership_source_value) != TYPE_STRING or str(ownership_source_value) not in ["manual", "automatic"]:
			return _reject_snapshot("Expansion snapshot contains an invalid ownership source.")
		var business_level_value: Variant = record.get("business_level", 0)
		if not _is_integer_value(business_level_value):
			return _reject_snapshot("Expansion snapshot contains an invalid business level.")
		if str(ownership_source_value) == "automatic":
			if int(business_level_value) < 11 or int(business_level_value) > 50 or int(purchase_cost_value) != 0:
				return _reject_snapshot("Automatic expansion snapshot metadata is invalid.")
		elif int(business_level_value) != 0:
			return _reject_snapshot("Manual expansion snapshots cannot include an automatic business level.")
		candidate[key] = {
			"chunk_id": _make_chunk_id(coordinate),
			"chunk_x": coordinate.x,
			"chunk_y": coordinate.y,
			"chunk_type": chunk_type,
			"purchase_cost": int(purchase_cost_value),
			"ownership_source": str(ownership_source_value),
			"business_level": int(business_level_value)
		}

	if not _are_chunks_connected_to_core(candidate):
		return _reject_snapshot("Expansion snapshot contains a disconnected chunk region.")

	_expansion_chunks = candidate
	expansion_snapshot_restored.emit(_expansion_chunks.size())
	return true


func _get_claim_rejection_reason(
	chunk_coordinate: Vector2i,
	chunk_type: String
) -> String:
	if not _initialized:
		return "expansion_system_not_initialized"
	if not _grid_data.is_valid_chunk_coordinate(chunk_coordinate):
		return "chunk_coordinate_out_of_range"
	if _grid_data.is_core_chunk(chunk_coordinate):
		return "chunk_belongs_to_core_property"
	if not SUPPORTED_CHUNK_TYPES.has(chunk_type):
		return "unsupported_chunk_type"
	if _expansion_chunks.has(_coordinate_key(chunk_coordinate)):
		return "chunk_already_claimed"
	if _expansion_chunks.size() >= _grid_data.max_expansion_chunks:
		return "maximum_expansion_chunks_reached"

	var candidate: Dictionary = _expansion_chunks.duplicate(true)
	candidate[_coordinate_key(chunk_coordinate)] = {
		"chunk_x": chunk_coordinate.x,
		"chunk_y": chunk_coordinate.y,
		"chunk_type": chunk_type
	}
	if not _are_chunks_connected_to_core(candidate):
		return "chunk_must_connect_to_existing_property"
	return ""


func _are_chunks_connected_to_core(candidate: Dictionary) -> bool:
	if candidate.is_empty():
		return true

	var visited: Dictionary = {}
	var frontier: Array[Vector2i] = []
	for record_variant in candidate.values():
		if typeof(record_variant) != TYPE_DICTIONARY:
			return false
		var record: Dictionary = record_variant
		var coordinate := Vector2i(
			int(record.get("chunk_x", 2147483647)),
			int(record.get("chunk_y", 2147483647))
		)
		if _is_edge_adjacent_to_core(coordinate):
			var key: String = _coordinate_key(coordinate)
			if not visited.has(key):
				visited[key] = true
				frontier.append(coordinate)

	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		for offset in NEIGHBOR_OFFSETS:
			var neighbor: Vector2i = current + offset
			var neighbor_key: String = _coordinate_key(neighbor)
			if candidate.has(neighbor_key) and not visited.has(neighbor_key):
				visited[neighbor_key] = true
				frontier.append(neighbor)

	return visited.size() == candidate.size()


func _is_edge_adjacent_to_core(coordinate: Vector2i) -> bool:
	var core_rect: Rect2i = _grid_data.get_core_chunk_rect()
	var left: int = core_rect.position.x
	var top: int = core_rect.position.y
	var right: int = core_rect.position.x + core_rect.size.x - 1
	var bottom: int = core_rect.position.y + core_rect.size.y - 1
	if coordinate.x == left - 1 and coordinate.y >= top and coordinate.y <= bottom:
		return true
	if coordinate.x == right + 1 and coordinate.y >= top and coordinate.y <= bottom:
		return true
	if coordinate.y == top - 1 and coordinate.x >= left and coordinate.x <= right:
		return true
	if coordinate.y == bottom + 1 and coordinate.x >= left and coordinate.x <= right:
		return true
	return false


func _sort_coordinates(left: Vector2i, right: Vector2i) -> bool:
	if left.y == right.y:
		return left.x < right.x
	return left.y < right.y


func _coordinate_key(coordinate: Vector2i) -> String:
	return "%d,%d" % [coordinate.x, coordinate.y]


func _make_chunk_id(coordinate: Vector2i) -> String:
	return "expansion_%s_%s" % [
		_format_coordinate(coordinate.x),
		_format_coordinate(coordinate.y)
	]


func _format_coordinate(value: int) -> String:
	if value < 0:
		return "n%d" % absi(value)
	return "p%d" % value


func _is_integer_value(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var numeric_value: float = float(value)
	return is_finite(numeric_value) and is_equal_approx(numeric_value, roundf(numeric_value))


func _reject_snapshot(reason: String) -> bool:
	expansion_snapshot_rejected.emit(reason)
	return false
