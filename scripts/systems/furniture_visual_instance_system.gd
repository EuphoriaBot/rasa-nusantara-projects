class_name FurnitureVisualInstanceSystem
extends Node2D

signal setup_rejected(reason: String)
signal visual_instance_created(
	placement_id: String,
	furniture_id: String,
	visual_mode: String
)
signal visual_instance_removed(placement_id: String, furniture_id: String)
signal visual_instance_warning(placement_id: String, reason: String)
signal visual_transform_updated(placement_id: String, local_position: Vector2)

const REASON_INVALID_DEPENDENCIES: String = "invalid_visual_system_dependencies"
const REASON_MISSING_NODE2D_PARENT: String = "visual_system_requires_node2d_parent"
const REASON_INVALID_GRID_TRANSFORM: String = "could_not_resolve_active_grid_transform"
const REASON_INVALID_FURNITURE: String = "furniture_visual_data_missing"
const REASON_INVALID_FOOTPRINT: String = "furniture_visual_footprint_invalid"
const REASON_INVALID_SCENE_ROOT: String = "visual_scene_root_must_be_node2d"

var _catalog: FurnitureCatalog
var _placement_system: FurniturePlacementSystem
var _layout_system: RestaurantLayoutSystem
var _occupancy_system: RestaurantLayoutOccupancySystem
var _visual_instances: Dictionary = {}
var _initialized: bool = false


func setup(
	catalog: FurnitureCatalog,
	placement_system: FurniturePlacementSystem,
	layout_system: RestaurantLayoutSystem,
	occupancy_system: RestaurantLayoutOccupancySystem
) -> bool:
	if _initialized:
		return _reject_setup("Furniture visual instance system is already initialized.")
	if not (get_parent() is Node2D):
		return _reject_setup(REASON_MISSING_NODE2D_PARENT)
	if catalog == null or placement_system == null or layout_system == null or occupancy_system == null:
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if not catalog.is_valid():
		return _reject_setup("Furniture visual catalog validation failed.")
	if not placement_system.is_initialized() or not layout_system.is_initialized():
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if not occupancy_system.is_initialized():
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if not placement_system.has_method("get_placement_ids") or not placement_system.has_method("get_placement"):
		return _reject_setup("Placement system does not expose placement lookup.")
	if not placement_system.has_method("has_placement"):
		return _reject_setup("Placement system does not expose placement identity checks.")
	if not placement_system.has_signal("furniture_placed"):
		return _reject_setup("Placement system lacks the furniture_placed signal.")
	if not placement_system.has_signal("furniture_moved"):
		return _reject_setup("Placement system lacks the furniture_moved signal.")
	if not placement_system.has_signal("furniture_removed"):
		return _reject_setup("Placement system lacks the furniture_removed signal.")
	if not layout_system.has_signal("layout_changed"):
		return _reject_setup("Layout system lacks the layout_changed signal.")
	if not layout_system.has_method("cell_to_world") or not layout_system.has_method("cell_to_local"):
		return _reject_setup("Layout system lacks grid coordinate conversion.")
	if not layout_system.has_method("get_cell_size") or not layout_system.has_method("get_grid_dimensions"):
		return _reject_setup("Layout system lacks grid dimensions.")
	if not occupancy_system.has_signal("placement_validity_changed"):
		return _reject_setup("Occupancy system lacks placement_validity_changed.")
	if not occupancy_system.has_signal("layout_revalidated"):
		return _reject_setup("Occupancy system lacks layout_revalidated.")
	if not occupancy_system.has_signal("placement_removed"):
		return _reject_setup("Occupancy system lacks placement_removed.")
	if not occupancy_system.has_signal("placements_cleared"):
		return _reject_setup("Occupancy system lacks placements_cleared.")

	_catalog = catalog
	_placement_system = placement_system
	_layout_system = layout_system
	_occupancy_system = occupancy_system

	if not _synchronize_stage_transform():
		_clear_setup_state()
		return _reject_setup(REASON_INVALID_GRID_TRANSFORM)

	_placement_system.furniture_placed.connect(_on_furniture_placed)
	_placement_system.furniture_moved.connect(_on_furniture_moved)
	_placement_system.furniture_removed.connect(_on_furniture_removed)
	_layout_system.layout_changed.connect(_on_layout_changed)
	_occupancy_system.placement_validity_changed.connect(_on_placement_validity_changed)
	_occupancy_system.layout_revalidated.connect(_on_layout_revalidated)
	_occupancy_system.placement_removed.connect(_on_occupancy_placement_removed)
	_occupancy_system.placements_cleared.connect(_on_placements_cleared)

	_initialized = true
	_refresh_all_instances()
	return true


func is_initialized() -> bool:
	return _initialized


func get_visual_instance(placement_id: String) -> FurnitureVisualInstance:
	if not _initialized or not _visual_instances.has(placement_id):
		return null
	return _visual_instances[placement_id] as FurnitureVisualInstance


func has_visual_instance(placement_id: String) -> bool:
	return get_visual_instance(placement_id) != null


func get_visual_instance_count() -> int:
	if not _initialized:
		return 0
	return _visual_instances.size()


func get_visual_placement_ids() -> Array[String]:
	var result: Array[String] = []
	if not _initialized:
		return result
	for placement_id_variant in _visual_instances.keys():
		result.append(str(placement_id_variant))
	result.sort()
	return result


func refresh_visuals() -> bool:
	if not _initialized:
		return false
	if not _synchronize_stage_transform():
		return false
	_refresh_all_instances()
	return true


func _refresh_all_instances() -> void:
	if not _initialized:
		return
	var placement_ids: Array[String] = _placement_system.get_placement_ids()
	for placement_id in placement_ids:
		_upsert_visual_instance(placement_id)

	var stale_ids: Array[String] = []
	for placement_id_variant in _visual_instances.keys():
		var placement_id: String = str(placement_id_variant)
		if not _placement_system.has_placement(placement_id):
			stale_ids.append(placement_id)
	for placement_id in stale_ids:
		_remove_visual_instance(placement_id, "")


func _upsert_visual_instance(placement_id: String) -> void:
	if not _initialized:
		return
	var placement_data: Dictionary = _placement_system.get_placement(placement_id)
	if placement_data.is_empty():
		_remove_visual_instance(placement_id, "")
		return

	var furniture_id: String = str(placement_data.get("furniture_id", ""))
	var furniture: FurnitureData = _catalog.get_furniture(furniture_id)
	if furniture == null:
		_remove_visual_instance(placement_id, furniture_id)
		visual_instance_warning.emit(placement_id, REASON_INVALID_FURNITURE)
		return

	var footprint: Vector2i = placement_data.get("footprint_cells", Vector2i.ZERO)
	if footprint.x <= 0 or footprint.y <= 0:
		_remove_visual_instance(placement_id, furniture_id)
		visual_instance_warning.emit(placement_id, REASON_INVALID_FOOTPRINT)
		return

	if not bool(placement_data.get("is_valid", false)):
		var invalid_instance: FurnitureVisualInstance = get_visual_instance(placement_id)
		if invalid_instance != null:
			invalid_instance.visible = false
		return

	var instance: FurnitureVisualInstance = get_visual_instance(placement_id)
	if instance == null:
		instance = FurnitureVisualInstance.new()
		instance.name = "FurnitureVisual_%s" % placement_id
		if not instance.setup(furniture, _layout_system.get_cell_size()):
			instance.free()
			visual_instance_warning.emit(placement_id, "furniture_visual_instance_setup_failed")
			return
		add_child(instance)
		_visual_instances[placement_id] = instance
		if instance.get_visual_mode() == "placeholder" and furniture.visual_scene != null:
			visual_instance_warning.emit(placement_id, REASON_INVALID_SCENE_ROOT)
		visual_instance_created.emit(
			placement_id,
			furniture_id,
			instance.get_visual_mode()
		)

	var cell_size: Vector2i = _layout_system.get_cell_size()
	var top_left_cell: Vector2i = placement_data.get(
		"top_left_cell",
		Vector2i(-1, -1)
	)
	var local_first_cell_center: Vector2 = _layout_system.cell_to_local(top_left_cell)
	var center_offset: Vector2 = Vector2(
		float((footprint.x - 1) * cell_size.x) * 0.5,
		float((footprint.y - 1) * cell_size.y) * 0.5
	)
	instance.position = local_first_cell_center + center_offset
	instance.rotation = deg_to_rad(
		float(placement_data.get("rotation_degrees", 0))
	)
	instance.visible = true
	visual_transform_updated.emit(placement_id, instance.position)


func _remove_visual_instance(placement_id: String, furniture_id: String) -> void:
	if not _visual_instances.has(placement_id):
		return
	var instance: FurnitureVisualInstance = _visual_instances[placement_id]
	if furniture_id.is_empty():
		furniture_id = instance.get_furniture_id()
	_visual_instances.erase(placement_id)
	if is_instance_valid(instance):
		instance.queue_free()
	visual_instance_removed.emit(placement_id, furniture_id)


func _synchronize_stage_transform() -> bool:
	if not is_instance_valid(_layout_system):
		return false
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	var cell_size: Vector2i = _layout_system.get_cell_size()
	if dimensions.x < 2 or dimensions.y < 2 or cell_size.x <= 0 or cell_size.y <= 0:
		return false

	var origin_cell: Vector2i = Vector2i.ZERO
	var origin_world: Vector2 = _layout_system.cell_to_world(origin_cell)
	var next_x_world: Vector2 = _layout_system.cell_to_world(Vector2i.RIGHT)
	var next_y_world: Vector2 = _layout_system.cell_to_world(Vector2i.DOWN)
	var axis_x: Vector2 = (next_x_world - origin_world) / float(cell_size.x)
	var axis_y: Vector2 = (next_y_world - origin_world) / float(cell_size.y)
	if axis_x.length_squared() <= 0.0001 or axis_y.length_squared() <= 0.0001:
		return false

	var profile: RestaurantLayoutProfileData = _layout_system.get_active_profile()
	if profile == null:
		return false
	var grid_origin_world: Vector2 = (
		origin_world
		- axis_x * float(cell_size.x) * 0.5
		- axis_y * float(cell_size.y) * 0.5
	)
	# cell_to_local() returns coordinates relative to the stage origin and
	# already includes profile.grid_origin. Keep the manager transform aligned
	# to the stage origin to avoid applying the grid offset twice.
	var stage_origin_world: Vector2 = (
		grid_origin_world
		- axis_x * profile.grid_origin.x
		- axis_y * profile.grid_origin.y
	)
	global_transform = Transform2D(axis_x, axis_y, stage_origin_world)
	return true


func _on_furniture_placed(
	placement_id: String,
	_furniture_id: String,
	_top_left_cell: Vector2i,
	_footprint_cells: Vector2i,
	_rotation_degrees: int
) -> void:
	_upsert_visual_instance(placement_id)


func _on_furniture_moved(
	placement_id: String,
	_furniture_id: String,
	_previous_top_left_cell: Vector2i,
	_new_top_left_cell: Vector2i
) -> void:
	_upsert_visual_instance(placement_id)


func _on_furniture_removed(placement_id: String, furniture_id: String) -> void:
	_remove_visual_instance(placement_id, furniture_id)


func _on_layout_changed(
	_business_level: int,
	_layout_id: String,
	_display_name: String
) -> void:
	if not _initialized:
		return
	if not _synchronize_stage_transform():
		for instance_variant in _visual_instances.values():
			var instance: FurnitureVisualInstance = instance_variant as FurnitureVisualInstance
			if is_instance_valid(instance):
				instance.visible = false
		return
	_refresh_all_instances()


func _on_placement_validity_changed(
	placement_id: String,
	_is_valid: bool,
	_reason: String
) -> void:
	_upsert_visual_instance(placement_id)


func _on_layout_revalidated(
	_business_level: int,
	_active_placement_count: int,
	_invalid_placement_count: int
) -> void:
	if _initialized:
		_refresh_all_instances()


func _on_occupancy_placement_removed(placement_id: String) -> void:
	_remove_visual_instance(placement_id, "")


func _on_placements_cleared(_removed_count: int) -> void:
	var placement_ids: Array[String] = get_visual_placement_ids()
	for placement_id in placement_ids:
		_remove_visual_instance(placement_id, "")


func _reject_setup(reason: String) -> bool:
	setup_rejected.emit(reason)
	return false


func _clear_setup_state() -> void:
	_catalog = null
	_placement_system = null
	_layout_system = null
	_occupancy_system = null
	_initialized = false
