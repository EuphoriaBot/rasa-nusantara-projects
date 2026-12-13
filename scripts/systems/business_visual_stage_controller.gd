class_name BusinessVisualStageController
extends Node

signal stage_changed(
	business_level: int,
	visual_stage_id: String,
	display_name: String
)
signal stage_change_rejected(business_level: int, reason: String)

var _environment_root: Node2D
var _visual_catalog: BusinessVisualStageCatalog
var _active_stage: BusinessVisualStage
var _initialized: bool = false


func setup(
	environment_root: Node2D,
	visual_catalog: BusinessVisualStageCatalog,
	business_catalog: BusinessLevelCatalog,
	initial_business_level: int
) -> bool:
	if _initialized:
		return false
	if not is_instance_valid(environment_root):
		return false
	if visual_catalog == null or business_catalog == null:
		return false
	if not visual_catalog.validate_against_business_catalog(business_catalog).is_empty():
		return false
	# The scene tree node is a dedicated host. Refuse to replace unrelated
	# children so a future gameplay node cannot be removed accidentally.
	if environment_root.get_child_count() > 0:
		return false

	_environment_root = environment_root
	_visual_catalog = visual_catalog
	_initialized = true

	if not apply_business_level(initial_business_level):
		_initialized = false
		_environment_root = null
		_visual_catalog = null
		return false

	return true


func is_initialized() -> bool:
	return _initialized


func apply_business_level(business_level: int) -> bool:
	if not _initialized:
		return false
	if not is_instance_valid(_environment_root):
		return _reject_stage_change(
			business_level,
			"Business visual environment root is unavailable."
		)

	if is_instance_valid(_active_stage):
		if _active_stage.business_level == business_level:
			return true

	var stage_data: BusinessVisualStageData = (
		_visual_catalog.get_stage_data_for_level(business_level)
	)
	if stage_data == null:
		return _reject_stage_change(
			business_level,
			"No visual stage is registered for business level %d." % business_level
		)

	var stage_scene: PackedScene = stage_data.scene
	if stage_scene == null:
		return _reject_stage_change(
			business_level,
			"Visual stage scene is missing for business level %d." % business_level
		)

	var stage_node: Node = stage_scene.instantiate()
	if not (stage_node is BusinessVisualStage):
		stage_node.free()
		return _reject_stage_change(
			business_level,
			"Visual stage root does not use BusinessVisualStage."
		)

	var new_stage: BusinessVisualStage = stage_node as BusinessVisualStage
	var stage_error: String = new_stage.validate()
	if not stage_error.is_empty():
		new_stage.free()
		return _reject_stage_change(business_level, stage_error)

	if (
		new_stage.business_level != stage_data.business_level
		or new_stage.visual_stage_id != stage_data.visual_stage_id
		or new_stage.display_name != stage_data.display_name
	):
		new_stage.free()
		return _reject_stage_change(
			business_level,
			"Instanced visual stage metadata does not match its catalog resource."
		)

	# Validate the replacement before removing the current stage. The swap is
	# synchronous, so no rendered frame can show an empty environment.
	new_stage.name = "ActiveBusinessStage"
	new_stage.position = Vector2.ZERO

	var previous_stage: BusinessVisualStage = _active_stage
	if is_instance_valid(previous_stage):
		if previous_stage.get_parent() == _environment_root:
			_environment_root.remove_child(previous_stage)
		previous_stage.queue_free()

	_environment_root.add_child(new_stage)
	_active_stage = new_stage

	stage_changed.emit(
		new_stage.business_level,
		new_stage.visual_stage_id,
		new_stage.display_name
	)
	return true


func get_active_stage() -> BusinessVisualStage:
	if not is_instance_valid(_active_stage):
		return null
	return _active_stage


func get_active_business_level() -> int:
	if not is_instance_valid(_active_stage):
		return 0
	return _active_stage.business_level


func get_active_visual_stage_id() -> String:
	if not is_instance_valid(_active_stage):
		return ""
	return _active_stage.visual_stage_id


func get_active_display_name() -> String:
	if not is_instance_valid(_active_stage):
		return ""
	return _active_stage.display_name


func get_footprint_size() -> Vector2:
	if not is_instance_valid(_active_stage):
		return Vector2.ZERO
	return _active_stage.footprint_size


func get_customer_entrance_anchor() -> Marker2D:
	if not is_instance_valid(_active_stage):
		return null
	return _active_stage.get_customer_entrance_anchor()


func get_station_anchor(station_id: String) -> Marker2D:
	if not is_instance_valid(_active_stage):
		return null
	return _active_stage.get_station_anchor(station_id)


func get_employee_anchor(station_id: String) -> Marker2D:
	if not is_instance_valid(_active_stage):
		return null
	return _active_stage.get_employee_anchor(station_id)


func _reject_stage_change(business_level: int, reason: String) -> bool:
	stage_change_rejected.emit(business_level, reason)
	return false
