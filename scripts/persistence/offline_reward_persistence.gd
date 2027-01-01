class_name OfflineRewardPersistence
extends RefCounted

const SAVE_KEY: String = "offline_reward"
const MAX_SAFE_INTEGER: int = OfflineRewardClaim.MAX_SAFE_INTEGER
const MAX_PRODUCT_BREAKDOWN_ITEMS: int = 100
const ACCOUNTING_MODE_LEGACY: String = "legacy_income"
const ACCOUNTING_MODE_OFFLINE_SALES: String = "offline_sales"


# Read and normalize persisted reward data.
static func read(snapshot: Dictionary) -> Dictionary:
	if not SaveData.is_valid(snapshot):
		return _read_error(ERR_INVALID_DATA)

	# Backward compatibility with older saves.
	if not snapshot.has(SAVE_KEY):
		return {
			"error": OK,
			"accounted_until_unix": 0,
			"pending": {}
		}

	var raw: Variant = snapshot[SAVE_KEY]
	if typeof(raw) != TYPE_DICTIONARY:
		return _read_error(ERR_INVALID_DATA)

	var section: Dictionary = raw
	var accounted_until: int = _safe_int(section.get("accounted_until_unix"))
	if accounted_until < 0:
		return _read_error(ERR_INVALID_DATA)

	var pending_raw: Variant = section.get("pending")
	if typeof(pending_raw) != TYPE_DICTIONARY:
		return _read_error(ERR_INVALID_DATA)

	var pending: Dictionary = pending_raw
	if not pending.is_empty():
		pending = _normalize_pending(pending, accounted_until)
		if pending.is_empty():
			return _read_error(ERR_INVALID_DATA)

	return {
		"error": OK,
		"accounted_until_unix": accounted_until,
		"pending": pending
	}


# Determine the earliest eligible offline timestamp.
# Returns -1 when the data is invalid.
static func get_baseline(
	snapshot: Dictionary,
	saved_timestamp: Variant
) -> int:
	var saved: int = _safe_int(saved_timestamp)
	if saved < 0:
		return -1
	var data: Dictionary = read(snapshot)
	if data["error"] != OK:
		return -1
	return maxi(saved, int(data["accounted_until_unix"]))


# Prepare a snapshot containing a pending reward.
# Does not write to disk or modify GameState.
static func stage_reward(
	snapshot: Dictionary,
	saved_timestamp: Variant,
	current_timestamp: Variant,
	estimate: Dictionary
) -> Dictionary:
	var data: Dictionary = read(snapshot)
	if data["error"] != OK:
		return _stage_error(data["error"])
	if not data["pending"].is_empty():
		return _stage_error(ERR_ALREADY_IN_USE)

	var baseline: int = get_baseline(snapshot, saved_timestamp)
	var current: int = _safe_int(current_timestamp)
	if baseline < 0 or current <= 0:
		return _stage_error(ERR_INVALID_PARAMETER)

	var duration: Dictionary = OfflineDurationValidator.calculate(baseline, current)
	if duration["error"] != OK:
		return _stage_error(int(duration["error"]))
	if estimate.get("error", FAILED) != OK:
		return _stage_error(ERR_INVALID_DATA)

	var earnings: int = _safe_int(estimate.get("earnings"))
	var orders: int = _safe_int(estimate.get("completed_orders"))
	var elapsed: int = _safe_int(estimate.get("elapsed_seconds"))
	var capped: int = _safe_int(estimate.get("capped_seconds"))
	if earnings < 0 or orders < 0:
		return _stage_error(ERR_INVALID_DATA)
	if elapsed != int(duration["elapsed_seconds"]):
		return _stage_error(ERR_INVALID_DATA)
	if capped != int(duration["capped_seconds"]):
		return _stage_error(ERR_INVALID_DATA)
	if (earnings == 0) != (orders == 0):
		return _stage_error(ERR_INVALID_DATA)
	if capped == 0 and earnings > 0:
		return _stage_error(ERR_INVALID_DATA)

	var accounting_mode: String = str(
		estimate.get("accounting_mode", ACCOUNTING_MODE_LEGACY)
	)
	if accounting_mode not in [ACCOUNTING_MODE_LEGACY, ACCOUNTING_MODE_OFFLINE_SALES]:
		return _stage_error(ERR_INVALID_DATA)

	var pending: Dictionary = {}
	if earnings > 0:
		pending = {
			"earnings": earnings,
			"completed_orders": orders,
			"elapsed_seconds": elapsed,
			"capped_seconds": capped,
			"from_unix": baseline,
			"to_unix": current,
			"accounting_mode": accounting_mode
		}
		if accounting_mode == ACCOUNTING_MODE_OFFLINE_SALES:
			var detail_error: String = _copy_and_validate_sales_details(
				estimate,
				pending
			)
			if not detail_error.is_empty():
				return _stage_error(ERR_INVALID_DATA)

	var candidate: Dictionary = snapshot.duplicate(true)
	if current < baseline:
		return {
			"error": OK,
			"snapshot": candidate
		}

	candidate[SAVE_KEY] = {
		"accounted_until_unix": current,
		"pending": pending
	}
	var validated: Dictionary = read(candidate)
	if validated["error"] != OK:
		return _stage_error(ERR_INVALID_DATA)
	return {
		"error": OK,
		"snapshot": candidate
	}


# Prepare the pending reward for an atomic claim.
# The original snapshot remains unchanged.
static func prepare_claim(snapshot: Dictionary) -> Dictionary:
	var data: Dictionary = read(snapshot)
	if data["error"] != OK:
		return _stage_error(int(data["error"]))
	var pending: Dictionary = data["pending"]
	if pending.is_empty():
		return _stage_error(ERR_UNAVAILABLE)

	var candidate: Dictionary = snapshot.duplicate(true)
	candidate[SAVE_KEY]["pending"] = {}
	if not SaveData.is_valid(candidate):
		return _stage_error(ERR_INVALID_DATA)
	return {
		"error": OK,
		"snapshot": candidate,
		"estimate": pending.duplicate(true)
	}


# Validate and normalize a persisted pending reward. Saves created before v26.3
# remain valid and are treated as legacy non-sale income on claim.
static func _normalize_pending(
	pending: Dictionary,
	accounted_until: int
) -> Dictionary:
	var normalized: Dictionary = {}
	for key in [
		"earnings",
		"completed_orders",
		"elapsed_seconds",
		"capped_seconds",
		"from_unix",
		"to_unix"
	]:
		var value: int = _safe_int(pending.get(key))
		if value < 0:
			return {}
		normalized[key] = value

	if normalized["earnings"] <= 0 or normalized["completed_orders"] <= 0:
		return {}
	if normalized["from_unix"] <= 0 or normalized["to_unix"] != accounted_until:
		return {}

	var duration: Dictionary = OfflineDurationValidator.calculate(
		normalized["from_unix"],
		normalized["to_unix"]
	)
	if duration["error"] != OK:
		return {}
	if normalized["elapsed_seconds"] != int(duration["elapsed_seconds"]):
		return {}
	if normalized["capped_seconds"] != int(duration["capped_seconds"]):
		return {}
	if normalized["capped_seconds"] <= 0:
		return {}

	var accounting_mode: String = str(
		pending.get("accounting_mode", ACCOUNTING_MODE_LEGACY)
	)
	if accounting_mode not in [ACCOUNTING_MODE_LEGACY, ACCOUNTING_MODE_OFFLINE_SALES]:
		return {}
	normalized["accounting_mode"] = accounting_mode

	if accounting_mode == ACCOUNTING_MODE_LEGACY:
		# Preserve the original interpretation of a previously staged reward.
		normalized["gross_revenue"] = normalized["earnings"]
		normalized["ingredient_cost"] = 0
		normalized["net_profit"] = normalized["earnings"]
		normalized["automation_employee_count"] = 0
		normalized["active_product_count"] = 0
		normalized["active_station_count"] = 0
		normalized["staffed_station_count"] = 0
		normalized["staffing_ratio"] = 0.0
		normalized["production_speed_multiplier"] = 1.0
		normalized["product_breakdown"] = []
	else:
		if not pending.has("gross_revenue"):
			return {}
		var sales_details: Dictionary = pending
		var gross: int = _safe_int(sales_details.get("gross_revenue"))
		var ingredients: int = _safe_int(sales_details.get("ingredient_cost"))
		var net: int = _safe_int(sales_details.get("net_profit"))
		var employee_count: int = _safe_int(sales_details.get("automation_employee_count"))
		var active_products: int = _safe_int(sales_details.get("active_product_count"))
		var active_stations: int = _safe_int(sales_details.get("active_station_count"))
		var staffed_stations: int = _safe_int(sales_details.get("staffed_station_count"))
		var multiplier: float = _safe_float(sales_details.get("production_speed_multiplier"))
		var staffing_ratio: float = _safe_float(sales_details.get("staffing_ratio"))
		if (
			gross <= 0 or ingredients < 0 or net <= 0
			or gross - ingredients != net or net != normalized["earnings"]
			or ingredients > gross
			or employee_count <= 0 or active_products <= 0
			or active_stations <= 0 or staffed_stations <= 0
			or staffed_stations > active_stations
			or not is_finite(multiplier) or multiplier <= 0.0 or multiplier > 100.0
			or not is_finite(staffing_ratio) or staffing_ratio <= 0.0 or staffing_ratio > 1.0
		):
			return {}
		var breakdown: Variant = sales_details.get("product_breakdown")
		if typeof(breakdown) != TYPE_ARRAY:
			return {}
		if not _is_valid_product_breakdown(
			breakdown,
			normalized["completed_orders"],
			gross,
			ingredients
		):
			return {}
		normalized["gross_revenue"] = gross
		normalized["ingredient_cost"] = ingredients
		normalized["net_profit"] = net
		normalized["automation_employee_count"] = employee_count
		normalized["active_product_count"] = active_products
		normalized["active_station_count"] = active_stations
		normalized["staffed_station_count"] = staffed_stations
		normalized["staffing_ratio"] = staffing_ratio
		normalized["production_speed_multiplier"] = multiplier
		# JSON may decode integral values inside dictionaries as floats.
		# The breakdown has been validated with _safe_int above; normalize its
		# numeric fields so OfflineRewardClaim receives canonical integers.
		var normalized_breakdown: Array[Dictionary] = []
		for item_value in breakdown:
			var item: Dictionary = item_value
			var normalized_item: Dictionary = item.duplicate(true)
			for field in [
				"completed_orders",
				"sale_price",
				"ingredient_cost_per_order",
				"gross_revenue",
				"ingredient_cost",
				"net_profit"
			]:
				normalized_item[field] = _safe_int(item.get(field))
			normalized_breakdown.append(normalized_item)
		normalized["product_breakdown"] = normalized_breakdown

	# Required by OfflineRewardClaim and the UI.
	normalized["error"] = OK
	return normalized


static func _copy_and_validate_sales_details(
	estimate: Dictionary,
	pending: Dictionary
) -> String:
	var gross: int = _safe_int(estimate.get("gross_revenue"))
	var ingredients: int = _safe_int(estimate.get("ingredient_cost"))
	var net: int = _safe_int(estimate.get("net_profit"))
	var employee_count: int = _safe_int(estimate.get("automation_employee_count"))
	var active_products: int = _safe_int(estimate.get("active_product_count"))
	var active_stations: int = _safe_int(estimate.get("active_station_count"))
	var staffed_stations: int = _safe_int(estimate.get("staffed_station_count"))
	var multiplier: float = _safe_float(estimate.get("production_speed_multiplier"))
	var staffing_ratio: float = _safe_float(estimate.get("staffing_ratio"))
	var breakdown: Variant = estimate.get("product_breakdown")
	if (
		gross <= 0 or ingredients < 0 or net <= 0
		or gross - ingredients != net or net != int(estimate.get("earnings", -1))
		or ingredients > gross
		or employee_count <= 0 or active_products <= 0
		or active_stations <= 0 or staffed_stations <= 0
		or staffed_stations > active_stations
		or not is_finite(multiplier) or multiplier <= 0.0 or multiplier > 100.0
		or not is_finite(staffing_ratio) or staffing_ratio <= 0.0 or staffing_ratio > 1.0
		or typeof(breakdown) != TYPE_ARRAY
	):
		return "Invalid offline sales details."
	if not _is_valid_product_breakdown(
		breakdown,
		int(estimate.get("completed_orders", 0)),
		gross,
		ingredients
	):
		return "Offline product breakdown does not match the summary."
	pending["gross_revenue"] = gross
	pending["ingredient_cost"] = ingredients
	pending["net_profit"] = net
	pending["automation_employee_count"] = employee_count
	pending["active_product_count"] = active_products
	pending["active_station_count"] = active_stations
	pending["staffed_station_count"] = staffed_stations
	pending["staffing_ratio"] = staffing_ratio
	pending["production_speed_multiplier"] = multiplier
	pending["product_breakdown"] = breakdown.duplicate(true)
	return ""


static func _is_valid_product_breakdown(
	value: Variant,
	expected_orders: int,
	expected_gross: int,
	expected_ingredients: int
) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	var breakdown: Array = value
	if breakdown.is_empty() or breakdown.size() > MAX_PRODUCT_BREAKDOWN_ITEMS:
		return false
	var registered_ids: Dictionary = {}
	var order_total: int = 0
	var gross_total: int = 0
	var ingredient_total: int = 0
	for item_value in breakdown:
		if typeof(item_value) != TYPE_DICTIONARY:
			return false
		var item: Dictionary = item_value
		var product_id_value: Variant = item.get("product_id")
		var product_name_value: Variant = item.get("product_name")
		if typeof(product_id_value) != TYPE_STRING or typeof(product_name_value) != TYPE_STRING:
			return false
		var product_id: String = str(product_id_value)
		var product_name: String = str(product_name_value)
		if product_id.strip_edges().is_empty() or product_id.length() > 64:
			return false
		if product_name.strip_edges().is_empty() or product_name.length() > 120:
			return false
		if registered_ids.has(product_id):
			return false
		registered_ids[product_id] = true
		if item.has("production_station_id"):
			var station_id_value: Variant = item.get("production_station_id")
			if (
				typeof(station_id_value) != TYPE_STRING
				or str(station_id_value) not in SaveData.PRODUCTION_STATION_UPGRADE_IDS
			):
				return false
		var orders: int = _safe_int(item.get("completed_orders"))
		var sale_price: int = _safe_int(item.get("sale_price"))
		var ingredient_per_order: int = _safe_int(item.get("ingredient_cost_per_order"))
		var gross: int = _safe_int(item.get("gross_revenue"))
		var ingredients: int = _safe_int(item.get("ingredient_cost"))
		var net: int = _safe_int(item.get("net_profit"))
		if (
			orders <= 0 or sale_price <= 0 or ingredient_per_order < 0
			or ingredient_per_order > sale_price
			or orders > floori(float(MAX_SAFE_INTEGER) / float(sale_price))
			or (ingredient_per_order > 0 and orders > floori(float(MAX_SAFE_INTEGER) / float(ingredient_per_order)))
		):
			return false
		if (
			gross != orders * sale_price
			or ingredients != orders * ingredient_per_order
			or net != gross - ingredients or net <= 0
		):
			return false
		if (
			order_total > MAX_SAFE_INTEGER - orders
			or gross_total > MAX_SAFE_INTEGER - gross
			or ingredient_total > MAX_SAFE_INTEGER - ingredients
		):
			return false
		order_total += orders
		gross_total += gross
		ingredient_total += ingredients
	return (
		order_total == expected_orders
		and gross_total == expected_gross
		and ingredient_total == expected_ingredients
	)


static func _safe_float(value: Variant) -> float:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return -1.0
	var number: float = float(value)
	if not is_finite(number):
		return -1.0
	return number


static func _safe_int(value: Variant) -> int:
	match typeof(value):
		TYPE_INT:
			var integer: int = int(value)
			if integer >= 0 and integer <= MAX_SAFE_INTEGER:
				return integer
		TYPE_FLOAT:
			var number: float = float(value)
			if (
				is_finite(number)
				and number >= 0.0
				and number <= float(MAX_SAFE_INTEGER)
				and number == floor(number)
			):
				return int(number)
	return -1


static func _read_error(error: int) -> Dictionary:
	return {
		"error": error,
		"accounted_until_unix": 0,
		"pending": {}
	}


static func _stage_error(error: int) -> Dictionary:
	return {
		"error": error,
		"snapshot": {}
	}


# Preserve offline reward data when capturing a new gameplay snapshot.
static func carry_forward(
	fresh_snapshot: Dictionary,
	committed_snapshot: Dictionary
) -> Dictionary:
	var saved_data: Dictionary = read(committed_snapshot)
	if saved_data["error"] != OK:
		return _stage_error(int(saved_data["error"]))
	if not SaveData.is_valid(fresh_snapshot):
		return _stage_error(ERR_INVALID_DATA)
	var candidate: Dictionary = fresh_snapshot.duplicate(true)
	candidate.erase(SAVE_KEY)
	if committed_snapshot.has(SAVE_KEY):
		candidate[SAVE_KEY] = committed_snapshot[SAVE_KEY].duplicate(true)
	var validated: Dictionary = read(candidate)
	if validated["error"] != OK:
		return _stage_error(ERR_INVALID_DATA)
	return {
		"error": OK,
		"snapshot": candidate
	}
