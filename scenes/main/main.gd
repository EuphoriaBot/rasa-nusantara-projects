
extends Node

# Gameplay dependencies
@onready var _food_cart: FoodCart = $World/CartSpawn/FoodCart
@onready var _cooking_system: CookingSystem = $CookingSystem
@onready var _upgrade_system: UpgradeSystem = $UpgradeSystem
@onready var _employee_system: EmployeeSystem = $EmployeeSystem
@onready var _employee_recruitment: EmployeeRecruitment = $UI/EmployeeRecruitment
@onready var _employee_visual: EmployeeVisual = $World/CartSpawn/EmployeeSpawn/EmployeeVisual

# Customer dependencies
@onready var _customer_system: CustomerSystem = $CustomerSystem
@onready var _customer_path: Node2D = $World/CustomerPath
@onready var _customer_queue: CustomerQueueController = $World/CustomerQueueController

# UI dependencies
@onready var _upgrade_panel: UpgradePanel = $UI/UpgradePanel

# Visual effects
@onready var _income_spawn: Marker2D = (
	$World/CartSpawn/FoodCart/IncomeSpawn
)

# Persistence
var _save_session: SaveSession
var _save_dialog: AcceptDialog

func _ready() -> void:
	# Initialize persistence before gameplay.
	_save_session = SaveSession.new()
	_save_session.name = "SaveSession"

	add_child(_save_session)

	var save_error: Error = _save_session.start_session(
		_upgrade_system,
		_employee_system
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

	# Handle application shutdown manually.
	get_tree().set_auto_accept_quit(false)
	get_tree().set_quit_on_go_back(false)

	get_viewport().physics_object_picking = true

	# Initialize upgrade panel
	_upgrade_panel.setup(_upgrade_system)

	# Initialize employee recruitment
	_employee_recruitment.setup(_employee_system)

	# Food cart interactions
	_food_cart.interaction_requested.connect(
		_on_food_cart_interaction_requested
	)

	_food_cart.upgrade_requested.connect(
		_on_upgrade_requested
	)

	# Cooking signals
	_cooking_system.progress_changed.connect(
		_food_cart.set_cooking_progress
	)

	_cooking_system.cooking_state_changed.connect(
		_food_cart.set_cooking_active
	)

	# Upgrade signals
	_upgrade_system.upgrade_purchased.connect(
		_food_cart.set_production_level
	)

	# Initialize production level
	_food_cart.set_production_level(
		_upgrade_system.get_production_level()
	)

	# Employee visual signals
	_employee_system.employee_hired.connect(
		_on_employee_hired
	)

	_cooking_system.cooking_state_changed.connect(
		_employee_visual.set_working
	)

	# Initialize employee visual
	_employee_visual.set_employee_name(
		_employee_system.get_employee_name()
	)

	_employee_visual.set_hired(
		_employee_system.is_hired()
	)

	_employee_visual.set_working(
		_cooking_system.is_cooking()
	)

	# Income feedback
	_customer_system.sale_completed.connect(
		_on_sale_completed
	)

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


func _on_food_cart_interaction_requested() -> void:
	if _cooking_system.is_cooking():
		_cooking_system.accelerate_cooking()
	else:
		_cooking_system.try_start_cooking()


func _on_upgrade_requested() -> void:
	if _upgrade_panel.visible:
		_upgrade_panel.hide()
	else:
		_upgrade_panel.show_panel()


func _on_employee_hired() -> void:
	_employee_visual.set_hired(true)

	_employee_visual.set_working(
		_cooking_system.is_cooking()
	)


func _on_sale_completed(amount: int) -> void:
	var income_text := FloatingIncomeText.new()

	_income_spawn.add_child(income_text)

	if not income_text.play(amount):
		income_text.queue_free()


# Application lifecycle
func _notification(what: int) -> void:
	if not is_instance_valid(_save_session):
		return

	if not _save_session.is_active():
		return

	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_save_session.save_now()

		NOTIFICATION_WM_CLOSE_REQUEST, \
		NOTIFICATION_WM_GO_BACK_REQUEST:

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


# Persistence error feedback
func _on_save_failed(error: int) -> void:
	call_deferred(
		"_show_save_issue",
		error,
		false
	)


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

	add_child(_save_dialog)

	_save_dialog.popup_centered()


func _quit_after_load_failure() -> void:
	get_tree().quit()
