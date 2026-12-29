class_name BusinessVisualStageController
extends Node

signal stage_changed(
	business_level: int,
	visual_stage_id: String,
	display_name: String
)
signal stage_change_rejected(business_level: int, reason: String)
signal transition_started(previous_level: int, target_level: int)
signal _transition_completed
signal transition_finished(
	business_level: int,
	visual_stage_id: String,
	display_name: String
)

const DEFAULT_FADE_OUT_DURATION: float = 0.28
const DEFAULT_FADE_IN_DURATION: float = 0.38
const TRANSITION_START_SCALE: float = 0.985

var _environment_root: Node2D
var _visual_catalog: BusinessVisualStageCatalog
var _business_catalog: BusinessLevelCatalog
var _active_stage: BusinessVisualStage
var _initialized: bool = false
var _transitioning: bool = false
var _last_transition_succeeded: bool = false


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
	_business_catalog = business_catalog
	_initialized = true

	if not apply_business_level(initial_business_level):
		_initialized = false
		_environment_root = null
		_visual_catalog = null
		_business_catalog = null
		return false

	return true


func is_initialized() -> bool:
	return _initialized


func is_transitioning() -> bool:
	return _transitioning


func apply_business_level(business_level: int) -> bool:
	if not _initialized:
		return false
	if _transitioning:
		return _reject_stage_change(
			business_level,
			"A business visual transition is already in progress."
		)
	if not is_instance_valid(_environment_root):
		return _reject_stage_change(
			business_level,
			"Business visual environment root is unavailable."
		)
	var visual_level: int = _resolve_visual_level(business_level)
	if visual_level <= 0:
		return _reject_stage_change(
			business_level,
			"Business level is outside the configured progression catalog."
		)
	if is_instance_valid(_active_stage):
		if _active_stage.business_level == visual_level:
			return true

	var new_stage: BusinessVisualStage = _create_validated_stage(visual_level)
	if new_stage == null:
		return false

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


func transition_to_business_level(
	business_level: int,
	fade_out_duration: float = DEFAULT_FADE_OUT_DURATION,
	fade_in_duration: float = DEFAULT_FADE_IN_DURATION
) -> bool:
	if not _initialized:
		return false
	if _transitioning:
		return _reject_stage_change(
			business_level,
			"A business visual transition is already in progress."
		)
	if not is_instance_valid(_environment_root):
		return _reject_stage_change(
			business_level,
			"Business visual environment root is unavailable."
		)
	if not is_finite(fade_out_duration) or not is_finite(fade_in_duration):
		return _reject_stage_change(
			business_level,
			"Business visual transition durations must be finite."
		)
	if fade_out_duration < 0.0 or fade_in_duration < 0.0:
		return _reject_stage_change(
			business_level,
			"Business visual transition durations cannot be negative."
		)
	var visual_level: int = _resolve_visual_level(business_level)
	if visual_level <= 0:
		return _reject_stage_change(
			business_level,
			"Business level is outside the configured progression catalog."
		)
	if is_instance_valid(_active_stage):
		if _active_stage.business_level == visual_level:
			_last_transition_succeeded = true
			return true

	# Instantiate and validate the destination before animating the current
	# environment. A bad scene must never leave the player with an empty world.
	var new_stage: BusinessVisualStage = _create_validated_stage(visual_level)
	if new_stage == null:
		return false

	var previous_stage: BusinessVisualStage = _active_stage
	var previous_level: int = 0
	if is_instance_valid(previous_stage):
		previous_level = previous_stage.business_level

	new_stage.name = "ActiveBusinessStage"
	new_stage.position = Vector2.ZERO
	new_stage.modulate.a = 0.0
	new_stage.scale = Vector2.ONE * TRANSITION_START_SCALE
	_environment_root.add_child(new_stage)

	_transitioning = true
	_last_transition_succeeded = false
	transition_started.emit(previous_level, visual_level)

	# A crossfade keeps the environment visible while the new business stage
	# appears. PROCESS pause mode allows this short animation to finish while
	# Main temporarily pauses gameplay and NPC movement.
	var transition_tween: Tween = create_tween()
	transition_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	transition_tween.set_trans(Tween.TRANS_SINE)
	transition_tween.set_ease(Tween.EASE_IN_OUT)

	if is_instance_valid(previous_stage):
		transition_tween.tween_property(
			previous_stage,
			"modulate:a",
			0.0,
			maxf(fade_out_duration, 0.001)
		)
	else:
		transition_tween.tween_interval(0.0)

	transition_tween.parallel().tween_property(
		new_stage,
		"modulate:a",
		1.0,
		maxf(fade_in_duration, 0.001)
	)
	transition_tween.parallel().tween_property(
		new_stage,
		"scale",
		Vector2.ONE,
		maxf(fade_in_duration, 0.001)
	)
	transition_tween.finished.connect(
		_on_transition_tween_finished.bind(
			new_stage,
			previous_stage,
			visual_level
		)
	)
	return true


func wait_for_transition() -> bool:
	if _transitioning:
		await _transition_completed
	return _last_transition_succeeded


func _on_transition_tween_finished(
	new_stage: BusinessVisualStage,
	previous_stage: BusinessVisualStage,
	business_level: int
) -> void:
	if not is_instance_valid(_environment_root) or not is_instance_valid(new_stage):
		_transitioning = false
		_last_transition_succeeded = false
		_reject_stage_change(
			business_level,
			"Business visual transition was interrupted because its scene was removed."
		)
		_transition_completed.emit()
		return

	if is_instance_valid(previous_stage):
		if previous_stage.get_parent() == _environment_root:
			_environment_root.remove_child(previous_stage)
		previous_stage.queue_free()

	new_stage.modulate = Color.WHITE
	new_stage.scale = Vector2.ONE
	_active_stage = new_stage
	_transitioning = false
	_last_transition_succeeded = true

	stage_changed.emit(
		new_stage.business_level,
		new_stage.visual_stage_id,
		new_stage.display_name
	)
	transition_finished.emit(
		new_stage.business_level,
		new_stage.visual_stage_id,
		new_stage.display_name
	)
	_transition_completed.emit()


func _create_validated_stage(business_level: int) -> BusinessVisualStage:
	if not is_instance_valid(_visual_catalog):
		_reject_stage_change(business_level, "Business visual catalog is unavailable.")
		return null

	var stage_data: BusinessVisualStageData = (
		_visual_catalog.get_stage_data_for_level(business_level)
	)
	if stage_data == null:
		_reject_stage_change(
			business_level,
			"No visual stage is registered for business level %d." % business_level
		)
		return null

	var stage_scene: PackedScene = stage_data.scene
	if stage_scene == null:
		_reject_stage_change(
			business_level,
			"Visual stage scene is missing for business level %d." % business_level
		)
		return null

	var stage_node: Node = stage_scene.instantiate()
	if not (stage_node is BusinessVisualStage):
		stage_node.free()
		_reject_stage_change(
			business_level,
			"Visual stage root does not use BusinessVisualStage."
		)
		return null

	var new_stage: BusinessVisualStage = stage_node as BusinessVisualStage
	var stage_error: String = new_stage.validate()
	if not stage_error.is_empty():
		new_stage.free()
		_reject_stage_change(business_level, stage_error)
		return null

	if (
		new_stage.business_level != stage_data.business_level
		or new_stage.visual_stage_id != stage_data.visual_stage_id
		or new_stage.display_name != stage_data.display_name
	):
		new_stage.free()
		_reject_stage_change(
			business_level,
			"Instanced visual stage metadata does not match its catalog resource."
		)
		return null

	return new_stage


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




func _resolve_visual_level(business_level: int) -> int:
	if not is_instance_valid(_business_catalog) or not _business_catalog.has_level(business_level):
		return 0
	return mini(business_level, _visual_catalog.get_stage_count())

func _reject_stage_change(business_level: int, reason: String) -> bool:
	stage_change_rejected.emit(business_level, reason)
	return false
