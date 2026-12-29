class_name RestaurantLayoutSystem
extends Node

signal layout_changed(
	business_level: int,
	layout_id: String,
	display_name: String
)
signal layout_change_rejected(business_level: int, reason: String)
signal setup_rejected(reason: String)

const REASON_NOT_INITIALIZED: String = "layout_system_not_initialized"
const REASON_INVALID_LEVEL: String = "invalid_business_level"
const REASON_VISUAL_STAGE_MISMATCH: String = "visual_stage_and_layout_mismatch"

var _layout_catalog: RestaurantLayoutCatalog
var _business_catalog: BusinessLevelCatalog
var _visual_catalog: BusinessVisualStageCatalog
var _visual_stage_controller: Node
var _active_profile: RestaurantLayoutProfileData
var _initialized: bool = false


func setup(
	layout_catalog: RestaurantLayoutCatalog,
	business_catalog: BusinessLevelCatalog,
	visual_catalog: BusinessVisualStageCatalog,
	visual_stage_controller: Node,
	initial_business_level: int
) -> bool:
	if _initialized:
		return false
	if layout_catalog == null or business_catalog == null or visual_catalog == null:
		return false
	if not is_instance_valid(visual_stage_controller):
		return false

	var catalog_error: String = layout_catalog.validate_against_business_catalog(
		business_catalog,
		visual_catalog
	)
	if not catalog_error.is_empty():
		# Invalid setup is an expected, recoverable configuration rejection.
		# Report it through a signal instead of emitting an engine error.
		setup_rejected.emit(catalog_error)
		return false

	if not visual_stage_controller.has_method("get_active_business_level"):
		return false
	if not visual_stage_controller.has_method("get_active_visual_stage_id"):
		return false
	if not visual_stage_controller.has_method("get_active_stage"):
		return false
	if not visual_stage_controller.has_signal("stage_changed"):
		return false

	if not business_catalog.has_level(initial_business_level):
		return false
	var layout_level: int = mini(initial_business_level, visual_catalog.get_stage_count())
	var controller_level: int = int(
		visual_stage_controller.call("get_active_business_level")
	)
	if controller_level != layout_level:
		return false

	var initial_profile: RestaurantLayoutProfileData = (
		layout_catalog.get_profile_for_level(layout_level)
	)
	if initial_profile == null:
		return false

	var active_visual_id: String = str(
		visual_stage_controller.call("get_active_visual_stage_id")
	)
	if initial_profile.layout_id != active_visual_id:
		return false

	var active_stage: Node = visual_stage_controller.call("get_active_stage")
	if not (active_stage is Node2D):
		return false

	_layout_catalog = layout_catalog
	_business_catalog = business_catalog
	_visual_catalog = visual_catalog
	_visual_stage_controller = visual_stage_controller
	_active_profile = initial_profile

	var stage_changed_callback: Callable = Callable(
		self,
		"_on_visual_stage_changed"
	)
	if not _visual_stage_controller.is_connected(
		"stage_changed",
		stage_changed_callback
	):
		var connect_error: Error = _visual_stage_controller.connect(
			"stage_changed",
			stage_changed_callback
		)
		if connect_error != OK:
			_clear_setup_state()
			return false

	_initialized = true
	layout_changed.emit(
		_active_profile.business_level,
		_active_profile.layout_id,
		_active_profile.display_name
	)
	print(
		"[LAYOUT] Restaurant layout initialized: ",
		_active_profile.display_name,
		" (Level ",
		_active_profile.business_level,
		"), grid ",
		_active_profile.grid_dimensions.x,
		"x",
		_active_profile.grid_dimensions.y,
		"."
	)
	return true


func is_initialized() -> bool:
	return _initialized


func apply_business_level(business_level: int) -> bool:
	if not _initialized:
		return _reject_layout_change(
			business_level,
			REASON_NOT_INITIALIZED
		)

	if not is_instance_valid(_visual_stage_controller):
		return _reject_layout_change(
			business_level,
			"Business visual stage controller is unavailable."
		)

	if not _business_catalog.has_level(business_level):
		return _reject_layout_change(business_level, REASON_INVALID_LEVEL)
	var layout_level: int = mini(business_level, _visual_catalog.get_stage_count())
	var active_visual_level: int = int(
		_visual_stage_controller.call("get_active_business_level")
	)
	if active_visual_level != layout_level:
		return _reject_layout_change(
			business_level,
			REASON_VISUAL_STAGE_MISMATCH
		)

	var profile: RestaurantLayoutProfileData = (
		_layout_catalog.get_profile_for_level(layout_level)
	)
	if profile == null:
		return _reject_layout_change(
			business_level,
			REASON_INVALID_LEVEL
		)

	var active_visual_id: String = str(
		_visual_stage_controller.call("get_active_visual_stage_id")
	)
	if profile.layout_id != active_visual_id:
		return _reject_layout_change(
			business_level,
			REASON_VISUAL_STAGE_MISMATCH
		)

	if (
		_active_profile != null
		and _active_profile.business_level == profile.business_level
		and _active_profile.layout_id == profile.layout_id
	):
		return true

	_active_profile = profile
	layout_changed.emit(
		_active_profile.business_level,
		_active_profile.layout_id,
		_active_profile.display_name
	)
	print(
		"[LAYOUT] Restaurant layout changed: ",
		_active_profile.display_name,
		" (Level ",
		_active_profile.business_level,
		")."
	)
	return true


func get_active_profile() -> RestaurantLayoutProfileData:
	if not _initialized or _active_profile == null:
		return null
	return _active_profile.duplicate(true) as RestaurantLayoutProfileData


func get_active_business_level() -> int:
	if not _initialized or _active_profile == null:
		return 0
	return _active_profile.business_level


func get_active_layout_id() -> String:
	if not _initialized or _active_profile == null:
		return ""
	return _active_profile.layout_id


func get_active_display_name() -> String:
	if not _initialized or _active_profile == null:
		return ""
	return _active_profile.display_name


func is_furniture_placement_enabled() -> bool:
	if not _initialized or _active_profile == null:
		return false
	return _active_profile.furniture_placement_enabled


func get_cell_size() -> Vector2i:
	if not _initialized or _active_profile == null:
		return Vector2i.ZERO
	return _active_profile.cell_size


func get_grid_dimensions() -> Vector2i:
	if not _initialized or _active_profile == null:
		return Vector2i.ZERO
	return _active_profile.grid_dimensions


func get_grid_pixel_size() -> Vector2i:
	if not _initialized or _active_profile == null:
		return Vector2i.ZERO
	return _active_profile.get_grid_pixel_size()


func get_grid_bounds() -> Rect2:
	if not _initialized or _active_profile == null:
		return Rect2()
	return _active_profile.get_grid_bounds()


func local_to_cell(local_position: Vector2) -> Vector2i:
	if not _initialized or _active_profile == null:
		return Vector2i(-1, -1)
	return _active_profile.local_to_cell(local_position)


func cell_to_local(cell: Vector2i) -> Vector2:
	if not _initialized or _active_profile == null:
		return Vector2.ZERO
	if not _active_profile.is_cell_in_bounds(cell):
		return Vector2.ZERO
	return _active_profile.cell_to_local(cell)


func world_to_cell(world_position: Vector2) -> Vector2i:
	if not _initialized or _active_profile == null:
		return Vector2i(-1, -1)
	var active_stage: Node = _get_active_stage()
	if not (active_stage is Node2D):
		return Vector2i(-1, -1)
	var stage_local_position: Vector2 = (
		(active_stage as Node2D).to_local(world_position)
	)
	return _active_profile.local_to_cell(stage_local_position)


func cell_to_world(cell: Vector2i) -> Vector2:
	if not _initialized or _active_profile == null:
		return Vector2.ZERO
	if not _active_profile.is_cell_in_bounds(cell):
		return Vector2.ZERO
	var active_stage: Node = _get_active_stage()
	if not (active_stage is Node2D):
		return Vector2.ZERO
	return (active_stage as Node2D).to_global(
		_active_profile.cell_to_local(cell)
	)


func is_cell_in_bounds(cell: Vector2i) -> bool:
	if not _initialized or _active_profile == null:
		return false
	return _active_profile.is_cell_in_bounds(cell)


func is_cell_in_buildable_zone(cell: Vector2i) -> bool:
	if not _initialized or _active_profile == null:
		return false
	return _active_profile.is_cell_in_buildable_zone(cell)


func is_cell_reserved(cell: Vector2i) -> bool:
	if not _initialized or _active_profile == null:
		return true
	return _active_profile.is_cell_reserved(cell)


func can_place_cells(
	top_left_cell: Vector2i,
	footprint_cells: Vector2i
) -> bool:
	if not _initialized or _active_profile == null:
		return false
	return _active_profile.can_place_cells(
		top_left_cell,
		footprint_cells
	)


func get_buildable_zones() -> Array[Rect2]:
	if not _initialized or _active_profile == null:
		return []
	return _active_profile.buildable_zones.duplicate()


func get_reserved_customer_zones() -> Array[Rect2]:
	if not _initialized or _active_profile == null:
		return []
	return _active_profile.reserved_customer_zones.duplicate()


func get_reserved_station_zones() -> Array[Rect2]:
	if not _initialized or _active_profile == null:
		return []
	return _active_profile.reserved_station_zones.duplicate()


func get_reserved_structure_zones() -> Array[Rect2]:
	if not _initialized or _active_profile == null:
		return []
	return _active_profile.reserved_structure_zones.duplicate()


func _on_visual_stage_changed(
	business_level: int,
	_visual_stage_id: String,
	_display_name: String
) -> void:
	if not apply_business_level(business_level):
		push_error(
			"Restaurant layout could not follow business visual stage level %d."
			% business_level
		)


func _get_active_stage() -> Node:
	if not is_instance_valid(_visual_stage_controller):
		return null
	if not _visual_stage_controller.has_method("get_active_stage"):
		return null
	return _visual_stage_controller.call("get_active_stage") as Node


func _reject_layout_change(
	business_level: int,
	reason: String
) -> bool:
	layout_change_rejected.emit(business_level, reason)
	return false


func _clear_setup_state() -> void:
	_layout_catalog = null
	_business_catalog = null
	_visual_catalog = null
	_visual_stage_controller = null
	_active_profile = null
	_initialized = false
