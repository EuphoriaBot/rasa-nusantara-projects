class_name EconomyBalanceSimulator
extends RefCounted

## Deterministic, read-only economy simulator.
## This tool mirrors the game's active-menu throughput model but does not
## change GameState, SaveData, prices, upgrade costs, or live gameplay.

const MAX_SAFE_INTEGER: int = 9007199254740991
const MIN_INTERVAL_SECONDS: float = 0.1
## Currency is stored as whole rupiah; this tolerance only absorbs sub-rupiah
## floating-point noise from calculating the exact time needed for an upgrade.
const CURRENCY_COMPARISON_EPSILON: float = 0.0001


static func analyze_product(product: ProductData) -> Dictionary:
	if product == null or not product.is_valid():
		return {}

	var ingredient_cost: int = product.get_ingredient_cost()
	var net_contribution: int = product.sale_price - ingredient_cost
	var duration: float = product.base_cooking_duration
	if duration <= 0.0 or not is_finite(duration):
		return {}

	return {
		"product_id": product.product_id,
		"display_name": product.display_name,
		"sale_price": product.sale_price,
		"ingredient_cost": ingredient_cost,
		"net_contribution": net_contribution,
		"contribution_margin": float(net_contribution) / float(product.sale_price),
		"base_cooking_seconds": duration,
		"gross_per_base_second": float(product.sale_price) / duration,
		"net_per_base_second": float(net_contribution) / duration,
		"production_station_id": product.production_station_id,
		"required_business_level": product.required_business_level,
		"unlock_cost": product.unlock_cost
	}


## Simulates one menu for a chosen period.
## efficiency=1.0 represents the theoretical online arrival model.
## efficiency=0.05 mirrors the offline reward model.
## Unlike the offline reward calculator, this utility does not apply the
## eight-hour cap automatically; callers choose period_seconds explicitly.
static func simulate_menu_period(
	active_products: Array[ProductData],
	automation_employee_count: int,
	production_speed_multiplier: float,
	arrival_interval_seconds: float,
	period_seconds: float,
	efficiency: float = 1.0
) -> Dictionary:
	if (
		automation_employee_count < 0
		or not is_finite(production_speed_multiplier)
		or production_speed_multiplier <= 0.0
		or not is_finite(arrival_interval_seconds)
		or arrival_interval_seconds < MIN_INTERVAL_SECONDS
		or not is_finite(period_seconds)
		or period_seconds < 0.0
		or period_seconds > float(MAX_SAFE_INTEGER)
		or not is_finite(efficiency)
		or efficiency < 0.0
		or efficiency > 1.0
	):
		return _make_menu_result(ERR_INVALID_PARAMETER)

	var result: Dictionary = _make_menu_result(OK)
	result["period_seconds"] = period_seconds
	result["efficiency"] = efficiency
	result["automation_employee_count"] = automation_employee_count
	result["production_speed_multiplier"] = production_speed_multiplier
	result["arrival_interval_seconds"] = arrival_interval_seconds

	if active_products.is_empty() or period_seconds <= 0.0:
		result["bottleneck"] = "empty_menu"
		return result
	if automation_employee_count <= 0:
		result["bottleneck"] = "no_automation_staff"
		return result

	var registered_products: Dictionary = {}
	var station_workloads: Dictionary = {}
	var validated_products: Array[ProductData] = []
	for product in active_products:
		if product == null or not product.is_valid():
			return _make_menu_result(ERR_INVALID_DATA)
		if registered_products.has(product.product_id):
			return _make_menu_result(ERR_INVALID_DATA)
		registered_products[product.product_id] = true

		var adjusted_duration: float = (
			product.base_cooking_duration / production_speed_multiplier
		)
		if not is_finite(adjusted_duration) or adjusted_duration < MIN_INTERVAL_SECONDS:
			return _make_menu_result(ERR_INVALID_DATA)

		var station_id: String = product.production_station_id
		station_workloads[station_id] = (
			float(station_workloads.get(station_id, 0.0))
			+ adjusted_duration
		)
		validated_products.append(product)

	var product_count: int = validated_products.size()
	var station_count: int = station_workloads.size()
	if product_count <= 0 or station_count <= 0:
		return _make_menu_result(ERR_INVALID_DATA)

	var staffed_station_count: int = mini(
		automation_employee_count,
		station_count
	)
	var staffing_ratio: float = (
		float(staffed_station_count) / float(station_count)
	)
	if staffing_ratio <= 0.0:
		result["bottleneck"] = "no_staffed_station"
		return result

	# Match OfflineEarningsCalculator:
	# divide each station's total recipe workload by menu size; the slowest
	# station and staffing ratio define the production interval.
	var max_station_workload: float = 0.0
	for station_id in station_workloads.keys():
		var workload: float = (
			float(station_workloads[station_id]) / float(product_count)
		)
		max_station_workload = maxf(max_station_workload, workload)

	if not is_finite(max_station_workload) or max_station_workload <= 0.0:
		return _make_menu_result(ERR_INVALID_DATA)

	var production_interval: float = max_station_workload / staffing_ratio
	var effective_interval: float = maxf(
		arrival_interval_seconds,
		production_interval
	)
	if not is_finite(effective_interval) or effective_interval < MIN_INTERVAL_SECONDS:
		return _make_menu_result(ERR_INVALID_DATA)

	var expected_orders: float = (
		period_seconds / effective_interval * efficiency
	)
	if not is_finite(expected_orders) or expected_orders > float(MAX_SAFE_INTEGER):
		return _make_menu_result(ERR_INVALID_DATA)

	var completed_orders: int = floori(expected_orders)
	var gross_revenue: int = 0
	var ingredient_cost: int = 0
	var product_breakdown: Array[Dictionary] = []
	var base_orders_per_product: int = floori(
		float(completed_orders) / float(product_count)
	)
	var remaining_orders: int = completed_orders % product_count

	for index in range(validated_products.size()):
		var product: ProductData = validated_products[index]
		var product_orders: int = base_orders_per_product
		if index < remaining_orders:
			product_orders += 1
		if product_orders <= 0:
			continue

		var unit_ingredient_cost: int = product.get_ingredient_cost()
		if (
			product_orders > floori(float(MAX_SAFE_INTEGER) / float(product.sale_price))
			or (
				unit_ingredient_cost > 0
				and product_orders > floori(float(MAX_SAFE_INTEGER) / float(unit_ingredient_cost))
			)
		):
			return _make_menu_result(ERR_INVALID_DATA)

		var product_gross: int = product_orders * product.sale_price
		var product_ingredients: int = product_orders * unit_ingredient_cost
		if (
			gross_revenue > MAX_SAFE_INTEGER - product_gross
			or ingredient_cost > MAX_SAFE_INTEGER - product_ingredients
		):
			return _make_menu_result(ERR_INVALID_DATA)

		gross_revenue += product_gross
		ingredient_cost += product_ingredients
		product_breakdown.append({
			"product_id": product.product_id,
			"product_name": product.display_name,
			"orders": product_orders,
			"gross_revenue": product_gross,
			"ingredient_cost": product_ingredients,
			"contribution_after_ingredients": product_gross - product_ingredients
		})

	if ingredient_cost > gross_revenue:
		return _make_menu_result(ERR_INVALID_DATA)

	var net_contribution: int = gross_revenue - ingredient_cost
	var bottleneck: String = "production"
	if arrival_interval_seconds >= production_interval:
		bottleneck = "customer_arrival"

	result["completed_orders"] = completed_orders
	result["gross_revenue"] = gross_revenue
	result["ingredient_cost"] = ingredient_cost
	result["contribution_after_ingredients"] = net_contribution
	result["net_profit_before_other_operating_costs"] = net_contribution
	result["orders_per_minute"] = (
		float(completed_orders) / period_seconds * 60.0
		if period_seconds > 0.0 else 0.0
	)
	result["effective_interval_seconds"] = effective_interval
	result["production_interval_seconds"] = production_interval
	result["station_count"] = station_count
	result["staffed_station_count"] = staffed_station_count
	result["staffing_ratio"] = staffing_ratio
	result["bottleneck"] = bottleneck
	result["product_breakdown"] = product_breakdown
	return result


## Simulates business upgrades in sequence using continuous hourly rates.
## Gross revenue advances lifetime earnings; contribution after ingredients
## advances cash. Other discretionary purchases are intentionally excluded.
static func simulate_business_progression(
	business_catalog: BusinessLevelCatalog,
	gross_revenue_per_hour: float,
	contribution_per_hour: float,
	starting_cash: float = 0.0,
	starting_lifetime_earnings: float = 0.0
) -> Dictionary:
	if (
		business_catalog == null
		or not business_catalog.is_valid()
		or not is_finite(gross_revenue_per_hour)
		or not is_finite(contribution_per_hour)
		or not is_finite(starting_cash)
		or not is_finite(starting_lifetime_earnings)
		or gross_revenue_per_hour <= 0.0
		or contribution_per_hour <= 0.0
		or contribution_per_hour > gross_revenue_per_hour
		or starting_cash < 0.0
		or starting_lifetime_earnings < 0.0
	):
		return _make_progression_result(ERR_INVALID_PARAMETER)

	var levels: Array[BusinessLevelData] = business_catalog.get_all_levels()
	if levels.size() < 2:
		return _make_progression_result(ERR_INVALID_DATA)

	var current_cash: float = starting_cash
	var current_lifetime_earnings: float = starting_lifetime_earnings
	var elapsed_hours: float = 0.0
	var cumulative_business_spend: int = 0
	var transitions: Array[Dictionary] = []

	for index in range(1, levels.size()):
		var target: BusinessLevelData = levels[index]
		var cash_hours: float = 0.0
		var earnings_hours: float = 0.0
		if current_cash < float(target.upgrade_cost):
			cash_hours = (
				float(target.upgrade_cost) - current_cash
			) / contribution_per_hour
		if current_lifetime_earnings < float(target.required_total_earnings):
			earnings_hours = (
				float(target.required_total_earnings) - current_lifetime_earnings
			) / gross_revenue_per_hour

		var step_hours: float = maxf(cash_hours, earnings_hours)
		if not is_finite(step_hours) or step_hours < 0.0:
			return _make_progression_result(ERR_INVALID_DATA)

		var cash_before_upgrade: float = current_cash + contribution_per_hour * step_hours
		var earnings_after_upgrade: float = (
			current_lifetime_earnings + gross_revenue_per_hour * step_hours
		)
		var cash_shortfall: float = float(target.upgrade_cost) - cash_before_upgrade
		if cash_shortfall > CURRENCY_COMPARISON_EPSILON:
			return _make_progression_result(ERR_INVALID_DATA)
		# Upgrade costs are whole rupiah. When the exact theoretical cash gate is
		# reached, floating-point arithmetic can leave cash a fraction of one
		# rupiah below the target (for example 8,249,999.999999999). Clamp only
		# that sub-rupiah representation noise; meaningful shortfalls still fail.
		if cash_shortfall > 0.0:
			cash_before_upgrade = float(target.upgrade_cost)

		current_cash = maxf(0.0, cash_before_upgrade - float(target.upgrade_cost))
		current_lifetime_earnings = earnings_after_upgrade
		elapsed_hours += step_hours
		cumulative_business_spend += target.upgrade_cost

		transitions.append({
			"level": target.level,
			"business_name": target.display_name,
			"upgrade_cost": target.upgrade_cost,
			"required_lifetime_earnings": target.required_total_earnings,
			"hours_for_cash_gate": cash_hours,
			"hours_for_lifetime_earnings_gate": earnings_hours,
			"hours_for_upgrade": step_hours,
			"cumulative_hours": elapsed_hours,
			"cash_after_upgrade": current_cash,
			"lifetime_earnings_after_upgrade": current_lifetime_earnings
		})

	var final_level: int = levels[-1].level
	var final_data: BusinessLevelData = levels[-1]
	var cash_gate_hours: float = (
		float(cumulative_business_spend) / contribution_per_hour
	)
	var lifetime_gate_hours: float = (
		float(final_data.required_total_earnings) / gross_revenue_per_hour
	)
	return {
		"error": OK,
		"starting_cash": starting_cash,
		"starting_lifetime_earnings": starting_lifetime_earnings,
		"gross_revenue_per_hour": gross_revenue_per_hour,
		"contribution_per_hour": contribution_per_hour,
		"contribution_margin": contribution_per_hour / gross_revenue_per_hour,
		"final_level": final_level,
		"cumulative_business_upgrade_spend": cumulative_business_spend,
		"final_lifetime_earnings_requirement": final_data.required_total_earnings,
		"hours_to_fund_business_upgrades_only": cash_gate_hours,
		"hours_to_final_lifetime_earnings_gate": lifetime_gate_hours,
		"dominant_gate": "cash" if cash_gate_hours >= lifetime_gate_hours else "lifetime_earnings",
		"total_hours": elapsed_hours,
		"final_cash": current_cash,
		"final_lifetime_earnings": current_lifetime_earnings,
		"transitions": transitions
	}


static func _make_menu_result(error: Error) -> Dictionary:
	return {
		"error": error,
		"period_seconds": 0.0,
		"efficiency": 0.0,
		"completed_orders": 0,
		"gross_revenue": 0,
		"ingredient_cost": 0,
		"contribution_after_ingredients": 0,
		"net_profit_before_other_operating_costs": 0,
		"orders_per_minute": 0.0,
		"effective_interval_seconds": 0.0,
		"production_interval_seconds": 0.0,
		"station_count": 0,
		"staffed_station_count": 0,
		"staffing_ratio": 0.0,
		"bottleneck": "invalid",
		"product_breakdown": []
	}


static func _make_progression_result(error: Error) -> Dictionary:
	return {
		"error": error,
		"final_level": 0,
		"cumulative_business_upgrade_spend": 0,
		"total_hours": 0.0,
		"transitions": []
	}
