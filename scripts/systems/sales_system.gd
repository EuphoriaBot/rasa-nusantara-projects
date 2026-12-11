extends RefCounted

const OrderStatus = preload("res://scripts/core/order_status.gd")

# Legacy compatibility for the existing single-product gameplay.
const ICED_TEA_PRICE: int = 5000
const MAX_CURRENCY_AMOUNT: int = 9007199254740991

# Runtime idempotency protection. Each product order is paid at most once
# during the current application process.
static var _processed_order_keys: Dictionary = {}


static func sell_iced_tea() -> void:
	GameState.add_money(ICED_TEA_PRICE)


# Validate a completed order before committing its sale.
static func can_sell_product_order(order: Dictionary) -> bool:
	if order.is_empty():
		return false

	var order_id: Variant = order.get("order_id")
	if typeof(order_id) != TYPE_INT or int(order_id) <= 0:
		return false

	var session_id: Variant = order.get("session_id")
	if typeof(session_id) != TYPE_STRING:
		return false
	if str(session_id).strip_edges().is_empty():
		return false

	var product_id: Variant = order.get("product_id")
	if typeof(product_id) != TYPE_STRING:
		return false
	if str(product_id).strip_edges().is_empty():
		return false

	var product_name: Variant = order.get("product_name")
	if typeof(product_name) != TYPE_STRING:
		return false
	if str(product_name).strip_edges().is_empty():
		return false

	var sale_price: Variant = order.get("sale_price")
	if typeof(sale_price) != TYPE_INT:
		return false
	if int(sale_price) <= 0 or int(sale_price) > MAX_CURRENCY_AMOUNT:
		return false

	var cooking_duration: Variant = order.get("cooking_duration")
	if typeof(cooking_duration) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	if not is_finite(float(cooking_duration)):
		return false
	if float(cooking_duration) <= 0.0:
		return false

	var station_id: Variant = order.get("production_station_id")
	if typeof(station_id) != TYPE_STRING:
		return false
	if str(station_id).strip_edges().is_empty():
		return false

	if str(order.get("status", "")) != OrderStatus.COMPLETED:
		return false

	var order_key: String = _get_order_key(order)
	return not _processed_order_keys.has(order_key)


# Returns the amount paid, or 0 when the order is invalid/already processed.
static func sell_product_order(order: Dictionary) -> int:
	if not can_sell_product_order(order):
		return 0

	var amount: int = int(order["sale_price"])
	var order_key: String = _get_order_key(order)

	# GameState.add_money ignores invalid/non-positive amounts. The order
	# has already been validated above, so this operation is safe to commit.
	GameState.add_money(amount)
	_processed_order_keys[order_key] = true

	return amount


static func _get_order_key(order: Dictionary) -> String:
	return "%s:%d" % [
		str(order.get("session_id", "")),
		int(order.get("order_id", 0))
	]
