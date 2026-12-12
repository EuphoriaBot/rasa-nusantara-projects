class_name ProductionStationVisual
extends Area2D

# Stable identity used to connect this visual to ProductionStationManager.
@export var station_id: String = ""
@export var display_name: String = ""

@onready var _station_name_label: Label = $VisualRoot/StationSign/StationName


func _ready() -> void:
	_update_station_name()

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


func get_station_id() -> String:
	return station_id


func get_display_name() -> String:
	return display_name


func _update_station_name() -> void:
	if not is_instance_valid(_station_name_label):
		return

	_station_name_label.text = display_name.to_upper()
