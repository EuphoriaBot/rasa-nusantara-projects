extends Node

const CATALOG_DATA = preload(
	"res://data/products/product_catalog.tres"
)

const CUSTOMER_SCENE = preload(
	"res://scenes/customers/customer_system.tscn"
)

const PRODUCTION_DATA = preload(
	"res://data/upgrades/production_equipment.tres"
)

const EMPLOYEE_DATA = preload(
	"res://data/employees/mas_joko.tres"
)

var _test_path: String
var _legacy_path: String

var _customer: CustomerSystem
var _cooking: CookingSystem
var _upgrade: UpgradeSystem
var _employee: EmployeeSystem
var _unlock: ProductUnlockSystem
var _menu: ProductMenuSystem
var _session: SaveSession


func _ready() -> void:
	_test_path = "user://product_progression_test_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]

	_legacy_path = _test_path + ".legacy"

	var original_economy: Dictionary = (
		GameState.capture_economy_progress(
			SaveData.create_default()
		)
	)

	assert(not original_economy.is_empty())
	assert(
		GameState.restore_economy_progress(
			SaveData.create_default()
		)
	)

	# Test 1: Create initialized gameplay and product systems.
	_setup_runtime_systems()

	assert(_unlock.is_unlocked("es_teh"))
	assert(_menu.is_product_active("es_teh"))

	print("[PASS] Product progression system initialization")

	# Test 2: Start an isolated save session with product persistence.
	_session = _create_session()

	var start_error: Error = _session.start_session(
		_upgrade,
		_employee,
		_test_path,
		null,
		_unlock,
		_menu
	)

	assert(start_error == OK)
	assert(_session.is_active())

	print("[PASS] SaveSession product dependency integration")

	# Test 3: Buy and activate a second recipe.
	GameState.add_money(50000)

	assert(_unlock.can_unlock_product("es_jeruk"))
	assert(_unlock.unlock_product("es_jeruk"))
	assert(_unlock.is_unlocked("es_jeruk"))
	assert(GameState.get_money() == 25000)

	assert(_menu.set_product_active("es_jeruk"))
	assert(_menu.is_product_active("es_jeruk"))

	# Allow deferred important-save callbacks to run.
	await get_tree().process_frame
	await get_tree().process_frame

	assert(_session.save_now() == OK)

	print("[PASS] Product unlock and active menu autosave")

	# Test 4: Verify the saved product progression payload.
	var loaded: Dictionary = SaveManager.load_game(_test_path)

	assert(loaded["error"] == OK)

	var saved_products: Dictionary = loaded["data"]["products"]
	var saved_unlocked: Array = saved_products["unlocked_ids"]
	var saved_active: Array = saved_products["active_ids"]

	assert(saved_unlocked.has("es_teh"))
	assert(saved_unlocked.has("es_jeruk"))
	assert(saved_active.has("es_teh"))
	assert(saved_active.has("es_jeruk"))

	print("[PASS] Product progression save payload")

	# Test 5: Simulate a fresh runtime and restore the saved session.
	await _dispose_runtime_systems()

	assert(
		GameState.restore_economy_progress(
			SaveData.create_default()
		)
	)

	_setup_runtime_systems()
	_session = _create_session()

	start_error = _session.start_session(
		_upgrade,
		_employee,
		_test_path,
		null,
		_unlock,
		_menu
	)

	assert(start_error == OK)
	assert(_session.is_active())

	print("[PASS] Product progression session restoration")

	# Test 6: Recipe ownership is restored.
	assert(_unlock.is_unlocked("es_teh"))
	assert(_unlock.is_unlocked("es_jeruk"))
	assert(_unlock.get_unlocked_count() == 2)

	print("[PASS] Unlocked recipes restored")

	# Test 7: Active menu selection is restored.
	assert(_menu.is_product_active("es_teh"))
	assert(_menu.is_product_active("es_jeruk"))
	assert(_menu.get_active_count() == 2)

	print("[PASS] Active menu selection restored")

	# Test 8: Restoring ownership does not charge the player again.
	assert(GameState.get_money() == 25000)
	assert(GameState.get_total_earnings() == 50000)

	print("[PASS] Transaction-free product restoration")

	# Test 9: Unknown catalog product IDs are rejected safely.
	var invalid_snapshot: Dictionary = loaded["data"].duplicate(true)
	invalid_snapshot["products"]["unlocked_ids"].append(
		"unknown_recipe"
	)

	assert(SaveData.is_valid(invalid_snapshot))
	assert(not _unlock.can_restore_product_progress(invalid_snapshot))

	print("[PASS] Unknown product progression rejection")

	# Test 10: Legacy version-1 save is migrated in memory.
	var legacy_snapshot: Dictionary = SaveData.create_default()
	legacy_snapshot["schema_version"] = SaveData.LEGACY_SCHEMA_VERSION
	legacy_snapshot.erase("products")
	legacy_snapshot.erase("furniture")
	legacy_snapshot.erase("stations")
	legacy_snapshot.erase("restaurant_reputation")
	legacy_snapshot.erase("restaurant_expansion")
	legacy_snapshot["employees"].erase("station_assignments")
	legacy_snapshot["economy"]["money"] = 12345
	legacy_snapshot["economy"]["total_earnings"] = 23456

	var legacy_text: String = JSON.stringify(legacy_snapshot)
	_write_text(_legacy_path, legacy_text)

	var legacy_loaded: Dictionary = SaveManager.load_game(_legacy_path)

	assert(legacy_loaded["error"] == OK)
	assert(
		legacy_loaded["data"]["schema_version"]
		== SaveData.SCHEMA_VERSION
	)
	assert(legacy_loaded["data"]["products"]["unlocked_ids"].is_empty())
	assert(legacy_loaded["data"]["products"]["active_ids"].is_empty())

	# Loading must not rewrite the old file before a successful save.
	assert(
		FileAccess.get_file_as_string(_legacy_path)
		== legacy_text
	)

	print("[PASS] Version-1 save migration without disk mutation")

	# Test 11: Legacy saves restore catalog starting products.
	var legacy_unlock := ProductUnlockSystem.new()
	add_child(legacy_unlock)
	assert(legacy_unlock.setup(CATALOG_DATA))
	assert(legacy_unlock.restore_product_progress(legacy_loaded["data"]))
	assert(legacy_unlock.is_unlocked("es_teh"))
	assert(not legacy_unlock.is_unlocked("es_jeruk"))

	var legacy_menu := ProductMenuSystem.new()
	add_child(legacy_menu)
	assert(
		legacy_menu.setup(
			CATALOG_DATA,
			legacy_unlock,
			["drink_counter"],
			3
		)
	)
	assert(legacy_menu.restore_menu_progress(legacy_loaded["data"]))
	var legacy_active_ids: Array[String] = (
		legacy_menu.get_active_product_ids()
	)
	assert(legacy_active_ids.size() == 1)
	assert(legacy_active_ids.has("es_teh"))

	print("[PASS] Legacy starting recipe and menu defaults")

	# Test 12: A future schema is never downgraded.
	var future_snapshot: Dictionary = SaveData.create_default()
	future_snapshot["schema_version"] = SaveData.SCHEMA_VERSION + 1

	var future_result: Dictionary = SaveData.migrate(future_snapshot)

	assert(future_result["error"] == ERR_FILE_UNRECOGNIZED)

	print("[PASS] Unsupported future schema protection")

	legacy_unlock.queue_free()
	legacy_menu.queue_free()
	await get_tree().process_frame

	await _dispose_runtime_systems()
	_cleanup_test_files()

	assert(
		GameState.restore_economy_progress(original_economy)
	)

	print("[PASS] Product progression test cleanup")
	print(
		"[SUCCESS] All ProductProgressionPersistence tests passed!"
	)


func _setup_runtime_systems() -> void:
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

	_unlock = ProductUnlockSystem.new()
	add_child(_unlock)
	assert(_unlock.setup(CATALOG_DATA))

	_menu = ProductMenuSystem.new()
	add_child(_menu)
	assert(
		_menu.setup(
			CATALOG_DATA,
			_unlock,
			["drink_counter"],
			3
		)
	)


func _create_session() -> SaveSession:
	var session := SaveSession.new()
	session.autosave_interval = 300.0
	add_child(session)
	return session


func _dispose_runtime_systems() -> void:
	var nodes: Array[Node] = [
		_session,
		_menu,
		_unlock,
		_employee,
		_upgrade,
		_cooking,
		_customer
	]

	for node in nodes:
		if is_instance_valid(node):
			node.queue_free()

	await get_tree().process_frame

	_session = null
	_menu = null
	_unlock = null
	_employee = null
	_upgrade = null
	_cooking = null
	_customer = null


func _write_text(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)

	var written: bool = file.store_string(content)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()

	assert(written)
	assert(write_error == OK)


func _cleanup_test_files() -> void:
	var paths: Array[String] = [
		_test_path,
		_test_path + ".tmp",
		_test_path + ".bak",
		_test_path + ".bak.refresh.tmp",
		_test_path + ".recover.tmp",
		_legacy_path,
		_legacy_path + ".tmp",
		_legacy_path + ".bak"
	]

	for path in paths:
		if FileAccess.file_exists(path):
			var error: Error = DirAccess.remove_absolute(
				ProjectSettings.globalize_path(path)
			)
			assert(error == OK)
