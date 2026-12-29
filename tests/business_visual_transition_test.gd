extends Node

const CONTROLLER_SCRIPT: Script = preload(
	"res://scripts/systems/business_visual_stage_controller.gd"
)
const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const VISUAL_CATALOG: BusinessVisualStageCatalog = preload(
	"res://data/business_visual_stages/business_visual_stage_catalog.tres"
)

var _changed_levels: Array[int] = []
var _started_transitions: Array[Vector2i] = []
var _finished_levels: Array[int] = []
var _rejected_levels: Array[int] = []


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	assert(BUSINESS_CATALOG != null and BUSINESS_CATALOG.is_valid())
	assert(VISUAL_CATALOG != null and VISUAL_CATALOG.is_valid())

	var environment_root := Node2D.new()
	environment_root.name = "TransitionTestEnvironment"
	add_child(environment_root)

	var controller = CONTROLLER_SCRIPT.new()
	controller.name = "TransitionTestController"
	add_child(controller)
	controller.stage_changed.connect(_on_stage_changed)
	controller.transition_started.connect(_on_transition_started)
	controller.transition_finished.connect(_on_transition_finished)
	controller.stage_change_rejected.connect(_on_transition_rejected)

	assert(controller.setup(
		environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))
	assert(controller.get_active_business_level() == 1)
	assert(environment_root.get_child_count() == 1)
	print("[PASS] Transition controller initializes with the saved Level 1 cart stage")

	# The transition adds the prepared stage before the crossfade completes,
	# while keeping the previous stage active until the animation finishes.
	var original_stage: BusinessVisualStage = controller.get_active_stage()
	var level_two_accepted: bool = controller.transition_to_business_level(
		2,
		0.06,
		0.06
	)
	assert(level_two_accepted)
	assert(controller.is_transitioning())
	assert(controller.get_active_stage() == original_stage)
	assert(environment_root.get_child_count() == 2)
	assert(original_stage.modulate.a > 0.0)
	print("[PASS] New stage is prepared while the old stage remains visible during transition")

	# A second request during the crossfade must be rejected without disturbing
	# the active transition or replacing either stage.
	var overlapping_result: bool = controller.transition_to_business_level(
		3,
		0.01,
		0.01
	)
	assert(not overlapping_result)
	assert(controller.is_transitioning())
	print("[PASS] Overlapping business visual transition requests are rejected safely")

	var level_two_result: bool = await controller.wait_for_transition()
	assert(level_two_result)
	assert(not controller.is_transitioning())
	assert(controller.get_active_business_level() == 2)
	assert(controller.get_active_visual_stage_id() == "motor_cart")
	assert(environment_root.get_child_count() == 1)
	assert(original_stage.get_parent() == null)
	assert(original_stage.is_queued_for_deletion())
	assert(controller.get_active_stage().modulate == Color.WHITE)
	assert(controller.get_active_stage().scale == Vector2.ONE)
	print("[PASS] Level 1 to Level 2 crossfade completes and activates the Motor Cart stage")

	for level in range(3, 11):
		var transition_accepted: bool = controller.transition_to_business_level(
			level,
			0.01,
			0.01
		)
		assert(transition_accepted)
		var transition_result: bool = await controller.wait_for_transition()
		assert(transition_result)
		assert(controller.get_active_business_level() == level)
		assert(environment_root.get_child_count() == 1)
		assert(controller.get_active_stage().modulate == Color.WHITE)
	print("[PASS] Level 3 through Level 10 transition to their matching visual stages")

	# Reapplying the active level is a no-op and must not emit another transition.
	var started_before_same_level: int = _started_transitions.size()
	var finished_before_same_level: int = _finished_levels.size()
	var same_level_result: bool = controller.transition_to_business_level(10, 0.01, 0.01)
	assert(same_level_result)
	assert(_started_transitions.size() == started_before_same_level)
	assert(_finished_levels.size() == finished_before_same_level)
	print("[PASS] Reapplying the current level does not replay the transition")

	# Expansion upgrades do not replay or replace the final restaurant visual.
	var final_stage: BusinessVisualStage = controller.get_active_stage()
	var started_before_expansion: int = _started_transitions.size()
	var finished_before_expansion: int = _finished_levels.size()
	assert(controller.transition_to_business_level(11, 0.01, 0.01))
	assert(controller.transition_to_business_level(50, 0.01, 0.01))
	assert(_started_transitions.size() == started_before_expansion)
	assert(_finished_levels.size() == finished_before_expansion)
	var invalid_level_result: bool = controller.transition_to_business_level(51, 0.01, 0.01)
	var invalid_duration_result: bool = controller.transition_to_business_level(9, -0.1, 0.01)
	assert(not invalid_level_result)
	assert(not invalid_duration_result)
	assert(controller.get_active_stage() == final_stage)
	assert(controller.get_active_business_level() == 10)
	assert(environment_root.get_child_count() == 1)
	print("[PASS] Expansion levels preserve the restaurant stage; invalid levels and durations are rejected")

	assert(_changed_levels == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	assert(_started_transitions == [
		Vector2i(1, 2), Vector2i(2, 3), Vector2i(3, 4), Vector2i(4, 5),
		Vector2i(5, 6), Vector2i(6, 7), Vector2i(7, 8), Vector2i(8, 9),
		Vector2i(9, 10)
	])
	assert(_finished_levels == [2, 3, 4, 5, 6, 7, 8, 9, 10])
	assert(_rejected_levels == [3, 51, 9])
	print("[PASS] Transition lifecycle signals are emitted exactly once and in order")

	print("[SUCCESS] All BusinessVisualTransition tests passed!")


func _on_stage_changed(
	business_level: int,
	_visual_stage_id: String,
	_display_name: String
) -> void:
	_changed_levels.append(business_level)


func _on_transition_started(previous_level: int, target_level: int) -> void:
	_started_transitions.append(Vector2i(previous_level, target_level))


func _on_transition_finished(
	business_level: int,
	_visual_stage_id: String,
	_display_name: String
) -> void:
	_finished_levels.append(business_level)


func _on_transition_rejected(business_level: int, _reason: String) -> void:
	_rejected_levels.append(business_level)
