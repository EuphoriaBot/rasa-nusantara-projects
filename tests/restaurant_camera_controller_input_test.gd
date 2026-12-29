extends Node

const EXPANSION_GRID: RestaurantExpansionGridData = preload(
	"res://data/expansion/restaurant_expansion_grid.tres"
)
const CAMERA_CONTROLLER_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_camera_controller.gd"
)

var _passed: int = 0


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var property_root := Node2D.new()
	property_root.name = "TestPropertyRoot"
	add_child(property_root)

	var expansion_system := RestaurantExpansionSystem.new()
	expansion_system.name = "TestRestaurantExpansionSystem"
	add_child(expansion_system)
	assert(expansion_system.setup(EXPANSION_GRID, property_root))

	var camera: RestaurantCameraController = (
		CAMERA_CONTROLLER_SCRIPT.new() as RestaurantCameraController
	)
	camera.name = "TestRestaurantCameraController"
	add_child(camera)
	assert(camera.setup(expansion_system))
	camera.global_position = Vector2(100.0, 100.0)

	# Left drag must not steal ordinary gameplay clicks when the property map
	# is closed.
	var initial_position: Vector2 = camera.global_position
	camera.set_expansion_navigation_mode(false)
	camera._unhandled_input(_mouse_button(MOUSE_BUTTON_LEFT, true))
	camera._unhandled_input(_mouse_motion(Vector2(40.0, 20.0)))
	assert(camera.global_position.is_equal_approx(initial_position))
	_pass("Left mouse drag does not pan during normal gameplay")

	# In map mode, left drag pans the camera and release ends the drag.
	camera.set_expansion_navigation_mode(true)
	camera._unhandled_input(_mouse_button(MOUSE_BUTTON_LEFT, true))
	camera._unhandled_input(_mouse_motion(Vector2(40.0, 20.0)))
	var expected_left_position: Vector2 = initial_position - Vector2(40.0, 20.0)
	assert(camera.global_position.is_equal_approx(expected_left_position))
	camera._unhandled_input(_mouse_button(MOUSE_BUTTON_LEFT, false))
	_pass("Left mouse drag pans the property map and releases cleanly")

	# Closing map mode cancels an active left drag.
	camera._unhandled_input(_mouse_button(MOUSE_BUTTON_LEFT, true))
	camera.set_expansion_navigation_mode(false)
	var before_cancelled_motion: Vector2 = camera.global_position
	camera._unhandled_input(_mouse_motion(Vector2(25.0, 10.0)))
	assert(camera.global_position.is_equal_approx(before_cancelled_motion))
	camera._unhandled_input(_mouse_button(MOUSE_BUTTON_LEFT, false))
	_pass("Closing property map cancels an active left drag")

	# Preserve the existing middle-drag fallback in and out of map mode.
	camera._unhandled_input(_mouse_button(MOUSE_BUTTON_MIDDLE, true))
	camera._unhandled_input(_mouse_motion(Vector2(10.0, 5.0)))
	var expected_middle_position: Vector2 = before_cancelled_motion - Vector2(10.0, 5.0)
	assert(camera.global_position.is_equal_approx(expected_middle_position))
	camera._unhandled_input(_mouse_button(MOUSE_BUTTON_MIDDLE, false))
	_pass("Existing middle mouse drag remains supported")

	# Releasing or disabling navigation must not leave a stale drag state.
	camera._unhandled_input(_mouse_button(MOUSE_BUTTON_LEFT, true))
	camera.set_expansion_navigation_mode(true)
	camera.set_navigation_enabled(false)
	var before_disabled_motion: Vector2 = camera.global_position
	camera._unhandled_input(_mouse_motion(Vector2(30.0, 30.0)))
	assert(camera.global_position.is_equal_approx(before_disabled_motion))
	_pass("Disabling camera navigation safely cancels active dragging")
	camera.set_navigation_enabled(true)
	camera.set_expansion_navigation_mode(false)

	# The starting property keeps its familiar 0.5 minimum zoom. Larger owned
	# property bounds dynamically lower that limit so future Levels 21-50 can
	# still be inspected without changing a hard-coded zoom constant.
	var initial_min_zoom: float = camera.get_min_zoom_limit()
	assert(is_equal_approx(initial_min_zoom, RestaurantCameraController.MIN_ZOOM))
	_pass("Starter property retains the original minimum zoom level")

	# Claim a connected eastward chain to simulate a much larger late-game map.
	for chunk_x in range(4, 13):
		assert(expansion_system.claim_chunk(Vector2i(chunk_x, 0), "dining_area"))
	var expanded_min_zoom: float = camera.get_min_zoom_limit()
	assert(expanded_min_zoom < initial_min_zoom)
	assert(expanded_min_zoom >= RestaurantCameraController.ABSOLUTE_MIN_ZOOM)
	_pass("Minimum zoom-out limit decreases automatically as property bounds grow")

	assert(camera.set_zoom_level(expanded_min_zoom * 0.5))
	assert(is_equal_approx(camera.zoom.x, expanded_min_zoom))
	_pass("Programmatic zoom clamps to the dynamically calculated property fit")

	assert(camera.set_zoom_level(99.0))
	assert(is_equal_approx(camera.zoom.x, RestaurantCameraController.MAX_ZOOM))
	assert(not camera.set_zoom_level(INF))
	_pass("Zoom-in maximum remains unchanged and non-finite zoom is rejected")

	print("[SUCCESS] All RestaurantCameraControllerInput tests passed! (%d checks)" % _passed)
	camera.queue_free()
	expansion_system.queue_free()
	property_root.queue_free()
	queue_free()


func _mouse_button(button_index: MouseButton, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button_index
	event.pressed = pressed
	return event


func _mouse_motion(relative: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	return event


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)
