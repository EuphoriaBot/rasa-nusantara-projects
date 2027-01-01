extends Node

const PRODUCT_CATALOG: ProductCatalog = preload(
	"res://data/products/product_catalog.tres"
)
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
const EMPLOYEE_VISUAL_SCENE: PackedScene = preload(
	"res://scenes/employees/employee_visual.tscn"
)
const BUSINESS_LEVEL_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const BUSINESS_VISUAL_STAGE_CATALOG: BusinessVisualStageCatalog = preload(
	"res://data/business_visual_stages/business_visual_stage_catalog.tres"
)
const BUSINESS_VISUAL_STAGE_CONTROLLER_SCRIPT: Script = preload(
	"res://scripts/systems/business_visual_stage_controller.gd"
)
const RESTAURANT_LAYOUT_CATALOG: RestaurantLayoutCatalog = preload(
	"res://data/restaurant_layouts/restaurant_layout_catalog.tres"
)
const RESTAURANT_LAYOUT_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_system.gd"
)
const RESTAURANT_LAYOUT_OCCUPANCY_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_occupancy_system.gd"
)
const RESTAURANT_LAYOUT_SYNCHRONIZATION_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_synchronization_system.gd"
)
const RESTAURANT_EXPANSION_GRID_DATA: Resource = preload(
	"res://data/expansion/restaurant_expansion_grid.tres"
)
const RESTAURANT_EXPANSION_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_expansion_system.gd"
)
const AUTOMATIC_RESTAURANT_EXPANSION_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/automatic_restaurant_expansion_system.gd"
)
const RESTAURANT_FACILITY_EFFECT_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_facility_effect_system.gd"
)
const RESTAURANT_EXPANSION_BUILDING_CATALOG: RestaurantExpansionBuildingCatalog = preload(
	"res://data/expansion/restaurant_expansion_building_catalog.tres"
)
const RESTAURANT_EXPANSION_BUILDING_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_expansion_building_system.gd"
)
const FURNITURE_CATALOG: FurnitureCatalog = preload(
	"res://data/furniture/furniture_catalog.tres"
)
const PRIMARY_PRODUCTION_STATION_ID: String = "drink_counter"
const PRODUCTION_STATION_RESOURCES: Array[ProductionStationData] = [
	preload("res://data/stations/drink_counter.tres"),
	preload("res://data/stations/fryer.tres"),
	preload("res://data/stations/stove.tres"),
	preload("res://data/stations/boiling_pot.tres"),
	preload("res://data/stations/grill.tres")
]
const ADDITIONAL_PRODUCTION_STATION_IDS: Array[String] = [
	"fryer",
	"stove",
	"boiling_pot",
	"grill"
]
const FRYER_STATION_VISUAL_SCENE: PackedScene = preload(
	"res://scenes/warung/stations/fryer_station_visual.tscn"
)
const STOVE_STATION_VISUAL_SCENE: PackedScene = preload(
	"res://scenes/warung/stations/stove_station_visual.tscn"
)
const BOILING_POT_STATION_VISUAL_SCENE: PackedScene = preload(
	"res://scenes/warung/stations/boiling_pot_station_visual.tscn"
)
const GRILL_STATION_VISUAL_SCENE: PackedScene = preload(
	"res://scenes/warung/stations/grill_station_visual.tscn"
)

# Gameplay dependencies
@onready var _business_environment_root: Node2D = $World/Environment
@onready var _restaurant_expansion_root: Node2D = $World/ExpansionRoot
@onready var _expansion_grid_renderer: RestaurantExpansionGridRenderer = (
	$World/ExpansionRoot/ExpansionGridRenderer
)
@onready var _camera_controller: RestaurantCameraController = $World/Camera2D
@onready var _expansion_button: Button = $UI/ExpansionButton
@onready var _expansion_purchase_panel: RestaurantExpansionPurchasePanel = (
	$UI/ExpansionPurchasePanel
)
@onready var _financial_analytics_button: Button = $UI/FinancialAnalyticsButton
@onready var _expansion_building_panel: RestaurantExpansionBuildingPanel = (
	$UI/ExpansionBuildingPanel
)
@onready var _expansion_building_renderer: RestaurantExpansionBuildingRenderer = (
	$World/ExpansionRoot/ExpansionBuildingRenderer
)
@onready var _food_cart: FoodCart = $World/CartSpawn/FoodCart
@onready var _cooking_system: CookingSystem = $CookingSystem
@onready var _upgrade_system: UpgradeSystem = $UpgradeSystem
@onready var _employee_system: EmployeeSystem = $EmployeeSystem
@onready var _employee_recruitment: EmployeeRecruitment = $UI/EmployeeRecruitment
@onready var _employee_recruitment_panel: Control = $UI/EmployeeRecruitment/Panel
@onready var _employee_visual: EmployeeVisual = $World/CartSpawn/EmployeeSpawn/EmployeeVisual
var _employee_visuals: Dictionary = {}
var _employee_visual_slot_indices: Dictionary = {}

# Customer dependencies
@onready var _customer_system: CustomerSystem = $CustomerSystem
@onready var _customer_path: Node2D = $World/CustomerPath
@onready var _customer_queue: CustomerQueueController = $World/CustomerQueueController

# UI dependencies
@onready var _upgrade_panel: UpgradePanel = $UI/UpgradePanel
@onready var _welcome_back_panel: WelcomeBackPanel = (
	$UI/WelcomeBackPanel
)
@onready var _menu_management_panel: MenuManagementPanel = (
	$UI/MenuManagementPanel
)
@onready var _menu_button: Button = $UI/MenuButton
@onready var _business_button: Button = $UI/BusinessButton
@onready var _furniture_button: Button = $UI/FurnitureButton
@onready var _business_upgrade_panel: BusinessUpgradePanel = $UI/BusinessUpgradePanel
@onready var _furniture_store_panel: FurnitureStorePanel = $UI/FurnitureStorePanel
@onready var _furniture_placement_mode_panel: FurniturePlacementModePanel = (
	$UI/FurniturePlacementModePanel
)
@onready var _furniture_management_button: Button = $UI/FurnitureManagementButton
@onready var _furniture_management_panel: FurnitureManagementPanel = (
	$UI/FurnitureManagementPanel
)
@onready var _production_station_button: Button = $UI/ProductionStationButton
@onready var _production_station_panel: ProductionStationPanel = (
	$UI/ProductionStationPanel
)
@onready var _customer_analytics_button: Button = $UI/CustomerAnalyticsButton
@onready var _customer_analytics_panel: CustomerAnalyticsPanel = (
	$UI/CustomerAnalyticsPanel
)
@onready var _financial_analytics_panel: FinancialAnalyticsPanel = (
	$UI/FinancialAnalyticsPanel
)

# Visual effects
@onready var _income_spawn: Marker2D = (
	$World/CartSpawn/FoodCart/IncomeSpawn
)

# Persistence
var _save_session: SaveSession
var _business_progression_system: BusinessProgressionSystem
var _business_visual_stage_controller
var _restaurant_layout_system
var _restaurant_layout_occupancy_system
var _restaurant_layout_synchronization_system
var _restaurant_expansion_system: RestaurantExpansionSystem
var _restaurant_expansion_building_system: RestaurantExpansionBuildingSystem
var _automatic_restaurant_expansion_system: AutomaticRestaurantExpansionSystem
@onready var _automatic_restaurant_expansion_renderer: AutomaticRestaurantExpansionRenderer = (
	$World/ExpansionRoot/AutomaticExpansionRenderer
)
var _furniture_placement_system: FurniturePlacementSystem
var _furniture_inventory_system: FurnitureInventorySystem
var _furniture_purchase_system: FurniturePurchaseSystem
var _furniture_visual_instance_system: FurnitureVisualInstanceSystem
var _furniture_placement_preview: FurniturePlacementPreview
var _furniture_placement_interaction: FurniturePlacementInteraction
var _furniture_gameplay_controller: FurnitureGameplayController
var _furniture_move_interaction: FurnitureMoveInteraction
var _furniture_placement_input_requested: bool = true
var _business_visual_transition_running: bool = false
var _save_dialog: AcceptDialog

# Product progression
var _product_unlock_system: ProductUnlockSystem
var _product_menu_system: ProductMenuSystem
var _customer_order_system: CustomerOrderSystem
var _customer_satisfaction_system: CustomerSatisfactionSystem
var _customer_experience_system: CustomerExperienceSystem
var _restaurant_facility_effect_system: RestaurantFacilityEffectSystem
var _restaurant_reputation_system: RestaurantReputationSystem
var _customer_demand_system: CustomerDemandSystem
var _production_station_manager: ProductionStationManager
var _production_station_unlock_system: ProductionStationUnlockSystem
var _production_order_coordinator
@onready var _automation_system: AutomationSystem = $AutomationSystem

# Offline modal state
var _offline_modal_open: bool = false
var _previous_pause_state: bool = false

# Application lifecycle state
var _background_suspended: bool = false
var _background_save_succeeded: bool = false
var _background_previous_pause: bool = false

# Temporary desktop lifecycle simulation.
const DEBUG_DESKTOP_LIFECYCLE: bool = false

func _ready() -> void:
	# Manual land purchase/build panels are retained only for legacy compatibility.
	# New progression is upgrade-driven; the property map is read-only.
	if is_instance_valid(_expansion_purchase_panel):
		_expansion_purchase_panel.hide()
	if is_instance_valid(_expansion_building_panel):
		_expansion_building_panel.hide()

	if not _employee_system.configure_employee_catalog(
		EMPLOYEE_CATALOG,
		BUSINESS_LEVEL_CATALOG
	):
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Katalog pegawai gagal diinisialisasi. Gameplay dihentikan."
		)
		return

	# Create production facilities before the product menu so orderable
	# products are filtered by the stations that are currently unlocked.
	if not _initialize_production_station_manager():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Fasilitas produksi gagal diinisialisasi. Gameplay dihentikan."
		)
		return

	# Initialize product unlock system.
	_product_unlock_system = ProductUnlockSystem.new()
	_product_unlock_system.name = "ProductUnlockSystem"

	add_child(_product_unlock_system)

	if not _product_unlock_system.setup(PRODUCT_CATALOG):
		push_error("Failed to initialize ProductUnlockSystem.")

		get_tree().paused = true

		call_deferred(
			"_show_save_issue",
			ERR_UNCONFIGURED,
			true
		)

		return


	# Initialize product menu system.
	_product_menu_system = ProductMenuSystem.new()
	_product_menu_system.name = "ProductMenuSystem"

	add_child(_product_menu_system)

	if not _product_menu_system.setup(
		PRODUCT_CATALOG,
		_product_unlock_system,
		_production_station_manager.get_unlocked_station_ids(),
		BUSINESS_LEVEL_CATALOG.get_max_active_menu_slots()
	):
		push_error("Failed to initialize ProductMenuSystem.")

		get_tree().paused = true

		call_deferred(
			"_show_save_issue",
			ERR_UNCONFIGURED,
			true
		)

		return

	_production_station_manager.station_availability_changed.connect(
		_on_production_station_availability_changed
	)

	# Initialize persistence before gameplay.
	_save_session = SaveSession.new()
	_save_session.name = "SaveSession"

	add_child(_save_session)

	var save_error: Error = (
		_save_session.start_session(
			_upgrade_system,
			_employee_system,
			SaveManager.SAVE_PATH,
			_cooking_system,
			_product_unlock_system,
			_product_menu_system,
			null,
			_production_station_manager
		)
	)

	if save_error != OK:
		get_tree().paused = true

		call_deferred(
			"_show_save_issue",
			save_error,
			true
		)

		return

	_save_session.save_failed.connect(
		_on_save_failed
	)

	if not _initialize_business_progression_system():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Sistem perkembangan bisnis gagal diinisialisasi."
		)
		return

	if not _apply_business_capacity(GameState.get_warung_level()):
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Kapasitas pelanggan dan menu tidak sesuai dengan level bisnis."
		)
		return

	if not _initialize_production_station_unlock_system():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Sistem pembelian fasilitas produksi gagal diinisialisasi."
		)
		return

	# Restore the correct business building only after SaveSession has restored
	# the persisted business level and BusinessProgressionSystem is ready.
	if not _initialize_business_visual_stage_controller():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Tampilan tahap bisnis gagal diinisialisasi."
		)
		return

	# Initialize the runtime layout from the same restored business level.
	# The layout system follows BusinessVisualStageController.stage_changed,
	# so its active profile always matches the visible building.
	if not _initialize_restaurant_layout_system():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Tata ruang restoran gagal diinisialisasi."
		)
		return

	# Expansion chunks live beside (not inside) the replaceable visual stage root.
	# This keeps future property areas stable when the Level 1-5 stage changes.
	if not _initialize_restaurant_expansion_system():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Grid ekspansi properti gagal diinisialisasi."
		)
		return

	# Furniture placement depends on the restored business layout. Bootstrap it
	# only after SaveSession has restored the business level and the runtime
	# layout/occupancy systems are ready.
	if not _initialize_furniture_runtime_systems():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Sistem furnitur gagal diinisialisasi. Gameplay dihentikan."
		)
		return

	# Configure the furniture store only after the complete runtime controller
	# and persistence dependencies are ready.
	if not _furniture_store_panel.configure(_furniture_gameplay_controller):
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Toko furnitur gagal diinisialisasi."
		)
		return

	if not _furniture_placement_mode_panel.configure(_furniture_gameplay_controller):
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Panel mode penataan furnitur gagal diinisialisasi."
		)
		return

	if not _furniture_management_panel.configure(
		_furniture_gameplay_controller,
		_furniture_move_interaction
	):
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Panel pengelolaan furnitur gagal diinisialisasi."
		)
		return

	_furniture_management_panel.move_mode_changed.connect(
		_on_furniture_move_mode_changed
	)
	_furniture_management_button.pressed.connect(
		_on_furniture_management_button_pressed
	)
	_configure_furniture_management_button_style()

	_furniture_button.pressed.connect(_on_furniture_button_pressed)
	_furniture_store_panel.placement_requested.connect(
		_on_furniture_store_placement_requested
	)
	_configure_furniture_button_style()

	# Configure the business upgrade UI only after progression and SaveSession
	# have been initialized, so the preview always reflects restored progress.
	if not _business_upgrade_panel.setup(_business_progression_system):
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Panel peningkatan bisnis gagal diinisialisasi."
		)
		return

	_business_button.pressed.connect(_on_business_button_pressed)
	_configure_business_button_style()

	# Build the runtime employee-to-station assignment only after saved hire
	# state has been restored. The EmployeeData default is the initial duty.
	if not _employee_system.setup_station_assignments(
		_production_station_manager
	):
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Penugasan karyawan ke fasilitas produksi gagal diinisialisasi."
		)
		return

	# Apply each station's persisted equipment level independently. Purchases
	# update only the selected station; shared facility bonuses are layered on top.
	_apply_production_upgrade_to_stations()
	if not _upgrade_system.station_upgrade_purchased.is_connected(
		_on_production_station_upgrade_purchased
	):
		_upgrade_system.station_upgrade_purchased.connect(
			_on_production_station_upgrade_purchased
		)

	# Connect live customer orders after saved menu progression is restored.
	if not _initialize_customer_order_flow():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Sistem pesanan pelanggan gagal diinisialisasi. "
			+ "Gameplay dihentikan agar transaksi tidak kembali "
			+ "menggunakan sistem produk lama."
		)
		return

	# Configure the menu UI only after SaveSession has restored
	# unlocked recipes and active menu selections.
	var menu_panel_configured: bool = (
		_menu_management_panel.configure(
			PRODUCT_CATALOG,
			_product_unlock_system,
			_product_menu_system
		)
	)

	if menu_panel_configured:
		_menu_button.pressed.connect(
			_on_menu_button_pressed
		)

		_configure_menu_button_style()
	else:
		_menu_button.disabled = true

		push_error(
			"Failed to configure MenuManagementPanel."
		)

	# Handle application shutdown manually.
	get_tree().set_auto_accept_quit(false)
	get_tree().set_quit_on_go_back(false)

	get_viewport().physics_object_picking = true

	# Initialize upgrade panel
	_upgrade_panel.setup(_upgrade_system)

	# Initialize employee recruitment
	_employee_recruitment.setup(
		_employee_system,
		_production_station_manager
	)
	_employee_recruitment.panel_opened.connect(
		_on_employee_panel_opened
	)

	# Food cart interactions
	_food_cart.interaction_requested.connect(
		_on_food_cart_interaction_requested
	)

	_food_cart.upgrade_requested.connect(
		_on_upgrade_requested
	)

	# Production station signals drive the current FoodCart presentation.
	_production_station_manager.station_progress_changed.connect(
		_on_production_station_progress_changed
	)
	_production_station_manager.station_cooking_state_changed.connect(
		_on_production_station_cooking_state_changed
	)
	_food_cart.set_cooking_progress(0.0)
	_food_cart.set_cooking_active(
		_production_station_manager.get_station(
			PRIMARY_PRODUCTION_STATION_ID
		).is_cooking()
	)

	# Initialize the Drink Counter display from its own independent upgrade level.
	_food_cart.set_production_level(
		_upgrade_system.get_station_upgrade_level(PRIMARY_PRODUCTION_STATION_ID)
	)

	# Employee visual signals
	_employee_system.employee_hired.connect(
		_on_employee_hired
	)
	_employee_system.employee_assignment_changed.connect(
		_on_employee_assignment_changed
	)
	_employee_system.employee_roster_changed.connect(
		_on_employee_roster_changed
	)

	# Initialize the visual roster. Mas Joko keeps the existing scene instance;
	# additional hired staff receive their own EmployeeVisual instances.
	_sync_employee_visuals()

	# Income feedback
	_customer_system.sale_completed.connect(
		_on_sale_completed
	)
	_customer_system.customer_spawned.connect(
		_on_customer_spawned
	)
	_customer_system.customer_abandoned.connect(
		_on_customer_abandoned
	)

	# Start journey tracking before the visual queue spawns its initial customer.
	if not _initialize_customer_experience_system():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Pelacakan perjalanan pelanggan gagal diinisialisasi."
		)
		return

	# Initialize visual customer queue
	var queue_configured: bool = (
		_customer_system.setup_visual_queue(
			_customer_queue,
			_customer_path
		)
	)

	if not queue_configured:
		push_error(
			"Failed to initialize visual customer queue."
		)
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Antrean pelanggan gagal diinisialisasi. Gameplay dihentikan."
		)
		return

	if not _initialize_production_order_coordinator():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Penghubung pesanan ke fasilitas produksi gagal diinisialisasi."
		)
		return

	if not _initialize_customer_satisfaction_system():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Sistem kepuasan pelanggan gagal diinisialisasi."
		)
		return

	if not is_instance_valid(_customer_experience_system) or not _customer_experience_system.attach_satisfaction_system(
		_customer_satisfaction_system
	):
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Integrasi analitik perjalanan dan kepuasan pelanggan gagal."
		)
		return

	if not _initialize_restaurant_facility_effect_system():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Efek fasilitas restoran gagal diinisialisasi."
		)
		return
	if not _production_station_panel.configure_facility_analytics(
		_restaurant_facility_effect_system,
		_automatic_restaurant_expansion_system
	):
		push_warning("Facility analytics overview could not be configured; production station management remains available.")
	_apply_production_upgrade_to_stations()

	if not _initialize_restaurant_reputation_system():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Sistem reputasi restoran gagal diinisialisasi."
		)
		return

	if not _initialize_customer_demand_system():
		get_tree().paused = true
		call_deferred(
			"_show_gameplay_initialization_issue",
			"Sistem permintaan pelanggan gagal diinisialisasi."
		)
		return

	if not _initialize_customer_analytics_panel():
		push_warning("Customer analytics panel could not be initialized; gameplay will continue without the panel.")
	if not _initialize_financial_analytics_panel():
		push_warning("Financial analytics panel could not be initialized; gameplay will continue without the panel.")

	# Offline reward UI integration.
	_welcome_back_panel.claim_requested.connect(
		_on_offline_claim_requested
	)

	_expansion_button.pressed.connect(_on_expansion_button_pressed)
	_configure_expansion_button_style()

	_connect_furniture_input_gate_signals()
	_refresh_furniture_placement_input_state()
	_show_pending_offline_reward()

func _initialize_business_progression_system() -> bool:
	if is_instance_valid(_business_progression_system):
		return false
	if not is_instance_valid(_save_session) or not _save_session.is_active():
		return false

	_business_progression_system = BusinessProgressionSystem.new()
	_business_progression_system.name = "BusinessProgressionSystem"
	add_child(_business_progression_system)

	if not _business_progression_system.setup(
		BUSINESS_LEVEL_CATALOG,
		_save_session
	):
		push_error("Failed to initialize BusinessProgressionSystem.")
		_business_progression_system.queue_free()
		_business_progression_system = null
		return false

	_business_progression_system.business_level_upgraded.connect(
		_on_business_level_upgraded
	)
	print(
		"[BUSINESS] Business progression initialized at level ",
		GameState.get_warung_level(),
		"."
	)
	return true


func _apply_business_capacity(business_level: int) -> bool:
	var level_data: BusinessLevelData = BUSINESS_LEVEL_CATALOG.get_level_data(business_level)
	if level_data == null:
		push_error("Cannot apply capacity for unknown business level: %d" % business_level)
		return false
	if not is_instance_valid(_customer_system) or not is_instance_valid(_product_menu_system):
		return false
	if not _customer_system.can_set_customer_capacity(level_data.max_customer_capacity):
		push_error("Customer capacity %d cannot be applied to the current runtime state." % level_data.max_customer_capacity)
		return false
	if not _product_menu_system.can_set_max_active_slots(level_data.max_active_menu_slots):
		push_error("Menu capacity %d is lower than the active menu count." % level_data.max_active_menu_slots)
		return false
	if not _customer_system.set_customer_capacity(level_data.max_customer_capacity):
		return false
	if not _product_menu_system.set_max_active_slots(level_data.max_active_menu_slots):
		push_error("Failed to apply active menu capacity.")
		return false
	print(
		"[BUSINESS] Runtime capacity applied | Level ", business_level,
		" | Customers ", level_data.max_customer_capacity,
		" | Active menu slots ", level_data.max_active_menu_slots
	)
	return true


func _initialize_production_station_unlock_system() -> bool:
	if is_instance_valid(_production_station_unlock_system):
		return false
	if not is_instance_valid(_production_station_manager):
		return false
	if not is_instance_valid(_save_session) or not _save_session.is_active():
		return false

	_production_station_unlock_system = ProductionStationUnlockSystem.new()
	_production_station_unlock_system.name = "ProductionStationUnlockSystem"
	add_child(_production_station_unlock_system)

	if not _production_station_unlock_system.setup(
		_production_station_manager,
		BUSINESS_LEVEL_CATALOG,
		_save_session
	):
		push_error("Failed to initialize ProductionStationUnlockSystem.")
		_production_station_unlock_system.queue_free()
		_production_station_unlock_system = null
		return false

	if not _production_station_panel.configure(_production_station_unlock_system):
		push_error("Failed to configure ProductionStationPanel.")
		_production_station_unlock_system.queue_free()
		_production_station_unlock_system = null
		return false

	_production_station_button.pressed.connect(
		_on_production_station_button_pressed
	)
	_production_station_panel.close_requested.connect(
		_on_production_station_panel_closed
	)
	_configure_production_station_button_style()
	return true


func _on_business_level_upgraded(
	_previous_level: int,
	new_level: int,
	_remaining_balance: int
) -> void:
	if _business_visual_transition_running:
		push_warning("A business progression transition is already running.")
		return
	if _business_visual_stage_controller == null:
		push_error("Business visual stage controller is unavailable after upgrade.")
		return

	_business_visual_transition_running = true
	_refresh_furniture_placement_input_state()
	if is_instance_valid(_business_upgrade_panel) and _business_upgrade_panel.visible:
		_business_upgrade_panel.close_panel()
	if is_instance_valid(_production_station_panel) and _production_station_panel.visible:
		_production_station_panel.close_panel()

	# Phase 1 transforms the visible business only through Level 10. From
	# Level 11 onward the same restaurant is preserved and its property grows.
	if new_level <= 10:
		var previous_pause_state: bool = get_tree().paused
		get_tree().paused = true
		var transition_accepted: bool = (
			_business_visual_stage_controller.transition_to_business_level(new_level)
		)
		var transition_succeeded: bool = false
		if transition_accepted:
			transition_succeeded = await (
				_business_visual_stage_controller.wait_for_transition()
			)
		get_tree().paused = previous_pause_state
		if not transition_succeeded:
			push_warning(
				"Animated business transition failed. Applying the validated visual stage immediately."
			)
			if not _business_visual_stage_controller.apply_business_level(new_level):
				_business_visual_transition_running = false
				push_error(
					"Business level %d was saved, but its visual stage could not be applied." % new_level
				)
				return
	else:
		if not is_instance_valid(_automatic_restaurant_expansion_system):
			_business_visual_transition_running = false
			push_error("Automatic restaurant expansion system is unavailable after upgrade.")
			return
		if not _automatic_restaurant_expansion_system.apply_business_level(new_level):
			_business_visual_transition_running = false
			push_error(
				"Business level %d was saved, but automatic property expansion failed." % new_level
			)
			return

	if not _refresh_restaurant_facility_effects(new_level):
		_business_visual_transition_running = false
		get_tree().paused = true
		push_error(
			"Business level %d was upgraded, but facility effects could not be refreshed." % new_level
		)
		return

	if not _apply_business_capacity(new_level):
		_business_visual_transition_running = false
		get_tree().paused = true
		push_error("Business level %d was upgraded, but runtime capacity could not be applied." % new_level)
		return

	if is_instance_valid(_customer_demand_system) and not _customer_demand_system.set_business_level(new_level):
		_business_visual_transition_running = false
		get_tree().paused = true
		push_error("Business level %d was upgraded, but customer demand could not be refreshed." % new_level)
		return

	_update_employee_working_visual()
	_business_visual_transition_running = false
	_refresh_furniture_placement_input_state()
	if new_level <= 10:
		print("[BUSINESS] New business transformation stage active: ", new_level)
	else:
		print("[BUSINESS] Existing Nusantara restaurant automatically expanded to Level ", new_level)


func _initialize_business_visual_stage_controller() -> bool:
	if _business_visual_stage_controller != null:
		return false
	if not is_instance_valid(_business_environment_root):
		return false
	if not is_instance_valid(_business_progression_system):
		return false

	_business_visual_stage_controller = (
		BUSINESS_VISUAL_STAGE_CONTROLLER_SCRIPT.new()
	)
	_business_visual_stage_controller.name = "BusinessVisualStageController"
	add_child(_business_visual_stage_controller)

	if not _business_visual_stage_controller.setup(
		_business_environment_root,
		BUSINESS_VISUAL_STAGE_CATALOG,
		BUSINESS_LEVEL_CATALOG,
		GameState.get_warung_level()
	):
		push_error("Failed to initialize BusinessVisualStageController.")
		_business_visual_stage_controller.queue_free()
		_business_visual_stage_controller = null
		return false

	_business_visual_stage_controller.stage_changed.connect(
		_on_business_visual_stage_changed
	)
	if not _sync_production_station_visuals():
		push_error("Production station visuals could not be attached to the active business stage.")
		return false

	print(
		"[BUSINESS] Visual stage restored: ",
		_business_visual_stage_controller.get_active_display_name(),
		" (Level ",
		_business_visual_stage_controller.get_active_business_level(),
		")."
	)
	return true


func _on_business_visual_stage_changed(
	_business_level: int,
	_visual_stage_id: String,
	_display_name: String
) -> void:
	if not _sync_production_station_visuals():
		push_error("Production station visuals failed to follow the new business stage.")
	_update_employee_working_visual()


func _sync_production_station_visuals() -> bool:
	if not is_instance_valid(_business_visual_stage_controller):
		return false
	if not is_instance_valid(_production_station_manager):
		return false

	var active_stage: BusinessVisualStage = (
		_business_visual_stage_controller.get_active_stage()
	)
	if not is_instance_valid(active_stage):
		return false

	for station_id in ADDITIONAL_PRODUCTION_STATION_IDS:
		var station_anchor: Marker2D = active_stage.get_station_anchor(station_id)
		if not is_instance_valid(station_anchor):
			push_error("Missing %s station anchor in business visual stage." % station_id)
			return false

		var visual_name: String = "%sStationVisual" % station_id.to_pascal_case()
		var existing_visual: ProductionStationVisual = (
			station_anchor.get_node_or_null(visual_name) as ProductionStationVisual
		)
		if is_instance_valid(existing_visual):
			if not existing_visual.bind_station_manager(_production_station_manager):
				return false
			if not existing_visual.interaction_requested.is_connected(
				_on_production_station_visual_interaction_requested
			):
				existing_visual.interaction_requested.connect(
					_on_production_station_visual_interaction_requested
				)
			continue

		var visual_scene: PackedScene = _get_production_station_visual_scene(station_id)
		if visual_scene == null:
			push_error("No visual scene is registered for production station '%s'." % station_id)
			return false

		var visual: ProductionStationVisual = (
			visual_scene.instantiate() as ProductionStationVisual
		)
		if not is_instance_valid(visual):
			return false

		visual.name = visual_name
		visual.position = Vector2.ZERO
		station_anchor.add_child(visual)

		var station_data: ProductionStationData = (
			_production_station_manager.get_station_data(station_id)
		)
		if station_data == null or not visual.configure(station_data):
			visual.queue_free()
			return false
		if not visual.bind_station_manager(_production_station_manager):
			visual.queue_free()
			return false
		visual.interaction_requested.connect(
			_on_production_station_visual_interaction_requested
		)

	return true


func _on_production_station_visual_interaction_requested(station_id: String) -> void:
	if _is_furniture_gameplay_suspended():
		return
	if is_instance_valid(_upgrade_panel):
		_upgrade_panel.show_for_station(station_id)
	if _production_order_coordinator == null:
		return
	if not is_instance_valid(_production_station_manager):
		return
	var station: ProductionStation = _production_station_manager.get_station(station_id)
	if station == null or station.is_cooking():
		# A busy station has already received its tap-acceleration from the visual.
		return
	var allowed_station_ids: Array[String] = [station_id]
	_production_order_coordinator.try_accept_next_customer_order(
		allowed_station_ids
	)


func _get_production_station_visual_scene(station_id: String) -> PackedScene:
	match station_id:
		"fryer":
			return FRYER_STATION_VISUAL_SCENE
		"stove":
			return STOVE_STATION_VISUAL_SCENE
		"boiling_pot":
			return BOILING_POT_STATION_VISUAL_SCENE
		"grill":
			return GRILL_STATION_VISUAL_SCENE
		_:
			return null


func _initialize_restaurant_layout_system() -> bool:
	if is_instance_valid(_restaurant_layout_system):
		return false
	if not is_instance_valid(_business_visual_stage_controller):
		return false

	_restaurant_layout_system = RESTAURANT_LAYOUT_SYSTEM_SCRIPT.new()
	_restaurant_layout_system.name = "RestaurantLayoutSystem"
	add_child(_restaurant_layout_system)

	var initialized: bool = bool(
		_restaurant_layout_system.setup(
			RESTAURANT_LAYOUT_CATALOG,
			BUSINESS_LEVEL_CATALOG,
			BUSINESS_VISUAL_STAGE_CATALOG,
			_business_visual_stage_controller,
			GameState.get_warung_level()
		)
	)

	if not initialized:
		push_error("Failed to initialize RestaurantLayoutSystem.")
		_restaurant_layout_system.queue_free()
		_restaurant_layout_system = null
		return false

	_restaurant_layout_occupancy_system = (
		RESTAURANT_LAYOUT_OCCUPANCY_SYSTEM_SCRIPT.new()
	)
	_restaurant_layout_occupancy_system.name = "RestaurantLayoutOccupancySystem"
	add_child(_restaurant_layout_occupancy_system)

	if not _restaurant_layout_occupancy_system.setup(_restaurant_layout_system):
		push_error("Failed to initialize RestaurantLayoutOccupancySystem.")
		_restaurant_layout_occupancy_system.queue_free()
		_restaurant_layout_occupancy_system = null
		_restaurant_layout_system.queue_free()
		_restaurant_layout_system = null
		return false

	print("[LAYOUT] Restaurant occupancy initialized (runtime collision registry ready).")

	_restaurant_layout_synchronization_system = (
		RESTAURANT_LAYOUT_SYNCHRONIZATION_SYSTEM_SCRIPT.new()
	)
	_restaurant_layout_synchronization_system.name = (
		"RestaurantLayoutSynchronizationSystem"
	)
	add_child(_restaurant_layout_synchronization_system)

	if not _restaurant_layout_synchronization_system.setup(
		_restaurant_layout_system,
		_business_visual_stage_controller,
		_customer_path,
		_food_cart
	):
		push_error("Failed to initialize RestaurantLayoutSynchronizationSystem.")
		_restaurant_layout_synchronization_system.queue_free()
		_restaurant_layout_synchronization_system = null
		_restaurant_layout_occupancy_system.queue_free()
		_restaurant_layout_occupancy_system = null
		_restaurant_layout_system.queue_free()
		_restaurant_layout_system = null
		return false

	return true


func _initialize_restaurant_expansion_system() -> bool:
	if is_instance_valid(_restaurant_expansion_system):
		return false
	if not is_instance_valid(_restaurant_expansion_root):
		return false

	_restaurant_expansion_system = RESTAURANT_EXPANSION_SYSTEM_SCRIPT.new() as RestaurantExpansionSystem
	_restaurant_expansion_system.name = "RestaurantExpansionSystem"
	add_child(_restaurant_expansion_system)

	var initialized: bool = bool(
		_restaurant_expansion_system.call(
			"setup",
			RESTAURANT_EXPANSION_GRID_DATA,
			_restaurant_expansion_root
		)
	)
	if not initialized:
		push_error("Failed to initialize RestaurantExpansionSystem.")
		_restaurant_expansion_system.queue_free()
		_restaurant_expansion_system = null
		return false

	if not _expansion_grid_renderer.setup(_restaurant_expansion_system):
		push_error("Failed to initialize RestaurantExpansionGridRenderer.")
		return false
	if not _camera_controller.setup(_restaurant_expansion_system):
		push_error("Failed to initialize RestaurantCameraController.")
		return false

	var expansion_save_error: Error = _save_session.attach_restaurant_expansion_system(
		_restaurant_expansion_system
	)
	if expansion_save_error != OK:
		push_error(
			"Failed to attach restaurant expansion to SaveSession: "
			+ error_string(expansion_save_error)
		)
		return false

	_restaurant_expansion_building_system = (
		RESTAURANT_EXPANSION_BUILDING_SYSTEM_SCRIPT.new()
		as RestaurantExpansionBuildingSystem
	)
	_restaurant_expansion_building_system.name = "RestaurantExpansionBuildingSystem"
	add_child(_restaurant_expansion_building_system)
	if not _restaurant_expansion_building_system.setup(
		RESTAURANT_EXPANSION_BUILDING_CATALOG,
		_restaurant_expansion_system
	):
		push_error("Failed to initialize RestaurantExpansionBuildingSystem.")
		return false

	var building_save_error: Error = (
		_save_session.attach_restaurant_expansion_building_system(
			_restaurant_expansion_building_system
		)
	)
	if building_save_error != OK:
		push_error(
			"Failed to attach restaurant expansion buildings to SaveSession: "
			+ error_string(building_save_error)
		)
		return false

	# Restore historical manual placements for save compatibility, but hide their
	# obsolete standalone visuals. The connected automatic renderer now owns the
	# visible property expansion presentation.
	if not _expansion_building_renderer.setup(
		_restaurant_expansion_building_system,
		_restaurant_expansion_system,
		_save_session
	):
		push_error("Failed to initialize RestaurantExpansionBuildingRenderer.")
		return false
	_expansion_building_renderer.set_active(false)
	_expansion_building_renderer.set_legacy_placements_visible(false)

	_automatic_restaurant_expansion_system = (
		AUTOMATIC_RESTAURANT_EXPANSION_SYSTEM_SCRIPT.new()
		as AutomaticRestaurantExpansionSystem
	)
	_automatic_restaurant_expansion_system.name = "AutomaticRestaurantExpansionSystem"
	add_child(_automatic_restaurant_expansion_system)
	if not _automatic_restaurant_expansion_system.setup(
		_restaurant_expansion_system,
		_save_session
	):
		push_error("Failed to initialize AutomaticRestaurantExpansionSystem.")
		return false

	if not _automatic_restaurant_expansion_renderer.setup(
		_restaurant_expansion_system,
		_automatic_restaurant_expansion_system,
		_business_visual_stage_controller
	):
		push_error("Failed to initialize AutomaticRestaurantExpansionRenderer.")
		return false

	if is_instance_valid(_expansion_purchase_panel):
		_expansion_purchase_panel.hide()
	if is_instance_valid(_expansion_building_panel):
		_expansion_building_panel.hide()

	var chunk_size: Vector2i = _restaurant_expansion_system.call(
		"get_chunk_world_size"
	)
	var chunk_cells: Vector2i = _restaurant_expansion_system.call(
		"get_chunk_cell_dimensions"
	)
	print(
		"[EXPANSION] Property grid initialized | Cell ",
		RESTAURANT_EXPANSION_GRID_DATA.get("cell_size"),
		" | Chunk ",
		chunk_cells,
		" cells (",
		chunk_size,
		" world units) | Core ",
		RESTAURANT_EXPANSION_GRID_DATA.get("core_chunk_dimensions"),
		" chunks."
	)
	return true


func _initialize_furniture_runtime_systems() -> bool:
	if (
		is_instance_valid(_furniture_placement_system)
		or is_instance_valid(_furniture_inventory_system)
		or is_instance_valid(_furniture_purchase_system)
		or is_instance_valid(_furniture_visual_instance_system)
		or is_instance_valid(_furniture_placement_preview)
		or is_instance_valid(_furniture_placement_interaction)
	):
		return false
	if not is_instance_valid(_save_session) or not _save_session.is_active():
		return false
	if (
		not is_instance_valid(_restaurant_layout_system)
		or not is_instance_valid(_restaurant_layout_occupancy_system)
		or not is_instance_valid(_business_environment_root)
	):
		return false
	if not FURNITURE_CATALOG.is_valid():
		push_error("Furniture catalog validation failed during runtime bootstrap.")
		return false

	_furniture_placement_system = FurniturePlacementSystem.new()
	_furniture_placement_system.name = "FurniturePlacementSystem"
	add_child(_furniture_placement_system)
	if not _furniture_placement_system.setup(
		FURNITURE_CATALOG,
		_restaurant_layout_system,
		_restaurant_layout_occupancy_system
	):
		push_error("Failed to initialize FurniturePlacementSystem.")
		return false

	_furniture_inventory_system = FurnitureInventorySystem.new()
	_furniture_inventory_system.name = "FurnitureInventorySystem"
	add_child(_furniture_inventory_system)
	if not _furniture_inventory_system.setup(
		FURNITURE_CATALOG,
		_furniture_placement_system
	):
		push_error("Failed to initialize FurnitureInventorySystem.")
		return false

	var furniture_attach_error: Error = (
		_save_session.attach_furniture_inventory_system(
			_furniture_inventory_system
		)
	)
	if furniture_attach_error != OK:
		push_error(
			"Failed to attach furniture inventory to SaveSession: "
			+ error_string(furniture_attach_error)
		)
		return false

	_furniture_purchase_system = FurniturePurchaseSystem.new()
	_furniture_purchase_system.name = "FurniturePurchaseSystem"
	add_child(_furniture_purchase_system)
	if not _furniture_purchase_system.setup(
		FURNITURE_CATALOG,
		_furniture_inventory_system
	):
		push_error("Failed to initialize FurniturePurchaseSystem.")
		return false

	_furniture_visual_instance_system = FurnitureVisualInstanceSystem.new()
	_furniture_visual_instance_system.name = "FurnitureVisualInstanceSystem"
	_business_environment_root.add_child(
		_furniture_visual_instance_system
	)
	if not _furniture_visual_instance_system.setup(
		FURNITURE_CATALOG,
		_furniture_placement_system,
		_restaurant_layout_system,
		_restaurant_layout_occupancy_system
	):
		push_error("Failed to initialize FurnitureVisualInstanceSystem.")
		return false

	# Restore saved furniture placements only after the visual manager has
	# subscribed to placement signals. This rebuilds furniture art through the
	# same runtime path used by normal player placement.
	var placement_attach_error: Error = (
		_save_session.attach_furniture_placement_system(
			_furniture_placement_system
		)
	)
	if placement_attach_error != OK:
		push_error(
			"Failed to attach furniture placements to SaveSession: "
			+ error_string(placement_attach_error)
		)
		return false

	_furniture_placement_preview = FurniturePlacementPreview.new()
	_furniture_placement_preview.name = "FurniturePlacementPreview"
	_business_environment_root.add_child(_furniture_placement_preview)
	if not _furniture_placement_preview.setup(
		_furniture_placement_system,
		_restaurant_layout_system
	):
		push_error("Failed to initialize FurniturePlacementPreview.")
		return false

	_furniture_placement_interaction = FurniturePlacementInteraction.new()
	_furniture_placement_interaction.name = "FurniturePlacementInteraction"
	add_child(_furniture_placement_interaction)
	if not _furniture_placement_interaction.setup(
		_furniture_placement_system,
		_furniture_placement_preview
	):
		push_error("Failed to initialize FurniturePlacementInteraction.")
		return false

	_furniture_gameplay_controller = FurnitureGameplayController.new()
	_furniture_gameplay_controller.name = "FurnitureGameplayController"
	add_child(_furniture_gameplay_controller)
	if not _furniture_gameplay_controller.setup(
		FURNITURE_CATALOG,
		_furniture_inventory_system,
		_furniture_purchase_system,
		_furniture_placement_system,
		_furniture_placement_interaction,
		_save_session
	):
		push_error("Failed to initialize FurnitureGameplayController.")
		_furniture_gameplay_controller.queue_free()
		_furniture_gameplay_controller = null
		return false

	_furniture_move_interaction = FurnitureMoveInteraction.new()
	_furniture_move_interaction.name = "FurnitureMoveInteraction"
	_business_environment_root.add_child(_furniture_move_interaction)
	if not _furniture_move_interaction.setup(
		_furniture_gameplay_controller,
		_furniture_placement_system,
		_restaurant_layout_system,
		_restaurant_layout_occupancy_system
	):
		push_error("Failed to initialize FurnitureMoveInteraction.")
		_furniture_move_interaction.queue_free()
		_furniture_move_interaction = null
		return false

	print("[FURNITURE] Runtime systems initialized and inventory restored.")
	print("[FURNITURE] Management move interaction initialized.")
	print("[FURNITURE] Gameplay controller connected to purchase, placement, and save systems.")
	return true


func get_furniture_inventory_system() -> FurnitureInventorySystem:
	return _furniture_inventory_system


func get_furniture_purchase_system() -> FurniturePurchaseSystem:
	return _furniture_purchase_system


func get_furniture_placement_system() -> FurniturePlacementSystem:
	return _furniture_placement_system


func get_furniture_placement_interaction() -> FurniturePlacementInteraction:
	return _furniture_placement_interaction


func get_furniture_gameplay_controller() -> FurnitureGameplayController:
	return _furniture_gameplay_controller


func get_furniture_move_interaction() -> FurnitureMoveInteraction:
	return _furniture_move_interaction


func try_purchase_furniture(furniture_id: String, quantity: int = 1) -> bool:
	if (
		_offline_modal_open
		or _background_suspended
		or _business_visual_transition_running
		or not is_instance_valid(_furniture_purchase_system)
	):
		return false
	if not is_instance_valid(_furniture_gameplay_controller):
		return false
	return _furniture_gameplay_controller.purchase_furniture(furniture_id, quantity)


func begin_furniture_placement(furniture_id: String) -> bool:
	if (
		_offline_modal_open
		or _background_suspended
		or _business_visual_transition_running
		or not is_instance_valid(_furniture_placement_interaction)
	):
		return false
	if _is_furniture_placement_blocked_by_ui():
		return false
	if not is_instance_valid(_furniture_gameplay_controller):
		return false
	return _furniture_gameplay_controller.begin_placement(furniture_id)


func cancel_furniture_placement() -> void:
	if is_instance_valid(_furniture_gameplay_controller):
		_furniture_gameplay_controller.cancel_placement()
	elif is_instance_valid(_furniture_placement_interaction):
		_furniture_placement_interaction.cancel_placement()


func set_furniture_placement_input_enabled(enabled: bool) -> void:
	_furniture_placement_input_requested = enabled
	_refresh_furniture_placement_input_state()


func move_furniture_placement(placement_id: String, target_cell: Vector2i) -> bool:
	if _is_furniture_gameplay_suspended():
		return false
	if not is_instance_valid(_furniture_gameplay_controller):
		return false
	return _furniture_gameplay_controller.move_placement(placement_id, target_cell)


func remove_furniture_placement(placement_id: String) -> bool:
	if _is_furniture_gameplay_suspended():
		return false
	if not is_instance_valid(_furniture_gameplay_controller):
		return false
	return _furniture_gameplay_controller.remove_placement(placement_id)


func _connect_furniture_input_gate_signals() -> void:
	var blocking_panels: Array[Control] = [
		_upgrade_panel,
		_menu_management_panel,
		_business_upgrade_panel,
		_employee_recruitment_panel,
		_furniture_store_panel,
		_furniture_management_panel,
		_production_station_panel,
		_customer_analytics_panel,
		_financial_analytics_panel
	]
	for panel in blocking_panels:
		if is_instance_valid(panel) and not panel.visibility_changed.is_connected(
			_on_furniture_blocking_ui_visibility_changed
		):
			panel.visibility_changed.connect(
				_on_furniture_blocking_ui_visibility_changed
			)


func _on_furniture_blocking_ui_visibility_changed() -> void:
	_refresh_furniture_placement_input_state()


func _on_furniture_move_mode_changed(_is_active: bool) -> void:
	_refresh_furniture_placement_input_state()


func _is_furniture_gameplay_suspended() -> bool:
	return (
		_offline_modal_open
		or _background_suspended
		or _business_visual_transition_running
		or get_tree().paused
	)


func _is_furniture_placement_blocked_by_ui() -> bool:
	if _is_furniture_gameplay_suspended():
		return true
	if (
		is_instance_valid(_expansion_grid_renderer)
		and _expansion_grid_renderer.is_grid_visible()
	):
		return true
	if is_instance_valid(_upgrade_panel) and _upgrade_panel.visible:
		return true
	if is_instance_valid(_menu_management_panel) and _menu_management_panel.visible:
		return true
	if is_instance_valid(_business_upgrade_panel) and _business_upgrade_panel.visible:
		return true
	if is_instance_valid(_furniture_store_panel) and _furniture_store_panel.visible:
		return true
	if is_instance_valid(_production_station_panel) and _production_station_panel.visible:
		return true
	if is_instance_valid(_employee_recruitment_panel) and _employee_recruitment_panel.visible:
		return true
	if is_instance_valid(_customer_analytics_panel) and _customer_analytics_panel.visible:
		return true
	if is_instance_valid(_financial_analytics_panel) and _financial_analytics_panel.visible:
		return true
	if is_instance_valid(_expansion_purchase_panel) and _expansion_purchase_panel.visible:
		return true
	if (
		is_instance_valid(_furniture_management_panel)
		and _furniture_management_panel.blocks_placement_input()
	):
		return true
	if is_instance_valid(_save_dialog) and _save_dialog.visible:
		return true
	return not _furniture_placement_input_requested


func _is_camera_navigation_blocked_by_ui() -> bool:
	if _is_furniture_gameplay_suspended():
		return true
	if is_instance_valid(_save_dialog) and _save_dialog.visible:
		return true
	if is_instance_valid(_expansion_purchase_panel) and _expansion_purchase_panel.visible:
		return true
	# Read-only property map uses middle-drag and wheel independently from
	# furniture placement input. Keep camera navigation active over the map.
	if (
		is_instance_valid(_expansion_grid_renderer)
		and _expansion_grid_renderer.is_grid_visible()
	):
		return false
	return _is_furniture_placement_blocked_by_ui()


func _refresh_furniture_placement_input_state() -> void:
	if is_instance_valid(_camera_controller):
		_camera_controller.set_navigation_enabled(
			not _is_camera_navigation_blocked_by_ui()
		)
	if not is_instance_valid(_furniture_placement_interaction):
		return
	var input_enabled: bool = (
		_furniture_placement_input_requested
		and not _is_furniture_placement_blocked_by_ui()
	)
	if is_instance_valid(_furniture_gameplay_controller):
		_furniture_gameplay_controller.set_placement_input_enabled(input_enabled)
	else:
		_furniture_placement_interaction.set_input_enabled(input_enabled)
	_refresh_furniture_management_input_state()


func _refresh_furniture_management_input_state() -> void:
	if not is_instance_valid(_furniture_move_interaction):
		return
	var input_enabled: bool = (
		is_instance_valid(_furniture_management_panel)
		and _furniture_management_panel.is_move_mode_active()
		and not _is_furniture_placement_blocked_by_ui()
	)
	_furniture_move_interaction.set_input_enabled(input_enabled)


func _on_employee_panel_opened() -> void:
	# Keep the employee assignment panel mutually exclusive with other modal UI.
	if _offline_modal_open or _background_suspended or _business_visual_transition_running:
		_employee_recruitment_panel.hide()
		return

	if is_instance_valid(_production_station_panel) and _production_station_panel.visible:
		_production_station_panel.close_panel()
	if is_instance_valid(_menu_management_panel) and _menu_management_panel.visible:
		_menu_management_panel.close_panel()
	if is_instance_valid(_business_upgrade_panel) and _business_upgrade_panel.visible:
		_business_upgrade_panel.close_panel()
	if is_instance_valid(_furniture_store_panel) and _furniture_store_panel.visible:
		_furniture_store_panel.close_panel()
	if is_instance_valid(_furniture_management_panel) and _furniture_management_panel.visible:
		_furniture_management_panel.close_panel()
	if is_instance_valid(_upgrade_panel) and _upgrade_panel.visible:
		_upgrade_panel.hide()
	cancel_furniture_placement()
	_refresh_furniture_placement_input_state()


func _on_furniture_button_pressed() -> void:
	if _is_furniture_gameplay_suspended():
		return
	if is_instance_valid(_financial_analytics_panel) and _financial_analytics_panel.visible:
		_financial_analytics_panel.close_panel()
	if is_instance_valid(_employee_recruitment_panel) and _employee_recruitment_panel.visible:
		_employee_recruitment_panel.hide()

	if is_instance_valid(_production_station_panel) and _production_station_panel.visible:
		_production_station_panel.close_panel()
	if _furniture_management_panel.visible:
		_furniture_management_panel.close_panel()

	if _furniture_store_panel.visible:
		_furniture_store_panel.close_panel()
		return

	# Do not leave a stale placement preview active underneath the store.
	cancel_furniture_placement()
	_close_expansion_purchase_panel_for_modal()
	_furniture_store_panel.open_panel()


func _on_furniture_management_button_pressed() -> void:
	if _is_furniture_gameplay_suspended():
		return
	if is_instance_valid(_financial_analytics_panel) and _financial_analytics_panel.visible:
		_financial_analytics_panel.close_panel()
	if is_instance_valid(_employee_recruitment_panel) and _employee_recruitment_panel.visible:
		_employee_recruitment_panel.hide()

	if is_instance_valid(_production_station_panel) and _production_station_panel.visible:
		_production_station_panel.close_panel()
	if _furniture_management_panel.visible:
		_furniture_management_panel.close_panel()
		return

	if _furniture_store_panel.visible:
		_furniture_store_panel.close_panel()

	cancel_furniture_placement()
	_close_expansion_purchase_panel_for_modal()
	_furniture_management_panel.open_panel()
	_refresh_furniture_placement_input_state()
	_refresh_furniture_management_input_state()


func _configure_furniture_management_button_style() -> void:
	_furniture_management_button.custom_minimum_size = Vector2(132, 36)
	_furniture_management_button.focus_mode = Control.FOCUS_NONE
	_furniture_management_button.text = "ATUR"
	_furniture_management_button.add_theme_font_size_override("font_size", 12)

	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color("#667B4D")
	normal_style.border_color = Color("#D6B477")
	normal_style.set_border_width_all(2)
	normal_style.set_corner_radius_all(0)
	normal_style.content_margin_left = 10.0
	normal_style.content_margin_right = 10.0
	normal_style.content_margin_top = 5.0
	normal_style.content_margin_bottom = 5.0

	var hover_style := normal_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color("#788D5F")
	hover_style.border_color = Color("#E8CB8D")

	var pressed_style := normal_style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color("#4D603B")

	_furniture_management_button.add_theme_stylebox_override("normal", normal_style)
	_furniture_management_button.add_theme_stylebox_override("hover", hover_style)
	_furniture_management_button.add_theme_stylebox_override("pressed", pressed_style)
	_furniture_management_button.add_theme_color_override("font_color", Color("#F1E2BF"))
	_furniture_management_button.add_theme_color_override("font_hover_color", Color("#FFF1CD"))




func _on_furniture_store_placement_requested(furniture_id: String) -> void:
	# The store emits this signal before it hides. Defer startup so the
	# visibility gate has time to re-enable placement input after the panel closes.
	call_deferred(
		"_begin_furniture_placement_after_store_close",
		furniture_id
	)


func _begin_furniture_placement_after_store_close(furniture_id: String) -> void:
	if _is_furniture_gameplay_suspended():
		return
	if is_instance_valid(_furniture_store_panel) and _furniture_store_panel.visible:
		return

	_refresh_furniture_placement_input_state()
	if not begin_furniture_placement(furniture_id):
		push_warning(
			"Could not begin furniture placement for '%s': %s"
			% [
				furniture_id,
				_furniture_gameplay_controller.get_last_action_error()
			]
		)


func _configure_furniture_button_style() -> void:
	_furniture_button.custom_minimum_size = Vector2(180, 36)
	_furniture_button.focus_mode = Control.FOCUS_NONE
	_furniture_button.text = "FURNITUR"
	_furniture_button.add_theme_font_size_override("font_size", 12)

	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color("#65432D")
	normal_style.border_color = Color("#D6B477")
	normal_style.set_border_width_all(2)
	normal_style.set_corner_radius_all(0)
	normal_style.content_margin_left = 10.0
	normal_style.content_margin_right = 10.0
	normal_style.content_margin_top = 5.0
	normal_style.content_margin_bottom = 5.0

	var hover_style := normal_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color("#795638")
	hover_style.border_color = Color("#E8CB8D")

	var pressed_style := normal_style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color("#493023")

	_furniture_button.add_theme_stylebox_override("normal", normal_style)
	_furniture_button.add_theme_stylebox_override("hover", hover_style)
	_furniture_button.add_theme_stylebox_override("pressed", pressed_style)
	_furniture_button.add_theme_color_override("font_color", Color("#F1E2BF"))
	_furniture_button.add_theme_color_override("font_hover_color", Color("#FFF1CD"))


func _on_business_button_pressed() -> void:
	if _offline_modal_open or _background_suspended or _business_visual_transition_running:
		return
	if is_instance_valid(_financial_analytics_panel) and _financial_analytics_panel.visible:
		_financial_analytics_panel.close_panel()
	if is_instance_valid(_employee_recruitment_panel) and _employee_recruitment_panel.visible:
		_employee_recruitment_panel.hide()

	if is_instance_valid(_production_station_panel) and _production_station_panel.visible:
		_production_station_panel.close_panel()
	if _furniture_management_panel.visible:
		_furniture_management_panel.close_panel()

	if _business_upgrade_panel.visible:
		_business_upgrade_panel.close_panel()
	else:
		_close_expansion_purchase_panel_for_modal()
		_business_upgrade_panel.open_panel()


func _on_production_station_button_pressed() -> void:
	if _is_furniture_gameplay_suspended():
		return
	if is_instance_valid(_financial_analytics_panel) and _financial_analytics_panel.visible:
		_financial_analytics_panel.close_panel()
	if not is_instance_valid(_production_station_panel):
		return

	if _production_station_panel.visible:
		_production_station_panel.close_panel()
		return

	# Keep one modal panel open at a time and cancel stale world placement input.
	if is_instance_valid(_menu_management_panel) and _menu_management_panel.visible:
		_menu_management_panel.close_panel()
	if is_instance_valid(_business_upgrade_panel) and _business_upgrade_panel.visible:
		_business_upgrade_panel.close_panel()
	if is_instance_valid(_furniture_store_panel) and _furniture_store_panel.visible:
		_furniture_store_panel.close_panel()
	if is_instance_valid(_furniture_management_panel) and _furniture_management_panel.visible:
		_furniture_management_panel.close_panel()
	if is_instance_valid(_upgrade_panel) and _upgrade_panel.visible:
		_upgrade_panel.hide()
	if is_instance_valid(_employee_recruitment_panel) and _employee_recruitment_panel.visible:
		_employee_recruitment_panel.hide()
	cancel_furniture_placement()
	_close_expansion_purchase_panel_for_modal()
	_production_station_panel.open_panel()
	_refresh_furniture_placement_input_state()


func _on_production_station_panel_closed() -> void:
	_refresh_furniture_placement_input_state()


func _configure_production_station_button_style() -> void:
	_production_station_button.custom_minimum_size = Vector2(132, 36)
	_production_station_button.focus_mode = Control.FOCUS_NONE
	_production_station_button.text = "FASILITAS"
	_production_station_button.add_theme_font_size_override("font_size", 12)

	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color("#65432D")
	normal_style.border_color = Color("#D6B477")
	normal_style.set_border_width_all(2)
	normal_style.set_corner_radius_all(0)
	normal_style.content_margin_left = 10.0
	normal_style.content_margin_right = 10.0
	normal_style.content_margin_top = 5.0
	normal_style.content_margin_bottom = 5.0

	var hover_style := normal_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color("#795638")
	hover_style.border_color = Color("#E8CB8D")

	var pressed_style := normal_style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color("#493023")

	_production_station_button.add_theme_stylebox_override("normal", normal_style)
	_production_station_button.add_theme_stylebox_override("hover", hover_style)
	_production_station_button.add_theme_stylebox_override("pressed", pressed_style)
	_production_station_button.add_theme_color_override("font_color", Color("#F1E2BF"))
	_production_station_button.add_theme_color_override("font_hover_color", Color("#FFF1CD"))


func _configure_business_button_style() -> void:
	_business_button.custom_minimum_size = Vector2(142, 36)
	_business_button.focus_mode = Control.FOCUS_NONE
	_business_button.text = "BISNIS"
	_business_button.add_theme_font_size_override("font_size", 12)

	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color("#65432D")
	normal_style.border_color = Color("#D6B477")
	normal_style.set_border_width_all(2)
	normal_style.set_corner_radius_all(0)
	normal_style.content_margin_left = 10.0
	normal_style.content_margin_right = 10.0
	normal_style.content_margin_top = 5.0
	normal_style.content_margin_bottom = 5.0

	var hover_style := normal_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color("#795638")
	hover_style.border_color = Color("#E8CB8D")

	var pressed_style := normal_style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color("#493023")

	_business_button.add_theme_stylebox_override("normal", normal_style)
	_business_button.add_theme_stylebox_override("hover", hover_style)
	_business_button.add_theme_stylebox_override("pressed", pressed_style)
	_business_button.add_theme_color_override("font_color", Color("#F1E2BF"))
	_business_button.add_theme_color_override("font_hover_color", Color("#FFF1CD"))


func _initialize_production_station_manager() -> bool:
	if is_instance_valid(_production_station_manager):
		return false

	_production_station_manager = ProductionStationManager.new()
	_production_station_manager.name = "ProductionStationManager"
	add_child(_production_station_manager)

	if not _production_station_manager.setup(PRODUCTION_STATION_RESOURCES):
		push_error("Failed to initialize ProductionStationManager.")
		_production_station_manager.queue_free()
		_production_station_manager = null
		return false

	if not _upgrade_system.configure_station_manager(_production_station_manager):
		push_error("Failed to connect independent station equipment upgrades.")
		_production_station_manager.queue_free()
		_production_station_manager = null
		return false

	print(
		"[PRODUCTION] Stations initialized: ",
		_production_station_manager.get_station_ids()
	)
	return true


func _initialize_production_order_coordinator() -> bool:
	if _production_order_coordinator != null:
		return false
	if not is_instance_valid(_customer_system):
		return false
	if not is_instance_valid(_production_station_manager):
		return false

	var coordinator_script = preload(
		"res://scripts/systems/production_order_coordinator.gd"
	)
	_production_order_coordinator = coordinator_script.new()
	_production_order_coordinator.name = "ProductionOrderCoordinator"
	add_child(_production_order_coordinator)

	if not _production_order_coordinator.setup(
		_customer_system,
		_production_station_manager
	):
		push_error("Failed to initialize ProductionOrderCoordinator.")
		_production_order_coordinator.queue_free()
		_production_order_coordinator = null
		return false

	if not _employee_system.setup_production_progression(
		_production_order_coordinator
	):
		push_error("Failed to connect employee development to completed production orders.")
		_production_order_coordinator.queue_free()
		_production_order_coordinator = null
		return false

	_automation_system.production_order_coordinator = (
		_production_order_coordinator
	)
	print("[PRODUCTION] Customer orders connected to production stations.")
	return true


func _initialize_customer_experience_system() -> bool:
	if is_instance_valid(_customer_experience_system):
		return false
	if not is_instance_valid(_customer_system):
		return false

	_customer_experience_system = CustomerExperienceSystem.new()
	_customer_experience_system.name = "CustomerExperienceSystem"
	add_child(_customer_experience_system)
	if not _customer_experience_system.setup(_customer_system):
		push_error("Failed to initialize CustomerExperienceSystem.")
		_customer_experience_system.queue_free()
		_customer_experience_system = null
		return false
	print("[CUSTOMER] Customer journey tracking initialized.")
	return true


func _initialize_customer_satisfaction_system() -> bool:
	if is_instance_valid(_customer_satisfaction_system):
		return false
	if not is_instance_valid(_customer_system):
		return false
	if not is_instance_valid(_production_order_coordinator):
		return false

	_customer_satisfaction_system = CustomerSatisfactionSystem.new()
	_customer_satisfaction_system.name = "CustomerSatisfactionSystem"
	add_child(_customer_satisfaction_system)

	if not _customer_satisfaction_system.setup(
		_customer_system,
		_production_order_coordinator
	):
		push_error("Failed to initialize CustomerSatisfactionSystem.")
		_customer_satisfaction_system.queue_free()
		_customer_satisfaction_system = null
		return false

	_customer_satisfaction_system.satisfaction_calculated.connect(
		_on_customer_satisfaction_calculated
	)
	print("[CUSTOMER] Satisfaction scoring initialized.")
	return true


func _initialize_restaurant_facility_effect_system() -> bool:
	if is_instance_valid(_restaurant_facility_effect_system):
		return false
	if not is_instance_valid(_customer_satisfaction_system):
		return false

	_restaurant_facility_effect_system = (
		RESTAURANT_FACILITY_EFFECT_SYSTEM_SCRIPT.new()
		as RestaurantFacilityEffectSystem
	)
	_restaurant_facility_effect_system.name = "RestaurantFacilityEffectSystem"
	add_child(_restaurant_facility_effect_system)

	var current_level: int = GameState.get_warung_level()
	if not _restaurant_facility_effect_system.setup(current_level):
		push_error("Failed to initialize RestaurantFacilityEffectSystem.")
		_restaurant_facility_effect_system.queue_free()
		_restaurant_facility_effect_system = null
		return false

	if not _customer_satisfaction_system.set_facility_score_bonus(
		_restaurant_facility_effect_system.get_customer_satisfaction_bonus()
	):
		push_error("Failed to apply restaurant facility satisfaction bonus.")
		_restaurant_facility_effect_system.queue_free()
		_restaurant_facility_effect_system = null
		return false

	_log_restaurant_facility_effects()
	return true


func _refresh_restaurant_facility_effects(business_level: int) -> bool:
	if not is_instance_valid(_restaurant_facility_effect_system):
		return false
	if not is_instance_valid(_customer_satisfaction_system):
		return false
	if not _restaurant_facility_effect_system.refresh_for_business_level(
		business_level
	):
		return false
	if not _customer_satisfaction_system.set_facility_score_bonus(
		_restaurant_facility_effect_system.get_customer_satisfaction_bonus()
	):
		return false

	_apply_production_upgrade_to_stations()
	_log_restaurant_facility_effects()
	return true


func _log_restaurant_facility_effects() -> void:
	if not is_instance_valid(_restaurant_facility_effect_system):
		return
	print(
		"[FACILITY] Gameplay effects applied | Level ",
		_restaurant_facility_effect_system.get_current_business_level(),
		" | Production +",
		_restaurant_facility_effect_system.get_production_speed_bonus_percent(),
		"% | Customer satisfaction +",
		_restaurant_facility_effect_system.get_customer_satisfaction_bonus()
	)


func _initialize_restaurant_reputation_system() -> bool:
	if is_instance_valid(_restaurant_reputation_system):
		return false
	if not is_instance_valid(_customer_satisfaction_system):
		return false
	if not is_instance_valid(_save_session) or not _save_session.is_active():
		return false

	_restaurant_reputation_system = RestaurantReputationSystem.new()
	_restaurant_reputation_system.name = "RestaurantReputationSystem"
	add_child(_restaurant_reputation_system)

	if not _restaurant_reputation_system.setup(_customer_satisfaction_system):
		push_error("Failed to initialize RestaurantReputationSystem.")
		_restaurant_reputation_system.queue_free()
		_restaurant_reputation_system = null
		return false

	var attach_error: Error = _save_session.attach_restaurant_reputation_system(
		_restaurant_reputation_system
	)
	if attach_error != OK:
		push_error(
			"Failed to attach RestaurantReputationSystem to SaveSession: "
			+ error_string(attach_error)
		)
		_restaurant_reputation_system.queue_free()
		_restaurant_reputation_system = null
		return false

	_restaurant_reputation_system.reputation_updated.connect(
		_on_restaurant_reputation_updated
	)
	print(
		"[REPUTATION] Restaurant reputation initialized. Current state: ",
		_restaurant_reputation_system.get_reputation_tier(),
		" (",
		_restaurant_reputation_system.get_reputation_score(),
		"/100)."
	)
	return true


func _initialize_customer_demand_system() -> bool:
	if is_instance_valid(_customer_demand_system):
		return false
	if (
		not is_instance_valid(_customer_system)
		or not is_instance_valid(_restaurant_reputation_system)
		or not is_instance_valid(_restaurant_facility_effect_system)
		or not is_instance_valid(_production_station_manager)
		or not is_instance_valid(_employee_system)
	):
		return false

	_customer_demand_system = CustomerDemandSystem.new()
	_customer_demand_system.name = "CustomerDemandSystem"
	add_child(_customer_demand_system)
	if not _customer_demand_system.setup(
		_customer_system,
		GameState.get_warung_level(),
		_restaurant_reputation_system,
		_restaurant_facility_effect_system,
		_production_station_manager,
		_employee_system
	):
		push_error("CustomerDemandSystem rejected the current gameplay dependencies.")
		_customer_demand_system.queue_free()
		_customer_demand_system = null
		return false

	var demand: Dictionary = _customer_demand_system.get_demand_snapshot()
	print(
		"[CUSTOMER][DEMAND] Scaling active | Level ",
		GameState.get_warung_level(),
		" | Arrival every ",
		snappedf(float(demand.get("arrival_interval_seconds", 0.0)), 0.01),
		"s | Estimated ",
		snappedf(float(demand.get("customers_per_minute", 0.0)), 0.1),
		" customers/min"
	)
	return true


func _initialize_customer_analytics_panel() -> bool:
	if not is_instance_valid(_customer_analytics_panel):
		return false
	if not is_instance_valid(_customer_system):
		return false
	if not is_instance_valid(_customer_satisfaction_system):
		return false
	if not is_instance_valid(_restaurant_reputation_system):
		return false
	if not _customer_analytics_panel.setup(
		_customer_system,
		_customer_satisfaction_system,
		_restaurant_reputation_system,
		_customer_experience_system
	):
		return false

	if not _customer_analytics_button.pressed.is_connected(
		_on_customer_analytics_button_pressed
	):
		_customer_analytics_button.pressed.connect(
			_on_customer_analytics_button_pressed
		)
	_configure_customer_analytics_button_style()
	print("[UI] Customer experience and analytics panel initialized.")
	return true


func _initialize_financial_analytics_panel() -> bool:
	if not is_instance_valid(_financial_analytics_panel):
		return false
	if not _financial_analytics_panel.setup():
		return false
	if not _financial_analytics_button.pressed.is_connected(
		_on_financial_analytics_button_pressed
	):
		_financial_analytics_button.pressed.connect(
			_on_financial_analytics_button_pressed
		)
	_configure_financial_analytics_button_style()
	print("[UI] Financial analytics panel initialized.")
	return true


func _on_financial_analytics_button_pressed() -> void:
	if _offline_modal_open or _background_suspended or _business_visual_transition_running:
		return
	if _financial_analytics_panel.visible:
		_financial_analytics_panel.close_panel()
		_refresh_furniture_placement_input_state()
		return
	if is_instance_valid(_employee_recruitment_panel) and _employee_recruitment_panel.visible:
		_employee_recruitment_panel.hide()
	if is_instance_valid(_production_station_panel) and _production_station_panel.visible:
		_production_station_panel.close_panel()
	if is_instance_valid(_menu_management_panel) and _menu_management_panel.visible:
		_menu_management_panel.close_panel()
	if is_instance_valid(_business_upgrade_panel) and _business_upgrade_panel.visible:
		_business_upgrade_panel.close_panel()
	if is_instance_valid(_furniture_store_panel) and _furniture_store_panel.visible:
		_furniture_store_panel.close_panel()
	if is_instance_valid(_furniture_management_panel) and _furniture_management_panel.visible:
		_furniture_management_panel.close_panel()
	if is_instance_valid(_customer_analytics_panel) and _customer_analytics_panel.visible:
		_customer_analytics_panel.close_panel()
	if is_instance_valid(_upgrade_panel) and _upgrade_panel.visible:
		_upgrade_panel.hide()
	cancel_furniture_placement()
	_close_expansion_purchase_panel_for_modal()
	_financial_analytics_panel.open_panel()
	_refresh_furniture_placement_input_state()


func _configure_financial_analytics_button_style() -> void:
	_financial_analytics_button.visible = true
	_financial_analytics_button.disabled = false
	_financial_analytics_button.custom_minimum_size = Vector2(136, 36)
	_financial_analytics_button.focus_mode = Control.FOCUS_NONE
	_financial_analytics_button.text = "KEUANGAN"
	_financial_analytics_button.tooltip_text = "Lihat pendapatan, biaya bahan baku, laba, riwayat transaksi, dan performa produk."
	_financial_analytics_button.add_theme_font_size_override("font_size", 12)
	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color("#65432D")
	normal_style.border_color = Color("#D6B477")
	normal_style.set_border_width_all(2)
	normal_style.set_corner_radius_all(0)
	normal_style.content_margin_left = 9.0
	normal_style.content_margin_right = 9.0
	normal_style.content_margin_top = 5.0
	normal_style.content_margin_bottom = 5.0
	var hover_style := normal_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color("#795638")
	hover_style.border_color = Color("#E8CB8D")
	var pressed_style := normal_style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color("#493023")
	_financial_analytics_button.add_theme_stylebox_override("normal", normal_style)
	_financial_analytics_button.add_theme_stylebox_override("hover", hover_style)
	_financial_analytics_button.add_theme_stylebox_override("pressed", pressed_style)
	_financial_analytics_button.add_theme_color_override("font_color", Color("#F1E2BF"))
	_financial_analytics_button.add_theme_color_override("font_hover_color", Color("#FFF1CD"))


func _close_expansion_purchase_panel_for_modal() -> void:
	# Kept as a shared modal hook for existing UI flows. Manual expansion panels
	# are intentionally not initialized in the upgrade-driven progression.
	if is_instance_valid(_expansion_purchase_panel):
		_expansion_purchase_panel.hide()
	if is_instance_valid(_expansion_building_panel):
		_expansion_building_panel.hide()
	if is_instance_valid(_expansion_building_renderer):
		_expansion_building_renderer.set_active(false)


func _on_expansion_button_pressed() -> void:
	if _is_furniture_gameplay_suspended():
		return
	if not is_instance_valid(_expansion_grid_renderer):
		return

	var enable_grid: bool = not _expansion_grid_renderer.is_grid_visible()
	if enable_grid:
		if is_instance_valid(_employee_recruitment_panel) and _employee_recruitment_panel.visible:
			_employee_recruitment_panel.hide()
		if is_instance_valid(_production_station_panel) and _production_station_panel.visible:
			_production_station_panel.close_panel()
		if is_instance_valid(_menu_management_panel) and _menu_management_panel.visible:
			_menu_management_panel.close_panel()
		if is_instance_valid(_business_upgrade_panel) and _business_upgrade_panel.visible:
			_business_upgrade_panel.close_panel()
		if is_instance_valid(_furniture_store_panel) and _furniture_store_panel.visible:
			_furniture_store_panel.close_panel()
		if is_instance_valid(_furniture_management_panel) and _furniture_management_panel.visible:
			_furniture_management_panel.close_panel()
		if is_instance_valid(_customer_analytics_panel) and _customer_analytics_panel.visible:
			_customer_analytics_panel.close_panel()
		if is_instance_valid(_financial_analytics_panel) and _financial_analytics_panel.visible:
			_financial_analytics_panel.close_panel()
		if is_instance_valid(_upgrade_panel) and _upgrade_panel.visible:
			_upgrade_panel.hide()
		cancel_furniture_placement()

	_expansion_grid_renderer.set_grid_visible(enable_grid)
	_camera_controller.set_expansion_navigation_mode(enable_grid)
	_expansion_button.text = "TUTUP PETA" if enable_grid else "PETA"
	_refresh_furniture_placement_input_state()
	print(
		"[EXPANSION] Property map visualization ",
		"enabled." if enable_grid else "disabled.",
		" Camera controls: left or middle mouse drag / mouse wheel zoom."
	)


func _configure_expansion_button_style() -> void:
	_expansion_button.custom_minimum_size = Vector2(140.0, 36.0)
	_expansion_button.focus_mode = Control.FOCUS_NONE
	_expansion_button.text = "PETA"
	_expansion_button.tooltip_text = (
		"Tampilkan peta properti dan area pengembangan. Saat PETA terbuka, "
		+ "tahan klik kiri atau tengah lalu geser untuk memindahkan kamera. "
		+ "Scroll wheel: zoom. Ekspansi bisnis terbuka otomatis melalui upgrade."
	)
	_expansion_button.add_theme_font_size_override("font_size", 12)

	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color("#667B4D")
	normal_style.border_color = Color("#D6B477")
	normal_style.set_border_width_all(2)
	normal_style.set_corner_radius_all(0)
	normal_style.content_margin_left = 8.0
	normal_style.content_margin_right = 8.0
	normal_style.content_margin_top = 5.0
	normal_style.content_margin_bottom = 5.0

	var hover_style := normal_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color("#788D5C")
	hover_style.border_color = Color("#E8CB8D")
	var pressed_style := normal_style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color("#493023")

	_expansion_button.add_theme_stylebox_override("normal", normal_style)
	_expansion_button.add_theme_stylebox_override("hover", hover_style)
	_expansion_button.add_theme_stylebox_override("pressed", pressed_style)
	_expansion_button.add_theme_color_override("font_color", Color("#F1E2BF"))
	_expansion_button.add_theme_color_override("font_hover_color", Color("#FFF1CD"))


func _on_customer_analytics_button_pressed() -> void:
	if _offline_modal_open or _background_suspended or _business_visual_transition_running:
		return
	if _customer_analytics_panel.visible:
		_customer_analytics_panel.close_panel()
		_refresh_furniture_placement_input_state()
		return

	if is_instance_valid(_employee_recruitment_panel) and _employee_recruitment_panel.visible:
		_employee_recruitment_panel.hide()
	if is_instance_valid(_financial_analytics_panel) and _financial_analytics_panel.visible:
		_financial_analytics_panel.close_panel()
	if is_instance_valid(_production_station_panel) and _production_station_panel.visible:
		_production_station_panel.close_panel()
	if is_instance_valid(_menu_management_panel) and _menu_management_panel.visible:
		_menu_management_panel.close_panel()
	if is_instance_valid(_business_upgrade_panel) and _business_upgrade_panel.visible:
		_business_upgrade_panel.close_panel()
	if is_instance_valid(_furniture_store_panel) and _furniture_store_panel.visible:
		_furniture_store_panel.close_panel()
	if is_instance_valid(_furniture_management_panel) and _furniture_management_panel.visible:
		_furniture_management_panel.close_panel()
	if is_instance_valid(_upgrade_panel) and _upgrade_panel.visible:
		_upgrade_panel.hide()

	cancel_furniture_placement()
	_close_expansion_purchase_panel_for_modal()
	_customer_analytics_panel.open_panel()
	_refresh_furniture_placement_input_state()


func _configure_customer_analytics_button_style() -> void:
	_customer_analytics_button.custom_minimum_size = Vector2(138, 36)
	_customer_analytics_button.focus_mode = Control.FOCUS_NONE
	_customer_analytics_button.text = "PELANGGAN"
	_customer_analytics_button.add_theme_font_size_override("font_size", 12)

	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color("#65432D")
	normal_style.border_color = Color("#D6B477")
	normal_style.set_border_width_all(2)
	normal_style.set_corner_radius_all(0)
	normal_style.content_margin_left = 9.0
	normal_style.content_margin_right = 9.0
	normal_style.content_margin_top = 5.0
	normal_style.content_margin_bottom = 5.0

	var hover_style := normal_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color("#795638")
	hover_style.border_color = Color("#E8CB8D")
	var pressed_style := normal_style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color("#493023")

	_customer_analytics_button.add_theme_stylebox_override("normal", normal_style)
	_customer_analytics_button.add_theme_stylebox_override("hover", hover_style)
	_customer_analytics_button.add_theme_stylebox_override("pressed", pressed_style)
	_customer_analytics_button.add_theme_color_override("font_color", Color("#F1E2BF"))
	_customer_analytics_button.add_theme_color_override("font_hover_color", Color("#FFF1CD"))


func _on_customer_spawned(
	customer_id: int,
	behavior_id: String,
	patience_seconds: float
) -> void:
	if OS.is_debug_build():
		print(
			"[CUSTOMER] Spawned | Customer ", customer_id,
			" | Behavior ", behavior_id,
			" | Patience ", snappedf(patience_seconds, 0.1), "s"
		)


func _on_customer_abandoned(customer_id: int, behavior_id: String) -> void:
	if OS.is_debug_build():
		print(
			"[CUSTOMER] Abandoned queue | Customer ", customer_id,
			" | Behavior ", behavior_id
		)


func _on_customer_satisfaction_calculated(result: Dictionary) -> void:
	if not OS.is_debug_build():
		return

	print(
		"[CUSTOMER] Satisfaction | Customer %d | %s | Score %d/100 (%s) | Wait %.2fs / Expected %.2fs" % [
			int(result.get("customer_id", -1)),
			str(result.get("product_name", "Unknown")),
			int(result.get("score", 0)),
			str(result.get("rating", "unknown")),
			float(result.get("service_wait_seconds", 0.0)),
			float(result.get("expected_cooking_seconds", 0.0))
		]
	)


func _on_restaurant_reputation_updated(
	_snapshot: Dictionary,
	latest_review: Dictionary
) -> void:
	if is_instance_valid(_customer_demand_system):
		_customer_demand_system.refresh_demand()
	if not OS.is_debug_build():
		return

	print(
		"[REPUTATION] Review %d | Score %d/100 (%s) | Total reviews: %d" % [
			int(latest_review.get("order_id", -1)),
			int(latest_review.get("reputation_score", 0)),
			str(latest_review.get("reputation_tier", "unrated")),
			int(latest_review.get("total_reviews", 0))
		]
	)


func _on_production_station_availability_changed(
	station_id: String,
	is_unlocked: bool
) -> void:
	if is_instance_valid(_product_menu_system):
		_product_menu_system.set_station_available(
			station_id,
			is_unlocked
		)


func _on_production_station_progress_changed(
	station_id: String,
	progress: float
) -> void:
	if station_id == PRIMARY_PRODUCTION_STATION_ID:
		_food_cart.set_cooking_progress(progress)


func _on_production_station_cooking_state_changed(
	station_id: String,
	_is_cooking: bool
) -> void:
	if station_id == PRIMARY_PRODUCTION_STATION_ID:
		var primary_station: ProductionStation = (
			_production_station_manager.get_station(
				PRIMARY_PRODUCTION_STATION_ID
			)
		)
		_food_cart.set_cooking_active(
			primary_station != null and primary_station.is_cooking()
		)
	_update_employee_working_visual()


func _update_employee_working_visual() -> void:
	_sync_employee_visuals()


func _sync_employee_visuals() -> void:
	if not is_instance_valid(_employee_visual):
		return
	if not is_instance_valid(_employee_system):
		return
	if not is_instance_valid(_production_station_manager):
		return

	var hired_ids: Array[String] = _employee_system.get_hired_employee_ids()
	_employee_visual_slot_indices.clear()
	var hired_lookup: Dictionary = {}
	var station_counts: Dictionary = {}
	for employee_id in hired_ids:
		hired_lookup[employee_id] = true
		var assigned_id: String = _employee_system.get_assigned_station_id(employee_id)
		var slot_key: String = assigned_id if not assigned_id.is_empty() else "_unassigned"
		station_counts[slot_key] = int(station_counts.get(slot_key, 0)) + 1

	# Remove visuals for staff that are no longer present in the saved roster.
	for existing_id_variant in _employee_visuals.keys():
		var existing_id: String = str(existing_id_variant)
		if hired_lookup.has(existing_id):
			continue
		var existing_visual: EmployeeVisual = _employee_visuals[existing_id] as EmployeeVisual
		if is_instance_valid(existing_visual):
			if existing_visual == _employee_visual:
				existing_visual.set_hired(false)
			else:
				existing_visual.queue_free()
		_employee_visuals.erase(existing_id)

	# Mas Joko remains attached to the original EmployeeSpawn for Level 1
	# compatibility. Other staff are instantiated beside that stable parent.
	for employee_id in hired_ids:
		var visual: EmployeeVisual = _employee_visuals.get(employee_id) as EmployeeVisual
		if not is_instance_valid(visual):
			if employee_id == _employee_system.employee_data.employee_id:
				visual = _employee_visual
			else:
				visual = EMPLOYEE_VISUAL_SCENE.instantiate() as EmployeeVisual
				if visual == null:
					push_error("Failed to instantiate employee visual for %s." % employee_id)
					continue
				visual.name = "EmployeeVisual_%s" % employee_id
				_employee_visual.get_parent().add_child(visual)
			_employee_visuals[employee_id] = visual

		var employee_record: EmployeeData = _employee_system.get_employee_data(employee_id)
		if employee_record == null:
			continue
		visual.set_employee_name(employee_record.display_name)
		visual.set_hired(true)

		var station_id: String = _employee_system.get_assigned_station_id(employee_id)
		var station_name: String = ""
		var station_is_working: bool = false
		if not station_id.is_empty():
			var station: ProductionStation = _production_station_manager.get_station(station_id)
			if station != null:
				var station_data: ProductionStationData = station.get_station_data()
				if station_data != null:
					station_name = station_data.display_name
				station_is_working = station.is_cooking()
		visual.set_station_assignment(station_id, station_name)

		var slot_key: String = station_id if not station_id.is_empty() else "_unassigned"
		var slot_index: int = int(_employee_visual_slot_indices.get(slot_key, 0))
		_employee_visual_slot_indices[slot_key] = slot_index + 1
		var slot_total: int = int(station_counts.get(slot_key, 1))
		var horizontal_offset: float = (float(slot_index) - (float(slot_total) - 1.0) / 2.0) * 42.0
		var anchor: Node2D = _resolve_employee_station_anchor(station_id)
		if anchor == null:
			anchor = get_node_or_null("World/CartSpawn/EmployeeSpawn") as Node2D
		if anchor != null:
			visual.set_station_anchor(anchor, Vector2(horizontal_offset, 0.0))
		visual.set_working(station_is_working)


func _resolve_employee_station_anchor(
	station_id: String
) -> Node2D:
	if station_id.is_empty():
		return null

	# Each active business visual stage owns the authoritative employee anchor
	# for every supported production station. Level 1's drink anchor matches
	# the existing EmployeeSpawn world position.
	if _business_visual_stage_controller != null:
		var stage_employee_anchor: Node2D = (
			_business_visual_stage_controller.get_employee_anchor(station_id)
		)
		if stage_employee_anchor != null:
			return stage_employee_anchor

	# Keep the legacy marker as a safe fallback for the Level 1 cart.
	if station_id == PRIMARY_PRODUCTION_STATION_ID:
		return get_node_or_null(
			"World/CartSpawn/EmployeeSpawn"
		) as Node2D

	# Later progression levels can instance additional station visuals. Each
	# visual exposes its own stand point, allowing the same employee visual to
	# move without hard-coding coordinates for every restaurant layout.
	for visual_node in get_tree().get_nodes_in_group(
		"production_station_visual"
	):
		var station_visual := visual_node as ProductionStationVisual
		if station_visual == null:
			continue
		if station_visual.get_station_id() != station_id:
			continue

		return station_visual.get_employee_stand_point()

	return null


func _on_production_station_upgrade_purchased(
	station_id: String,
	new_level: int
) -> void:
	if station_id == PRIMARY_PRODUCTION_STATION_ID:
		_food_cart.set_production_level(new_level)
	_apply_production_upgrade_to_station(station_id)


func _apply_production_upgrade_to_stations() -> void:
	if not is_instance_valid(_production_station_manager):
		return
	for station_id in _production_station_manager.get_station_ids():
		_apply_production_upgrade_to_station(station_id)


func _apply_production_upgrade_to_station(station_id: String) -> void:
	if not is_instance_valid(_production_station_manager):
		return
	if not is_instance_valid(_upgrade_system):
		return
	if not _production_station_manager.has_station(station_id):
		return
	var multiplier: float = _upgrade_system.get_station_speed_multiplier(station_id)
	if is_instance_valid(_restaurant_facility_effect_system):
		multiplier *= (
			_restaurant_facility_effect_system.get_production_speed_multiplier()
		)
	if not _production_station_manager.set_station_production_speed_multiplier(
		station_id,
		multiplier
	):
		push_warning(
			"Could not apply production speed to station: %s" % station_id
		)


# Create one shared order generator and attach it to CustomerSystem.
# This runs after SaveSession restores the player's active menu selection,
# and before the visual queue spawns its first customer.
func _initialize_customer_order_flow() -> bool:
	if not is_instance_valid(_customer_system):
		push_error("CustomerSystem is unavailable.")
		return false

	if not is_instance_valid(_product_menu_system):
		push_error("ProductMenuSystem is unavailable.")
		return false

	_customer_order_system = CustomerOrderSystem.new()
	_customer_order_system.name = "CustomerOrderSystem"
	add_child(_customer_order_system)

	if not _customer_order_system.setup(_product_menu_system):
		push_error("Failed to initialize CustomerOrderSystem.")
		_customer_order_system.queue_free()
		_customer_order_system = null
		return false

	if not _customer_system.setup_order_system(_customer_order_system):
		push_error("Failed to connect CustomerOrderSystem to CustomerSystem.")
		_customer_order_system.queue_free()
		_customer_order_system = null
		return false

	# Keep order details visible in development logs for F5 verification.
	if OS.is_debug_build():
		_customer_order_system.order_generated.connect(
			_on_customer_order_generated
		)
		_customer_order_system.order_generation_failed.connect(
			_on_customer_order_generation_failed
		)

	print("[ORDER] Product-based customer orders initialized.")
	return true


func _on_customer_order_generated(order: Dictionary) -> void:
	print(
		"[ORDER] Customer %d (%s) ordered %s | Rp %d | %.2f seconds | preference applied: %s" % [
			int(order.get("customer_id", -1)),
			str(order.get("customer_behavior_id", "normal")),
			str(order.get("product_name", "Unknown")),
			int(order.get("sale_price", 0)),
			float(order.get("cooking_duration", 0.0)),
			"yes" if bool(order.get("preference_applied", false)) else "no"
		]
	)


func _on_customer_order_generation_failed(reason: String) -> void:
	push_warning("[ORDER] Customer order generation failed: %s" % reason)


func _on_food_cart_interaction_requested() -> void:
	if not is_instance_valid(_production_station_manager):
		return
	if is_instance_valid(_upgrade_panel):
		_upgrade_panel.show_for_station(PRIMARY_PRODUCTION_STATION_ID)
	if _production_order_coordinator == null:
		return

	# The current cart is the drink-counter interaction surface. Taps speed
	# up its active order; when idle, a tap accepts the next customer order.
	if _production_station_manager.accelerate_station(
		PRIMARY_PRODUCTION_STATION_ID
	):
		return

	var allowed_station_ids: Array[String] = [
		PRIMARY_PRODUCTION_STATION_ID
	]
	await _production_order_coordinator.try_accept_next_customer_order(
		allowed_station_ids
	)


func _on_upgrade_requested() -> void:
	if is_instance_valid(_financial_analytics_panel) and _financial_analytics_panel.visible:
		_financial_analytics_panel.close_panel()
	if _upgrade_panel.visible:
		_upgrade_panel.hide()
	else:
		_close_expansion_purchase_panel_for_modal()
		_upgrade_panel.show_for_station(PRIMARY_PRODUCTION_STATION_ID)


func _on_menu_button_pressed() -> void:
	if _offline_modal_open or _background_suspended:
		return
	if is_instance_valid(_financial_analytics_panel) and _financial_analytics_panel.visible:
		_financial_analytics_panel.close_panel()
	if is_instance_valid(_employee_recruitment_panel) and _employee_recruitment_panel.visible:
		_employee_recruitment_panel.hide()

	if is_instance_valid(_production_station_panel) and _production_station_panel.visible:
		_production_station_panel.close_panel()
	if _furniture_management_panel.visible:
		_furniture_management_panel.close_panel()

	if is_instance_valid(_menu_management_panel):
		_close_expansion_purchase_panel_for_modal()
		_menu_management_panel.open_panel()


func _configure_menu_button_style() -> void:
	_menu_button.custom_minimum_size = Vector2(128, 36)
	_menu_button.focus_mode = Control.FOCUS_NONE

	var normal_style := StyleBoxFlat.new()
	normal_style.bg_color = Color("#65432D")
	normal_style.border_color = Color("#D6B477")
	normal_style.set_border_width_all(2)
	normal_style.set_corner_radius_all(0)
	normal_style.content_margin_left = 10.0
	normal_style.content_margin_right = 10.0
	normal_style.content_margin_top = 5.0
	normal_style.content_margin_bottom = 5.0

	var hover_style := normal_style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color("#795638")
	hover_style.border_color = Color("#E8CB8D")

	var pressed_style := normal_style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color("#493023")

	_menu_button.add_theme_stylebox_override(
		"normal",
		normal_style
	)

	_menu_button.add_theme_stylebox_override(
		"hover",
		hover_style
	)

	_menu_button.add_theme_stylebox_override(
		"pressed",
		pressed_style
	)

	_menu_button.add_theme_color_override(
		"font_color",
		Color("#F1E2BF")
	)

	_menu_button.add_theme_color_override(
		"font_hover_color",
		Color("#FFF1CD")
	)

	_menu_button.add_theme_font_size_override(
		"font_size",
		12
	)


func _on_employee_hired() -> void:
	_update_employee_working_visual()


func _on_employee_roster_changed() -> void:
	_sync_employee_visuals()


func _on_employee_assignment_changed(
	_employee_id: String,
	_previous_station_id: String,
	_new_station_id: String
) -> void:
	_update_employee_working_visual()


func _on_sale_completed(amount: int) -> void:
	var income_text := FloatingIncomeText.new()

	_income_spawn.add_child(income_text)

	if not income_text.play(amount):
		income_text.queue_free()




# Application lifecycle
func _notification(what: int) -> void:
	if not is_instance_valid(_save_session):
		return

	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_on_application_suspended()

		NOTIFICATION_APPLICATION_RESUMED:
			_on_application_resumed()

		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if _is_desktop_lifecycle_debug():
				_on_application_suspended()

		NOTIFICATION_APPLICATION_FOCUS_IN:
			if _is_desktop_lifecycle_debug():
				_on_application_resumed()

		NOTIFICATION_WM_CLOSE_REQUEST, \
		NOTIFICATION_WM_GO_BACK_REQUEST:

			if not _save_session.is_active():
				get_tree().quit()
				return

			if (
				_background_suspended
				and _background_save_succeeded
			):
				get_tree().quit()
				return

			var save_error: Error = (
				_save_session.save_now()
			)

			if save_error == OK:
				get_tree().quit()

			else:
				call_deferred(
					"_show_save_issue",
					save_error,
					false
				)


func _on_save_failed(error: int) -> void:
	# The offline panel handles claim failures.
	if _offline_modal_open:
		return

	call_deferred(
		"_show_save_issue",
		error,
		false
	)


func _show_gameplay_initialization_issue(message: String) -> void:
	_save_dialog = AcceptDialog.new()
	_save_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	_save_dialog.title = "Gagal Menyiapkan Gameplay"
	_save_dialog.dialog_text = message
	_save_dialog.ok_button_text = "Tutup Game"
	_save_dialog.confirmed.connect(_quit_after_load_failure)
	_save_dialog.canceled.connect(_quit_after_load_failure)
	_save_dialog.visibility_changed.connect(_refresh_furniture_placement_input_state)
	add_child(_save_dialog)
	_save_dialog.popup_centered()
	_refresh_furniture_placement_input_state()


func _show_save_issue(
	error: int,
	startup_failure: bool
) -> void:

	if is_instance_valid(_save_dialog):
		if _save_dialog.visible:
			return

		_save_dialog.queue_free()

	_save_dialog = AcceptDialog.new()

	_save_dialog.process_mode = (
		Node.PROCESS_MODE_ALWAYS
	)

	if startup_failure:
		_save_dialog.title = "Gagal Memuat Progres"

		_save_dialog.dialog_text = (
			"Progres permainan tidak dapat dimuat.\n"
			+ "Data penyimpanan tidak akan direset.\n\n"
			+ error_string(error)
		)

		_save_dialog.ok_button_text = "Tutup Game"

		_save_dialog.confirmed.connect(
			_quit_after_load_failure
		)

		_save_dialog.canceled.connect(
			_quit_after_load_failure
		)

	else:
		_save_dialog.title = "Penyimpanan Gagal"

		_save_dialog.dialog_text = (
			"Progres terbaru belum berhasil disimpan.\n"
			+ "Silakan coba kembali.\n\n"
			+ error_string(error)
		)

		_save_dialog.ok_button_text = "OK"

	_save_dialog.visibility_changed.connect(_refresh_furniture_placement_input_state)
	add_child(_save_dialog)
	_save_dialog.popup_centered()
	_refresh_furniture_placement_input_state()


func _quit_after_load_failure() -> void:
	get_tree().quit()


# Display an existing persisted offline reward.
func _show_pending_offline_reward() -> void:
	if _offline_modal_open:
		return

	if not _save_session.is_active():
		return

	if not _save_session.has_pending_offline_reward():
		return

	var pending: Dictionary = (
		_save_session.get_pending_offline_reward()
	)

	var opened: bool = (
		_welcome_back_panel.show_reward(pending)
	)

	if not opened:
		push_error(
			"Unable to display pending offline reward."
		)
		return

	# Lock gameplay while the reward is available.
	_previous_pause_state = get_tree().paused
	_offline_modal_open = true
	_refresh_furniture_placement_input_state()

	get_tree().paused = true

	print("[OFFLINE] Welcome back panel opened.")


# Process an offline reward claim.
func _on_offline_claim_requested() -> void:
	if _background_suspended:
		_welcome_back_panel.set_claim_failed()
		return

	if not _offline_modal_open:
		return

	var claim_error: Error = (
		_save_session.try_claim_offline_reward()
	)

	# A failed transaction must not close the panel.
	if claim_error != OK:

		if not _save_session.is_active():
			_welcome_back_panel.set_claim_blocked()
		else:
			_welcome_back_panel.set_claim_failed()

		print(
			"[OFFLINE] Claim failed: ",
			error_string(claim_error)
		)

		return

	# The economy has already been restored
	# from the successfully committed snapshot.
	_welcome_back_panel.complete_claim()

	_offline_modal_open = false

	get_tree().paused = _previous_pause_state
	_refresh_furniture_placement_input_state()

	print("[OFFLINE] Gameplay resumed.")


# Suspend gameplay and save the current progression.
func _on_application_suspended() -> void:
	if not _save_session.is_active():
		return

	if _background_suspended:
		return

	_background_suspended = true
	_refresh_furniture_placement_input_state()

	_background_previous_pause = (
		get_tree().paused
	)

	get_tree().paused = true

	var save_error: Error = (
		_save_session.save_now()
	)

	_background_save_succeeded = (
		save_error == OK
	)

	if _background_save_succeeded:
		print("[LIFECYCLE] Background save completed.")

	else:
		print(
			"[LIFECYCLE] Background save failed: ",
			error_string(save_error)
		)


# Resume gameplay and process offline earnings.
func _on_application_resumed() -> void:
	if not _background_suspended:
		return

	_background_suspended = false

	var previous_pause: bool = (
		_background_previous_pause
	)

	var can_process_offline: bool = (
		_background_save_succeeded
	)

	_background_save_succeeded = false

	if not _save_session.is_active():
		get_tree().paused = true
		return

	var offline_error: Error = OK

	# Only calculate from a confirmed background save.
	if can_process_offline:
		offline_error = (
			_save_session.process_offline_resume(
				_cooking_system
			)
		)

		if offline_error != OK:
			print(
				"[LIFECYCLE] Offline processing failed: ",
				error_string(offline_error)
			)

	else:
		print(
			"[LIFECYCLE] Offline calculation skipped "
			+ "because background save failed."
		)

	# Preserve any existing offline modal.
	if _offline_modal_open:
		get_tree().paused = true
		return

	get_tree().paused = previous_pause
	_refresh_furniture_placement_input_state()

	# Display a persisted reward when available.
	_show_pending_offline_reward()

	print("[LIFECYCLE] Application resumed.")


# Allow lifecycle simulation on Windows debug builds.
func _is_desktop_lifecycle_debug() -> bool:
	return (
		DEBUG_DESKTOP_LIFECYCLE
		and OS.is_debug_build()
		and OS.get_name() == "Windows"
	)
