
class_name OfflineEarningsSystem
extends RefCounted

# Dependencies
const SALES_SCRIPT = preload(
	"res://scripts/systems/sales_system.gd"
)


# Estimate offline earnings from gameplay systems.
static func estimate(
	saved_timestamp: Variant,
	current_timestamp: Variant,
	employee_system: EmployeeSystem,
	cooking_system: CookingSystem
) -> Dictionary:

	# Validate dependencies.
	if (
		not is_instance_valid(employee_system)
		or not is_instance_valid(cooking_system)
	):
		return _make_result(ERR_UNCONFIGURED)

	# Calculate and validate offline duration.
	var duration: Dictionary = (
		OfflineDurationValidator.calculate(
			saved_timestamp,
			current_timestamp
		)
	)

	if duration["error"] != OK:
		return _make_result(
			duration["error"],
			duration
		)

	# Read actual gameplay configuration.
	var has_automation: bool = (
		employee_system.is_auto_cooking_unlocked()
	)

	var sale_price: int = (
		SALES_SCRIPT.ICED_TEA_PRICE
	)

	var cooking_duration: float = (
		cooking_system.get_configured_duration()
	)

	var arrival_interval: float = (
		CustomerSystem.ARRIVAL_INTERVAL
	)

	# Calculate estimated offline production.
	var calculation: Dictionary = (
		OfflineEarningsCalculator.calculate(
			duration["capped_seconds"],
			has_automation,
			sale_price,
			cooking_duration,
			arrival_interval
		)
	)

	return _make_result(
		calculation["error"],
		duration,
		calculation,
		has_automation,
		sale_price,
		cooking_duration,
		arrival_interval
	)


# Standard offline estimate result.
static func _make_result(
	error: Error,
	duration: Dictionary = {},
	calculation: Dictionary = {},
	has_automation: bool = false,
	sale_price: int = 0,
	cooking_duration: float = 0.0,
	arrival_interval: float = 0.0
) -> Dictionary:

	return {
		"error": error,
		"duration_status": duration.get(
			"status", "invalid"
		),
		"elapsed_seconds": duration.get(
			"elapsed_seconds", 0
		),
		"capped_seconds": duration.get(
			"capped_seconds", 0
		),
		"was_capped": duration.get(
			"was_capped", false
		),
		"clock_rollback": duration.get(
			"clock_rollback", false
		),
		"has_automation": has_automation,
		"sale_price": sale_price,
		"cooking_duration": cooking_duration,
		"arrival_interval": arrival_interval,
		"effective_interval": calculation.get(
			"effective_interval", 0.0
		),
		"completed_orders": calculation.get(
			"completed_orders", 0
		),
		"earnings": calculation.get(
			"earnings", 0
		)
	}
