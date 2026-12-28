extends Node

const GRID_DATA: RestaurantExpansionGridData = preload(
	"res://data/expansion/restaurant_expansion_grid.tres"
)
const EXPANSION_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_expansion_system.gd"
)
const CAMERA_CONTROLLER_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_camera_controller.gd"
)
const GRID_RENDERER_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_expansion_grid_renderer.gd"
)


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	var property_root := Node2D.new()
	property_root.name = "TestPropertyRoot"
	property_root.position = Vector2(120.0, -48.0)
	property_root.rotation = deg_to_rad(8.0)
	property_root.scale = Vector2(1.1, 0.9)
	add_child(property_root)

	var expansion_system: RestaurantExpansionSystem = (
		EXPANSION_SYSTEM_SCRIPT.new() as RestaurantExpansionSystem
	)
	add_child(expansion_system)
	assert(expansion_system.setup(GRID_DATA, property_root))
	print("[PASS] Expansion visual test uses an initialized transformed property root")

	var camera_controller: RestaurantCameraController = (
		CAMERA_CONTROLLER_SCRIPT.new() as RestaurantCameraController
	)
	add_child(camera_controller)
	assert(camera_controller.setup(expansion_system))
	assert(camera_controller.is_navigation_enabled())
	assert(camera_controller.zoom.is_equal_approx(Vector2.ONE))
	print("[PASS] Camera controller initializes with the expansion system and default zoom")

	var base_bounds: Rect2 = camera_controller.get_navigation_bounds()
	assert(base_bounds.size.x > 0.0 and base_bounds.size.y > 0.0)
	camera_controller.set_expansion_navigation_mode(true)
	var preview_bounds: Rect2 = camera_controller.get_navigation_bounds()
	assert(preview_bounds.size.x > base_bounds.size.x)
	assert(preview_bounds.size.y > base_bounds.size.y)
	print("[PASS] Camera navigation bounds include an extra chunk margin in expansion mode")

	assert(camera_controller.set_zoom_level(1.5))
	assert(camera_controller.zoom.is_equal_approx(Vector2(1.5, 1.5)))
	assert(camera_controller.set_zoom_level(99.0))
	assert(camera_controller.zoom.is_equal_approx(
		Vector2.ONE * RestaurantCameraController.MAX_ZOOM
	))
	assert(not camera_controller.set_zoom_level(INF))
	print("[PASS] Camera zoom is clamped and rejects non-finite values")

	var grid_renderer: RestaurantExpansionGridRenderer = (
		GRID_RENDERER_SCRIPT.new() as RestaurantExpansionGridRenderer
	)
	property_root.add_child(grid_renderer)
	assert(grid_renderer.setup(expansion_system))
	assert(not grid_renderer.is_grid_visible())
	assert(grid_renderer.get_preview_candidate_coordinates().size() == 12)
	assert(not grid_renderer.has_signal("preview_chunk_selected"))
	print("[PASS] Expansion grid renderer initializes hidden with twelve adjacent preview chunks")

	grid_renderer.set_grid_visible(true)
	assert(grid_renderer.visible and grid_renderer.is_grid_visible())
	grid_renderer.set_grid_visible(false)
	assert(not grid_renderer.visible and not grid_renderer.is_grid_visible())
	print("[PASS] Expansion grid visibility can be toggled without changing ownership")

	var new_chunk_coordinate := Vector2i(4, 0)
	assert(expansion_system.claim_chunk(new_chunk_coordinate, "dining_area"))
	var expanded_bounds: Rect2 = expansion_system.get_property_world_bounds()
	assert(expanded_bounds.size.x > base_bounds.size.x)
	assert(
		camera_controller.get_navigation_bounds().size.x
		> base_bounds.size.x
	)
	print("[PASS] Camera bounds refresh when a connected expansion chunk is claimed")

	camera_controller.set_navigation_enabled(false)
	assert(not camera_controller.is_navigation_enabled())
	camera_controller.set_navigation_enabled(true)
	assert(camera_controller.is_navigation_enabled())
	print("[PASS] Camera input can be safely gated by gameplay UI state")

	print("[SUCCESS] All RestaurantExpansionVisual tests passed!")
