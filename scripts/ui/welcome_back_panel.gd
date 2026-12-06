
class_name WelcomeBackPanel
extends Control

# Signals
signal claim_requested

# Runtime state
var _is_claiming: bool = false
var _appearance_tween: Tween

# UI references
@onready var _panel: PanelContainer = %Panel
@onready var _duration_label: Label = %DurationLabel
@onready var _orders_label: Label = %OrdersLabel
@onready var _earnings_label: Label = %EarningsLabel
@onready var _cap_label: Label = %CapLabel
@onready var _status_label: Label = %StatusLabel
@onready var _claim_button: Button = %ClaimButton


func _ready() -> void:
	_claim_button.pressed.connect(
		_on_claim_pressed
	)

	hide()


# Display a valid offline earnings estimate.
func show_reward(estimate: Dictionary) -> bool:
	if not is_node_ready():
		return false

	if visible:
		return false

	if not _is_valid_estimate(estimate):
		return false

	var earnings: int = estimate["earnings"]
	var orders: int = estimate["completed_orders"]
	var elapsed: int = estimate["elapsed_seconds"]
	var capped: int = estimate["capped_seconds"]

	_is_claiming = false

	_duration_label.text = (
		"Waktu offline: " + _format_duration(elapsed)
	)

	_orders_label.text = (
		"Pesanan terjual: " + _format_number(orders)
	)

	_earnings_label.text = (
		"Rp " + _format_number(earnings)
	)

	_cap_label.visible = elapsed > capped

	_cap_label.text = (
		"Pendapatan dihitung maksimal "
		+ _format_duration(capped)
	)

	_status_label.text = ""

	_claim_button.disabled = false
	_claim_button.text = "Ambil Pendapatan"

	show()

	_claim_button.grab_focus()

	_play_appearance_animation()

	return true


# Return whether a claim is currently processing.
func is_claim_in_progress() -> bool:
	return _is_claiming


# Restore the claim button after a failed transaction.
func set_claim_failed() -> void:
	if not visible or not _is_claiming:
		return

	_is_claiming = false

	_status_label.text = (
		"Transaksi gagal. Silakan coba lagi."
	)

	_claim_button.text = "Coba Lagi"
	_claim_button.disabled = false

	_claim_button.grab_focus()


# Close the panel after a confirmed successful claim.
func complete_claim() -> void:
	if not visible or not _is_claiming:
		return

	_is_claiming = false

	_stop_appearance_animation()

	hide()


# Request a claim without modifying the economy.
func _on_claim_pressed() -> void:
	if not visible or _is_claiming:
		return

	if _claim_button.disabled:
		return

	_is_claiming = true

	_status_label.text = ""
	_claim_button.disabled = true
	_claim_button.text = "Memproses..."

	claim_requested.emit()


# Validate the display data.
func _is_valid_estimate(
	estimate: Dictionary
) -> bool:

	if estimate.get("error", FAILED) != OK:
		return false

	for key in [
		"earnings",
		"completed_orders",
		"elapsed_seconds",
		"capped_seconds"
	]:
		if typeof(estimate.get(key)) != TYPE_INT:
			return false

	var earnings: int = estimate["earnings"]
	var orders: int = estimate["completed_orders"]
	var elapsed: int = estimate["elapsed_seconds"]
	var capped: int = estimate["capped_seconds"]

	return (
		earnings > 0
		and earnings <= OfflineRewardClaim.MAX_SAFE_INTEGER
		and orders > 0
		and capped > 0
		and elapsed >= capped
		and capped <= OfflineEarningsCalculator.MAX_OFFLINE_SECONDS
	)


# Format non-negative integers using Indonesian separators.
func _format_number(value: int) -> String:
	var digits: String = str(value)
	var formatted: String = ""

	while digits.length() > 3:
		formatted = (
			"." + digits.right(3) + formatted
		)

		digits = digits.left(
			digits.length() - 3
		)

	return digits + formatted


# Format elapsed seconds into readable Indonesian text.
func _format_duration(seconds: int) -> String:
	var days: int = floori(float(seconds) / 86400.0)

	var hours: int = floori(
		float(seconds % 86400) / 3600.0
	)

	var minutes: int = floori(
		float(seconds % 3600) / 60.0
	)

	var parts := PackedStringArray()

	if days > 0:
		parts.append(_format_number(days) + " hari")

	if hours > 0:
		parts.append(str(hours) + " jam")

	if minutes > 0:
		parts.append(str(minutes) + " menit")

	if parts.is_empty():
		return str(seconds) + " detik"

	return " ".join(parts)


# Play a short entrance animation.
func _play_appearance_animation() -> void:
	_stop_appearance_animation()

	_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)

	_appearance_tween = create_tween()

	_appearance_tween.tween_property(
		_panel,
		"modulate:a",
		1.0,
		0.18
	)


func _stop_appearance_animation() -> void:
	if _appearance_tween != null:
		if _appearance_tween.is_valid():
			_appearance_tween.kill()

		_appearance_tween = null

	_panel.modulate = Color.WHITE


# Disable claiming when the current session
# can no longer safely process transactions.
func set_claim_blocked() -> void:
	if not visible:
		return

	_is_claiming = false

	_claim_button.disabled = true
	_claim_button.text = "Klaim Tidak Tersedia"

	_status_label.text = "Silakan buka ulang game."
