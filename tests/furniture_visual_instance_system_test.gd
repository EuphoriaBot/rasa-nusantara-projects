extends Node

const FURNITURE_CATALOG: FurnitureCatalog = preload(
	"res://data/furniture/furniture_catalog.tres"
)
const LAYOUT_CATALOG: RestaurantLayoutCatalog = preload(
	"res://data/restaurant_layouts/restaurant_layout_catalog.tres"
)
const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const VISUAL_CATALOG: BusinessVisualStageCatalog = preload(
	"res://data/business_visual_stages/business_visual_stage_catalog.tres"
)

const VISUAL_CONTROLLER_SCRIPT: Script = preload(
	"res://scripts/systems/business_visual_stage_controller.gd"
)
const LAYOUT_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_system.gd"
)
const OCCUPANCY_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_occupancy_system.gd"
)
const PLACEMENT_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/furniture_placement_system.gd"
)
const VISUAL_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/furniture_visual_instance_system.gd"
)

var _passed: int = 0
var _warnings: Array[String] = []


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var environment_root: Node2D = Node2D.new()
	environment_root.name = "FurnitureVisualTestEnvironment"
	environment_root.position = Vector2(137.0, -84.0)
	environment_root.rotation = deg_to_rad(17.0)
	environment_root.scale = Vector2(1.15, 0.9)
	add_child(environment_root)

	var visual_controller = VISUAL_CONTROLLER_SCRIPT.new()
	visual_controller.name = "FurnitureVisualTestStageController"
	add_child(visual_controller)
	assert(visual_controller.setup(
		environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))
	_pass("Visual test initializes against a transformed restaurant environment")

	var layout_system = LAYOUT_SYSTEM_SCRIPT.new()
	layout_system.name = "FurnitureVisualTestLayoutSystem"
	add_child(layout_system)
	assert(layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		visual_controller,
		1
	))

	var occupancy_system = OCCUPANCY_SYSTEM_SCRIPT.new()
	occupancy_system.name = "FurnitureVisualTestOccupancySystem"
	add_child(occupancy_system)
	assert(occupancy_system.setup(layout_system))

	var catalog: FurnitureCatalog = _make_test_catalog()
	assert(catalog.is_valid())
	var placement_system = PLACEMENT_SYSTEM_SCRIPT.new()
	placement_system.name = "FurnitureVisualTestPlacementSystem"
	add_child(placement_system)
	assert(placement_system.setup(catalog, layout_system, occupancy_system))

	var visual_system = VISUAL_SYSTEM_SCRIPT.new()
	visual_system.name = "FurnitureVisualInstanceSystem"
	environment_root.add_child(visual_system)
	visual_system.visual_instance_warning.connect(_on_visual_warning)
	assert(visual_system.setup(
		catalog,
		placement_system,
		layout_system,
		occupancy_system
	))
	assert(visual_system.is_initialized())
	_pass("Visual instance manager initializes against catalog, placement, layout, and occupancy")

	assert(visual_system.global_transform.is_equal_approx(
		visual_controller.get_active_stage().global_transform
	))
	_pass("Visual manager transform follows the active business stage rotation and scale")

	assert(visual_controller.apply_business_level(2))
	assert(placement_system.set_owned_count("small_dining_table", 2))
	assert(placement_system.select_furniture("small_dining_table"))
	assert(placement_system.rotate_selected(true))
	var table_cell: Vector2i = _find_valid_selected_cell(placement_system, layout_system)
	assert(table_cell.x >= 0)
	assert(placement_system.set_preview_cell(table_cell))
	var table_placement_id: String = placement_system.place_selected("visual_table_01")
	assert(not table_placement_id.is_empty())
	assert(visual_system.has_visual_instance(table_placement_id))
	var table_visual: FurnitureVisualInstance = visual_system.get_visual_instance(table_placement_id)
	assert(table_visual != null)
	assert(table_visual.get_visual_mode() == "custom_scene")
	assert(absf(table_visual.rotation_degrees - 90.0) < 0.01)
	assert(table_visual.get_node_or_null("FurnitureArt/CustomArtMarker") != null)
	_pass("Placed furniture instantiates its assigned visual scene and placement rotation")

	var table_record: Dictionary = placement_system.get_placement(table_placement_id)
	var table_footprint: Vector2i = table_record.get("footprint_cells", Vector2i.ZERO)
	var expected_table_position: Vector2 = _expected_visual_center(
		layout_system,
		table_cell,
		table_footprint
	)
	assert(table_visual.position.distance_to(expected_table_position) < 0.01)
	_pass("Multi-cell visual is centered over its rotated occupancy footprint")

	var moved_cell: Vector2i = _find_valid_move_cell(
		layout_system,
		occupancy_system,
		table_placement_id,
		table_footprint,
		table_cell
	)
	assert(moved_cell.x >= 0)
	assert(placement_system.move_placement(table_placement_id, moved_cell))
	assert(table_visual.position.distance_to(
		_expected_visual_center(layout_system, moved_cell, table_footprint)
	) < 0.01)
	_pass("Visual instance follows furniture movement without losing its art scene")

	assert(placement_system.remove_placement(table_placement_id))
	assert(not visual_system.has_visual_instance(table_placement_id))
	_pass("Removing a placement also removes its visual instance")

	assert(placement_system.set_owned_count("potted_plant", 1))
	assert(placement_system.select_furniture("potted_plant"))
	var plant_cell: Vector2i = _find_valid_selected_cell(placement_system, layout_system)
	assert(plant_cell.x >= 0)
	assert(placement_system.set_preview_cell(plant_cell))
	var plant_placement_id: String = placement_system.place_selected("visual_plant_01")
	assert(not plant_placement_id.is_empty())
	var plant_visual: FurnitureVisualInstance = visual_system.get_visual_instance(plant_placement_id)
	assert(plant_visual != null)
	assert(plant_visual.get_visual_mode() == "placeholder")
	_pass("Furniture without a final asset receives a visible category placeholder")

	assert(placement_system.set_owned_count("floor_lamp", 1))
	assert(placement_system.select_furniture("floor_lamp"))
	var lamp_cell: Vector2i = _find_valid_selected_cell(placement_system, layout_system)
	assert(lamp_cell.x >= 0)
	assert(placement_system.set_preview_cell(lamp_cell))
	var lamp_placement_id: String = placement_system.place_selected("visual_lamp_01")
	assert(not lamp_placement_id.is_empty())
	var lamp_visual: FurnitureVisualInstance = visual_system.get_visual_instance(lamp_placement_id)
	assert(lamp_visual != null)
	assert(lamp_visual.get_visual_mode() == "placeholder")
	assert(_warnings.has("visual_scene_root_must_be_node2d"))
	_pass("Invalid visual scene roots fall back safely and report a visual warning")

	assert(visual_controller.apply_business_level(1))
	assert(not plant_visual.visible)
	assert(not lamp_visual.visible)
	_pass("Visual instances hide when the active business layout no longer permits furniture")

	assert(visual_controller.apply_business_level(2))
	assert(visual_system.global_transform.is_equal_approx(
		visual_controller.get_active_stage().global_transform
	))
	_pass("Visual manager resynchronizes its transform after a business-stage change")

	occupancy_system.clear_all_placements()
	assert(visual_system.get_visual_instance_count() == 0)
	_pass("Clearing occupancy placements clears all corresponding visual instances")

	print("[SUCCESS] All FurnitureVisualInstanceSystem tests passed! (%d checks)" % _passed)


func _make_test_catalog() -> FurnitureCatalog:
	var catalog: FurnitureCatalog = FurnitureCatalog.new()
	var custom_scene: PackedScene = _make_custom_visual_scene()
	var invalid_scene: PackedScene = _make_invalid_visual_scene()
	for item in FURNITURE_CATALOG.get_all_furniture():
		if item.furniture_id == "small_dining_table":
			item.visual_scene = custom_scene
		elif item.furniture_id == "potted_plant":
			# Keep a deliberate no-scene case to verify placeholder fallback.
			item.visual_scene = null
		elif item.furniture_id == "floor_lamp":
			item.visual_scene = invalid_scene
		catalog.furniture_items.append(item)
	return catalog


func _make_custom_visual_scene() -> PackedScene:
	var root: Node2D = Node2D.new()
	root.name = "CustomFurnitureScene"
	var marker: Node2D = Node2D.new()
	marker.name = "CustomArtMarker"
	root.add_child(marker)
	marker.owner = root
	var packed_scene: PackedScene = PackedScene.new()
	assert(packed_scene.pack(root) == OK)
	root.free()
	return packed_scene


func _make_invalid_visual_scene() -> PackedScene:
	var root: Node = Node.new()
	root.name = "InvalidVisualRoot"
	var packed_scene: PackedScene = PackedScene.new()
	assert(packed_scene.pack(root) == OK)
	root.free()
	return packed_scene


func _find_valid_selected_cell(
	placement_system: FurniturePlacementSystem,
	layout_system: RestaurantLayoutSystem
) -> Vector2i:
	var dimensions: Vector2i = layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell: Vector2i = Vector2i(x, y)
			if placement_system.can_place_selected_at(cell):
				return cell
	return Vector2i(-1, -1)


func _find_valid_move_cell(
	layout_system: RestaurantLayoutSystem,
	occupancy_system: RestaurantLayoutOccupancySystem,
	_placement_id: String,
	footprint: Vector2i,
	excluded_cell: Vector2i
) -> Vector2i:
	var dimensions: Vector2i = layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell: Vector2i = Vector2i(x, y)
			if cell == excluded_cell:
				continue
			if not layout_system.can_place_cells(cell, footprint):
				continue
			if occupancy_system.can_place("visual_move_probe", cell, footprint):
				return cell
	return Vector2i(-1, -1)


func _expected_visual_center(
	layout_system: RestaurantLayoutSystem,
	top_left_cell: Vector2i,
	footprint: Vector2i
) -> Vector2:
	var cell_size: Vector2i = layout_system.get_cell_size()
	return layout_system.cell_to_local(top_left_cell) + Vector2(
		float((footprint.x - 1) * cell_size.x) * 0.5,
		float((footprint.y - 1) * cell_size.y) * 0.5
	)


func _on_visual_warning(_placement_id: String, reason: String) -> void:
	_warnings.append(reason)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)
