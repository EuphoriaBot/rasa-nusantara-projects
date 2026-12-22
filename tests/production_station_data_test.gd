extends Node

const DRINK_COUNTER: ProductionStationData = preload(
	"res://data/stations/drink_counter.tres"
)
const FRYER: ProductionStationData = preload(
	"res://data/stations/fryer.tres"
)
const STOVE: ProductionStationData = preload(
	"res://data/stations/stove.tres"
)
const BOILING_POT: ProductionStationData = preload(
	"res://data/stations/boiling_pot.tres"
)
const GRILL: ProductionStationData = preload(
	"res://data/stations/grill.tres"
)


func _ready() -> void:
	_test_station_resources()
	_test_station_identity()
	_test_starting_station()
	_test_locked_stations()
	_test_invalid_station_ids()
	_test_empty_station_name()
	_test_invalid_unlock_cost()
	_test_invalid_business_level()
	_test_starting_station_restrictions()
	_test_optional_icon()
	_test_resource_isolation()

	print("[SUCCESS] All ProductionStationData tests passed!")


func _test_station_resources() -> void:
	var stations: Array[ProductionStationData] = [
		DRINK_COUNTER,
		FRYER,
		STOVE,
		BOILING_POT,
		GRILL
	]

	assert(stations.size() == 5)

	var registered_ids: Dictionary = {}

	for station in stations:
		assert(station != null)
		assert(station.is_valid())
		assert(not registered_ids.has(station.station_id))
		registered_ids[station.station_id] = true

	print("[PASS] All station resources are valid and unique")


func _test_station_identity() -> void:
	assert(DRINK_COUNTER.station_id == "drink_counter")
	assert(DRINK_COUNTER.display_name == "Drink Counter")
	assert(FRYER.station_id == "fryer")
	assert(STOVE.station_id == "stove")
	assert(BOILING_POT.station_id == "boiling_pot")
	assert(GRILL.station_id == "grill")
	assert(GRILL.display_name == "Grill")

	print("[PASS] Station identity configuration")


func _test_starting_station() -> void:
	assert(DRINK_COUNTER.starts_unlocked)
	assert(DRINK_COUNTER.unlock_cost == 0)
	assert(DRINK_COUNTER.required_business_level == 1)

	print("[PASS] Starting station configuration")


func _test_locked_stations() -> void:
	assert(not FRYER.starts_unlocked)
	assert(not STOVE.starts_unlocked)
	assert(not BOILING_POT.starts_unlocked)
	assert(not GRILL.starts_unlocked)

	assert(FRYER.unlock_cost == 75000)
	assert(STOVE.unlock_cost == 150000)
	assert(BOILING_POT.unlock_cost == 250000)

	assert(FRYER.required_business_level == 2)
	assert(STOVE.required_business_level == 2)
	assert(BOILING_POT.required_business_level == 3)
	assert(GRILL.unlock_cost == 350000)
	assert(GRILL.required_business_level == 3)

	print("[PASS] Locked station progression configuration")


func _test_invalid_station_ids() -> void:
	var candidate: ProductionStationData = _make_candidate()

	candidate.station_id = ""
	assert(not candidate.is_valid())

	candidate.station_id = "Drink Counter"
	assert(not candidate.is_valid())

	candidate.station_id = "DRINK_COUNTER"
	assert(not candidate.is_valid())

	print("[PASS] Invalid station ID rejection")


func _test_empty_station_name() -> void:
	var candidate: ProductionStationData = _make_candidate()
	candidate.display_name = "   "

	assert(not candidate.is_valid())

	print("[PASS] Empty station name rejection")


func _test_invalid_unlock_cost() -> void:
	var candidate: ProductionStationData = _make_candidate()

	candidate.unlock_cost = -1
	assert(not candidate.is_valid())

	candidate.unlock_cost = (
		ProductionStationData.MAX_CURRENCY_AMOUNT + 1
	)
	assert(not candidate.is_valid())

	print("[PASS] Invalid station unlock cost rejection")


func _test_invalid_business_level() -> void:
	var candidate: ProductionStationData = _make_candidate()
	candidate.required_business_level = 0

	assert(not candidate.is_valid())

	print("[PASS] Invalid required business level rejection")


func _test_starting_station_restrictions() -> void:
	var candidate: ProductionStationData = _make_candidate()
	candidate.starts_unlocked = true
	candidate.unlock_cost = 1000

	assert(not candidate.is_valid())

	candidate.unlock_cost = 0
	candidate.required_business_level = 2

	assert(not candidate.is_valid())

	print("[PASS] Starting station unlock restrictions")


func _test_optional_icon() -> void:
	var candidate: ProductionStationData = _make_candidate()
	candidate.icon = null

	assert(candidate.is_valid())

	print("[PASS] Optional station icon compatibility")


func _test_resource_isolation() -> void:
	var candidate: ProductionStationData = (
		DRINK_COUNTER.duplicate(true) as ProductionStationData
	)

	candidate.display_name = "Temporary Counter"
	candidate.unlock_cost = 999

	assert(DRINK_COUNTER.display_name == "Drink Counter")
	assert(DRINK_COUNTER.unlock_cost == 0)
	assert(DRINK_COUNTER.is_valid())

	print("[PASS] Station resource isolation")


func _make_candidate() -> ProductionStationData:
	var candidate: ProductionStationData = (
		DRINK_COUNTER.duplicate(true) as ProductionStationData
	)

	return candidate
