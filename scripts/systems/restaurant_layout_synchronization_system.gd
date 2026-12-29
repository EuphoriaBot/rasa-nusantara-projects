class_name RestaurantLayoutSynchronizationSystem
extends Node

signal synchronization_completed(
	business_level: int,
	layout_id: String,
	customer_marker_count: int,
	station_anchor_count: int,
	station_visual_count: int
)
signal synchronization_rejected(business_level: int, reason: String)
signal setup_rejected(reason: String)

const CUSTOMER_PATH_MARKERS: Array[String] = [
	"SpawnPoint",
	"RoadJunction",
	"EntrancePoint",
	"InteriorJunction",
	"QueueApproach",
	"QueueSlots/QueueSlot1",
	"QueueSlots/QueueSlot2",
	"QueueSlots/QueueSlot3",
	"QueueSlots/QueueSlot4",
	"QueueSlots/QueueSlot5",
	"ExitTurn1",
	"ExitTurn2",
	"ExitPoint",
	"WaitingSlots/WaitingSlot1",
	"WaitingSlots/WaitingSlot2",
	"WaitingSlots/WaitingSlot3",
	"WaitingSlots/WaitingSlot4",
	"WaitingSlots/WaitingSlot5",
	"WaitingSlots/WaitingSlot6",
	"WaitingSlots/WaitingSlot7",
	"WaitingSlots/WaitingSlot8",
	"WaitingSlots/WaitingSlot9",
	"WaitingSlots/WaitingSlot10",
	"WaitingSlots/WaitingSlot11",
	"WaitingSlots/WaitingSlot12",
	"WaitingSlots/WaitingSlot13",
	"WaitingSlots/WaitingSlot14",
	"WaitingSlots/WaitingSlot15",
	"WaitingSlots/WaitingSlot16",
	"WaitingSlots/WaitingSlot17",
	"WaitingSlots/WaitingSlot18",
	"WaitingSlots/WaitingSlot19",
	"WaitingSlots/WaitingSlot20",
	"WaitingSlots/WaitingSlot21",
	"WaitingSlots/WaitingSlot22",
	"WaitingSlots/WaitingSlot23",
	"WaitingSlots/WaitingSlot24",
	"WaitingSlots/WaitingSlot25"
]

const RESERVED_CUSTOMER_MARKERS: Array[String] = [
	"QueueSlots/QueueSlot1",
	"QueueSlots/QueueSlot2",
	"QueueSlots/QueueSlot3",
	"QueueSlots/QueueSlot4",
	"QueueSlots/QueueSlot5",
	"WaitingSlots/WaitingSlot1",
	"WaitingSlots/WaitingSlot2",
	"WaitingSlots/WaitingSlot3",
	"WaitingSlots/WaitingSlot4",
	"WaitingSlots/WaitingSlot5",
	"WaitingSlots/WaitingSlot6",
	"WaitingSlots/WaitingSlot7",
	"WaitingSlots/WaitingSlot8",
	"WaitingSlots/WaitingSlot9",
	"WaitingSlots/WaitingSlot10",
	"WaitingSlots/WaitingSlot11",
	"WaitingSlots/WaitingSlot12",
	"WaitingSlots/WaitingSlot13",
	"WaitingSlots/WaitingSlot14",
	"WaitingSlots/WaitingSlot15",
	"WaitingSlots/WaitingSlot16",
	"WaitingSlots/WaitingSlot17",
	"WaitingSlots/WaitingSlot18",
	"WaitingSlots/WaitingSlot19",
	"WaitingSlots/WaitingSlot20",
	"WaitingSlots/WaitingSlot21",
	"WaitingSlots/WaitingSlot22",
	"WaitingSlots/WaitingSlot23",
	"WaitingSlots/WaitingSlot24",
	"WaitingSlots/WaitingSlot25"
]

const SUPPORTED_STATION_IDS: Array[String] = [
	"drink_counter",
	"fryer",
	"stove",
	"boiling_pot",
	"grill"
]

const STATION_VISUAL_GROUP: String = "production_station_visual"

var _layout_system: RestaurantLayoutSystem
var _visual_stage_controller: BusinessVisualStageController
var _customer_path: Node2D
var _primary_station_visual: Node2D
var _initialized: bool = false
var _last_synchronized_business_level: int = 0
var _last_customer_marker_count: int = 0
var _last_station_visual_count: int = 0


func setup(
	layout_system: RestaurantLayoutSystem,
	visual_stage_controller: BusinessVisualStageController,
	customer_path: Node2D,
	primary_station_visual: Node2D = null
) -> bool:
	if _initialized:
		return false
	if not is_instance_valid(layout_system) or not layout_system.is_initialized():
		setup_rejected.emit("RestaurantLayoutSystem is unavailable or uninitialized.")
		return false
	if not is_instance_valid(visual_stage_controller):
		setup_rejected.emit("BusinessVisualStageController is unavailable.")
		return false
	if not is_instance_valid(customer_path):
		setup_rejected.emit("CustomerPath is unavailable.")
		return false
	if not visual_stage_controller.is_initialized():
		setup_rejected.emit("BusinessVisualStageController is not initialized.")
		return false

	_layout_system = layout_system
	_visual_stage_controller = visual_stage_controller
	_customer_path = customer_path
	_primary_station_visual = primary_station_visual

	var initial_level: int = layout_system.get_active_business_level()
	var plan: Dictionary = _build_synchronization_plan(initial_level)
	var plan_error: String = str(plan.get("error", ""))
	if not plan_error.is_empty():
		setup_rejected.emit(plan_error)
		_clear_setup_state()
		return false

	var layout_changed_callback: Callable = Callable(
		self,
		"_on_layout_changed"
	)
	if not _layout_system.is_connected(
		"layout_changed",
		layout_changed_callback
	):
		var connect_error: Error = _layout_system.connect(
			"layout_changed",
			layout_changed_callback
		)
		if connect_error != OK:
			setup_rejected.emit("Failed to subscribe to restaurant layout changes.")
			_clear_setup_state()
			return false

	_initialized = true
	_apply_synchronization_plan(plan)
	_emit_synchronization_completed(plan)
	return true


func is_initialized() -> bool:
	return _initialized


func get_last_synchronized_business_level() -> int:
	return _last_synchronized_business_level


func get_last_customer_marker_count() -> int:
	return _last_customer_marker_count


func get_last_station_visual_count() -> int:
	return _last_station_visual_count


func get_customer_path() -> Node2D:
	return _customer_path


func get_station_anchor_global_position(station_id: String) -> Vector2:
	var stage: BusinessVisualStage = _get_active_stage()
	if stage == null:
		return Vector2.ZERO
	var anchor: Marker2D = stage.get_station_anchor(station_id)
	if anchor == null:
		return Vector2.ZERO
	return anchor.global_position


func get_employee_anchor_global_position(station_id: String) -> Vector2:
	var stage: BusinessVisualStage = _get_active_stage()
	if stage == null:
		return Vector2.ZERO
	var anchor: Marker2D = stage.get_employee_anchor(station_id)
	if anchor == null:
		return Vector2.ZERO
	return anchor.global_position


func synchronize_now() -> bool:
	if not _initialized:
		synchronization_rejected.emit(0, "Layout synchronization system is not initialized.")
		return false

	var business_level: int = _layout_system.get_active_business_level()
	var plan: Dictionary = _build_synchronization_plan(business_level)
	var plan_error: String = str(plan.get("error", ""))
	if not plan_error.is_empty():
		synchronization_rejected.emit(business_level, plan_error)
		return false

	_apply_synchronization_plan(plan)
	_emit_synchronization_completed(plan)
	return true


func _on_layout_changed(
	business_level: int,
	_layout_id: String,
	_display_name: String
) -> void:
	if not _initialized:
		return

	var plan: Dictionary = _build_synchronization_plan(business_level)
	var plan_error: String = str(plan.get("error", ""))
	if not plan_error.is_empty():
		synchronization_rejected.emit(business_level, plan_error)
		return

	_apply_synchronization_plan(plan)
	_emit_synchronization_completed(plan)


func _build_synchronization_plan(business_level: int) -> Dictionary:
	if not is_instance_valid(_layout_system) or not _layout_system.is_initialized():
		return {"error": "RestaurantLayoutSystem is unavailable."}
	if not is_instance_valid(_visual_stage_controller):
		return {"error": "BusinessVisualStageController is unavailable."}
	if not is_instance_valid(_customer_path):
		return {"error": "CustomerPath is unavailable."}

	if _layout_system.get_active_business_level() != business_level:
		return {"error": "Active layout and requested business level do not match."}
	if _visual_stage_controller.get_active_business_level() != business_level:
		return {"error": "Active visual stage and business level do not match."}

	var profile: RestaurantLayoutProfileData = _layout_system.get_active_profile()
	if profile == null or profile.business_level != business_level:
		return {"error": "Active restaurant layout profile is unavailable or mismatched."}

	var stage: BusinessVisualStage = _get_active_stage()
	if stage == null or not stage.is_valid():
		return {"error": "Active business visual stage is invalid."}
	if stage.visual_stage_id != profile.layout_id:
		return {"error": "Business visual stage and layout profile IDs do not match."}

	var entrance_anchor: Marker2D = stage.get_customer_entrance_anchor()
	if entrance_anchor == null:
		return {"error": "Active business stage has no customer entrance anchor."}

	var entrance_marker: Marker2D = _customer_path.get_node_or_null(
		NodePath("EntrancePoint")
	) as Marker2D
	if entrance_marker == null:
		return {"error": "CustomerPath is missing EntrancePoint."}

	for marker_path in _get_all_customer_path_markers():
		var marker: Marker2D = _customer_path.get_node_or_null(
			NodePath(marker_path)
		) as Marker2D
		if marker == null:
			return {"error": "CustomerPath is missing marker: %s" % marker_path}
		if not _is_finite_vector2(marker.position):
			return {"error": "CustomerPath marker has a non-finite position: %s" % marker_path}

	var reserved_customer_markers: Array[String] = _get_reserved_customer_markers(business_level)
	var customer_marker_cells: Dictionary = {}
	for marker_path in reserved_customer_markers:
		var marker: Marker2D = _customer_path.get_node_or_null(
			NodePath(marker_path)
		) as Marker2D
		if marker == null:
			return {"error": "Customer reservation marker is missing: %s" % marker_path}

		# Preserve each route marker's local offset while aligning the entire
		# CustomerPath root to the active business stage transform.
		var marker_local_position: Vector2 = _customer_path.to_local(
			marker.global_position
		)
		var candidate_world_position: Vector2 = stage.to_global(
			marker_local_position
		)
		var stage_local_position: Vector2 = stage.to_local(
			candidate_world_position
		)
		var cell: Vector2i = profile.local_to_cell(stage_local_position)
		if not profile.is_cell_in_bounds(cell):
			return {
				"error": "Customer marker %s falls outside the active grid." % marker_path
			}

		if profile.furniture_placement_enabled and not profile.is_cell_reserved(cell):
			return {
				"error": "Customer marker %s is not protected by a reserved customer zone." % marker_path
			}

		if customer_marker_cells.has(cell):
			return {
				"error": "Multiple customer queue or waiting markers share grid cell %s." % str(cell)
			}
		customer_marker_cells[cell] = marker_path

	var station_anchor_positions: Dictionary = {}
	for station_id in SUPPORTED_STATION_IDS:
		var station_anchor: Marker2D = stage.get_station_anchor(station_id)
		if station_anchor == null:
			return {"error": "Business stage is missing station anchor: %s" % station_id}

		var station_local_position: Vector2 = stage.to_local(
			station_anchor.global_position
		)
		var station_cell: Vector2i = profile.local_to_cell(station_local_position)
		if not profile.is_cell_in_bounds(station_cell):
			return {"error": "Station anchor %s falls outside the active grid." % station_id}
		if profile.furniture_placement_enabled and not profile.is_cell_reserved(station_cell):
			return {
				"error": "Station anchor %s is not protected by a reserved station zone." % station_id
			}

		var employee_anchor: Marker2D = stage.get_employee_anchor(station_id)
		if employee_anchor == null:
			return {"error": "Business stage is missing employee anchor: %s" % station_id}

		station_anchor_positions[station_id] = station_anchor.global_transform

	var station_visual_targets: Array[Dictionary] = []
	for visual_node in get_tree().get_nodes_in_group(STATION_VISUAL_GROUP):
		var station_visual: ProductionStationVisual = visual_node as ProductionStationVisual
		if station_visual == null:
			return {"error": "A node in the production_station_visual group has an invalid type."}

		var station_id: String = station_visual.get_station_id()
		if not station_anchor_positions.has(station_id):
			return {"error": "No active business anchor exists for station visual: %s" % station_id}

		station_visual_targets.append({
			"node": station_visual,
			"global_transform": station_anchor_positions[station_id]
		})

	var primary_station_transform: Transform2D = station_anchor_positions["drink_counter"]
	if is_instance_valid(_primary_station_visual):
		if not (_primary_station_visual is Node2D):
			return {"error": "Primary station visual must inherit Node2D."}

	return {
		"business_level": business_level,
		"layout_id": profile.layout_id,
		"stage": stage,
		"path_transform": stage.global_transform,
		"entrance_marker": entrance_marker,
		"entrance_global_position": entrance_anchor.global_position,
		"primary_station_transform": primary_station_transform,
		"station_visual_targets": station_visual_targets,
		"customer_marker_count": reserved_customer_markers.size(),
		"station_anchor_count": SUPPORTED_STATION_IDS.size(),
		"station_visual_count": station_visual_targets.size()
	}


func _apply_synchronization_plan(plan: Dictionary) -> void:
	_customer_path.global_transform = plan["path_transform"]

	var entrance_marker: Marker2D = plan["entrance_marker"]
	entrance_marker.global_position = plan["entrance_global_position"]

	if is_instance_valid(_primary_station_visual):
		_primary_station_visual.global_transform = plan["primary_station_transform"]

	var station_visual_targets: Array = plan["station_visual_targets"]
	for target in station_visual_targets:
		var station_visual: ProductionStationVisual = target["node"] as ProductionStationVisual
		if is_instance_valid(station_visual):
			station_visual.global_transform = target["global_transform"]

	_last_synchronized_business_level = int(plan["business_level"])
	_last_customer_marker_count = int(plan["customer_marker_count"])
	_last_station_visual_count = int(plan["station_visual_count"])


func _emit_synchronization_completed(plan: Dictionary) -> void:
	synchronization_completed.emit(
		int(plan["business_level"]),
		str(plan["layout_id"]),
		int(plan["customer_marker_count"]),
		int(plan["station_anchor_count"]),
		int(plan["station_visual_count"])
	)
	print(
		"[LAYOUT] Customer path and station anchors synchronized: ",
		str(plan["layout_id"]),
		" (Level ",
		int(plan["business_level"]),
		")."
	)


func _get_all_customer_path_markers() -> Array[String]:
	var result: Array[String] = CUSTOMER_PATH_MARKERS.duplicate()
	for slot in range(26, 101):
		result.append("WaitingSlots/WaitingSlot%d" % slot)
	return result


func _get_reserved_customer_markers(business_level: int) -> Array[String]:
	var result: Array[String] = RESERVED_CUSTOMER_MARKERS.duplicate()
	if business_level >= 10:
		for slot in range(26, 101):
			result.append("WaitingSlots/WaitingSlot%d" % slot)
	return result


func _get_active_stage() -> BusinessVisualStage:
	if not is_instance_valid(_visual_stage_controller):
		return null
	return _visual_stage_controller.get_active_stage() as BusinessVisualStage


func _clear_setup_state() -> void:
	_layout_system = null
	_visual_stage_controller = null
	_customer_path = null
	_primary_station_visual = null
	_initialized = false


func _is_finite_vector2(value: Vector2) -> bool:
	return is_finite(value.x) and is_finite(value.y)
