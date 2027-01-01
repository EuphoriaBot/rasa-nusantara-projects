
class_name OfflineEarningsCalculator
extends RefCounted

# Offline economy configuration
const MAX_OFFLINE_SECONDS: int = 8 * 60 * 60
const DEFAULT_EFFICIENCY: float = 0.05

# Numeric safety configuration
const MIN_INTERVAL: float = 0.1
const MAX_SAFE_INTEGER: int = 9007199254740991


# Calculate estimated offline earnings.
static func calculate(
	offline_seconds: int,
	has_employee: bool,
	sale_price: int,
	cooking_duration: float,
	arrival_interval: float,
	efficiency: float = DEFAULT_EFFICIENCY
) -> Dictionary:

	# Validate offline duration.
	if offline_seconds < 0:
		return _make_result(ERR_INVALID_PARAMETER)

	# Validate product price.
	if sale_price <= 0 or sale_price > MAX_SAFE_INTEGER:
		return _make_result(ERR_INVALID_PARAMETER)

	# Validate production duration.
	if not is_finite(cooking_duration):
		return _make_result(ERR_INVALID_PARAMETER)

	if cooking_duration < MIN_INTERVAL:
		return _make_result(ERR_INVALID_PARAMETER)

	# Validate customer arrival interval.
	if not is_finite(arrival_interval):
		return _make_result(ERR_INVALID_PARAMETER)

	if arrival_interval < MIN_INTERVAL:
		return _make_result(ERR_INVALID_PARAMETER)

	# Validate offline efficiency.
	if not is_finite(efficiency):
		return _make_result(ERR_INVALID_PARAMETER)

	if efficiency < 0.0 or efficiency > 1.0:
		return _make_result(ERR_INVALID_PARAMETER)

	# Apply maximum offline duration.
	var capped_seconds: int = mini(
		offline_seconds,
		MAX_OFFLINE_SECONDS
	)

	# Production is limited by the slower system.
	var effective_interval: float = maxf(
		cooking_duration,
		arrival_interval
	)

	# Offline earnings require an employee.
	if not has_employee:
		return _make_result(
			OK,
			capped_seconds,
			effective_interval
		)

	# Calculate estimated completed orders.
	var estimated_orders: float = (
		float(capped_seconds)
		/ effective_interval
		* efficiency
	)

	var completed_orders: int = floori(
		estimated_orders
	)

	# Protect JSON-compatible integer precision.
	if (
		float(completed_orders) * float(sale_price)
		> float(MAX_SAFE_INTEGER)
	):
		return _make_result(ERR_INVALID_DATA)

	var earnings: int = (
		completed_orders * sale_price
	)

	return _make_result(
		OK,
		capped_seconds,
		effective_interval,
		completed_orders,
		earnings
	)


# Calculate conservative offline sales from the actual active menu.
# Offline estimates distribute orders evenly across active products as a stable
# baseline. Live customer preferences can skew the real product mix. Each
# unlocked station contributes a lane, and auto-cooking employees staff lanes.
static func calculate_for_active_products(
	offline_seconds: int,
	products: Array[ProductData],
	automation_employee_count: int,
	production_speed_multiplier: float,
	arrival_interval: float,
	efficiency: float = DEFAULT_EFFICIENCY,
	station_speed_multipliers: Dictionary = {}
) -> Dictionary:
	if offline_seconds < 0 or automation_employee_count < 0:
		return _make_menu_result(ERR_INVALID_PARAMETER)
	if not is_finite(production_speed_multiplier) or production_speed_multiplier <= 0.0:
		return _make_menu_result(ERR_INVALID_PARAMETER)
	if not is_finite(arrival_interval) or arrival_interval < MIN_INTERVAL:
		return _make_menu_result(ERR_INVALID_PARAMETER)
	if not is_finite(efficiency) or efficiency < 0.0 or efficiency > 1.0:
		return _make_menu_result(ERR_INVALID_PARAMETER)

	var capped_seconds: int = mini(offline_seconds, MAX_OFFLINE_SECONDS)
	var result: Dictionary = _make_menu_result(OK)
	result["capped_seconds"] = capped_seconds
	result["effective_interval"] = arrival_interval
	result["automation_employee_count"] = automation_employee_count
	result["production_speed_multiplier"] = production_speed_multiplier

	if automation_employee_count <= 0 or products.is_empty() or capped_seconds <= 0:
		return result

	var validated_products: Array[ProductData] = []
	var registered_products: Dictionary = {}
	var station_workloads: Dictionary = {}
	var registered_stations: Dictionary = {}
	for product in products:
		if product == null or not product.is_valid():
			return _make_menu_result(ERR_INVALID_DATA)
		if registered_products.has(product.product_id):
			return _make_menu_result(ERR_INVALID_DATA)
		registered_products[product.product_id] = true
		var station_id: String = product.production_station_id
		if station_id.strip_edges().is_empty():
			return _make_menu_result(ERR_INVALID_DATA)
		var station_multiplier_value: Variant = station_speed_multipliers.get(
			station_id,
			production_speed_multiplier
		)
		if typeof(station_multiplier_value) not in [TYPE_INT, TYPE_FLOAT]:
			return _make_menu_result(ERR_INVALID_PARAMETER)
		var station_multiplier: float = float(station_multiplier_value)
		if not is_finite(station_multiplier) or station_multiplier <= 0.0:
			return _make_menu_result(ERR_INVALID_PARAMETER)
		var adjusted_duration: float = product.base_cooking_duration / station_multiplier
		if not is_finite(adjusted_duration) or adjusted_duration < MIN_INTERVAL:
			return _make_menu_result(ERR_INVALID_DATA)
		validated_products.append(product)
		registered_stations[station_id] = true
		station_workloads[station_id] = float(station_workloads.get(station_id, 0.0)) + adjusted_duration

	if validated_products.is_empty() or registered_stations.is_empty():
		return result

	var product_count: int = validated_products.size()
	var station_count: int = registered_stations.size()
	var staffed_station_count: int = mini(automation_employee_count, station_count)
	var staffing_ratio: float = float(staffed_station_count) / float(station_count)
	if staffing_ratio <= 0.0:
		return result

	# Workload is weighted by each product's equal selection probability. The
	# slowest station determines the restaurant-wide production bottleneck.
	var max_station_workload: float = 0.0
	for station_id in station_workloads.keys():
		var workload: float = float(station_workloads[station_id]) / float(product_count)
		max_station_workload = maxf(max_station_workload, workload)
	if max_station_workload <= 0.0 or not is_finite(max_station_workload):
		return _make_menu_result(ERR_INVALID_DATA)

	var production_interval: float = max_station_workload / staffing_ratio
	var effective_interval: float = maxf(arrival_interval, production_interval)
	if not is_finite(effective_interval) or effective_interval < MIN_INTERVAL:
		return _make_menu_result(ERR_INVALID_DATA)

	var expected_orders: float = float(capped_seconds) / effective_interval * efficiency
	if not is_finite(expected_orders) or expected_orders > float(MAX_SAFE_INTEGER):
		return _make_menu_result(ERR_INVALID_DATA)
	var completed_orders: int = floori(expected_orders)
	if completed_orders <= 0:
		result["active_product_count"] = product_count
		result["active_station_count"] = station_count
		result["staffed_station_count"] = staffed_station_count
		result["staffing_ratio"] = staffing_ratio
		result["effective_interval"] = effective_interval
		return result

	var gross_revenue: int = 0
	var ingredient_cost: int = 0
	var net_profit: int = 0
	var product_breakdown: Array[Dictionary] = []
	var base_orders_per_product: int = floori(float(completed_orders) / float(product_count))
	var remaining_orders: int = completed_orders % product_count
	for index in range(validated_products.size()):
		var product: ProductData = validated_products[index]
		var product_orders: int = base_orders_per_product
		if index < remaining_orders:
			product_orders += 1
		if product_orders <= 0:
			continue
		var ingredient_cost_per_order: int = product.get_ingredient_cost()
		if (
			product_orders > floori(float(MAX_SAFE_INTEGER) / float(product.sale_price))
			or (ingredient_cost_per_order > 0 and product_orders > floori(float(MAX_SAFE_INTEGER) / float(ingredient_cost_per_order)))
		):
			return _make_menu_result(ERR_INVALID_DATA)
		var product_gross: int = product_orders * product.sale_price
		var product_ingredients: int = product_orders * ingredient_cost_per_order
		if (
			product_gross > MAX_SAFE_INTEGER
			or product_ingredients > product_gross
			or gross_revenue > MAX_SAFE_INTEGER - product_gross
			or ingredient_cost > MAX_SAFE_INTEGER - product_ingredients
		):
			return _make_menu_result(ERR_INVALID_DATA)
		gross_revenue += product_gross
		ingredient_cost += product_ingredients
		product_breakdown.append({
			"product_id": product.product_id,
			"product_name": product.display_name,
			"production_station_id": product.production_station_id,
			"completed_orders": product_orders,
			"sale_price": product.sale_price,
			"ingredient_cost_per_order": ingredient_cost_per_order,
			"gross_revenue": product_gross,
			"ingredient_cost": product_ingredients,
			"net_profit": product_gross - product_ingredients
		})

	if ingredient_cost > gross_revenue:
		return _make_menu_result(ERR_INVALID_DATA)
	net_profit = gross_revenue - ingredient_cost
	if net_profit <= 0:
		return _make_menu_result(ERR_INVALID_DATA)

	result["completed_orders"] = completed_orders
	result["gross_revenue"] = gross_revenue
	result["ingredient_cost"] = ingredient_cost
	result["net_profit"] = net_profit
	result["earnings"] = net_profit
	result["active_product_count"] = product_count
	result["active_station_count"] = station_count
	result["staffed_station_count"] = staffed_station_count
	result["staffing_ratio"] = staffing_ratio
	result["effective_interval"] = effective_interval
	result["product_breakdown"] = product_breakdown
	return result


static func _make_menu_result(error: Error) -> Dictionary:
	return {
		"error": error,
		"capped_seconds": 0,
		"effective_interval": 0.0,
		"completed_orders": 0,
		"earnings": 0,
		"gross_revenue": 0,
		"ingredient_cost": 0,
		"net_profit": 0,
		"automation_employee_count": 0,
		"active_product_count": 0,
		"active_station_count": 0,
		"staffed_station_count": 0,
		"staffing_ratio": 0.0,
		"production_speed_multiplier": 1.0,
		"product_breakdown": []
	}


# Standard calculation result.
static func _make_result(
	error: Error,
	capped_seconds: int = 0,
	effective_interval: float = 0.0,
	completed_orders: int = 0,
	earnings: int = 0
) -> Dictionary:

	return {
		"error": error,
		"capped_seconds": capped_seconds,
		"effective_interval": effective_interval,
		"completed_orders": completed_orders,
		"earnings": earnings
	}
