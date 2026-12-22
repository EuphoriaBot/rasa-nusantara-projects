class_name ProductionStationVisual
extends Area2D

signal interaction_requested(station_id: String)
signal availability_changed(station_id: String, is_available: bool)
signal presentation_changed(station_id: String, presentation: Dictionary)

const INTERACTION_COLLISION_LAYER: int = 1

# Stable identity used to connect this visual to ProductionStationManager.
@export var station_id: String = ""
@export var display_name: String = ""
@export var cooking_action_label: String = "MEMASAK"

@onready var _station_name_label: Label = $VisualRoot/StationSign/StationName
@onready var _interaction_shape: CollisionShape2D = $InteractionShape
@onready var _status_panel: Panel = $VisualRoot/ProductionStatus/StatusPanel
@onready var _state_label: Label = $VisualRoot/ProductionStatus/StatusPanel/StateLabel
@onready var _order_label: Label = $VisualRoot/ProductionStatus/StatusPanel/OrderLabel
@onready var _progress_bar: ProgressBar = $VisualRoot/ProductionStatus/StatusPanel/ProgressBar
@onready var _queue_label: Label = $VisualRoot/ProductionStatus/StatusPanel/QueueLabel
@onready var _progress_value_label: Label = $VisualRoot/ProductionStatus/StatusPanel/ProgressValue
@onready var _activity_indicator: Polygon2D = $VisualRoot/ProductionStatus/ActivityIndicator
@onready var _employee_stand_point: Marker2D = $EmployeeStandPoint

var _station_manager: ProductionStationManager
var _station_available: bool = false
var _is_cooking: bool = false
var _current_progress: float = 0.0
var _queued_order_count: int = 0
var _active_order: Dictionary = {}
var _pulse_time: float = 0.0


func _ready() -> void:
	add_to_group("production_station_visual")
	# Use viewport-level hit testing as a reliable fallback for station clicks.
	# This runs after GUI controls, so buttons and panels keep their normal input.
	set_process_unhandled_input(true)
	_update_station_name()
	_set_interaction_enabled(false)
	_refresh_progress_presentation()

	# A visual may be bound before it enters the scene tree. Re-apply the
	# manager's authoritative state after onready references exist.
	if is_instance_valid(_station_manager):
		_apply_station_availability(
			_station_manager.is_station_unlocked(station_id)
		)
		_sync_station_snapshot()

	if station_id.strip_edges().is_empty():
		push_error("ProductionStationVisual requires a station_id.")


func configure(station_data: ProductionStationData) -> bool:
	if station_data == null or not station_data.is_valid():
		return false

	if station_id != station_data.station_id:
		return false

	display_name = station_data.display_name
	_update_station_name()
	return true


# Bind this visual to the authoritative station manager. All production
# progress is received through manager signals, never simulated locally.
func bind_station_manager(manager: ProductionStationManager) -> bool:
	if not is_instance_valid(manager) or not manager.is_initialized():
		return false

	if station_id.strip_edges().is_empty() or not manager.has_station(station_id):
		return false

	if is_instance_valid(_station_manager):
		return _station_manager == manager

	_station_manager = manager

	if not manager.station_availability_changed.is_connected(
		_on_station_availability_changed
	):
		manager.station_availability_changed.connect(
			_on_station_availability_changed
		)

	if not manager.station_progress_changed.is_connected(
		_on_station_progress_changed
	):
		manager.station_progress_changed.connect(
			_on_station_progress_changed
		)

	if not manager.station_cooking_state_changed.is_connected(
		_on_station_cooking_state_changed
	):
		manager.station_cooking_state_changed.connect(
			_on_station_cooking_state_changed
		)

	if not manager.station_active_order_changed.is_connected(
		_on_station_active_order_changed
	):
		manager.station_active_order_changed.connect(
			_on_station_active_order_changed
		)

	if not manager.station_queue_changed.is_connected(
		_on_station_queue_changed
	):
		manager.station_queue_changed.connect(
			_on_station_queue_changed
		)

	_apply_station_availability(manager.is_station_unlocked(station_id))
	_sync_station_snapshot()
	return true


func get_station_id() -> String:
	return station_id


func get_display_name() -> String:
	return display_name


func get_employee_stand_point() -> Marker2D:
	return _employee_stand_point


func is_station_available() -> bool:
	return _station_available


func is_interaction_enabled() -> bool:
	return (
		_station_available
		and is_visible_in_tree()
		and input_pickable
		and _station_manager != null
		and is_instance_valid(_station_manager)
		and _station_manager.is_station_unlocked(station_id)
	)


func get_progress_presentation_state() -> Dictionary:
	return {
		"station_id": station_id,
		"is_available": _station_available,
		"is_cooking": _is_cooking,
		"progress": _current_progress,
		"queued_orders": _queued_order_count,
		"active_product_name": str(_active_order.get("product_name", "")),
		"action_label": cooking_action_label
	}


func request_interaction() -> bool:
	if not is_interaction_enabled():
		return false

	var station: ProductionStation = _station_manager.get_station(station_id)
	if station == null:
		return false

	if station.is_cooking():
		if not _station_manager.accelerate_station(station_id):
			return false

	interaction_requested.emit(station_id)
	return true


func contains_viewport_position(viewport_position: Vector2) -> bool:
	if not is_interaction_enabled():
		return false
	if not is_instance_valid(_interaction_shape) or _interaction_shape.disabled:
		return false
	var rectangle_shape: RectangleShape2D = (
		_interaction_shape.shape as RectangleShape2D
	)
	if rectangle_shape == null:
		return false

	# Convert viewport coordinates through the Area2D and its collision-shape
	# transforms. This also respects camera, canvas, and station scaling.
	var area_local_position: Vector2 = (
		get_global_transform_with_canvas().affine_inverse()
		* viewport_position
	)
	var shape_local_position: Vector2 = (
		_interaction_shape.transform.affine_inverse()
		* area_local_position
	)
	var hit_bounds: Rect2 = Rect2(
		-rectangle_shape.size * 0.5,
		rectangle_shape.size
	)
	return hit_bounds.has_point(shape_local_position)


func _unhandled_input(event: InputEvent) -> void:
	# Area2D physics picking can be inconsistent when several station visuals
	# occupy the same kitchen row. Handle pointer input after GUI controls and
	# test this station's own transformed interaction rectangle directly.
	var pointer_position: Vector2
	var is_pointer_press: bool = false
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index != MOUSE_BUTTON_LEFT:
			return
		pointer_position = mouse_event.position
		is_pointer_press = mouse_event.pressed
	elif event is InputEventScreenTouch:
		var touch_event: InputEventScreenTouch = event as InputEventScreenTouch
		pointer_position = touch_event.position
		is_pointer_press = touch_event.pressed
	else:
		return

	if not is_pointer_press:
		return
	if not contains_viewport_position(pointer_position):
		return
	if request_interaction():
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _is_cooking or not is_instance_valid(_activity_indicator):
		return

	_pulse_time += delta
	var pulse_alpha: float = 0.62 + (
		0.38 * (0.5 + 0.5 * sin(_pulse_time * 6.0))
	)
	_activity_indicator.modulate = Color(1.0, 1.0, 1.0, pulse_alpha)


func _on_station_availability_changed(
	changed_station_id: String,
	is_unlocked: bool
) -> void:
	if changed_station_id != station_id:
		return

	_apply_station_availability(is_unlocked)


func _on_station_progress_changed(
	changed_station_id: String,
	progress: float
) -> void:
	if changed_station_id != station_id:
		return

	_current_progress = clampf(progress, 0.0, 1.0)
	_refresh_progress_presentation()


func _on_station_cooking_state_changed(
	changed_station_id: String,
	is_cooking: bool
) -> void:
	if changed_station_id != station_id:
		return

	_is_cooking = is_cooking
	if not is_cooking:
		_current_progress = 0.0
		_pulse_time = 0.0
	_refresh_progress_presentation()


func _on_station_active_order_changed(
	changed_station_id: String,
	order: Dictionary
) -> void:
	if changed_station_id != station_id:
		return

	_active_order = order.duplicate(true)
	_refresh_progress_presentation()


func _on_station_queue_changed(
	changed_station_id: String,
	queued_orders: int
) -> void:
	if changed_station_id != station_id:
		return

	_queued_order_count = maxi(queued_orders, 0)
	_refresh_progress_presentation()


func _apply_station_availability(is_unlocked: bool) -> void:
	_station_available = is_unlocked
	visible = is_unlocked
	_set_interaction_enabled(is_unlocked)
	_refresh_progress_presentation()
	availability_changed.emit(station_id, is_unlocked)


func _sync_station_snapshot() -> void:
	if not is_instance_valid(_station_manager):
		return

	var snapshot: Dictionary = _station_manager.get_station_status(station_id)
	if snapshot.is_empty():
		return

	_is_cooking = bool(snapshot.get("is_cooking", false))
	_current_progress = clampf(float(snapshot.get("progress", 0.0)), 0.0, 1.0)
	_queued_order_count = maxi(int(snapshot.get("queue_size", 0)), 0)
	var active_order_value: Variant = snapshot.get("active_order", {})
	if typeof(active_order_value) == TYPE_DICTIONARY:
		_active_order = active_order_value.duplicate(true)
	else:
		_active_order.clear()

	_refresh_progress_presentation()


func _refresh_progress_presentation() -> void:
	var has_active_order: bool = not _active_order.is_empty()
	var show_progress: bool = _station_available and _is_cooking
	var show_queue: bool = _station_available and _queued_order_count > 0

	if is_instance_valid(_status_panel):
		_status_panel.visible = _station_available

	if is_instance_valid(_state_label):
		if _is_cooking:
			_state_label.text = cooking_action_label.to_upper()
		elif _queued_order_count > 0:
			_state_label.text = "MENUNGGU"
		else:
			_state_label.text = "SIAP"

	if is_instance_valid(_order_label):
		_order_label.visible = _station_available and has_active_order
		if has_active_order:
			_order_label.text = str(
				_active_order.get("product_name", "PESANAN")
			).to_upper()
		else:
			_order_label.text = ""

	if is_instance_valid(_progress_bar):
		_progress_bar.visible = show_progress
		_progress_bar.value = _current_progress * 100.0

	if is_instance_valid(_progress_value_label):
		_progress_value_label.visible = show_progress
		_progress_value_label.text = "%d%%" % int(
			round(_current_progress * 100.0)
		)

	if is_instance_valid(_queue_label):
		_queue_label.visible = show_queue
		_queue_label.text = "ANTREAN: %d" % _queued_order_count

	if is_instance_valid(_activity_indicator):
		_activity_indicator.visible = show_progress
		if not show_progress:
			_activity_indicator.modulate = Color.WHITE

	set_process(show_progress)
	presentation_changed.emit(station_id, get_progress_presentation_state())


func _set_interaction_enabled(enabled: bool) -> void:
	if is_instance_valid(_interaction_shape):
		_interaction_shape.disabled = not enabled

	collision_layer = INTERACTION_COLLISION_LAYER if enabled else 0
	collision_mask = 0
	input_pickable = enabled
	monitoring = false
	monitorable = false


func _update_station_name() -> void:
	if not is_instance_valid(_station_name_label):
		return

	_station_name_label.text = display_name.to_upper()
