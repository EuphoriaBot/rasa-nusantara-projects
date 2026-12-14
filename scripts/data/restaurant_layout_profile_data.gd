class_name RestaurantLayoutProfileData
extends Resource

@export_group("Layout Identity")
@export var business_level: int = 0
@export var layout_id: String = ""
@export var display_name: String = ""

@export_group("Grid")
@export var cell_size: Vector2i = Vector2i(32, 32)
@export var grid_origin: Vector2 = Vector2.ZERO
@export var grid_dimensions: Vector2i = Vector2i.ZERO

@export_group("Placement")
@export var furniture_placement_enabled: bool = false
@export var buildable_zones: Array[Rect2] = []
@export var reserved_customer_zones: Array[Rect2] = []
@export var reserved_station_zones: Array[Rect2] = []
@export var reserved_structure_zones: Array[Rect2] = []


func validate() -> String:
	if business_level < 1:
		return "Restaurant layout business level must be positive."
	if not _is_valid_id(layout_id):
		return "Restaurant layout ID is invalid."
	if display_name.strip_edges().is_empty():
		return "Restaurant layout display name cannot be empty."
	if cell_size.x <= 0 or cell_size.y <= 0:
		return "Restaurant layout cell size must be positive."
	if not _is_finite_vector2(grid_origin):
		return "Restaurant layout grid origin must be finite."
	if grid_dimensions.x <= 0 or grid_dimensions.y <= 0:
		return "Restaurant layout grid dimensions must be positive."

	var total_cells: int = grid_dimensions.x * grid_dimensions.y
	if total_cells > 16384:
		return "Restaurant layout grid exceeds the supported cell limit."

	if furniture_placement_enabled and buildable_zones.is_empty():
		return "Furniture placement requires at least one buildable zone."
	if not furniture_placement_enabled and not buildable_zones.is_empty():
		return "A layout without furniture placement cannot expose buildable zones."

	var grid_bounds: Rect2 = get_grid_bounds()
	var zone_error: String = _validate_zone_array(
		buildable_zones,
		grid_bounds,
		"Buildable"
	)
	if not zone_error.is_empty():
		return zone_error

	for zone_index in range(buildable_zones.size()):
		for other_index in range(zone_index + 1, buildable_zones.size()):
			if buildable_zones[zone_index].intersects(
				buildable_zones[other_index]
			):
				return "Buildable zones cannot overlap."

	zone_error = _validate_zone_array(
		reserved_customer_zones,
		grid_bounds,
		"Customer-reserved"
	)
	if not zone_error.is_empty():
		return zone_error

	zone_error = _validate_zone_array(
		reserved_station_zones,
		grid_bounds,
		"Station-reserved"
	)
	if not zone_error.is_empty():
		return zone_error

	zone_error = _validate_zone_array(
		reserved_structure_zones,
		grid_bounds,
		"Structure-reserved"
	)
	if not zone_error.is_empty():
		return zone_error

	if business_level == 1 and furniture_placement_enabled:
		return "The starting cart level must not enable furniture placement."

	return ""


func is_valid() -> bool:
	return validate().is_empty()


func get_grid_pixel_size() -> Vector2i:
	return Vector2i(
		grid_dimensions.x * cell_size.x,
		grid_dimensions.y * cell_size.y
	)


func get_grid_bounds() -> Rect2:
	return Rect2(
		grid_origin,
		Vector2(
			grid_dimensions.x * cell_size.x,
			grid_dimensions.y * cell_size.y
		)
	)


func local_to_cell(local_position: Vector2) -> Vector2i:
	if cell_size.x <= 0 or cell_size.y <= 0:
		return Vector2i(-1, -1)

	return Vector2i(
		floori((local_position.x - grid_origin.x) / float(cell_size.x)),
		floori((local_position.y - grid_origin.y) / float(cell_size.y))
	)


func cell_to_local(cell: Vector2i) -> Vector2:
	return grid_origin + Vector2(
		(cell.x + 0.5) * cell_size.x,
		(cell.y + 0.5) * cell_size.y
	)


func get_cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(
		grid_origin + Vector2(
			cell.x * cell_size.x,
			cell.y * cell_size.y
		),
		Vector2(cell_size)
	)


func is_cell_in_bounds(cell: Vector2i) -> bool:
	return (
		cell.x >= 0
		and cell.y >= 0
		and cell.x < grid_dimensions.x
		and cell.y < grid_dimensions.y
	)


func is_cell_in_buildable_zone(cell: Vector2i) -> bool:
	if not furniture_placement_enabled or not is_cell_in_bounds(cell):
		return false

	var cell_rect: Rect2 = get_cell_rect(cell)
	for zone in buildable_zones:
		if zone.encloses(cell_rect):
			return true

	return false


func is_cell_reserved(cell: Vector2i) -> bool:
	if not is_cell_in_bounds(cell):
		return true

	var cell_rect: Rect2 = get_cell_rect(cell)
	for zone in reserved_customer_zones:
		if zone.intersects(cell_rect):
			return true
	for zone in reserved_station_zones:
		if zone.intersects(cell_rect):
			return true
	for zone in reserved_structure_zones:
		if zone.intersects(cell_rect):
			return true

	return false


func can_place_cells(
	top_left_cell: Vector2i,
	footprint_cells: Vector2i
) -> bool:
	if not furniture_placement_enabled:
		return false
	if footprint_cells.x <= 0 or footprint_cells.y <= 0:
		return false

	for y in range(top_left_cell.y, top_left_cell.y + footprint_cells.y):
		for x in range(top_left_cell.x, top_left_cell.x + footprint_cells.x):
			var cell := Vector2i(x, y)
			if not is_cell_in_buildable_zone(cell):
				return false
			if is_cell_reserved(cell):
				return false

	return true


func _validate_zone_array(
	zones: Array[Rect2],
	grid_bounds: Rect2,
	label: String
) -> String:
	for zone_index in range(zones.size()):
		var zone: Rect2 = zones[zone_index]
		if (
			not _is_finite_vector2(zone.position)
			or not _is_finite_vector2(zone.size)
		):
			return "%s zone contains a non-finite coordinate." % label
		if zone.size.x <= 0.0 or zone.size.y <= 0.0:
			return "%s zone must have a positive area." % label
		if not grid_bounds.encloses(zone):
			return "%s zone must be fully inside the layout grid." % label
		if not _is_grid_aligned(zone.position.x, grid_origin.x, cell_size.x):
			return "%s zone left edge must align to the grid." % label
		if not _is_grid_aligned(zone.position.y, grid_origin.y, cell_size.y):
			return "%s zone top edge must align to the grid." % label
		if not _is_grid_aligned(zone.size.x, 0.0, cell_size.x):
			return "%s zone width must be a multiple of the cell size." % label
		if not _is_grid_aligned(zone.size.y, 0.0, cell_size.y):
			return "%s zone height must be a multiple of the cell size." % label

	return ""


func _is_grid_aligned(
	value: float,
	origin: float,
	step: int
) -> bool:
	if step <= 0 or not is_finite(value) or not is_finite(origin):
		return false

	var steps: float = (value - origin) / float(step)
	return absf(steps - roundf(steps)) < 0.001


func _is_finite_vector2(value: Vector2) -> bool:
	return is_finite(value.x) and is_finite(value.y)


func _is_valid_id(value: String) -> bool:
	return (
		not value.is_empty()
		and value.is_valid_identifier()
		and value == value.to_lower()
	)
