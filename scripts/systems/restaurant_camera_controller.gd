extends Camera2D
class_name RestaurantCameraController

const MIN_ZOOM: float = 0.5
const MAX_ZOOM: float = 2.0
const ZOOM_FACTOR: float = 1.12
const PREVIEW_MARGIN_CHUNKS: int = 1

var _expansion_system: RestaurantExpansionSystem
var _navigation_enabled: bool = true
var _expansion_navigation_mode: bool = false
var _is_middle_dragging: bool = false
var _is_left_dragging: bool = false
var _last_navigation_bounds: Rect2 = Rect2()


func setup(expansion_system: RestaurantExpansionSystem) -> bool:
	if is_instance_valid(_expansion_system):
		return false
	if not is_instance_valid(expansion_system):
		return false
	if not expansion_system.is_initialized():
		return false

	_expansion_system = expansion_system
	if not _expansion_system.expansion_chunk_claimed.is_connected(
		_refresh_camera_limits
	):
		_expansion_system.expansion_chunk_claimed.connect(
			_refresh_camera_limits
		)
	if not _expansion_system.expansion_snapshot_restored.is_connected(
		_on_expansion_snapshot_restored
	):
		_expansion_system.expansion_snapshot_restored.connect(
			_on_expansion_snapshot_restored
		)

	position_smoothing_enabled = false
	zoom = Vector2.ONE
	make_current()
	_refresh_camera_limits()
	return true


func set_navigation_enabled(navigation_enabled: bool) -> void:
	_navigation_enabled = navigation_enabled
	if not navigation_enabled:
		_is_middle_dragging = false
		_is_left_dragging = false


func is_navigation_enabled() -> bool:
	return _navigation_enabled


func set_expansion_navigation_mode(expansion_mode_enabled: bool) -> void:
	if _expansion_navigation_mode == expansion_mode_enabled:
		return
	_expansion_navigation_mode = expansion_mode_enabled
	if not expansion_mode_enabled:
		_is_left_dragging = false
	_refresh_camera_limits()


func is_expansion_navigation_mode() -> bool:
	return _expansion_navigation_mode


func set_zoom_level(value: float) -> bool:
	if not is_finite(value):
		return false
	zoom = Vector2.ONE * clampf(value, MIN_ZOOM, MAX_ZOOM)
	if is_inside_tree():
		force_update_scroll()
	return true


func get_navigation_bounds() -> Rect2:
	return _last_navigation_bounds


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton

		# Left-drag is reserved for the read-only property map so normal
		# gameplay clicks and furniture placement remain unchanged.
		if mouse_button.button_index == MOUSE_BUTTON_LEFT:
			if not mouse_button.pressed:
				if _is_left_dragging:
					_is_left_dragging = false
					get_viewport().set_input_as_handled()
				return
			if not _expansion_navigation_mode or not _can_navigate_from_pointer():
				return
			_is_left_dragging = true
			get_viewport().set_input_as_handled()
			return

		if mouse_button.button_index == MOUSE_BUTTON_MIDDLE:
			if not mouse_button.pressed:
				if _is_middle_dragging:
					_is_middle_dragging = false
					get_viewport().set_input_as_handled()
				return
			if not _can_navigate_from_pointer():
				return
			_is_middle_dragging = true
			get_viewport().set_input_as_handled()
			return

		if not mouse_button.pressed or not _can_navigate_from_pointer():
			return
		if mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at_pointer(ZOOM_FACTOR)
			get_viewport().set_input_as_handled()
		elif mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at_pointer(1.0 / ZOOM_FACTOR)
			get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion:
		if not _is_middle_dragging and not _is_left_dragging:
			return
		if (
			 not _navigation_enabled
			 or get_tree().paused
			 or not is_instance_valid(_expansion_system)
			 or (_is_left_dragging and not _expansion_navigation_mode)
		):
			_is_middle_dragging = false
			_is_left_dragging = false
			return
		var motion := event as InputEventMouseMotion
		global_position -= motion.relative / zoom
		get_viewport().set_input_as_handled()


func _can_navigate_from_pointer() -> bool:
	if not _navigation_enabled:
		return false
	if not is_instance_valid(_expansion_system):
		return false
	if get_tree().paused:
		return false
	var hovered_control: Control = get_viewport().gui_get_hovered_control()
	if hovered_control != null and hovered_control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return false
	return true


func _zoom_at_pointer(factor: float) -> void:
	var world_before: Vector2 = get_global_mouse_position()
	var target_zoom: float = clampf(zoom.x * factor, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2.ONE * target_zoom
	force_update_scroll()
	var world_after: Vector2 = get_global_mouse_position()
	global_position += world_before - world_after
	force_update_scroll()


func _refresh_camera_limits(
	_chunk_coordinate: Vector2i = Vector2i.ZERO,
	_chunk_id: String = "",
	_chunk_type: String = ""
) -> void:
	if not is_instance_valid(_expansion_system):
		return
	var preview_margin: int = (
		PREVIEW_MARGIN_CHUNKS if _expansion_navigation_mode else 0
	)
	var bounds: Rect2 = _expansion_system.get_property_world_bounds(preview_margin)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	_last_navigation_bounds = bounds
	limit_left = floori(bounds.position.x)
	limit_top = floori(bounds.position.y)
	limit_right = ceili(bounds.end.x)
	limit_bottom = ceili(bounds.end.y)
	force_update_scroll()


func _on_expansion_snapshot_restored(_chunk_count: int) -> void:
	_refresh_camera_limits()
