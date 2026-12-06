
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
