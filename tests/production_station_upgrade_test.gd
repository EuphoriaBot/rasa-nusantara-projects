extends Node

const CUSTOMER_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_system.tscn"
)
const PRODUCTION_DATA: ProductionUpgradeData = preload(
	"res://data/upgrades/production_equipment.tres"
)
const UPGRADE_PANEL_SCENE: PackedScene = preload(
	"res://scenes/ui/upgrade_panel.tscn"
)
const STATION_RESOURCES: Array[ProductionStationData] = [
	preload("res://data/stations/drink_counter.tres"),
	preload("res://data/stations/fryer.tres"),
	preload("res://data/stations/stove.tres"),
	preload("res://data/stations/boiling_pot.tres"),
	preload("res://data/stations/grill.tres")
]


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	var original_economy: Dictionary = GameState.capture_economy_progress(
		SaveData.create_default()
	)
	assert(not original_economy.is_empty())
	var test_economy: Dictionary = SaveData.create_default()
	test_economy["economy"]["money"] = 75000
	test_economy["economy"]["total_earnings"] = 75000
	assert(GameState.restore_economy_progress(test_economy))

	var customer_system: CustomerSystem = CUSTOMER_SCENE.instantiate() as CustomerSystem
	add_child(customer_system)
	var cooking_system: CookingSystem = CookingSystem.new()
	cooking_system.customer_system = customer_system
	add_child(cooking_system)

	var station_manager: ProductionStationManager = ProductionStationManager.new()
	add_child(station_manager)
	assert(station_manager.setup(STATION_RESOURCES))

	var upgrade_system: UpgradeSystem = UpgradeSystem.new()
	upgrade_system.cooking_system = cooking_system
	upgrade_system.production_data = PRODUCTION_DATA.duplicate(true) as ProductionUpgradeData
	add_child(upgrade_system)
	assert(upgrade_system.configure_station_manager(station_manager))
	print("[PASS] Independent equipment upgrades initialize against all five stations")

	var upgrade_panel: UpgradePanel = UPGRADE_PANEL_SCENE.instantiate() as UpgradePanel
	add_child(upgrade_panel)
	assert(upgrade_panel.setup(upgrade_system))
	assert(upgrade_panel.show_for_station("grill"))
	assert(upgrade_panel.visible)
	assert(upgrade_panel.get_selected_station_id() == "grill")
	print("[PASS] Clicking a station can open its dedicated selected upgrade panel")

	assert(upgrade_system.get_station_upgrade_level("drink_counter") == 1)
	assert(upgrade_system.get_station_upgrade_level("fryer") == 1)
	assert(upgrade_system.get_station_upgrade_level("stove") == 1)
	assert(upgrade_system.get_station_upgrade_level("boiling_pot") == 1)
	assert(upgrade_system.get_station_upgrade_level("grill") == 1)

	assert(station_manager.set_station_unlocked("grill", true))
	assert(station_manager.set_station_unlocked("fryer", true))
	assert(upgrade_system.get_station_next_cost("grill") == 25000)
	assert(upgrade_system.try_purchase_station_upgrade("grill"))
	assert(upgrade_system.get_station_upgrade_level("grill") == 2)
	assert(upgrade_system.get_station_upgrade_level("drink_counter") == 1)
	assert(upgrade_system.get_station_upgrade_level("fryer") == 1)
	assert(upgrade_system.get_station_upgrade_level("stove") == 1)
	assert(upgrade_system.get_station_upgrade_level("boiling_pot") == 1)
	assert(is_equal_approx(station_manager.get_station("grill").get_production_speed_multiplier(), 1.1))
	assert(is_equal_approx(station_manager.get_station("fryer").get_production_speed_multiplier(), 1.0))
	assert(is_equal_approx(station_manager.get_station("drink_counter").get_production_speed_multiplier(), 1.0))
	assert(upgrade_system.get_station_next_cost("grill") == 27500)
	assert(upgrade_system.get_station_next_cost("fryer") == 25000)
	print("[PASS] Grill upgrade changes only Grill level, speed, and next cost")

	assert(upgrade_system.try_purchase_station_upgrade("fryer"))
	assert(upgrade_system.get_station_upgrade_level("fryer") == 2)
	assert(upgrade_system.get_station_upgrade_level("grill") == 2)
	assert(is_equal_approx(station_manager.get_station("fryer").get_production_speed_multiplier(), 1.1))
	assert(is_equal_approx(station_manager.get_station("grill").get_production_speed_multiplier(), 1.1))
	print("[PASS] Multiple stations can progress independently")

	assert(upgrade_system.try_purchase_production_upgrade())
	assert(GameState.get_money() == 0)
	assert(not upgrade_system.can_purchase_station_upgrade("grill"))
	assert(upgrade_system.get_production_level() == 2)
	assert(is_equal_approx(cooking_system.get_configured_duration(), 3.0 / 1.1))
	assert(upgrade_system.get_station_upgrade_level("grill") == 2)
	print("[PASS] Legacy upgrade API now targets only the Drink Counter")

	assert(not upgrade_system.try_purchase_station_upgrade("not_a_station"))
	assert(not upgrade_system.try_purchase_station_upgrade("boiling_pot"))
	assert(upgrade_system.get_station_upgrade_level("boiling_pot") == 1)
	print("[PASS] Unknown station and unaffordable upgrades are rejected")

	var captured: Dictionary = upgrade_system.capture_upgrade_progress(
		SaveData.create_default()
	)
	assert(not captured.is_empty())
	assert(captured["upgrades"]["production_stations"]["drink_counter"] == 2)
	assert(captured["upgrades"]["production_stations"]["fryer"] == 2)
	assert(captured["upgrades"]["production_stations"]["grill"] == 2)
	assert(captured["upgrades"]["production_stations"]["stove"] == 1)
	assert(captured["upgrades"]["production_stations"]["boiling_pot"] == 1)
	assert(captured["upgrades"]["production_equipment"] == 2)
	print("[PASS] Save snapshot stores all five station upgrade levels independently")

	var restore_system: UpgradeSystem = UpgradeSystem.new()
	restore_system.cooking_system = cooking_system
	restore_system.production_data = PRODUCTION_DATA.duplicate(true) as ProductionUpgradeData
	add_child(restore_system)
	assert(restore_system.configure_station_manager(station_manager))
	assert(restore_system.restore_upgrade_progress(captured))
	assert(restore_system.get_station_upgrade_level("grill") == 2)
	assert(restore_system.get_station_upgrade_level("boiling_pot") == 1)
	assert(is_equal_approx(station_manager.get_station("grill").get_production_speed_multiplier(), 1.1))
	assert(is_equal_approx(station_manager.get_station("boiling_pot").get_production_speed_multiplier(), 1.0))
	print("[PASS] Restore reapplies the matching speed multiplier to each station")

	assert(GameState.restore_economy_progress(original_economy))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All ProductionStationUpgrade tests passed!")
	get_tree().quit()
