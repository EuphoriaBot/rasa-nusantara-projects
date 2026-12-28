extends Node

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
const VISUAL_CONTROLLER_SCRIPT: Script = preload(
	"res://scripts/systems/business_visual_stage_controller.gd"
)
const LAYOUT_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_system.gd"
)
const OCCUPANCY_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_occupancy_system.gd"
)
const PLACEMENT_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/furniture_placement_system.gd"
)
const INVENTORY_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/furniture_inventory_system.gd"
)
const PURCHASE_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/furniture_purchase_system.gd"
)

var _passed: int = 0
var _visual_controller: Node
var _layout_system: Node
var _occupancy_system: Node
var _placement_system: Node
var _inventory_system: Node
var _purchase_system: Node
var _original_economy_snapshot: Dictionary = {}
var _purchase_events: Array[Dictionary] = []
var _rejection_reasons: Array[String] = []


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_original_economy_snapshot = GameState.capture_economy_progress(
		SaveData.create_default()
	)
	assert(not _original_economy_snapshot.is_empty())
	assert(_set_test_economy(0, 0, 1))

	var environment_root: Node2D = Node2D.new()
	environment_root.name = "FurniturePurchaseTestEnvironment"
	add_child(environment_root)

	_visual_controller = VISUAL_CONTROLLER_SCRIPT.new()
	_visual_controller.name = "FurniturePurchaseTestVisualController"
	add_child(_visual_controller)
	assert(_visual_controller.setup(
		environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	_layout_system = LAYOUT_SYSTEM_SCRIPT.new()
	_layout_system.name = "FurniturePurchaseTestLayoutSystem"
	add_child(_layout_system)
	assert(_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		_visual_controller,
		1
	))

	_occupancy_system = OCCUPANCY_SYSTEM_SCRIPT.new()
	_occupancy_system.name = "FurniturePurchaseTestOccupancySystem"
	add_child(_occupancy_system)
	assert(_occupancy_system.setup(_layout_system))

	_placement_system = PLACEMENT_SYSTEM_SCRIPT.new()
	_placement_system.name = "FurniturePurchaseTestPlacementSystem"
	add_child(_placement_system)
	assert(_placement_system.setup(
		FURNITURE_CATALOG,
		_layout_system,
		_occupancy_system
	))

	_inventory_system = INVENTORY_SYSTEM_SCRIPT.new()
	_inventory_system.name = "FurniturePurchaseTestInventorySystem"
	add_child(_inventory_system)
	assert(_inventory_system.setup(
		FURNITURE_CATALOG,
		_placement_system
	))

	var invalid_purchase: Node = PURCHASE_SYSTEM_SCRIPT.new()
	add_child(invalid_purchase)
	assert(not invalid_purchase.setup(null, _inventory_system))
	assert(not invalid_purchase.is_initialized())
	_pass("Purchase setup rejects missing dependencies without partial initialization")

	_purchase_system = PURCHASE_SYSTEM_SCRIPT.new()
	_purchase_system.name = "FurniturePurchaseSystem"
	add_child(_purchase_system)
	_purchase_system.purchase_completed.connect(_on_purchase_completed)
	_purchase_system.purchase_rejected.connect(_on_purchase_rejected)
	assert(_purchase_system.setup(FURNITURE_CATALOG, _inventory_system))
	assert(_purchase_system.is_initialized())
	assert(not _purchase_system.setup(FURNITURE_CATALOG, _inventory_system))
	_pass("Purchase system initializes once against the matching catalog and inventory")

	assert(not _purchase_system.try_purchase("small_dining_table", 1))
	assert(
		_purchase_system.get_last_rejection_reason()
		== "business_level_requirement_not_met"
	)
	assert(_inventory_system.get_owned_count("small_dining_table") == 0)
	assert(GameState.get_money() == 0)
	_pass("Level 1 cannot purchase furniture even when the catalog item exists")

	assert(not _purchase_system.try_purchase("missing_furniture", 1))
	assert(not _purchase_system.try_purchase("small_dining_table", 0))
	assert(not _purchase_system.try_purchase("small_dining_table", -1))
	assert(
		_rejection_reasons.has("unknown_furniture_id")
		and _rejection_reasons.has("invalid_purchase_quantity")
	)
	_pass("Unknown furniture IDs and invalid purchase quantities are rejected")

	assert(_set_test_economy(0, 0, 2))
	assert(_visual_controller.apply_business_level(2))
	var locked_preview: Dictionary = _purchase_system.get_purchase_preview(
		"small_dining_table",
		1
	)
	assert(locked_preview["required_business_level"] == 5)
	assert(locked_preview["business_level"] == 2)
	assert(locked_preview["unit_cost"] == 30000)
	assert(locked_preview["total_cost"] == 30000)
	_pass("Purchase preview exposes item price, required level, and current business level")

	assert(not _purchase_system.try_purchase("small_dining_table", 1))
	assert(_purchase_system.get_last_rejection_reason() == "business_level_requirement_not_met")
	assert(_inventory_system.get_owned_count("small_dining_table") == 0)
	assert(GameState.get_money() == 0)
	_pass("Furniture remains locked before Warung Tenda despite a valid catalog item")

	assert(_set_test_economy(0, 0, 5))
	assert(_visual_controller.apply_business_level(5))
	GameState.add_money(100000)
	var batch_preview: Dictionary = _purchase_system.get_purchase_preview(
		"small_dining_table",
		2
	)
	assert(batch_preview["can_purchase"])
	assert(batch_preview["total_cost"] == 60000)
	assert(batch_preview["remaining_balance"] == 40000)
	assert(_purchase_system.try_purchase("small_dining_table", 2))
	assert(GameState.get_money() == 40000)
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	assert(_inventory_system.get_available_count("small_dining_table") == 2)
	assert(_purchase_events.size() == 1)
	_pass("Batch purchase charges the exact total and grants the requested inventory quantity")

	assert(not _purchase_system.try_purchase("wooden_dining_table", 1))
	assert(
		_purchase_system.get_last_rejection_reason()
		== "insufficient_funds"
	)
	assert(_inventory_system.get_owned_count("wooden_dining_table") == 0)
	assert(GameState.get_money() == 40000)
	_pass("A more expensive item cannot spend more money than the available balance")

	assert(_inventory_system.grant_owned("small_dining_table", 8))
	var balance_before_limit_test: int = GameState.get_money()
	assert(_inventory_system.get_owned_count("small_dining_table") == 10)
	assert(not _purchase_system.try_purchase("small_dining_table", 1))
	assert(
		_purchase_system.get_last_rejection_reason()
		== "maximum_owned_count_reached"
	)
	assert(GameState.get_money() == balance_before_limit_test)
	assert(_inventory_system.get_owned_count("small_dining_table") == 10)
	_pass("Maximum owned count is enforced before any money is deducted")

	assert(_purchase_system.try_purchase("wooden_chair", 2))
	assert(GameState.get_money() == 16000)
	assert(_inventory_system.get_owned_count("wooden_chair") == 2)
	assert(_inventory_system.get_available_count("wooden_chair") == 2)
	assert(_purchase_events.size() == 2)
	_pass("A second furniture category can be purchased through the same transaction flow")

	assert(_placement_system.get_owned_count("wooden_chair") == 2)
	assert(_visual_controller.apply_business_level(5))
	assert(_placement_system.select_furniture("wooden_chair"))
	_pass("Purchased inventory synchronizes with placement ownership and becomes selectable")

	var no_funds_preview: Dictionary = _purchase_system.get_purchase_preview(
		"wooden_dining_table",
		1
	)
	assert(not no_funds_preview["can_purchase"])
	assert(no_funds_preview["reason"] == "insufficient_funds")
	assert(no_funds_preview["current_balance"] == 16000)
	assert(no_funds_preview["total_cost"] == 45000)
	_pass("Store preview accurately reports blocked purchases and remaining balance")

	assert(not _purchase_system.try_purchase("wooden_chair", 1001))
	assert(
		_purchase_system.get_last_rejection_reason()
		== "invalid_purchase_quantity"
	)
	_pass("Purchase quantity is capped to a safe inventory transaction size")

	assert(GameState.restore_economy_progress(_original_economy_snapshot))
	_pass("Test restores the original GameState economy after completing all checks")

	print(
		"[SUCCESS] All FurniturePurchaseSystem tests passed! (%d checks)"
		% _passed
	)


func _set_test_economy(
	money: int,
	total_earnings: int,
	business_level: int
) -> bool:
	var snapshot: Dictionary = SaveData.create_default()
	snapshot["economy"]["money"] = money
	snapshot["economy"]["total_earnings"] = total_earnings
	snapshot["business"]["level"] = business_level
	return GameState.restore_economy_progress(snapshot)


func _on_purchase_completed(
	furniture_id: String,
	quantity: int,
	total_cost: int,
	remaining_balance: int,
	new_owned_count: int
) -> void:
	_purchase_events.append({
		"furniture_id": furniture_id,
		"quantity": quantity,
		"total_cost": total_cost,
		"remaining_balance": remaining_balance,
		"new_owned_count": new_owned_count
	})


func _on_purchase_rejected(
	_furniture_id: String,
	reason: String
) -> void:
	_rejection_reasons.append(reason)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)
