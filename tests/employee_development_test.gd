extends Node2D

const EMPLOYEE_CATALOG: Array[EmployeeData] = [
	preload("res://data/employees/mas_joko.tres"),
	preload("res://data/employees/mbak_sari.tres"),
	preload("res://data/employees/bang_budi.tres"),
	preload("res://data/employees/mbak_rina.tres"),
	preload("res://data/employees/mas_wayan.tres"),
	preload("res://data/employees/mbak_dewi.tres"),
	preload("res://data/employees/mas_fajar.tres"),
	preload("res://data/employees/mbak_nia.tres")
]
const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const STATION_RESOURCES: Array[ProductionStationData] = [
	preload("res://data/stations/drink_counter.tres"),
	preload("res://data/stations/fryer.tres"),
	preload("res://data/stations/stove.tres"),
	preload("res://data/stations/boiling_pot.tres"),
	preload("res://data/stations/grill.tres")
]
const ALL_STATIONS: Array[String] = [
	"drink_counter", "fryer", "stove", "boiling_pot", "grill"
]

var _original_economy: Dictionary = {}


func _ready() -> void:
	_original_economy = GameState.capture_economy_progress(SaveData.create_default())
	_run_tests()


func _run_tests() -> void:
	var snapshot: Dictionary = _make_snapshot()
	var station_manager := ProductionStationManager.new()
	add_child(station_manager)
	assert(station_manager.setup(STATION_RESOURCES))
	assert(station_manager.restore_unlocked_station_ids(ALL_STATIONS))

	var employee := EmployeeSystem.new()
	employee.employee_data = EMPLOYEE_CATALOG[0]
	add_child(employee)
	assert(employee.configure_employee_catalog(EMPLOYEE_CATALOG, BUSINESS_CATALOG))
	assert(employee.restore_employee_progress(snapshot))
	assert(employee.setup_station_assignments(station_manager))
	assert(employee.get_employee_ids_for_station("drink_counter") == ["mas_joko", "mbak_sari"])
	assert(employee.get_employee_ids_for_station("fryer") == ["bang_budi"])
	print("[PASS] Employee development initializes for the restored roster and station assignments")

	assert(employee.get_employee_level("mas_joko") == 1)
	assert(employee.get_employee_level_title("mas_joko") == "Pemula")
	assert(employee.get_employee_experience("mas_joko") == 0)
	assert(is_equal_approx(employee.get_station_employee_efficiency_multiplier("drink_counter"), 1.03))
	print("[PASS] New employees start at Level 1 and receive only their station specialization bonus")

	var first_order: Dictionary = {
		"session_id": "employee_development_session",
		"order_id": 1,
		"production_station_id": "drink_counter"
	}
	assert(employee.award_station_experience("drink_counter", first_order))
	assert(employee.get_employee_experience("mas_joko") == 5)
	assert(employee.get_employee_experience("mbak_sari") == 5)
	assert(not employee.award_station_experience("drink_counter", first_order))
	assert(employee.get_employee_experience("mas_joko") == 5)
	assert(employee.award_station_experience("fryer", first_order) == false)
	print("[PASS] A completed order awards EXP once and shares it across assigned station employees")

	for order_number in range(2, 21):
		var order: Dictionary = {
			"session_id": "employee_development_session",
			"order_id": order_number,
			"production_station_id": "drink_counter"
		}
		assert(employee.award_station_experience("drink_counter", order))
	assert(employee.get_employee_experience("mas_joko") == 100)
	assert(employee.get_employee_experience("mbak_sari") == 100)
	assert(employee.get_employee_level("mas_joko") == 2)
	assert(employee.get_employee_level_title("mas_joko") == "Terlatih")
	assert(is_equal_approx(employee.get_station_employee_efficiency_multiplier("drink_counter"), 1.05))
	assert(is_equal_approx(employee.get_station_employee_efficiency_multiplier("fryer"), 1.03))
	print("[PASS] Experience thresholds trigger Level 2 and the assigned station's efficiency improvement")

	var fryer_order: Dictionary = {
		"session_id": "employee_development_session",
		"order_id": 21,
		"production_station_id": "fryer"
	}
	assert(employee.award_station_experience("fryer", fryer_order))
	assert(employee.get_employee_experience("bang_budi") == 10)
	assert(employee.get_employee_experience("mas_joko") == 100)
	print("[PASS] Production experience remains isolated between different stations")

	assert(station_manager.set_station_production_speed_multiplier("drink_counter", 2.0))
	var drink_counter: ProductionStation = station_manager.get_station("drink_counter")
	assert(is_instance_valid(drink_counter))
	assert(is_equal_approx(drink_counter.get_configured_duration(10.0), 10.0 / 2.1))
	print("[PASS] Employee efficiency combines with independent equipment speed without overwriting it")

	assert(employee.assign_employee_to_station("mas_joko", "grill"))
	assert(is_equal_approx(employee.get_station_employee_efficiency_multiplier("drink_counter"), 1.05))
	assert(is_equal_approx(employee.get_station_employee_efficiency_multiplier("grill"), 1.02))
	print("[PASS] Specialization bonus follows the employee's default station and does not stack across stations")

	var captured: Dictionary = employee.capture_employee_progress(snapshot)
	assert(not captured.is_empty())
	assert(SaveData.is_valid(captured))
	assert(captured["employees"]["employee_progress"]["mas_joko"]["total_experience"] == 100)
	assert(captured["employees"]["processed_order_keys"].has("employee_development_session:1"))
	print("[PASS] Employee experience and processed order identities persist in the save snapshot")

	var restored_manager := ProductionStationManager.new()
	add_child(restored_manager)
	assert(restored_manager.setup(STATION_RESOURCES))
	assert(restored_manager.restore_unlocked_station_ids(ALL_STATIONS))
	var restored_employee := EmployeeSystem.new()
	restored_employee.employee_data = EMPLOYEE_CATALOG[0]
	add_child(restored_employee)
	assert(restored_employee.configure_employee_catalog(EMPLOYEE_CATALOG, BUSINESS_CATALOG))
	assert(restored_employee.restore_employee_progress(captured))
	assert(restored_employee.setup_station_assignments(restored_manager))
	assert(restored_employee.get_employee_experience("mas_joko") == 100)
	assert(restored_employee.get_employee_level("mas_joko") == 2)
	assert(is_equal_approx(restored_employee.get_station_employee_efficiency_multiplier("grill"), 1.02))
	print("[PASS] Save restoration reapplies employee levels and station efficiency")

	var offline_estimate: Dictionary = {
		"error": OK,
		"accounting_mode": "offline_sales",
		"from_unix": 1800000000,
		"to_unix": 1800003600,
		"product_breakdown": [{
			"product_id": "es_teh",
			"completed_orders": 2,
			"production_station_id": "grill"
		}]
	}
	var offline_candidate: Dictionary = employee.apply_offline_experience_to_snapshot(
		captured,
		offline_estimate
	)
	assert(not offline_candidate.is_empty())
	assert(offline_candidate["employees"]["employee_progress"]["mbak_sari"]["total_experience"] == 100)
	assert(offline_candidate["employees"]["employee_progress"]["mas_joko"]["total_experience"] == 120)
	assert(offline_candidate["employees"]["processed_order_keys"].has("offline_1800000000_1800003600"))
	var repeated_candidate: Dictionary = employee.apply_offline_experience_to_snapshot(
		offline_candidate,
		offline_estimate
	)
	assert(repeated_candidate["employees"]["employee_progress"]["mas_joko"]["total_experience"] == 120)
	print("[PASS] Offline employee experience is transactionally staged and protected against duplicate claims")

	var legacy_offline: Dictionary = offline_estimate.duplicate(true)
	legacy_offline["from_unix"] = 1800003600
	legacy_offline["to_unix"] = 1800007200
	legacy_offline["product_breakdown"] = [{"product_id": "legacy_product", "completed_orders": 3}]
	var legacy_candidate: Dictionary = employee.apply_offline_experience_to_snapshot(captured, legacy_offline)
	assert(not legacy_candidate.is_empty())
	assert(legacy_candidate["employees"]["employee_progress"]["mas_joko"]["total_experience"] == 100)
	print("[PASS] Older offline reward breakdowns remain compatible and do not invent station EXP")

	assert(SaveData.is_valid(offline_candidate))
	assert(GameState.restore_economy_progress(_original_economy))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All EmployeeDevelopment tests passed!")


func _make_snapshot() -> Dictionary:
	var snapshot: Dictionary = SaveData.create_default()
	snapshot["business"]["level"] = 10
	snapshot["business"]["automatic_expansion_level"] = 10
	snapshot["stations"]["unlocked_ids"] = ALL_STATIONS.duplicate()
	snapshot["employees"]["hired_ids"] = ["mas_joko", "mbak_sari", "bang_budi"]
	snapshot["employees"]["station_assignments"] = {
		"mas_joko": "drink_counter",
		"mbak_sari": "drink_counter",
		"bang_budi": "fryer"
	}
	snapshot["employees"]["employee_progress"] = {
		"mas_joko": {"total_experience": 0},
		"mbak_sari": {"total_experience": 0},
		"bang_budi": {"total_experience": 0}
	}
	return snapshot

