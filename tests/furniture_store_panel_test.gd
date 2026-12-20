extends Node

const CUSTOMER_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_system.tscn"
)
const PRODUCTION_DATA: ProductionUpgradeData = preload(
	"res://data/upgrades/production_equipment.tres"
)
const EMPLOYEE_DATA: EmployeeData = preload(
	"res://data/employees/mas_joko.tres"
)
const FURNITURE_CATALOG: FurnitureCatalog = preload(
	"res://data/furniture/furniture_catalog.tres"
)
const LAYOUT_CATALOG: RestaurantLayoutCatalog = preload(
	"res://data/restaurant_layouts/restaurant_layout_catalog.tres"
)
const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const VISUAL_CATALOG: BusinessVisualStageCatalog = preload(
	"res://data/business_visual_stages/business_visual_stage_catalog.tres"
)

var _passed: int = 0
var _test_path: String = ""
var _original_economy: Dictionary = {}

var _customer_system: CustomerSystem
var _cooking_system: CookingSystem
var _upgrade_system: UpgradeSystem
var _employee_system: EmployeeSystem
var _session: SaveSession
var _environment_root: Node2D
var _visual_controller: BusinessVisualStageController
var _layout_system: RestaurantLayoutSystem
var _occupancy_system: RestaurantLayoutOccupancySystem
var _placement_system: FurniturePlacementSystem
var _inventory_system: FurnitureInventorySystem
var _purchase_system: FurniturePurchaseSystem
var _visual_system: FurnitureVisualInstanceSystem
var _preview: FurniturePlacementPreview
var _interaction: FurniturePlacementInteraction
var _controller: FurnitureGameplayController
var _store: FurnitureStorePanel
var _placement_requests: Array[String] = []
var _purchase_events: Array[Dictionary] = []


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_path = "user://furniture_store_panel_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]
	_original_economy = GameState.capture_economy_progress(SaveData.create_default())
	assert(not _original_economy.is_empty())
	assert(_set_test_economy(0, 0, 1))

	_setup_save_dependencies()
	_session = SaveSession.new()
	_session.name = "FurnitureStorePanelTestSaveSession"
	_session.autosave_interval = 60.0
	add_child(_session)
	assert(_session.start_session(_upgrade_system, _employee_system, _test_path) == OK)

	_setup_furniture_runtime()

	_store = FurnitureStorePanel.new()
	_store.name = "FurnitureStorePanelUnderTest"
	add_child(_store)

	assert(not _store.is_configured())
	assert(not _store.configure(null))
	_pass("Store panel rejects missing controller dependencies without partial setup")

	assert(_store.configure(_controller))
	_store.placement_requested.connect(_on_placement_requested)
	_store.purchase_succeeded.connect(_on_purchase_succeeded)
	assert(_store.is_configured())
	assert(not _store.configure(_controller))
	_pass("Store panel configures once against the initialized gameplay controller")

	assert(not _store.visible)
	_store.open_panel()
	assert(_store.visible)
	assert(_store.get_visible_item_count() == FURNITURE_CATALOG.get_furniture_count())
	_pass("Opening the store displays the complete furniture catalog")

	assert(
		_store.get_visible_card_artwork_count()
		== _store.get_visible_item_count()
	)
	_pass("Every catalog card renders its dedicated pixel-art furniture icon")

	assert(_store.get_visible_card_style_tag_count() > 0)
	_pass("Furniture cards display localized style-tag chips from catalog data")

	assert(_store.set_category_filter("chair"))
	assert(_store.get_visible_item_count() == 1)
	assert(_store.get_visible_card_artwork_count() == 1)
	assert(_store.set_category_filter("lighting"))
	assert(_store.get_visible_item_count() == 1)
	assert(_store.get_visible_card_artwork_count() == 1)
	assert(not _store.set_category_filter("invalid_category"))
	_pass("Category tabs filter furniture and reject unsupported categories")

	assert(_store.set_category_filter("all"))
	_store.set_search_query("tanaman")
	assert(_store.get_visible_item_count() == 1)
	assert(_store.get_selected_furniture_id() == "potted_plant")
	_store.set_search_query("")
	assert(_store.get_visible_item_count() == FURNITURE_CATALOG.get_furniture_count())
	_pass("Search filters catalog rows by furniture name, ID, and description")

	assert(_store.select_furniture("small_dining_table"))
	var locked_preview: Dictionary = _store.get_selected_purchase_preview()
	assert(not bool(locked_preview.get("can_purchase", true)))
	assert(
		str(locked_preview.get("reason", ""))
		== FurniturePurchaseSystem.REASON_LEVEL_LOCKED
	)
	_pass("Level 1 details remain visible while purchase is correctly locked")

	assert(_set_test_economy(100000, 0, 2))
	assert(_visual_controller.apply_business_level(2))
	_store.refresh_store()
	var unlocked_preview: Dictionary = _store.get_selected_purchase_preview()
	assert(bool(unlocked_preview.get("can_purchase", false)))
	assert(int(unlocked_preview.get("total_cost", 0)) == 30000)
	_pass("Store detail state refreshes when the business expands to Level 2")

	_store.set_purchase_quantity(2)
	assert(_store.get_selected_quantity() == 2)
	assert(int(_store.get_selected_purchase_preview().get("total_cost", 0)) == 60000)
	var selected_detail: Dictionary = _store.get_selected_details()
	assert(int(selected_detail.get("resale_value", -1)) == 15000)
	assert(int(selected_detail.get("max_owned_count", -1)) == 10)
	_pass("Detail panel exposes resale estimate and maximum ownership information")

	var purchase_button: Button = _store.find_child(
		"PurchaseButton", true, false
	) as Button
	assert(purchase_button != null)
	purchase_button.pressed.emit()
	assert(_store.is_purchase_confirmation_open())
	var confirmation: Dictionary = _store.get_purchase_confirmation_details()
	assert(str(confirmation.get("furniture_id", "")) == "small_dining_table")
	assert(int(confirmation.get("quantity", 0)) == 2)
	assert(int(confirmation.get("unit_cost", 0)) == 30000)
	assert(int(confirmation.get("total_cost", 0)) == 60000)
	assert(int(confirmation.get("balance_before", 0)) == 100000)
	assert(int(confirmation.get("balance_after", 0)) == 40000)
	assert(GameState.get_money() == 100000)
	assert(_inventory_system.get_owned_count("small_dining_table") == 0)
	_pass("Purchase confirmation displays item, quantity, full cost, and projected balance without charging")

	var cancel_button: Button = _store.find_child(
		"CancelPurchaseButton", true, false
	) as Button
	assert(cancel_button != null)
	cancel_button.pressed.emit()
	assert(not _store.is_purchase_confirmation_open())
	assert(GameState.get_money() == 100000)
	assert(_inventory_system.get_owned_count("small_dining_table") == 0)
	_pass("Cancelling confirmation leaves money and inventory unchanged")

	purchase_button.pressed.emit()
	assert(_store.is_purchase_confirmation_open())
	assert(_set_test_economy(50000, 0, 2))
	assert(not _store.confirm_purchase())
	assert(_store.is_purchase_confirmation_open())
	assert(GameState.get_money() == 50000)
	assert(_inventory_system.get_owned_count("small_dining_table") == 0)
	assert(not _store.get_purchase_confirmation_feedback().is_empty())
	_pass("Confirmation revalidates live balance and blocks a stale unaffordable purchase")

	assert(_set_test_economy(100000, 0, 2))
	var confirm_button: Button = _store.find_child(
		"ConfirmPurchaseButton", true, false
	) as Button
	assert(confirm_button != null)
	confirm_button.pressed.emit()
	assert(not _store.is_purchase_confirmation_open())
	assert(GameState.get_money() == 40000)
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	assert(_session.capture_progress()["furniture"]["owned_counts"]["small_dining_table"] == 2)
	assert(_purchase_events.size() == 1)
	_pass("Confirmed purchase updates economy, ownership, persistence snapshot, and UI event")

	_store.set_purchase_quantity(99)
	assert(_store.get_selected_quantity() == 8)
	assert(not bool(_store.get_selected_purchase_preview().get("can_purchase", true)))
	_store.set_purchase_quantity(1)
	_pass("Purchase quantity respects the remaining per-item ownership limit")

	assert(_store.request_placement_selected())
	assert(not _store.visible)
	assert(_placement_requests.size() == 1)
	assert(_placement_requests[0] == "small_dining_table")
	assert(_controller.begin_placement("small_dining_table"))
	_controller.cancel_placement()
	_pass("Placement action closes the store and emits a request for main gameplay")

	_store.open_panel()
	assert(_store.visible)
	_store.close_panel()
	assert(not _store.visible)
	_pass("Store panel can reopen and close without losing controller configuration")

	assert(_store.select_furniture("wooden_chair"))
	assert(_inventory_system.grant_owned("wooden_chair", 1))
	assert(int(_store.get_selected_details().get("available_count", 0)) == 1)
	_pass("Inventory changes refresh the selected store detail and available stock")

	await _cleanup_test_state()
	print("[SUCCESS] All FurnitureStorePanel tests passed! (%d checks)" % _passed)


func _setup_save_dependencies() -> void:
	_customer_system = CUSTOMER_SCENE.instantiate() as CustomerSystem
	add_child(_customer_system)
	var arrival_timer: Timer = _customer_system.get_node_or_null("ArrivalTimer") as Timer
	if arrival_timer != null:
		arrival_timer.stop()

	_cooking_system = CookingSystem.new()
	_cooking_system.customer_system = _customer_system
	add_child(_cooking_system)

	_upgrade_system = UpgradeSystem.new()
	_upgrade_system.cooking_system = _cooking_system
	_upgrade_system.production_data = PRODUCTION_DATA
	add_child(_upgrade_system)

	_employee_system = EmployeeSystem.new()
	_employee_system.employee_data = EMPLOYEE_DATA
	add_child(_employee_system)


func _setup_furniture_runtime() -> void:
	_environment_root = Node2D.new()
	_environment_root.name = "FurnitureStorePanelEnvironment"
	add_child(_environment_root)

	_visual_controller = BusinessVisualStageController.new()
	_visual_controller.name = "FurnitureStorePanelStage"
	add_child(_visual_controller)
	assert(_visual_controller.setup(
		_environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	_layout_system = RestaurantLayoutSystem.new()
	_layout_system.name = "FurnitureStorePanelLayout"
	add_child(_layout_system)
	assert(_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		_visual_controller,
		1
	))

	_occupancy_system = RestaurantLayoutOccupancySystem.new()
	_occupancy_system.name = "FurnitureStorePanelOccupancy"
	add_child(_occupancy_system)
	assert(_occupancy_system.setup(_layout_system))

	_placement_system = FurniturePlacementSystem.new()
	_placement_system.name = "FurnitureStorePanelPlacement"
	add_child(_placement_system)
	assert(_placement_system.setup(
		FURNITURE_CATALOG,
		_layout_system,
		_occupancy_system
	))

	_inventory_system = FurnitureInventorySystem.new()
	_inventory_system.name = "FurnitureStorePanelInventory"
	add_child(_inventory_system)
	assert(_inventory_system.setup(FURNITURE_CATALOG, _placement_system))
	assert(_session.attach_furniture_inventory_system(_inventory_system) == OK)

	_purchase_system = FurniturePurchaseSystem.new()
	_purchase_system.name = "FurnitureStorePanelPurchase"
	add_child(_purchase_system)
	assert(_purchase_system.setup(FURNITURE_CATALOG, _inventory_system))

	_visual_system = FurnitureVisualInstanceSystem.new()
	_visual_system.name = "FurnitureStorePanelVisuals"
	_environment_root.add_child(_visual_system)
	assert(_visual_system.setup(
		FURNITURE_CATALOG,
		_placement_system,
		_layout_system,
		_occupancy_system
	))
	assert(_session.attach_furniture_placement_system(_placement_system) == OK)

	_preview = FurniturePlacementPreview.new()
	_preview.name = "FurnitureStorePanelPreview"
	_environment_root.add_child(_preview)
	assert(_preview.setup(_placement_system, _layout_system))

	_interaction = FurniturePlacementInteraction.new()
	_interaction.name = "FurnitureStorePanelInteraction"
	add_child(_interaction)
	assert(_interaction.setup(_placement_system, _preview))

	_controller = FurnitureGameplayController.new()
	_controller.name = "FurnitureStorePanelGameplayController"
	add_child(_controller)
	assert(_controller.setup(
		FURNITURE_CATALOG,
		_inventory_system,
		_purchase_system,
		_placement_system,
		_interaction,
		_session
	))


func _on_placement_requested(furniture_id: String) -> void:
	_placement_requests.append(furniture_id)


func _on_purchase_succeeded(
	furniture_id: String,
	quantity: int,
	total_cost: int,
	remaining_balance: int
) -> void:
	_purchase_events.append({
		"furniture_id": furniture_id,
		"quantity": quantity,
		"total_cost": total_cost,
		"remaining_balance": remaining_balance
	})


func _set_test_economy(money: int, total_earnings: int, business_level: int) -> bool:
	var snapshot: Dictionary = SaveData.create_default()
	snapshot["economy"]["money"] = money
	snapshot["economy"]["total_earnings"] = total_earnings
	snapshot["business"]["level"] = business_level
	return GameState.restore_economy_progress(snapshot)


func _cleanup_test_state() -> void:
	if _store != null:
		_store.queue_free()
		await get_tree().process_frame
		_store = null

	if _session != null:
		_session.queue_free()
		await get_tree().process_frame
		_session = null

	assert(GameState.restore_economy_progress(_original_economy))
	var paths: Array[String] = [_test_path, _test_path + ".tmp", _test_path + ".bak"]
	for path in paths:
		if FileAccess.file_exists(path):
			assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)
