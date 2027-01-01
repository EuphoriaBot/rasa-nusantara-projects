
class_name OfflineEarningsSystem
extends RefCounted

# Dependencies
const SALES_SCRIPT = preload(
	"res://scripts/systems/sales_system.gd"
)
const CUSTOMER_DEMAND_SYSTEM_SCRIPT = preload(
	"res://scripts/systems/customer_demand_system.gd"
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


# Estimate offline sales from the player's persisted menu, unlocked production
# stations, hired automation staff, equipment upgrade, and business facilities.
# This path is used by the full gameplay session. The legacy estimate() method
# remains available for old callers and compatibility tests.
static func estimate_from_gameplay(
	saved_timestamp: Variant,
	current_timestamp: Variant,
	employee_system: EmployeeSystem,
	product_menu_system: ProductMenuSystem,
	station_manager: ProductionStationManager,
	upgrade_system: UpgradeSystem,
	business_level: int,
	reputation_score: int = 0,
	reputation_review_count: int = 0
) -> Dictionary:
	if (
		not is_instance_valid(employee_system)
		or not is_instance_valid(product_menu_system)
		or not is_instance_valid(station_manager)
		or not is_instance_valid(upgrade_system)
	):
		return _make_gameplay_result(ERR_UNCONFIGURED)
	if (
		not product_menu_system.is_initialized()
		or not station_manager.is_initialized()
	):
		return _make_gameplay_result(ERR_UNCONFIGURED)

	var duration: Dictionary = OfflineDurationValidator.calculate(
		saved_timestamp,
		current_timestamp
	)
	if duration["error"] != OK:
		return _make_gameplay_result(int(duration["error"]), duration)

	var automation_employee_count: int = 0
	for employee_id in employee_system.get_hired_employee_ids():
		if employee_system.is_auto_cooking_unlocked(employee_id):
			automation_employee_count += 1

	var active_products: Array[ProductData] = product_menu_system.get_orderable_products()
	var unlocked_station_ids: Array[String] = station_manager.get_unlocked_station_ids()
	var unlocked_lookup: Dictionary = {}
	for station_id in unlocked_station_ids:
		unlocked_lookup[station_id] = true
	var eligible_products: Array[ProductData] = []
	for product in active_products:
		if product == null:
			continue
		if unlocked_lookup.has(product.production_station_id):
			eligible_products.append(product)

	var facility_snapshot: Dictionary = RestaurantFacilityEffectSystem.calculate_effects_for_level(
		business_level
	)
	if facility_snapshot.is_empty():
		return _make_gameplay_result(ERR_INVALID_PARAMETER, duration)
	var facility_multiplier: float = float(
		facility_snapshot.get("production_speed_multiplier", 1.0)
	)
	var facility_satisfaction_bonus: int = int(
		facility_snapshot.get("customer_satisfaction_bonus", 0)
	)
	if not is_finite(facility_multiplier) or facility_multiplier <= 0.0:
		return _make_gameplay_result(ERR_INVALID_DATA, duration)

	# Calculate each station lane using its own equipment level. Facilities still
	# apply their shared bonus to every lane, matching live production behavior.
	var station_speed_multipliers: Dictionary = {}
	var combined_multiplier_total: float = 0.0
	for product in eligible_products:
		var station_id: String = product.production_station_id
		if station_speed_multipliers.has(station_id):
			continue
		var equipment_multiplier: float = upgrade_system.get_station_speed_multiplier(
			station_id
		)
		var employee_multiplier: float = employee_system.get_station_employee_efficiency_multiplier(
			station_id
		)
		var station_combined_multiplier: float = (
			equipment_multiplier * facility_multiplier * employee_multiplier
		)
		if not is_finite(station_combined_multiplier) or station_combined_multiplier <= 0.0:
			return _make_gameplay_result(ERR_INVALID_DATA, duration)
		station_speed_multipliers[station_id] = station_combined_multiplier
		combined_multiplier_total += station_combined_multiplier

	var combined_multiplier: float = upgrade_system.get_speed_multiplier() * facility_multiplier
	if not station_speed_multipliers.is_empty():
		combined_multiplier = combined_multiplier_total / float(station_speed_multipliers.size())
	if not is_finite(combined_multiplier) or combined_multiplier <= 0.0:
		return _make_gameplay_result(ERR_INVALID_DATA, duration)

	var arrival_interval: float = CUSTOMER_DEMAND_SYSTEM_SCRIPT.calculate_base_arrival_interval(
		business_level,
		reputation_score,
		reputation_review_count,
		facility_satisfaction_bonus
	)
	if arrival_interval <= 0.0:
		return _make_gameplay_result(ERR_INVALID_PARAMETER, duration)

	var calculation: Dictionary = OfflineEarningsCalculator.calculate_for_active_products(
		int(duration["capped_seconds"]),
		eligible_products,
		automation_employee_count,
		combined_multiplier,
		arrival_interval,
		OfflineEarningsCalculator.DEFAULT_EFFICIENCY,
		station_speed_multipliers
	)
	return _make_gameplay_result(
		int(calculation.get("error", ERR_INVALID_DATA)),
		duration,
		calculation,
		automation_employee_count,
		eligible_products.size(),
		combined_multiplier,
		arrival_interval
	)


static func _make_gameplay_result(
	error: int,
	duration: Dictionary = {},
	calculation: Dictionary = {},
	automation_employee_count: int = 0,
	active_product_count: int = 0,
	production_speed_multiplier: float = 1.0,
	arrival_interval: float = CustomerSystem.ARRIVAL_INTERVAL
) -> Dictionary:
	return {
		"error": error,
		"duration_status": duration.get("status", "invalid"),
		"elapsed_seconds": int(duration.get("elapsed_seconds", 0)),
		"capped_seconds": int(duration.get("capped_seconds", 0)),
		"was_capped": bool(duration.get("was_capped", false)),
		"clock_rollback": bool(duration.get("clock_rollback", false)),
		"has_automation": automation_employee_count > 0,
		"automation_employee_count": automation_employee_count,
		"active_product_count": int(calculation.get("active_product_count", active_product_count)),
		"active_station_count": int(calculation.get("active_station_count", 0)),
		"staffed_station_count": int(calculation.get("staffed_station_count", 0)),
		"staffing_ratio": float(calculation.get("staffing_ratio", 0.0)),
		"production_speed_multiplier": production_speed_multiplier,
		"arrival_interval": arrival_interval,
		"effective_interval": float(calculation.get("effective_interval", 0.0)),
		"completed_orders": int(calculation.get("completed_orders", 0)),
		"gross_revenue": int(calculation.get("gross_revenue", 0)),
		"ingredient_cost": int(calculation.get("ingredient_cost", 0)),
		"net_profit": int(calculation.get("net_profit", 0)),
		"earnings": int(calculation.get("earnings", 0)),
		"product_breakdown": calculation.get("product_breakdown", []).duplicate(true),
		"accounting_mode": "offline_sales"
	}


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
