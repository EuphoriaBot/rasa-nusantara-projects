
extends Node

var _claim_requests: int = 0
var _manual_mode: bool = false
var _demo_fail_next: bool = true

const ES_TEH_PRODUCT: ProductData = preload("res://data/products/es_teh.tres")

@onready var _panel: WelcomeBackPanel = (
	$WelcomeBackPanel
)

@onready var _button: Button = (
	_panel.get_node("%ClaimButton")
)

@onready var _duration_label: Label = (
	_panel.get_node("%DurationLabel")
)

@onready var _orders_label: Label = (
	_panel.get_node("%OrdersLabel")
)

@onready var _earnings_label: Label = (
	_panel.get_node("%EarningsLabel")
)
@onready var _net_caption_label: Label = _panel.get_node("%NetCaptionLabel")
@onready var _sales_details: VBoxContainer = _panel.get_node("%SalesDetails")
@onready var _gross_revenue_label: Label = _panel.get_node("%GrossRevenueLabel")
@onready var _ingredient_cost_label: Label = _panel.get_node("%IngredientCostLabel")
@onready var _operations_label: Label = _panel.get_node("%OperationsLabel")
@onready var _speed_label: Label = _panel.get_node("%SpeedLabel")

@onready var _cap_label: Label = (
	_panel.get_node("%CapLabel")
)

@onready var _status_label: Label = (
	_panel.get_node("%StatusLabel")
)


func _ready() -> void:
	var money_before: int = GameState.get_money()

	var earnings_before: int = (
		GameState.get_total_earnings()
	)

	_panel.claim_requested.connect(
		_on_claim_requested
	)

	var estimate: Dictionary = _make_estimate(7200)

	var opened: bool

	# Test 1: Initial hidden state.
	assert(not _panel.visible)
	assert(not _panel.is_claim_in_progress())

	print("[PASS] Initial hidden state")

	# Test 2: Invalid estimate rejection.
	opened = _panel.show_reward({})

	assert(not opened)
	assert(not _panel.visible)

	var invalid: Dictionary = estimate.duplicate(true)

	invalid["earnings"] = "600000"

	opened = _panel.show_reward(invalid)

	assert(not opened)

	print("[PASS] Invalid estimate rejection")

	# Test 3: Zero reward rejection.
	var empty_reward: Dictionary = _make_estimate(0)

	opened = _panel.show_reward(empty_reward)

	assert(not opened)
	assert(not _panel.visible)

	print("[PASS] Zero reward rejection")

	# Test 4: Valid reward display.
	opened = _panel.show_reward(estimate)

	assert(opened)
	assert(_panel.visible)
	assert(not _button.disabled)
	assert(not _cap_label.visible)

	print("[PASS] Valid reward display")

	# Test 5: Indonesian text formatting.
	assert(
		_earnings_label.text == "Rp 600.000"
	)
	assert(_net_caption_label.text == "Pendapatan offline")
	assert(not _sales_details.visible)

	assert(
		_orders_label.text == "Pesanan terjual: 120"
	)

	assert(
		_duration_label.text == "Waktu offline: 2 jam"
	)

	print("[PASS] Indonesian reward formatting")

	# Test 6: Duplicate panel protection.
	var another: Dictionary = _make_estimate(3600)

	opened = _panel.show_reward(another)

	assert(not opened)

	assert(
		_earnings_label.text == "Rp 600.000"
	)

	print("[PASS] Duplicate panel protection")

	# Test 7: Claim request.
	_button.pressed.emit()

	assert(_claim_requests == 1)
	assert(_panel.is_claim_in_progress())
	assert(_button.disabled)
	assert(_button.text == "Memproses...")

	print("[PASS] Claim request and processing state")

	# Test 8: Duplicate request protection.
	for _attempt in range(10):
		_button.pressed.emit()

	assert(_claim_requests == 1)

	print("[PASS] Duplicate claim request protection")

	# Test 9: Failed claim and retry.
	_panel.set_claim_failed()

	assert(_panel.visible)
	assert(not _panel.is_claim_in_progress())
	assert(not _button.disabled)
	assert(_button.text == "Coba Lagi")
	assert(not _status_label.text.is_empty())

	_button.pressed.emit()

	assert(_claim_requests == 2)
	assert(_panel.is_claim_in_progress())
	assert(_status_label.text.is_empty())

	print("[PASS] Failed claim recovery and retry")

	# Test 10: Successful claim.
	_panel.complete_claim()

	assert(not _panel.visible)
	assert(not _panel.is_claim_in_progress())

	_button.pressed.emit()

	assert(_claim_requests == 2)

	print("[PASS] Successful claim completion")

	# Test 11: Maximum duration information.
	estimate = _make_estimate(43200)

	opened = _panel.show_reward(estimate)

	assert(opened)
	assert(_cap_label.visible)

	assert(
		_duration_label.text == "Waktu offline: 12 jam"
	)

	assert(
		_cap_label.text
		== "Pendapatan dihitung maksimal 8 jam"
	)

	assert(
		_earnings_label.text == "Rp 2.400.000"
	)

	_button.pressed.emit()
	_panel.complete_claim()

	assert(not _panel.visible)

	print("[PASS] Maximum duration information")

	# Test 12: New offline sales show gross, ingredients, net, and staffing details.
	var menu: Array[ProductData] = [ES_TEH_PRODUCT]
	var sales_estimate: Dictionary = OfflineEarningsCalculator.calculate_for_active_products(
		7200, menu, 1, 1.0, CustomerSystem.ARRIVAL_INTERVAL
	)
	sales_estimate["error"] = OK
	sales_estimate["elapsed_seconds"] = 7200
	sales_estimate["accounting_mode"] = OfflineRewardPersistence.ACCOUNTING_MODE_OFFLINE_SALES
	assert(sales_estimate["gross_revenue"] == 600000)
	assert(sales_estimate["ingredient_cost"] == 240000)
	assert(sales_estimate["net_profit"] == 360000)
	opened = _panel.show_reward(sales_estimate)
	assert(opened)
	assert(_sales_details.visible)
	assert(_net_caption_label.text == "Laba bersih offline")
	assert(_earnings_label.text == "Rp 360.000")
	assert(_orders_label.text == "Pesanan tersimulasikan: 120")
	assert(_gross_revenue_label.text == "Pendapatan kotor: Rp 600.000")
	assert(_ingredient_cost_label.text == "Biaya bahan baku: Rp 240.000")
	assert(_operations_label.text == "Operasional: 1 pegawai otomatis • 1/1 stasiun • 1 menu aktif")
	assert(_speed_label.text == "Kecepatan produksi: 1,00×")
	_button.pressed.emit()
	_panel.complete_claim()
	assert(not _panel.visible)

	print("[PASS] Offline sales accounting details display")

	# Test 13: Economy isolation.
	assert(GameState.get_money() == money_before)

	assert(
		GameState.get_total_earnings()
		== earnings_before
	)

	print("[PASS] Economy isolation")

	print(
		"[SUCCESS] All WelcomeBackPanel tests passed!"
	)

	# Display a manual demo after automated testing.
	_manual_mode = true

	opened = _panel.show_reward(
		_make_estimate(7200)
	)

	assert(opened)

	print("[DEMO] First claim simulates failure.")
	print("[DEMO] Second claim simulates success.")


# Build a simulated estimate using the real calculator.
func _make_estimate(seconds: int) -> Dictionary:
	var estimate: Dictionary = (
		OfflineEarningsCalculator.calculate(
			seconds,
			true,
			5000,
			3.0,
			3.0
		)
	)

	estimate["elapsed_seconds"] = seconds

	return estimate


# Simulate claim processing.
func _on_claim_requested() -> void:
	_claim_requests += 1

	if not _manual_mode:
		return

	if _demo_fail_next:
		_demo_fail_next = false

		_panel.set_claim_failed()

		print("[DEMO] Claim failed. Retry available.")

		return

	_panel.complete_claim()

	print("[DEMO] Claim completed successfully.")
