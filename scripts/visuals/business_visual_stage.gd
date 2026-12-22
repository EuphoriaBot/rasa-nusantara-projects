class_name BusinessVisualStage
extends Node2D

const SUPPORTED_STATION_IDS: Array[String] = [
	"drink_counter",
	"fryer",
	"stove",
	"boiling_pot",
	"grill"
]

@export_group("Business Stage Identity")
@export var visual_stage_id: String = ""
@export var business_level: int = 0
@export var display_name: String = ""
@export var footprint_size: Vector2 = Vector2.ZERO


func validate() -> String:
	if visual_stage_id.is_empty() or not visual_stage_id.is_valid_identifier():
		return "Business visual stage ID is invalid."
	if visual_stage_id != visual_stage_id.to_lower():
		return "Business visual stage ID must be lowercase."
	if business_level < 1:
		return "Business visual stage level must be positive."
	if display_name.strip_edges().is_empty():
		return "Business visual stage display name cannot be empty."
	if footprint_size.x <= 0.0 or footprint_size.y <= 0.0:
		return "Business visual stage footprint must be positive."
	if get_customer_entrance_anchor() == null:
		return "Business visual stage is missing its customer entrance anchor."

	for station_id in SUPPORTED_STATION_IDS:
		if get_station_anchor(station_id) == null:
			return "Business visual stage is missing station anchor: %s" % station_id
		if get_employee_anchor(station_id) == null:
			return "Business visual stage is missing employee anchor: %s" % station_id

	return ""


func is_valid() -> bool:
	return validate().is_empty()


func get_customer_entrance_anchor() -> Marker2D:
	return get_node_or_null("Anchors/CustomerEntrance") as Marker2D


func get_station_anchor(station_id: String) -> Marker2D:
	var anchor_name: String = _get_station_anchor_name(station_id)
	if anchor_name.is_empty():
		return null
	return get_node_or_null(
		NodePath("Anchors/StationAnchors/" + anchor_name)
	) as Marker2D


func get_employee_anchor(station_id: String) -> Marker2D:
	var anchor_name: String = _get_employee_anchor_name(station_id)
	if anchor_name.is_empty():
		return null
	return get_node_or_null(
		NodePath("Anchors/EmployeeAnchors/" + anchor_name)
	) as Marker2D


func get_supported_station_ids() -> Array[String]:
	return SUPPORTED_STATION_IDS.duplicate()


func _get_station_anchor_name(station_id: String) -> String:
	match station_id:
		"drink_counter":
			return "DrinkCounter"
		"fryer":
			return "Fryer"
		"stove":
			return "Stove"
		"boiling_pot":
			return "BoilingPot"
		"grill":
			return "Grill"
		_:
			return ""


func _get_employee_anchor_name(station_id: String) -> String:
	match station_id:
		"drink_counter":
			return "DrinkCounter"
		"fryer":
			return "Fryer"
		"stove":
			return "Stove"
		"boiling_pot":
			return "BoilingPot"
		"grill":
			return "Grill"
		_:
			return ""
