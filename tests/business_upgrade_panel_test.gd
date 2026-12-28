extends Node

const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const PANEL_SCENE: PackedScene = preload(
	"res://scenes/ui/business_upgrade_panel.tscn"
)
const CUSTOMER_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_system.tscn"
)
const PRODUCTION_DATA: ProductionUpgradeData = preload(
	"res://data/upgrades/production_equipment.tres"
)
const EMPLOYEE_DATA: EmployeeData = preload(
	"res://data/employees/mas_joko.tres"
)

var _customer: CustomerSystem
var _cooking: CookingSystem
var _upgrade: UpgradeSystem
var _employee: EmployeeSystem
var _session: SaveSession
var _progression: BusinessProgressionSystem
var _panel: BusinessUpgradePanel
var _test_path: String


func _ready() -> void:
	_test_path = "user://business_upgrade_panel_test_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]

	var original_snapshot: Dictionary = GameState.capture_economy_progress(
		SaveData.create_default()
	)
	assert(not original_snapshot.is_empty())
	assert(GameState.restore_economy_progress(SaveData.create_default()))

	_setup_dependencies()
	await get_tree().process_frame

	assert(_create_session() == OK)
	assert(_create_progression_system())

	_panel = PANEL_SCENE.instantiate() as BusinessUpgradePanel
	assert(is_instance_valid(_panel))
	add_child(_panel)
	await get_tree().process_frame

	assert(_panel.setup(_progression))
	await _run_tests()

	_cleanup_test_files()
	if is_instance_valid(_panel):
		_panel.queue_free()
	if is_instance_valid(_progression):
		_progression.queue_free()
	if is_instance_valid(_session):
		_session.queue_free()
	if is_instance_valid(_upgrade):
		_upgrade.queue_free()
	if is_instance_valid(_cooking):
		_cooking.queue_free()
	if is_instance_valid(_customer):
		_customer.queue_free()
	if is_instance_valid(_employee):
		_employee.queue_free()
	await get_tree().process_frame

	assert(GameState.restore_economy_progress(original_snapshot))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All BusinessUpgradePanel tests passed!")


func _setup_dependencies() -> void:
	_customer = CUSTOMER_SCENE.instantiate() as CustomerSystem
	add_child(_customer)

	_cooking = CookingSystem.new()
	_cooking.customer_system = _customer
	add_child(_cooking)

	_upgrade = UpgradeSystem.new()
	_upgrade.cooking_system = _cooking
	_upgrade.production_data = PRODUCTION_DATA
	add_child(_upgrade)

	_employee = EmployeeSystem.new()
	_employee.employee_data = EMPLOYEE_DATA
	add_child(_employee)


func _create_session() -> Error:
	_session = SaveSession.new()
	_session.autosave_interval = 3600.0
	add_child(_session)
	return _session.start_session(
		_upgrade,
		_employee,
		_test_path
	)


func _create_progression_system() -> bool:
	_progression = BusinessProgressionSystem.new()
	add_child(_progression)
	return _progression.setup(BUSINESS_CATALOG, _session)


func _run_tests() -> void:
	assert(not _panel.visible)
	print("[PASS] Business upgrade panel starts hidden")

	_panel.open_panel()
	assert(_panel.visible)
	assert(_panel.get_current_level_name() == "Gerobak Dorong")
	assert(_panel.get_target_level_name() == "Gerobak Motor")
	print("[PASS] Panel displays the current and next business stages")

	assert(_panel.is_upgrade_button_disabled())
	assert(_panel.get_earnings_text().contains("Rp 0"))
	assert(_panel.get_status_text().contains("pendapatan"))
	print("[PASS] Upgrade is blocked when earnings and balance requirements are unmet")

	# Meet the lifetime earnings requirement, then reduce available balance.
	GameState.add_money(50000)
	assert(GameState.get_total_earnings() == 50000)
	assert(GameState.get_money() == 50000)
	GameState.add_money(50000)
	assert(GameState.get_total_earnings() == 100000)
	assert(GameState.get_money() == 100000)
	assert(GameState.spend_money(75000))
	assert(GameState.get_money() == 25000)
	assert(_panel.is_upgrade_button_disabled())
	assert(_panel.get_status_text().contains("Saldo"))
	print("[PASS] Live balance changes refresh the disabled purchase state")

	GameState.add_money(25000)
	assert(GameState.get_money() == 50000)
	assert(not _panel.is_upgrade_button_disabled())
	assert(_panel.get_balance_text().contains("Rp 50.000"))
	assert(_panel.get_earnings_text().contains("Rp 100.000"))
	print("[PASS] Panel enables purchase when both requirements are met")

	_panel.get_upgrade_button().pressed.emit()
	assert(GameState.get_warung_level() == 2)
	assert(GameState.get_money() == 0)
	assert(_panel.get_current_level_name() == "Gerobak Motor")
	assert(_panel.get_target_level_name() == "Lapak Kaki Lima")
	assert(_panel.get_status_text().contains("berhasil"))
	print("[PASS] UI purchase upgrades the business and refreshes the panel")

	_panel.close_panel()
	assert(not _panel.visible)
	print("[PASS] Close action hides the business upgrade panel")


func _cleanup_test_files() -> void:
	for path in [_test_path, _test_path + ".tmp", _test_path + ".bak"]:
		if FileAccess.file_exists(path):
			var error: Error = DirAccess.remove_absolute(
				ProjectSettings.globalize_path(path)
			)
			assert(error == OK)
