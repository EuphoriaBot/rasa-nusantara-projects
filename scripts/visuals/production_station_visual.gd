class_name ProductionStationVisual
extends Area2D

signal interaction_requested(station_id: String)
signal availability_changed(station_id: String, is_available: bool)

const INTERACTION_COLLISION_LAYER: int = 1

# Stable identity used to connect this visual to ProductionStationManager.
@export var station_id: String = ""
@export var display_name: String = ""

@onready var _station_name_label: Label = $VisualRoot/StationSign/StationName
@onready var _interaction_shape: CollisionShape2D = $InteractionShape

var _station_manager: ProductionStationManager
var _station_available: bool = false


func _ready() -> void:
	_update_station_name()
	_set_interaction_enabled(false)

	# A visual may be bound before it enters the scene tree. Re-apply the
	# manager's authoritative availability after onready references exist.
	if is_instance_valid(_station_manager):
		_apply_station_availability(
			_station_manager.is_station_unlocked(station_id)
		)

	if station_id.strip_edges().is_empty():
		push_error("ProductionStationVisual requires a station_id.")


# Bind the visual to the matching station resource without changing progression.
func configure(station_data: ProductionStationData) -> bool:
	if station_data == null or not station_data.is_valid():
		return false

	if station_id != station_data.station_id:
		return false

	display_name = station_data.display_name
	_update_station_name()
	return true


# Connect this visual to the runtime station manager. Locked facilities remain
# hidden and non-interactive until the manager reports that they are unlocked.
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

	_apply_station_availability(manager.is_station_unlocked(station_id))
	return true


func get_station_id() -> String:
	return station_id


func get_display_name() -> String:
	return display_name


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


# Public entry point shared by mouse/touch input and automated tests.
# An available idle station still emits an interaction request, allowing a
# future station detail panel to respond. A busy station receives the tap boost.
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


func _input_event(
	_viewport: Viewport,
	event: InputEvent,
	_shape_idx: int
) -> void:
	# Match FoodCart's existing mouse-emulated touch interaction so Android
	# retains the same input behavior as the current Level 1 control.
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if (
			mouse_event.button_index == MOUSE_BUTTON_LEFT
			and mouse_event.pressed
		):
			request_interaction()


func _on_station_availability_changed(
	changed_station_id: String,
	is_unlocked: bool
) -> void:
	if changed_station_id != station_id:
		return

	_apply_station_availability(is_unlocked)


func _apply_station_availability(is_unlocked: bool) -> void:
	_station_available = is_unlocked
	visible = is_unlocked
	_set_interaction_enabled(is_unlocked)
	availability_changed.emit(station_id, is_unlocked)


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
