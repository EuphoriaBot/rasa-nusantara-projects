class_name SaveData
extends RefCounted

# Save configuration.
const LEGACY_SCHEMA_VERSION: int = 1
const SCHEMA_VERSION: int = 2

# Maximum safe integer for JSON serialization.
const MAX_SAFE_INTEGER: int = 9007199254740991
const MAX_PRODUCT_IDS: int = 10000


# Create a new game save structure.
static func create_default() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"saved_at_unix": 0,

		"economy": {
			"money": 0,
			"total_earnings": 0
		},

		"business": {
			"level": 1
		},

		"upgrades": {
			"production_equipment": 1
		},

		"employees": {
			"hired_ids": []
		},

		# Empty product arrays are intentional. Product systems
		# populate their starting products from the catalog.
		"products": {
			"unlocked_ids": [],
			"active_ids": []
		}
	}


# Public validation.
static func is_valid(data: Variant) -> bool:
	return validate(data).is_empty()


static func validate(data: Variant) -> String:
	if typeof(data) != TYPE_DICTIONARY:
		return "Save data must be a Dictionary."

	var snapshot: Dictionary = data

	var core_error: String = _validate_core(
		snapshot,
		SCHEMA_VERSION
	)

	if not core_error.is_empty():
		return core_error

	# Validate product progression.
	var products: Variant = snapshot.get("products")

	if typeof(products) != TYPE_DICTIONARY:
		return "Missing or invalid product progression."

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

	# Active menu entries must always be owned.
	var unlocked_lookup: Dictionary = {}

	for product_id in unlocked_ids:
		unlocked_lookup[product_id] = true

	for product_id in active_ids:
		if not unlocked_lookup.has(product_id):
			return "Active product is not unlocked."

	return ""


# Migrate a supported save to the current schema.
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

	if numeric_version == SCHEMA_VERSION:
		var current_error: String = validate(snapshot)

		if not current_error.is_empty():
			return _migration_result(
				ERR_INVALID_DATA,
				{},
				current_error,
				false
			)

		return _migration_result(
			OK,
			snapshot,
			"Save data is already current.",
			false
		)

	if numeric_version == LEGACY_SCHEMA_VERSION:
		# Validate every version-1 field before adding defaults.
		var legacy_error: String = _validate_core(
			snapshot,
			LEGACY_SCHEMA_VERSION
		)

		if not legacy_error.is_empty():
			return _migration_result(
				ERR_INVALID_DATA,
				{},
				legacy_error,
				false
			)

		# Version 1 had no product progression. Starting recipes
		# and the initial active menu are restored from the catalog.
		# Preserve an extension section if one already exists; never
		# silently discard user data during migration.
		if not snapshot.has("products"):
			snapshot["products"] = {
				"unlocked_ids": [],
				"active_ids": []
			}
		else:
			if typeof(snapshot["products"]) != TYPE_DICTIONARY:
				return _migration_result(
					ERR_INVALID_DATA,
					{},
					"Invalid legacy product extension.",
					false
				)

			var legacy_products: Dictionary = snapshot["products"]
			legacy_products["unlocked_ids"] = legacy_products.get(
				"unlocked_ids",
				[]
			)
			legacy_products["active_ids"] = legacy_products.get(
				"active_ids",
				[]
			)
			snapshot["products"] = legacy_products

		snapshot["schema_version"] = SCHEMA_VERSION

		var migrated_error: String = validate(snapshot)

		if not migrated_error.is_empty():
			return _migration_result(
				ERR_INVALID_DATA,
				{},
				migrated_error,
				false
			)

		return _migration_result(
			OK,
			snapshot,
			"Save data migrated from version 1 to version 2.",
			true
		)

	# Never downgrade or overwrite a save from a newer game build.
	return _migration_result(
		ERR_FILE_UNRECOGNIZED,
		{},
		"Unsupported schema version.",
		false
	)


static func _validate_core(
	snapshot: Dictionary,
	expected_version: int
) -> String:
	# Validate schema version.
	var version: Variant = snapshot.get("schema_version")

	if not _is_valid_integer(version, 1):
		return "Invalid schema version."

	if int(version) != expected_version:
		return "Unsupported schema version."

	# Validate save timestamp.
	if not _is_valid_integer(
		snapshot.get("saved_at_unix"),
		0
	):
		return "Invalid save timestamp."

	# Validate economy.
	var economy: Variant = snapshot.get("economy")

	if typeof(economy) != TYPE_DICTIONARY:
		return "Missing or invalid economy data."

	if not _is_valid_integer(economy.get("money"), 0):
		return "Invalid money value."

	if not _is_valid_integer(economy.get("total_earnings"), 0):
		return "Invalid total earnings."

	# Validate business.
	var business: Variant = snapshot.get("business")

	if typeof(business) != TYPE_DICTIONARY:
		return "Missing or invalid business data."

	if not _is_valid_integer(business.get("level"), 1):
		return "Invalid business level."

	# Validate upgrades.
	var upgrades: Variant = snapshot.get("upgrades")

	if typeof(upgrades) != TYPE_DICTIONARY:
		return "Missing or invalid upgrade data."

	if not _is_valid_integer(
		upgrades.get("production_equipment"),
		1
	):
		return "Invalid production equipment level."

	# Validate employees.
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

		var product_id: String = item

		if (
			product_id.strip_edges().is_empty()
			or not product_id.is_valid_identifier()
			or product_id != product_id.to_lower()
		):
			return "Invalid product ID in " + label + "."

		if registered_ids.has(product_id):
			return "Duplicate product ID in " + label + "."

		registered_ids[product_id] = true

	return ""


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


# JSON-compatible integer validation.
static func _is_valid_integer(
	value: Variant,
	minimum: int
) -> bool:
	if typeof(value) == TYPE_INT:
		return (
			value >= minimum
			and value <= MAX_SAFE_INTEGER
		)

	if typeof(value) == TYPE_FLOAT:
		var number: float = value

		return (
			is_finite(number)
			and number >= float(minimum)
			and number <= float(MAX_SAFE_INTEGER)
			and floorf(number) == number
		)

	return false
