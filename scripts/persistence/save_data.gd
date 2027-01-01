class_name SaveData
extends RefCounted

# Save configuration.
const LEGACY_SCHEMA_VERSION: int = 1
const PREVIOUS_SCHEMA_VERSION: int = 2
const FURNITURE_INVENTORY_SCHEMA_VERSION: int = 3
const FURNITURE_PLACEMENT_SCHEMA_VERSION: int = 4
const PRODUCTION_STATION_SCHEMA_VERSION: int = 5
const EMPLOYEE_STATION_ASSIGNMENT_SCHEMA_VERSION: int = 6
const RESTAURANT_REPUTATION_SCHEMA_VERSION: int = 7
const RESTAURANT_EXPANSION_SCHEMA_VERSION: int = 8
const RESTAURANT_BUILDING_PLACEMENT_SCHEMA_VERSION: int = 9
const BUSINESS_PROGRESSION_V2_SCHEMA_VERSION: int = 10
const AUTOMATIC_RESTAURANT_EXPANSION_SCHEMA_VERSION: int = 11
const FINANCIAL_ACCOUNTING_SCHEMA_VERSION: int = 12
const FINANCIAL_ANALYTICS_SCHEMA_VERSION: int = 13
const INDIVIDUAL_PRODUCTION_UPGRADE_SCHEMA_VERSION: int = 14
const EMPLOYEE_DEVELOPMENT_SCHEMA_VERSION: int = 15
const SCHEMA_VERSION: int = EMPLOYEE_DEVELOPMENT_SCHEMA_VERSION
const MAX_BUSINESS_LEVEL: int = 50
const FIRST_AUTOMATIC_EXPANSION_LEVEL: int = 11

# Maximum safe integer for JSON serialization.
const MAX_SAFE_INTEGER: int = 9007199254740991
const MAX_PRODUCT_IDS: int = 10000
const MAX_FURNITURE_ITEMS: int = 10000
const MAX_FURNITURE_OWNED_COUNT: int = 1000
const MAX_FURNITURE_PLACEMENTS: int = 10000
const MAX_FURNITURE_GRID_COORDINATE: int = 100000
const MAX_STATION_IDS: int = 1000
const PRODUCTION_STATION_UPGRADE_IDS: Array[String] = [
	"drink_counter", "fryer", "stove", "boiling_pot", "grill"
]
const MAX_PRODUCTION_UPGRADE_LEVEL: int = 100
const MAX_EMPLOYEE_EXPERIENCE: int = 1000
const MAX_EMPLOYEE_PROCESSED_ORDER_KEYS: int = 100
const MAX_REPUTATION_RECENT_SCORES: int = 20
const MAX_REPUTATION_PROCESSED_ORDERS: int = 100
const MAX_FINANCIAL_PROCESSED_ORDER_KEYS: int = 100
const MAX_FINANCIAL_RECENT_TRANSACTIONS: int = 50
const MAX_RESTAURANT_EXPANSION_CHUNKS: int = 168
const MAX_RESTAURANT_BUILDING_PLACEMENTS: int = 2048
const MAX_EXPANSION_BUILDING_FOOTPRINT_CELLS: int = 196
const EXPANSION_CHUNK_DIMENSIONS_CELLS: Vector2i = Vector2i(16, 16)
const MAX_EXPANSION_CHUNK_COORDINATE: int = 1024
const EXPANSION_CORE_ORIGIN: Vector2i = Vector2i.ZERO
const EXPANSION_CORE_DIMENSIONS: Vector2i = Vector2i(4, 2)
const EXPANSION_SNAPSHOT_VERSION: int = 1
const SUPPORTED_EXPANSION_CHUNK_TYPES: Array[String] = [
	"dining_area", "kitchen", "regional_pavilion", "garden",
	"warehouse", "parking", "service_area", "decorative_area"
]
const SUPPORTED_EXPANSION_BUILDING_IDS: Array[String] = [
	"dining_hall",
	"kitchen_annex",
	"regional_pavilion",
	"tropical_garden",
	"storage_warehouse",
	"parking_lot",
	"service_building",
	"decorative_plaza"
]
const EXPANSION_BUILDING_LAND_TYPES: Dictionary = {
	"dining_hall": "dining_area",
	"kitchen_annex": "kitchen",
	"regional_pavilion": "regional_pavilion",
	"tropical_garden": "garden",
	"storage_warehouse": "warehouse",
	"parking_lot": "parking",
	"service_building": "service_area",
	"decorative_plaza": "decorative_area"
}


# Create a new game save structure.
static func create_default() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"saved_at_unix": 0,

		"economy": {
			"money": 0,
			"total_earnings": 0
		},

		# Financial accounting starts tracking from schema v12. Historical
		# lifetime earnings remain in economy.total_earnings and are not guessed
		# into gross revenue or expenses during migration.		
		"financial_accounting": _create_default_financial_accounting(),

		"business": {
			"level": 1,
			# Level 10 is the base restaurant property; automatic expansion starts at 11.
			"automatic_expansion_level": 10
		},

		"upgrades": {
			# Keep the original scalar as a compatibility mirror for old callers.
			# The v14 station map is authoritative for independent equipment levels.
			"production_equipment": 1,
			"production_stations": {
				"drink_counter": 1,
				"fryer": 1,
				"stove": 1,
				"boiling_pot": 1,
				"grill": 1
			}
		},

		"employees": {
			"hired_ids": [],
			"station_assignments": {},
			"employee_progress": {},
			"processed_order_keys": []
		},

		# Empty product arrays are intentional. Product systems
		# populate their starting products from the catalog.
		"products": {
			"unlocked_ids": [],
			"active_ids": []
		},

		# Furniture ownership and physical placement are persisted separately.
		"furniture": {
			"owned_counts": {},
			"placements": []
		},

		# Drink Counter is the only facility available from a new game.
		"stations": {
			"unlocked_ids": ["drink_counter"]
		},

		# Reputation is based on the most recent successful service reviews.
		# Derived score and tier are calculated by RestaurantReputationSystem.
		"restaurant_reputation": {
			"recent_scores": [],
			"total_reviews": 0,
			"processed_order_keys": []
		},

		# Purchased property chunks are persisted independently from the replaceable
		# Level 1-5 visual stage. A new property starts with its 4x2 core only.
		"restaurant_expansion": {
			"version": EXPANSION_SNAPSHOT_VERSION,
			"records": []
		},

		# Expansion buildings are purchased and placed only on owned chunks.
		"restaurant_expansion_buildings": {
			"version": 1,
			"records": []
		}
	}


# Public validation.
static func is_valid(data: Variant) -> bool:
	return validate(data).is_empty()


static func validate(data: Variant) -> String:
	if typeof(data) != TYPE_DICTIONARY:
		return "Save data must be a Dictionary."
	var snapshot: Dictionary = data
	var core_error: String = _validate_core(snapshot, SCHEMA_VERSION)
	if not core_error.is_empty():
		return core_error
	var existing_sections_error: String = _validate_existing_sections(snapshot)
	if not existing_sections_error.is_empty():
		return existing_sections_error
	return _validate_financial_accounting(snapshot.get("financial_accounting"))


static func _validate_pre_financial_accounting_snapshot(snapshot: Dictionary) -> String:
	var core_error: String = _validate_core(
		snapshot,
		AUTOMATIC_RESTAURANT_EXPANSION_SCHEMA_VERSION
	)
	if not core_error.is_empty():
		return core_error
	return _validate_existing_sections(snapshot)


static func _validate_existing_sections(snapshot: Dictionary) -> String:
	var products_error: String = _validate_products(snapshot.get("products"))
	if not products_error.is_empty():
		return products_error
	var furniture_error: String = _validate_furniture_inventory(snapshot.get("furniture"))
	if not furniture_error.is_empty():
		return furniture_error
	var stations_error: String = _validate_stations(snapshot.get("stations"))
	if not stations_error.is_empty():
		return stations_error
	var employee_assignments_error: String = _validate_employee_station_assignments(snapshot)
	if not employee_assignments_error.is_empty():
		return employee_assignments_error
	var reputation_error: String = _validate_restaurant_reputation(snapshot.get("restaurant_reputation"))
	if not reputation_error.is_empty():
		return reputation_error
	var expansion_error: String = _validate_restaurant_expansion(snapshot.get("restaurant_expansion"))
	if not expansion_error.is_empty():
		return expansion_error
	var expansion_buildings_error: String = _validate_restaurant_expansion_buildings(
		snapshot.get("restaurant_expansion_buildings"),
		snapshot.get("restaurant_expansion")
	)
	if not expansion_buildings_error.is_empty():
		return expansion_buildings_error
	return ""


static func _create_default_financial_accounting_v12() -> Dictionary:
	return {
		"gross_revenue": 0,
		"ingredient_expenses": 0,
		"other_income": 0,
		"other_expenses": 0,
		"completed_orders": 0,
		"processed_order_keys": []
	}


static func _create_default_financial_accounting() -> Dictionary:
	var accounting: Dictionary = _create_default_financial_accounting_v12()
	accounting["recent_transactions"] = []
	accounting["product_totals"] = {}
	return accounting


static func _validate_financial_accounting_v12(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "Missing or invalid financial accounting data."
	var accounting: Dictionary = value
	for field_name in [
		"gross_revenue",
		"ingredient_expenses",
		"other_income",
		"other_expenses",
		"completed_orders"
	]:
		if not _is_valid_integer(accounting.get(field_name), 0):
			return "Invalid financial accounting value: %s." % field_name
	var gross_revenue: int = int(accounting["gross_revenue"])
	var ingredient_expenses: int = int(accounting["ingredient_expenses"])
	var other_income: int = int(accounting["other_income"])
	var other_expenses: int = int(accounting["other_expenses"])
	if ingredient_expenses > gross_revenue:
		return "Ingredient expenses cannot exceed gross revenue."
	if gross_revenue > MAX_SAFE_INTEGER - other_income:
		return "Financial income total exceeds the safe integer limit."
	if ingredient_expenses > MAX_SAFE_INTEGER - other_expenses:
		return "Financial expense total exceeds the safe integer limit."
	var keys_value: Variant = accounting.get("processed_order_keys")
	if typeof(keys_value) != TYPE_ARRAY:
		return "Invalid financial processed order identities."
	var keys: Array = keys_value
	if keys.size() > MAX_FINANCIAL_PROCESSED_ORDER_KEYS:
		return "Too many financial processed order identities."
	var registered: Dictionary = {}
	for key_value in keys:
		if typeof(key_value) != TYPE_STRING:
			return "Invalid financial order identity type."
		var key: String = str(key_value)
		if key.strip_edges().is_empty() or key.length() > 320:
			return "Malformed financial order identity."
		if registered.has(key):
			return "Duplicate financial order identity."
		registered[key] = true
	return ""


static func _validate_financial_accounting(value: Variant) -> String:
	var base_error: String = _validate_financial_accounting_v12(value)
	if not base_error.is_empty():
		return base_error
	var accounting: Dictionary = value
	var transactions_value: Variant = accounting.get("recent_transactions")
	if typeof(transactions_value) != TYPE_ARRAY:
		return "Invalid recent financial transactions."
	var transactions: Array = transactions_value
	if transactions.size() > MAX_FINANCIAL_RECENT_TRANSACTIONS:
		return "Too many recent financial transactions."
	for transaction_value in transactions:
		if typeof(transaction_value) != TYPE_DICTIONARY:
			return "Invalid financial transaction record."
		var transaction: Dictionary = transaction_value
		var transaction_type: String = str(transaction.get("type", ""))
		if transaction_type not in ["sale", "other_income", "other_expense"]:
			return "Unsupported financial transaction type."
		var label_value: Variant = transaction.get("label")
		if typeof(label_value) != TYPE_STRING or str(label_value).strip_edges().is_empty() or str(label_value).length() > 120:
			return "Invalid financial transaction label."
		for amount_field in ["amount", "ingredient_cost", "timestamp"]:
			if not _is_valid_integer(transaction.get(amount_field), 0):
				return "Invalid financial transaction value: %s." % amount_field
		var amount: int = int(transaction["amount"])
		var ingredient_cost: int = int(transaction["ingredient_cost"])
		if amount <= 0 or ingredient_cost > amount:
			return "Financial transaction amounts are inconsistent."
		var cash_delta_value: Variant = transaction.get("cash_delta")
		# JSON parsing may represent integral numbers as floats. Accept only
		# exact integers in the safe range, matching the other save validators.
		if not is_valid_json_integer(
			cash_delta_value,
			-MAX_SAFE_INTEGER,
			MAX_SAFE_INTEGER
		):
			return "Invalid financial transaction cash delta."
		var cash_delta: int = int(cash_delta_value)
		if cash_delta < -MAX_SAFE_INTEGER or cash_delta > MAX_SAFE_INTEGER:
			return "Financial transaction cash delta exceeds the safe integer limit."
		var product_id_value: Variant = transaction.get("product_id", "")
		var order_key_value: Variant = transaction.get("order_key", "")
		if typeof(product_id_value) != TYPE_STRING or typeof(order_key_value) != TYPE_STRING:
			return "Invalid financial transaction identity."
		var product_id: String = str(product_id_value)
		var order_key: String = str(order_key_value)
		match transaction_type:
			"sale":
				if product_id.strip_edges().is_empty() or product_id.length() > 64:
					return "Sale transaction requires a valid product ID."
				if order_key.strip_edges().is_empty() or order_key.length() > 320:
					return "Sale transaction requires an order identity."
				if cash_delta != amount - ingredient_cost:
					return "Sale cash delta does not match net proceeds."
			"other_income":
				if not product_id.is_empty() or not order_key.is_empty() or ingredient_cost != 0 or cash_delta != amount:
					return "Other income transaction fields are inconsistent."
			"other_expense":
				if not product_id.is_empty() or not order_key.is_empty() or ingredient_cost != 0 or cash_delta != -amount:
					return "Other expense transaction fields are inconsistent."
	var product_totals_value: Variant = accounting.get("product_totals")
	if typeof(product_totals_value) != TYPE_DICTIONARY:
		return "Invalid financial product totals."
	var product_totals: Dictionary = product_totals_value
	if product_totals.size() > MAX_PRODUCT_IDS:
		return "Too many financial product totals."
	for product_total_id_value in product_totals.keys():
		if typeof(product_total_id_value) != TYPE_STRING:
			return "Invalid financial product total ID."
		var product_total_id: String = str(product_total_id_value)
		if product_total_id.strip_edges().is_empty() or product_total_id.length() > 64:
			return "Malformed financial product total ID."
		var total_value: Variant = product_totals[product_total_id_value]
		if typeof(total_value) != TYPE_DICTIONARY:
			return "Invalid financial product total record."
		var total: Dictionary = total_value
		var product_name_value: Variant = total.get("product_name")
		if typeof(product_name_value) != TYPE_STRING or str(product_name_value).strip_edges().is_empty() or str(product_name_value).length() > 120:
			return "Invalid financial product name."
		for amount_field in ["completed_orders", "gross_revenue", "ingredient_expenses"]:
			if not _is_valid_integer(total.get(amount_field), 0):
				return "Invalid financial product total: %s." % amount_field
		if int(total["completed_orders"]) <= 0 or int(total["gross_revenue"]) <= 0:
			return "Financial product totals must contain completed sales."
		if int(total["ingredient_expenses"]) > int(total["gross_revenue"]):
			return "Product ingredient costs cannot exceed gross revenue."
	return ""


# Migrate supported historical saves to the current schema.
# Migration returns a new snapshot and never mutates the input.
static func migrate(data: Variant) -> Dictionary:
	if typeof(data) != TYPE_DICTIONARY:
		return _migration_result(
			ERR_INVALID_DATA,
			{},
			"Save data must be a Dictionary.",
			false
		)

	var snapshot: Dictionary = data.duplicate(true)
	var version: Variant = snapshot.get("schema_version")
	if not _is_valid_integer(version, 1):
		return _migration_result(
			ERR_INVALID_DATA,
			{},
			"Invalid schema version.",
			false
		)

	var numeric_version: int = int(version)
	var original_version: int = numeric_version

	if numeric_version == SCHEMA_VERSION:
		var current_error: String = validate(snapshot)
		if not current_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, current_error, false)
		return _migration_result(OK, snapshot, "Save data is already current.", false)

	if numeric_version > SCHEMA_VERSION:
		return _migration_result(
			ERR_FILE_UNRECOGNIZED,
			{},
			"Unsupported schema version.",
			false
		)

	# Version 1 -> 2: add product progression.
	if numeric_version == LEGACY_SCHEMA_VERSION:
		var legacy_error: String = _validate_core(snapshot, LEGACY_SCHEMA_VERSION)
		if not legacy_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, legacy_error, false)

		if not snapshot.has("products"):
			snapshot["products"] = {
				"unlocked_ids": [],
				"active_ids": []
			}
		elif typeof(snapshot["products"]) != TYPE_DICTIONARY:
			return _migration_result(
				ERR_INVALID_DATA, {}, "Invalid legacy product extension.", false
			)
		else:
			var legacy_products: Dictionary = snapshot["products"]
			legacy_products["unlocked_ids"] = legacy_products.get("unlocked_ids", [])
			legacy_products["active_ids"] = legacy_products.get("active_ids", [])
			snapshot["products"] = legacy_products

		var legacy_products_error: String = _validate_products(snapshot.get("products"))
		if not legacy_products_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, legacy_products_error, false)
		snapshot["schema_version"] = PREVIOUS_SCHEMA_VERSION
		numeric_version = PREVIOUS_SCHEMA_VERSION

	# Version 2 -> 3: add furniture ownership.
	if numeric_version == PREVIOUS_SCHEMA_VERSION:
		var previous_core_error: String = _validate_core(snapshot, PREVIOUS_SCHEMA_VERSION)
		if not previous_core_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, previous_core_error, false)
		var previous_products_error: String = _validate_products(snapshot.get("products"))
		if not previous_products_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, previous_products_error, false)

		if not snapshot.has("furniture"):
			snapshot["furniture"] = {"owned_counts": {}}
		elif typeof(snapshot["furniture"]) != TYPE_DICTIONARY:
			return _migration_result(
				ERR_INVALID_DATA, {}, "Invalid legacy furniture extension.", false
			)
		else:
			var legacy_furniture: Dictionary = snapshot["furniture"]
			legacy_furniture["owned_counts"] = legacy_furniture.get("owned_counts", {})
			snapshot["furniture"] = legacy_furniture

		var ownership_error: String = _validate_furniture_ownership(
			snapshot["furniture"].get("owned_counts")
		)
		if not ownership_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, ownership_error, false)
		snapshot["schema_version"] = FURNITURE_INVENTORY_SCHEMA_VERSION
		numeric_version = FURNITURE_INVENTORY_SCHEMA_VERSION

	# Version 3 -> 4: add physical furniture placements.
	if numeric_version == FURNITURE_INVENTORY_SCHEMA_VERSION:
		var v3_core_error: String = _validate_core(
			snapshot,
			FURNITURE_INVENTORY_SCHEMA_VERSION
		)
		if not v3_core_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v3_core_error, false)
		var v3_products_error: String = _validate_products(snapshot.get("products"))
		if not v3_products_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v3_products_error, false)
		if typeof(snapshot.get("furniture")) != TYPE_DICTIONARY:
			return _migration_result(
				ERR_INVALID_DATA, {}, "Missing or invalid furniture progression.", false
			)
		var v3_furniture: Dictionary = snapshot["furniture"]
		var v3_ownership_error: String = _validate_furniture_ownership(
			v3_furniture.get("owned_counts")
		)
		if not v3_ownership_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v3_ownership_error, false)
		if not v3_furniture.has("placements"):
			v3_furniture["placements"] = []
		elif typeof(v3_furniture["placements"]) != TYPE_ARRAY:
			return _migration_result(
				ERR_INVALID_DATA, {}, "Invalid legacy furniture placement list.", false
			)
		snapshot["furniture"] = v3_furniture
		snapshot["schema_version"] = FURNITURE_PLACEMENT_SCHEMA_VERSION
		numeric_version = FURNITURE_PLACEMENT_SCHEMA_VERSION

	# Version 4 -> 5: add purchased production-station ownership.
	# Historical saves retain the original Drink Counter as their only
	# guaranteed station; later facilities must be purchased explicitly.
	if numeric_version == FURNITURE_PLACEMENT_SCHEMA_VERSION:
		var v4_core_error: String = _validate_core(
			snapshot,
			FURNITURE_PLACEMENT_SCHEMA_VERSION
		)
		if not v4_core_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v4_core_error, false)
		var v4_products_error: String = _validate_products(snapshot.get("products"))
		if not v4_products_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v4_products_error, false)
		var v4_furniture_error: String = _validate_furniture_inventory(
			snapshot.get("furniture")
		)
		if not v4_furniture_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v4_furniture_error, false)

		if not snapshot.has("stations"):
			snapshot["stations"] = {"unlocked_ids": ["drink_counter"]}
		elif typeof(snapshot["stations"]) != TYPE_DICTIONARY:
			return _migration_result(
				ERR_INVALID_DATA, {}, "Invalid legacy station progression.", false
			)
		else:
			var legacy_stations: Dictionary = snapshot["stations"]
			legacy_stations["unlocked_ids"] = legacy_stations.get(
				"unlocked_ids",
				["drink_counter"]
			)
			snapshot["stations"] = legacy_stations

		snapshot["schema_version"] = PRODUCTION_STATION_SCHEMA_VERSION
		numeric_version = PRODUCTION_STATION_SCHEMA_VERSION

	# Version 5 -> 6: persist employee-to-station assignments. Existing saves
	# start with an empty map and EmployeeSystem restores the configured default.
	if numeric_version == PRODUCTION_STATION_SCHEMA_VERSION:
		var v5_core_error: String = _validate_core(
			snapshot,
			PRODUCTION_STATION_SCHEMA_VERSION
		)
		if not v5_core_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v5_core_error, false)
		var v5_products_error: String = _validate_products(snapshot.get("products"))
		if not v5_products_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v5_products_error, false)
		var v5_furniture_error: String = _validate_furniture_inventory(
			snapshot.get("furniture")
		)
		if not v5_furniture_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v5_furniture_error, false)
		var v5_stations_error: String = _validate_stations(snapshot.get("stations"))
		if not v5_stations_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v5_stations_error, false)

		var employee_data: Dictionary = snapshot["employees"]
		if not employee_data.has("station_assignments"):
			employee_data["station_assignments"] = {}
		elif typeof(employee_data["station_assignments"]) != TYPE_DICTIONARY:
			return _migration_result(
				ERR_INVALID_DATA, {}, "Invalid legacy employee station assignments.", false
			)
		snapshot["employees"] = employee_data
		snapshot["schema_version"] = EMPLOYEE_STATION_ASSIGNMENT_SCHEMA_VERSION
		numeric_version = EMPLOYEE_STATION_ASSIGNMENT_SCHEMA_VERSION

	# Version 6 -> 7: add persistent rolling restaurant reputation. The new
	# section starts unrated for legacy saves; existing progression is untouched.
	if numeric_version == EMPLOYEE_STATION_ASSIGNMENT_SCHEMA_VERSION:
		var v6_core_error: String = _validate_core(
			snapshot,
			EMPLOYEE_STATION_ASSIGNMENT_SCHEMA_VERSION
		)
		if not v6_core_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v6_core_error, false)
		var v6_products_error: String = _validate_products(snapshot.get("products"))
		if not v6_products_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v6_products_error, false)
		var v6_furniture_error: String = _validate_furniture_inventory(
			snapshot.get("furniture")
		)
		if not v6_furniture_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v6_furniture_error, false)
		var v6_stations_error: String = _validate_stations(snapshot.get("stations"))
		if not v6_stations_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v6_stations_error, false)
		var v6_assignments_error: String = _validate_employee_station_assignments(snapshot)
		if not v6_assignments_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v6_assignments_error, false)

		if not snapshot.has("restaurant_reputation"):
			snapshot["restaurant_reputation"] = _create_default_restaurant_reputation()
		else:
			var existing_reputation_error: String = _validate_restaurant_reputation(
				snapshot["restaurant_reputation"]
			)
			if not existing_reputation_error.is_empty():
				return _migration_result(
					ERR_INVALID_DATA, {}, existing_reputation_error, false
				)

		snapshot["schema_version"] = RESTAURANT_REPUTATION_SCHEMA_VERSION
		numeric_version = RESTAURANT_REPUTATION_SCHEMA_VERSION

	# Version 7 -> 8: add persistent ownership for purchased property chunks.
	# Existing properties keep their original 4x2 core and receive no free land.
	if numeric_version == RESTAURANT_REPUTATION_SCHEMA_VERSION:
		var v7_core_error: String = _validate_core(
			snapshot,
			RESTAURANT_REPUTATION_SCHEMA_VERSION
		)
		if not v7_core_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v7_core_error, false)
		var v7_products_error: String = _validate_products(snapshot.get("products"))
		if not v7_products_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v7_products_error, false)
		var v7_furniture_error: String = _validate_furniture_inventory(snapshot.get("furniture"))
		if not v7_furniture_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v7_furniture_error, false)
		var v7_stations_error: String = _validate_stations(snapshot.get("stations"))
		if not v7_stations_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v7_stations_error, false)
		var v7_assignments_error: String = _validate_employee_station_assignments(snapshot)
		if not v7_assignments_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v7_assignments_error, false)
		var v7_reputation_error: String = _validate_restaurant_reputation(
			snapshot.get("restaurant_reputation")
		)
		if not v7_reputation_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v7_reputation_error, false)

		if not snapshot.has("restaurant_expansion"):
			snapshot["restaurant_expansion"] = _create_default_restaurant_expansion()
		else:
			var existing_expansion_error: String = _validate_restaurant_expansion(
				snapshot["restaurant_expansion"]
			)
			if not existing_expansion_error.is_empty():
				return _migration_result(
					ERR_INVALID_DATA, {}, existing_expansion_error, false
				)
		snapshot["schema_version"] = RESTAURANT_EXPANSION_SCHEMA_VERSION
		numeric_version = RESTAURANT_EXPANSION_SCHEMA_VERSION

	# Version 8 -> 9: add permanent expansion building placements. Existing
	# properties retain every purchased land chunk and start with no buildings.
	if numeric_version == RESTAURANT_EXPANSION_SCHEMA_VERSION:
		var v8_core_error: String = _validate_core(
			snapshot,
			RESTAURANT_EXPANSION_SCHEMA_VERSION
		)
		if not v8_core_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v8_core_error, false)
		var v8_expansion_error: String = _validate_restaurant_expansion(
			snapshot.get("restaurant_expansion")
		)
		if not v8_expansion_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v8_expansion_error, false)

		if not snapshot.has("restaurant_expansion_buildings"):
			snapshot["restaurant_expansion_buildings"] = _create_default_restaurant_expansion_buildings()
		else:
			var existing_buildings_error: String = _validate_restaurant_expansion_buildings(
				snapshot["restaurant_expansion_buildings"],
				snapshot.get("restaurant_expansion")
			)
			if not existing_buildings_error.is_empty():
				return _migration_result(
					ERR_INVALID_DATA, {}, existing_buildings_error, false
				)
		snapshot["schema_version"] = RESTAURANT_BUILDING_PLACEMENT_SCHEMA_VERSION
		numeric_version = RESTAURANT_BUILDING_PLACEMENT_SCHEMA_VERSION

	# Version 9 -> 10: migrate the former five-stage progression into the new
	# ten-stage transformation curve. Keep all economy, unlock, furniture,
	# station, reputation, land, and building records unchanged.
	if numeric_version == RESTAURANT_BUILDING_PLACEMENT_SCHEMA_VERSION:
		var v9_core_error: String = _validate_core(
			snapshot,
			RESTAURANT_BUILDING_PLACEMENT_SCHEMA_VERSION
		)
		if not v9_core_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v9_core_error, false)
		var v9_products_error: String = _validate_products(snapshot.get("products"))
		if not v9_products_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v9_products_error, false)
		var v9_furniture_error: String = _validate_furniture_inventory(snapshot.get("furniture"))
		if not v9_furniture_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v9_furniture_error, false)
		var v9_stations_error: String = _validate_stations(snapshot.get("stations"))
		if not v9_stations_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v9_stations_error, false)
		var v9_assignments_error: String = _validate_employee_station_assignments(snapshot)
		if not v9_assignments_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v9_assignments_error, false)
		var v9_reputation_error: String = _validate_restaurant_reputation(snapshot.get("restaurant_reputation"))
		if not v9_reputation_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v9_reputation_error, false)
		var v9_expansion_error: String = _validate_restaurant_expansion(snapshot.get("restaurant_expansion"))
		if not v9_expansion_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v9_expansion_error, false)
		var v9_buildings_error: String = _validate_restaurant_expansion_buildings(
			snapshot.get("restaurant_expansion_buildings"),
			snapshot.get("restaurant_expansion")
		)
		if not v9_buildings_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v9_buildings_error, false)

		var business_data: Dictionary = snapshot.get("business", {})
		var old_level: int = int(business_data.get("level", 0))
		var migrated_level: int = _map_legacy_business_level(old_level)
		if migrated_level < 1:
			return _migration_result(
				ERR_INVALID_DATA, {}, "Unsupported legacy business level for progression v2.", false
			)
		business_data["level"] = migrated_level
		snapshot["business"] = business_data
		snapshot["schema_version"] = BUSINESS_PROGRESSION_V2_SCHEMA_VERSION
		numeric_version = BUSINESS_PROGRESSION_V2_SCHEMA_VERSION

	# Version 10 -> 11: expand business progression to Level 50 and introduce
	# an automatic-expansion watermark. Existing land/building records remain intact.
	if numeric_version == BUSINESS_PROGRESSION_V2_SCHEMA_VERSION:
		var v10_snapshot: Dictionary = snapshot.duplicate(true)
		var v10_business: Dictionary = v10_snapshot.get("business", {})
		# No automatic areas existed before v11, so the baseline is Level 10.
		v10_business["automatic_expansion_level"] = 10
		v10_snapshot["business"] = v10_business
		v10_snapshot["schema_version"] = AUTOMATIC_RESTAURANT_EXPANSION_SCHEMA_VERSION
		var v10_upgrade_error: String = _validate_pre_financial_accounting_snapshot(v10_snapshot)
		if not v10_upgrade_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v10_upgrade_error, false)
		snapshot = v10_snapshot
		numeric_version = AUTOMATIC_RESTAURANT_EXPANSION_SCHEMA_VERSION


	# Version 11 -> 12: add financial accounting without guessing historical
	# ingredient costs or reclassifying old lifetime earnings.
	if numeric_version == AUTOMATIC_RESTAURANT_EXPANSION_SCHEMA_VERSION:
		var v11_validation_error: String = _validate_pre_financial_accounting_snapshot(snapshot)
		if not v11_validation_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v11_validation_error, false)
		var v11_snapshot: Dictionary = snapshot.duplicate(true)
		v11_snapshot["financial_accounting"] = _create_default_financial_accounting_v12()
		v11_snapshot["schema_version"] = FINANCIAL_ACCOUNTING_SCHEMA_VERSION
		snapshot = v11_snapshot
		numeric_version = FINANCIAL_ACCOUNTING_SCHEMA_VERSION

	# Version 12 -> 13: persist a bounded transaction history and cumulative
	# per-product totals for the new financial analytics dashboard. Historical
	# transactions cannot be reconstructed, so these start empty while all
	# existing lifetime accounting aggregates remain untouched.
	if numeric_version == FINANCIAL_ACCOUNTING_SCHEMA_VERSION:
		var v12_core_error: String = _validate_core(snapshot, FINANCIAL_ACCOUNTING_SCHEMA_VERSION)
		if not v12_core_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v12_core_error, false)
		var v12_sections_error: String = _validate_existing_sections(snapshot)
		if not v12_sections_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v12_sections_error, false)
		var v12_accounting_error: String = _validate_financial_accounting_v12(
			snapshot.get("financial_accounting")
		)
		if not v12_accounting_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v12_accounting_error, false)
		var v12_snapshot: Dictionary = snapshot.duplicate(true)
		var v12_accounting: Dictionary = v12_snapshot["financial_accounting"]
		v12_accounting["recent_transactions"] = []
		v12_accounting["product_totals"] = {}
		v12_snapshot["financial_accounting"] = v12_accounting
		v12_snapshot["schema_version"] = FINANCIAL_ANALYTICS_SCHEMA_VERSION
		snapshot = v12_snapshot
		numeric_version = FINANCIAL_ANALYTICS_SCHEMA_VERSION

	# Version 13 -> 14: replace the shared equipment level with independent
	# station levels. Every station inherits the old global level so existing
	# players retain exactly the production speed they had before this update.
	if numeric_version == FINANCIAL_ANALYTICS_SCHEMA_VERSION:
		var v13_core_error: String = _validate_core(
			snapshot,
			FINANCIAL_ANALYTICS_SCHEMA_VERSION
		)
		if not v13_core_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v13_core_error, false)
		var v13_sections_error: String = _validate_existing_sections(snapshot)
		if not v13_sections_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v13_sections_error, false)
		var v13_accounting_error: String = _validate_financial_accounting(
			snapshot.get("financial_accounting")
		)
		if not v13_accounting_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v13_accounting_error, false)
		var v13_upgrades: Dictionary = snapshot.get("upgrades", {})
		var legacy_equipment_level: int = int(
			v13_upgrades.get("production_equipment", 1)
		)
		if legacy_equipment_level < 1 or legacy_equipment_level > MAX_PRODUCTION_UPGRADE_LEVEL:
			return _migration_result(
				ERR_INVALID_DATA, {}, "Invalid legacy production equipment level.", false
			)
		var v14_snapshot: Dictionary = snapshot.duplicate(true)
		var v14_upgrades: Dictionary = v14_snapshot.get("upgrades", {}).duplicate(true)
		var migrated_station_levels: Dictionary = {}
		for station_id in PRODUCTION_STATION_UPGRADE_IDS:
			migrated_station_levels[station_id] = legacy_equipment_level
		v14_upgrades["production_stations"] = migrated_station_levels
		v14_snapshot["upgrades"] = v14_upgrades
		v14_snapshot["schema_version"] = INDIVIDUAL_PRODUCTION_UPGRADE_SCHEMA_VERSION
		snapshot = v14_snapshot
		numeric_version = INDIVIDUAL_PRODUCTION_UPGRADE_SCHEMA_VERSION

	# Version 14 -> 15: add employee experience records and bounded order
	# identities. Existing hired staff start at Level 1 without losing roster
	# assignments or any other progression.
	if numeric_version == INDIVIDUAL_PRODUCTION_UPGRADE_SCHEMA_VERSION:
		var v14_core_error: String = _validate_core(
			snapshot,
			INDIVIDUAL_PRODUCTION_UPGRADE_SCHEMA_VERSION
		)
		if not v14_core_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v14_core_error, false)
		var v14_sections_error: String = _validate_existing_sections(snapshot)
		if not v14_sections_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v14_sections_error, false)
		var v14_accounting_error: String = _validate_financial_accounting(
			snapshot.get("financial_accounting")
		)
		if not v14_accounting_error.is_empty():
			return _migration_result(ERR_INVALID_DATA, {}, v14_accounting_error, false)
		var v15_snapshot: Dictionary = snapshot.duplicate(true)
		var v15_employees: Dictionary = v15_snapshot.get("employees", {}).duplicate(true)
		var migrated_employee_progress: Dictionary = {}
		for employee_id_variant in v15_employees.get("hired_ids", []):
			migrated_employee_progress[str(employee_id_variant)] = {
				"total_experience": 0
			}
		v15_employees["employee_progress"] = migrated_employee_progress
		v15_employees["processed_order_keys"] = []
		v15_snapshot["employees"] = v15_employees
		v15_snapshot["schema_version"] = EMPLOYEE_DEVELOPMENT_SCHEMA_VERSION
		snapshot = v15_snapshot
		numeric_version = EMPLOYEE_DEVELOPMENT_SCHEMA_VERSION

	var migrated_error: String = validate(snapshot)
	if not migrated_error.is_empty():
		return _migration_result(ERR_INVALID_DATA, {}, migrated_error, false)
	return _migration_result(
		OK,
		snapshot,
		"Save data migrated from version %d to version %d." % [
			original_version,
			SCHEMA_VERSION
		],
		true
	)


static func _map_legacy_business_level(old_level: int) -> int:
	match old_level:
		1:
			return 1
		2:
			return 5
		3:
			return 7
		4:
			return 8
		5:
			return 10
	return -1


static func _validate_core(
	snapshot: Dictionary,
	expected_version: int
) -> String:
	var version: Variant = snapshot.get("schema_version")
	if not _is_valid_integer(version, 1):
		return "Invalid schema version."
	if int(version) != expected_version:
		return "Unsupported schema version."

	if not _is_valid_integer(snapshot.get("saved_at_unix"), 0):
		return "Invalid save timestamp."

	var economy: Variant = snapshot.get("economy")
	if typeof(economy) != TYPE_DICTIONARY:
		return "Missing or invalid economy data."
	if not _is_valid_integer(economy.get("money"), 0):
		return "Invalid money value."
	if not _is_valid_integer(economy.get("total_earnings"), 0):
		return "Invalid total earnings."

	var business: Variant = snapshot.get("business")
	if typeof(business) != TYPE_DICTIONARY:
		return "Missing or invalid business data."
	var maximum_business_level: int = (
		MAX_BUSINESS_LEVEL
		if expected_version >= AUTOMATIC_RESTAURANT_EXPANSION_SCHEMA_VERSION
		else (10 if expected_version >= BUSINESS_PROGRESSION_V2_SCHEMA_VERSION else 5)
	)
	if not is_valid_json_integer(business.get("level"), 1, maximum_business_level):
		return "Invalid business level."
	if expected_version >= AUTOMATIC_RESTAURANT_EXPANSION_SCHEMA_VERSION:
		if not is_valid_json_integer(
			business.get("automatic_expansion_level"),
			10,
			MAX_BUSINESS_LEVEL
		):
			return "Invalid automatic restaurant expansion level."

	var upgrades: Variant = snapshot.get("upgrades")
	if typeof(upgrades) != TYPE_DICTIONARY:
		return "Missing or invalid upgrade data."
	if not is_valid_json_integer(
		upgrades.get("production_equipment"),
		1,
		MAX_PRODUCTION_UPGRADE_LEVEL
	):
		return "Invalid production equipment level."
	if expected_version >= INDIVIDUAL_PRODUCTION_UPGRADE_SCHEMA_VERSION:
		var station_upgrade_error: String = _validate_production_station_upgrades(
			upgrades.get("production_stations")
		)
		if not station_upgrade_error.is_empty():
			return station_upgrade_error

	var employees: Variant = snapshot.get("employees")
	if typeof(employees) != TYPE_DICTIONARY:
		return "Missing or invalid employee data."
	var hired_ids: Variant = employees.get("hired_ids")
	if typeof(hired_ids) != TYPE_ARRAY:
		return "Invalid hired employee list."

	var registered_ids: Dictionary = {}
	for employee_id in hired_ids:
		if typeof(employee_id) != TYPE_STRING:
			return "Invalid employee ID type."
		var id: String = employee_id
		if id.strip_edges().is_empty():
			return "Employee ID cannot be empty."
		if registered_ids.has(id):
			return "Duplicate employee ID."
		registered_ids[id] = true

	if expected_version >= EMPLOYEE_DEVELOPMENT_SCHEMA_VERSION:
		var employee_development_error: String = _validate_employee_development(
			employees,
			registered_ids
		)
		if not employee_development_error.is_empty():
			return employee_development_error

	return ""


static func _validate_employee_development(
	employees: Dictionary,
	hired_lookup: Dictionary
) -> String:
	var progress_value: Variant = employees.get("employee_progress")
	if typeof(progress_value) != TYPE_DICTIONARY:
		return "Missing or invalid employee development data."
	var progress_map: Dictionary = progress_value
	if progress_map.size() != hired_lookup.size():
		return "Employee development data must match the hired roster."
	for employee_id_variant in progress_map.keys():
		if typeof(employee_id_variant) != TYPE_STRING:
			return "Invalid employee development ID type."
		var employee_id: String = str(employee_id_variant)
		if not hired_lookup.has(employee_id):
			return "Employee development references an unknown or unhired employee."
		var progress_value_for_employee: Variant = progress_map[employee_id_variant]
		if typeof(progress_value_for_employee) != TYPE_DICTIONARY:
			return "Invalid employee development record."
		var progress: Dictionary = progress_value_for_employee
		if not is_valid_json_integer(
			progress.get("total_experience"),
			0,
			MAX_EMPLOYEE_EXPERIENCE
		):
			return "Invalid employee experience value."
	var processed_value: Variant = employees.get("processed_order_keys")
	if typeof(processed_value) != TYPE_ARRAY:
		return "Invalid employee processed order identities."
	var processed_keys: Array = processed_value
	if processed_keys.size() > MAX_EMPLOYEE_PROCESSED_ORDER_KEYS:
		return "Too many employee processed order identities."
	var processed_lookup: Dictionary = {}
	for key_value in processed_keys:
		if typeof(key_value) != TYPE_STRING:
			return "Invalid employee processed order identity type."
		var order_key: String = str(key_value)
		if order_key.strip_edges().is_empty() or order_key.length() > 320:
			return "Malformed employee processed order identity."
		if processed_lookup.has(order_key):
			return "Duplicate employee processed order identity."
		processed_lookup[order_key] = true
	return ""


static func _validate_production_station_upgrades(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "Missing or invalid production station upgrade levels."
	var levels: Dictionary = value
	if levels.size() != PRODUCTION_STATION_UPGRADE_IDS.size():
		return "Production station upgrade map must contain every configured station."
	for station_id in PRODUCTION_STATION_UPGRADE_IDS:
		if not levels.has(station_id):
			return "Missing production station upgrade level: %s." % station_id
		if not is_valid_json_integer(
			levels.get(station_id),
			1,
			MAX_PRODUCTION_UPGRADE_LEVEL
		):
			return "Invalid production station upgrade level: %s." % station_id
	for station_id_variant in levels.keys():
		if typeof(station_id_variant) != TYPE_STRING:
			return "Invalid production station upgrade ID type."
		if str(station_id_variant) not in PRODUCTION_STATION_UPGRADE_IDS:
			return "Unknown production station upgrade ID: %s." % str(station_id_variant)
	return ""


static func _validate_products(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "Missing or invalid product progression."

	var products: Dictionary = value
	var unlocked_error: String = _validate_id_array(
		products.get("unlocked_ids"),
		"unlocked product list"
	)
	if not unlocked_error.is_empty():
		return unlocked_error

	var active_error: String = _validate_id_array(
		products.get("active_ids"),
		"active product list"
	)
	if not active_error.is_empty():
		return active_error

	var unlocked_ids: Array = products.get("unlocked_ids")
	var active_ids: Array = products.get("active_ids")
	var unlocked_lookup: Dictionary = {}
	for product_id in unlocked_ids:
		unlocked_lookup[product_id] = true
	for product_id in active_ids:
		if not unlocked_lookup.has(product_id):
			return "Active product is not unlocked."

	return ""


static func _validate_employee_station_assignments(
	snapshot: Dictionary
) -> String:
	var employees_value: Variant = snapshot.get("employees")
	var stations_value: Variant = snapshot.get("stations")
	if typeof(employees_value) != TYPE_DICTIONARY:
		return "Missing or invalid employee data."
	if typeof(stations_value) != TYPE_DICTIONARY:
		return "Missing or invalid production-station progression."

	var employees: Dictionary = employees_value
	var stations: Dictionary = stations_value
	var assignments_value: Variant = employees.get("station_assignments")
	if typeof(assignments_value) != TYPE_DICTIONARY:
		return "Invalid employee station assignments."
	var assignments: Dictionary = assignments_value
	if assignments.size() > MAX_STATION_IDS:
		return "Too many employee station assignments."

	var hired_lookup: Dictionary = {}
	for employee_id_variant in employees.get("hired_ids", []):
		hired_lookup[str(employee_id_variant)] = true

	var unlocked_lookup: Dictionary = {}
	for station_id_variant in stations.get("unlocked_ids", []):
		unlocked_lookup[str(station_id_variant)] = true

	for employee_id_variant in assignments.keys():
		if typeof(employee_id_variant) != TYPE_STRING:
			return "Invalid employee station assignment ID type."
		var employee_id: String = str(employee_id_variant)
		if not _is_valid_id(employee_id) or not hired_lookup.has(employee_id):
			return "Employee station assignment references an unknown or unhired employee."
		var station_id_variant: Variant = assignments[employee_id_variant]
		if typeof(station_id_variant) != TYPE_STRING:
			return "Invalid assigned production-station ID type."
		var station_id: String = str(station_id_variant)
		if not _is_valid_id(station_id):
			return "Invalid assigned production-station ID."
		if not unlocked_lookup.has(station_id):
			return "Employee is assigned to a locked production station."

	return ""


static func _create_default_restaurant_reputation() -> Dictionary:
	return {
		"recent_scores": [],
		"total_reviews": 0,
		"processed_order_keys": []
	}


static func _validate_restaurant_reputation(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "Missing or invalid restaurant reputation data."

	var reputation: Dictionary = value
	var recent_scores_value: Variant = reputation.get("recent_scores")
	if typeof(recent_scores_value) != TYPE_ARRAY:
		return "Invalid recent restaurant reputation scores."
	var recent_scores: Array = recent_scores_value
	if recent_scores.size() > MAX_REPUTATION_RECENT_SCORES:
		return "Too many recent restaurant reputation scores."

	var total_reviews: Variant = reputation.get("total_reviews")
	if not is_valid_json_integer(total_reviews, 0):
		return "Invalid restaurant reputation review count."
	if int(total_reviews) < recent_scores.size():
		return "Restaurant reputation review count is below its retained sample size."
	if recent_scores.size() != mini(
		int(total_reviews),
		MAX_REPUTATION_RECENT_SCORES
	):
		return "Restaurant reputation score window does not match its review count."

	for score_variant in recent_scores:
		if not is_valid_json_integer(score_variant, 20, 100):
			return "Invalid restaurant reputation score type or range."

	var processed_keys_value: Variant = reputation.get("processed_order_keys")
	if typeof(processed_keys_value) != TYPE_ARRAY:
		return "Invalid processed restaurant order identities."
	var processed_keys: Array = processed_keys_value
	if processed_keys.size() > MAX_REPUTATION_PROCESSED_ORDERS:
		return "Too many processed restaurant order identities."
	if processed_keys.size() != mini(
		int(total_reviews),
		MAX_REPUTATION_PROCESSED_ORDERS
	):
		return "Processed restaurant order identities do not match the review count."

	var registered_keys: Dictionary = {}
	for key_variant in processed_keys:
		if typeof(key_variant) != TYPE_STRING:
			return "Invalid processed restaurant order identity type."
		var order_key: String = str(key_variant)
		if order_key.strip_edges().is_empty() or order_key.length() > 320:
			return "Malformed processed restaurant order identity."
		if registered_keys.has(order_key):
			return "Duplicate processed restaurant order identity."
		registered_keys[order_key] = true

	return ""


static func _create_default_restaurant_expansion() -> Dictionary:
	return {
		"version": EXPANSION_SNAPSHOT_VERSION,
		"records": []
	}


static func _validate_restaurant_expansion(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "Missing or invalid restaurant expansion data."
	var expansion: Dictionary = value
	var version: Variant = expansion.get("version")
	if not is_valid_json_integer(version, EXPANSION_SNAPSHOT_VERSION, EXPANSION_SNAPSHOT_VERSION):
		return "Unsupported restaurant expansion snapshot version."
	var records_value: Variant = expansion.get("records")
	if typeof(records_value) != TYPE_ARRAY:
		return "Invalid restaurant expansion chunk records."
	var records: Array = records_value
	if records.size() > MAX_RESTAURANT_EXPANSION_CHUNKS:
		return "Too many purchased restaurant expansion chunks."

	var coordinate_lookup: Dictionary = {}
	var registered_ids: Dictionary = {}
	for record_value in records:
		if typeof(record_value) != TYPE_DICTIONARY:
			return "Invalid restaurant expansion chunk record."
		var record: Dictionary = record_value
		var x_value: Variant = record.get("chunk_x")
		var y_value: Variant = record.get("chunk_y")
		if not is_valid_json_integer(x_value, -MAX_EXPANSION_CHUNK_COORDINATE, MAX_EXPANSION_CHUNK_COORDINATE):
			return "Invalid restaurant expansion chunk X coordinate."
		if not is_valid_json_integer(y_value, -MAX_EXPANSION_CHUNK_COORDINATE, MAX_EXPANSION_CHUNK_COORDINATE):
			return "Invalid restaurant expansion chunk Y coordinate."
		var coordinate := Vector2i(int(x_value), int(y_value))
		if _is_expansion_core_coordinate(coordinate):
			return "Restaurant expansion record cannot overlap the core property."
		var coordinate_key: String = _expansion_coordinate_key(coordinate)
		if coordinate_lookup.has(coordinate_key):
			return "Duplicate restaurant expansion chunk coordinate."

		var chunk_id_value: Variant = record.get("chunk_id")
		if typeof(chunk_id_value) != TYPE_STRING:
			return "Invalid restaurant expansion chunk ID."
		var chunk_id: String = str(chunk_id_value)
		if chunk_id != _make_expansion_chunk_id(coordinate):
			return "Restaurant expansion chunk ID does not match its coordinate."
		if registered_ids.has(chunk_id):
			return "Duplicate restaurant expansion chunk ID."
		registered_ids[chunk_id] = true

		var type_value: Variant = record.get("chunk_type")
		if typeof(type_value) != TYPE_STRING or not SUPPORTED_EXPANSION_CHUNK_TYPES.has(str(type_value)):
			return "Unsupported restaurant expansion chunk type."
		var purchase_cost: Variant = record.get("purchase_cost", 0)
		if not is_valid_json_integer(purchase_cost, 0):
			return "Invalid restaurant expansion purchase cost."
		var ownership_source: Variant = record.get("ownership_source", "manual")
		if typeof(ownership_source) != TYPE_STRING or str(ownership_source) not in ["manual", "automatic"]:
			return "Invalid restaurant expansion ownership source."
		var expansion_business_level: Variant = record.get("business_level", 0)
		if str(ownership_source) == "automatic":
			if not is_valid_json_integer(
				expansion_business_level,
				FIRST_AUTOMATIC_EXPANSION_LEVEL,
				MAX_BUSINESS_LEVEL
			):
				return "Invalid automatic expansion business level."
			if int(purchase_cost) != 0:
				return "Automatic restaurant expansion chunks cannot have a purchase cost."
		else:
			if not is_valid_json_integer(expansion_business_level, 0, 0):
				return "Manual expansion chunks cannot claim an automatic business level."
		coordinate_lookup[coordinate_key] = coordinate

	if not _are_expansion_records_connected(coordinate_lookup):
		return "Restaurant expansion chunks must remain connected to the core property."
	return ""


static func _is_valid_expansion_building_placement_id(value: String) -> bool:
	if not value.begins_with("building_") or value.strip_edges() != value:
		return false
	var serial_text: String = value.trim_prefix("building_")
	if not serial_text.is_valid_int():
		return false
	var serial: int = int(serial_text)
	return (
		serial >= 1
		and serial <= MAX_RESTAURANT_BUILDING_PLACEMENTS
		and value == "building_%06d" % serial
	)


static func _create_default_restaurant_expansion_buildings() -> Dictionary:
	return {
		"version": 1,
		"records": []
	}


static func _validate_restaurant_expansion_buildings(
	value: Variant,
	expansion_value: Variant
) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "Missing or invalid restaurant expansion building data."
	if typeof(expansion_value) != TYPE_DICTIONARY:
		return "Expansion building placements require valid expansion ownership."

	var building_snapshot: Dictionary = value
	var version: Variant = building_snapshot.get("version")
	if not is_valid_json_integer(version, 1, 1):
		return "Unsupported restaurant expansion building snapshot version."
	var records_value: Variant = building_snapshot.get("records")
	if typeof(records_value) != TYPE_ARRAY:
		return "Invalid restaurant expansion building records."
	var records: Array = records_value
	if records.size() > MAX_RESTAURANT_BUILDING_PLACEMENTS:
		return "Too many restaurant expansion building placements."

	var expansion_dictionary: Dictionary = expansion_value
	var expansion_records_value: Variant = expansion_dictionary.get("records")
	if typeof(expansion_records_value) != TYPE_ARRAY:
		return "Expansion building placements require valid owned land records."

	var owned_land_types: Dictionary = {}
	for expansion_record_value in expansion_records_value:
		if typeof(expansion_record_value) != TYPE_DICTIONARY:
			return "Expansion building placements contain malformed land ownership."
		var expansion_record: Dictionary = expansion_record_value
		var land_x: Variant = expansion_record.get("chunk_x")
		var land_y: Variant = expansion_record.get("chunk_y")
		if not is_valid_json_integer(land_x, -MAX_EXPANSION_CHUNK_COORDINATE, MAX_EXPANSION_CHUNK_COORDINATE):
			return "Expansion building land has an invalid X coordinate."
		if not is_valid_json_integer(land_y, -MAX_EXPANSION_CHUNK_COORDINATE, MAX_EXPANSION_CHUNK_COORDINATE):
			return "Expansion building land has an invalid Y coordinate."
		var land_key: String = _expansion_coordinate_key(
			Vector2i(int(land_x), int(land_y))
		)
		owned_land_types[land_key] = str(expansion_record.get("chunk_type", ""))

	var registered_ids: Dictionary = {}
	var occupied_cells: Dictionary = {}
	for record_value in records:
		if typeof(record_value) != TYPE_DICTIONARY:
			return "Invalid expansion building placement record."
		var record: Dictionary = record_value

		var placement_id_value: Variant = record.get("placement_id")
		if typeof(placement_id_value) != TYPE_STRING:
			return "Invalid expansion building placement ID."
		var placement_id: String = str(placement_id_value)
		if not _is_valid_expansion_building_placement_id(placement_id):
			return "Malformed expansion building placement ID."
		if registered_ids.has(placement_id):
			return "Duplicate expansion building placement ID."
		registered_ids[placement_id] = true

		var building_id_value: Variant = record.get("building_id")
		if typeof(building_id_value) != TYPE_STRING:
			return "Invalid expansion building catalog ID."
		var building_id: String = str(building_id_value)
		if not SUPPORTED_EXPANSION_BUILDING_IDS.has(building_id):
			return "Unsupported expansion building catalog ID."

		var chunk_x: Variant = record.get("chunk_x")
		var chunk_y: Variant = record.get("chunk_y")
		var cell_x: Variant = record.get("cell_x")
		var cell_y: Variant = record.get("cell_y")
		var footprint_x: Variant = record.get("footprint_x")
		var footprint_y: Variant = record.get("footprint_y")
		if not is_valid_json_integer(chunk_x, -MAX_EXPANSION_CHUNK_COORDINATE, MAX_EXPANSION_CHUNK_COORDINATE):
			return "Invalid expansion building chunk X coordinate."
		if not is_valid_json_integer(chunk_y, -MAX_EXPANSION_CHUNK_COORDINATE, MAX_EXPANSION_CHUNK_COORDINATE):
			return "Invalid expansion building chunk Y coordinate."
		if not is_valid_json_integer(cell_x, 0, EXPANSION_CHUNK_DIMENSIONS_CELLS.x - 1):
			return "Invalid expansion building cell X coordinate."
		if not is_valid_json_integer(cell_y, 0, EXPANSION_CHUNK_DIMENSIONS_CELLS.y - 1):
			return "Invalid expansion building cell Y coordinate."
		if not is_valid_json_integer(footprint_x, 1, EXPANSION_CHUNK_DIMENSIONS_CELLS.x):
			return "Invalid expansion building footprint X dimension."
		if not is_valid_json_integer(footprint_y, 1, EXPANSION_CHUNK_DIMENSIONS_CELLS.y):
			return "Invalid expansion building footprint Y dimension."

		var coordinate := Vector2i(int(chunk_x), int(chunk_y))
		var coordinate_key: String = _expansion_coordinate_key(coordinate)
		if not owned_land_types.has(coordinate_key):
			return "Expansion building must be placed on owned land."
		if str(owned_land_types[coordinate_key]) != str(EXPANSION_BUILDING_LAND_TYPES[building_id]):
			return "Expansion building does not match the owned land type."
		if (
			int(footprint_x) * int(footprint_y) > MAX_EXPANSION_BUILDING_FOOTPRINT_CELLS
			or int(cell_x) + int(footprint_x) > EXPANSION_CHUNK_DIMENSIONS_CELLS.x
			or int(cell_y) + int(footprint_y) > EXPANSION_CHUNK_DIMENSIONS_CELLS.y
		):
			return "Expansion building footprint is invalid or extends outside its owned chunk."

		var rotation_value: Variant = record.get("rotation_degrees")
		if (
			not is_valid_json_integer(rotation_value, 0, 270)
			or int(rotation_value) not in [0, 90, 180, 270]
		):
			return "Invalid expansion building rotation."
		var purchase_cost: Variant = record.get("purchase_cost")
		if not is_valid_json_integer(purchase_cost, 1, MAX_SAFE_INTEGER):
			return "Invalid expansion building purchase cost."

		for y in range(int(cell_y), int(cell_y) + int(footprint_y)):
			for x in range(int(cell_x), int(cell_x) + int(footprint_x)):
				var occupied_key: String = "%s:%d,%d" % [coordinate_key, x, y]
				if occupied_cells.has(occupied_key):
					return "Expansion building placements overlap."
				occupied_cells[occupied_key] = placement_id

	return ""


static func _are_expansion_records_connected(coordinate_lookup: Dictionary) -> bool:
	if coordinate_lookup.is_empty():
		return true
	var visited: Dictionary = {}
	var frontier: Array[Vector2i] = []
	for coordinate_value in coordinate_lookup.values():
		var coordinate: Vector2i = coordinate_value
		if _is_expansion_edge_adjacent_to_core(coordinate):
			var key: String = _expansion_coordinate_key(coordinate)
			visited[key] = true
			frontier.append(coordinate)
	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var neighbor: Vector2i = current + offset
			var neighbor_key: String = _expansion_coordinate_key(neighbor)
			if coordinate_lookup.has(neighbor_key) and not visited.has(neighbor_key):
				visited[neighbor_key] = true
				frontier.append(neighbor)
	return visited.size() == coordinate_lookup.size()


static func _is_expansion_core_coordinate(coordinate: Vector2i) -> bool:
	return (
		coordinate.x >= EXPANSION_CORE_ORIGIN.x
		and coordinate.x < EXPANSION_CORE_ORIGIN.x + EXPANSION_CORE_DIMENSIONS.x
		and coordinate.y >= EXPANSION_CORE_ORIGIN.y
		and coordinate.y < EXPANSION_CORE_ORIGIN.y + EXPANSION_CORE_DIMENSIONS.y
	)


static func _is_expansion_edge_adjacent_to_core(coordinate: Vector2i) -> bool:
	var left: int = EXPANSION_CORE_ORIGIN.x
	var top: int = EXPANSION_CORE_ORIGIN.y
	var right: int = left + EXPANSION_CORE_DIMENSIONS.x - 1
	var bottom: int = top + EXPANSION_CORE_DIMENSIONS.y - 1
	return (
		(coordinate.x == left - 1 and coordinate.y >= top and coordinate.y <= bottom)
		or (coordinate.x == right + 1 and coordinate.y >= top and coordinate.y <= bottom)
		or (coordinate.y == top - 1 and coordinate.x >= left and coordinate.x <= right)
		or (coordinate.y == bottom + 1 and coordinate.x >= left and coordinate.x <= right)
	)


static func _expansion_coordinate_key(coordinate: Vector2i) -> String:
	return "%d,%d" % [coordinate.x, coordinate.y]


static func _make_expansion_chunk_id(coordinate: Vector2i) -> String:
	return "expansion_%s_%s" % [
		_format_expansion_coordinate(coordinate.x),
		_format_expansion_coordinate(coordinate.y)
	]


static func _format_expansion_coordinate(value: int) -> String:
	if value < 0:
		return "n%d" % absi(value)
	return "p%d" % value


static func _validate_stations(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "Missing or invalid production-station progression."

	var stations: Dictionary = value
	var unlocked_error: String = _validate_id_array(
		stations.get("unlocked_ids"),
		"unlocked production-station list"
	)
	if not unlocked_error.is_empty():
		return unlocked_error

	var unlocked_ids: Array = stations.get("unlocked_ids")
	if not unlocked_ids.has("drink_counter"):
		return "The starting Drink Counter must remain unlocked."
	if unlocked_ids.size() > MAX_STATION_IDS:
		return "Too many unlocked production stations."
	return ""


static func _validate_furniture_inventory(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "Missing or invalid furniture progression."

	var furniture: Dictionary = value
	var ownership_error: String = _validate_furniture_ownership(
		furniture.get("owned_counts")
	)
	if not ownership_error.is_empty():
		return ownership_error

	var placements_value: Variant = furniture.get("placements")
	if typeof(placements_value) != TYPE_ARRAY:
		return "Invalid furniture placement list."
	var placements: Array = placements_value
	if placements.size() > MAX_FURNITURE_PLACEMENTS:
		return "Too many furniture placements."

	var owned_counts: Dictionary = furniture["owned_counts"]
	var registered_placement_ids: Dictionary = {}
	var placed_counts: Dictionary = {}
	for record_variant in placements:
		if typeof(record_variant) != TYPE_DICTIONARY:
			return "Invalid furniture placement record."
		var record: Dictionary = record_variant
		var placement_id: Variant = record.get("placement_id")
		var furniture_id: Variant = record.get("furniture_id")
		if typeof(placement_id) != TYPE_STRING or typeof(furniture_id) != TYPE_STRING:
			return "Invalid furniture placement identity."
		var placement_id_text: String = placement_id
		var furniture_id_text: String = furniture_id
		if not _is_valid_id(placement_id_text) or not _is_valid_id(furniture_id_text):
			return "Malformed furniture placement ID."
		if registered_placement_ids.has(placement_id_text):
			return "Duplicate furniture placement ID."
		registered_placement_ids[placement_id_text] = true

		if not _is_valid_integer(record.get("cell_x"), 0):
			return "Invalid furniture placement X coordinate."
		if not _is_valid_integer(record.get("cell_y"), 0):
			return "Invalid furniture placement Y coordinate."
		var cell_x: int = int(record["cell_x"])
		var cell_y: int = int(record["cell_y"])
		if cell_x > MAX_FURNITURE_GRID_COORDINATE or cell_y > MAX_FURNITURE_GRID_COORDINATE:
			return "Furniture placement coordinate exceeds the safe maximum."

		var rotation_value: Variant = record.get("rotation_degrees")
		if not _is_valid_integer(rotation_value, 0):
			return "Invalid furniture placement rotation."
		if int(rotation_value) not in [0, 90, 180, 270]:
			return "Unsupported furniture placement rotation."

		placed_counts[furniture_id_text] = int(
			placed_counts.get(furniture_id_text, 0)
		) + 1

	for placed_furniture_id_variant in placed_counts.keys():
		var placed_furniture_id: String = str(placed_furniture_id_variant)
		if not owned_counts.has(placed_furniture_id):
			return "Placed furniture is missing from ownership counts."
		if int(placed_counts[placed_furniture_id]) > int(owned_counts[placed_furniture_id]):
			return "Placed furniture exceeds the owned quantity."

	return ""


static func _validate_furniture_ownership(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "Invalid furniture ownership counts."
	var owned_counts: Dictionary = value
	if owned_counts.size() > MAX_FURNITURE_ITEMS:
		return "Too many furniture ownership entries."
	for key_variant in owned_counts.keys():
		if typeof(key_variant) != TYPE_STRING:
			return "Invalid furniture ID type."
		var furniture_id: String = str(key_variant)
		if not _is_valid_id(furniture_id):
			return "Invalid furniture ID."
		var count_variant: Variant = owned_counts[key_variant]
		if not _is_valid_integer(count_variant, 0):
			return "Invalid furniture ownership count."
		if int(count_variant) > MAX_FURNITURE_OWNED_COUNT:
			return "Furniture ownership count exceeds the safe maximum."
	return ""


static func _validate_id_array(
	value: Variant,
	label: String
) -> String:
	if typeof(value) != TYPE_ARRAY:
		return "Invalid " + label + "."

	var values: Array = value
	if values.size() > MAX_PRODUCT_IDS:
		return "Too many entries in " + label + "."

	var registered_ids: Dictionary = {}
	for item in values:
		if typeof(item) != TYPE_STRING:
			return "Invalid ID type in " + label + "."
		var id: String = item
		if not _is_valid_id(id):
			return "Invalid ID in " + label + "."
		if registered_ids.has(id):
			return "Duplicate ID in " + label + "."
		registered_ids[id] = true

	return ""


static func _is_valid_id(value: String) -> bool:
	return (
		not value.strip_edges().is_empty()
		and value.is_valid_identifier()
		and value == value.to_lower()
	)


static func _migration_result(
	error: Error,
	data: Dictionary,
	message: String,
	migrated: bool
) -> Dictionary:
	return {
		"error": error,
		"data": data,
		"message": message,
		"migrated": migrated
	}


# JSON-compatible integer validation. JSON.parse_string() may represent an
# integer-valued JSON number as TYPE_FLOAT, so persisted counters and scores
# must accept finite whole-number floats as well as native integers.
static func is_valid_json_integer(
	value: Variant,
	minimum: int,
	maximum: int = MAX_SAFE_INTEGER
) -> bool:
	if typeof(value) == TYPE_INT:
		return value >= minimum and value <= maximum

	if typeof(value) == TYPE_FLOAT:
		var number: float = value
		return (
			is_finite(number)
			and number >= float(minimum)
			and number <= float(maximum)
			and floorf(number) == number
		)

	return false


# Keep existing schema validators on the shared JSON-compatible rule.
static func _is_valid_integer(
	value: Variant,
	minimum: int
) -> bool:
	return is_valid_json_integer(value, minimum)
