class_name RestaurantExpansionPurchaseSystem
extends Node

signal purchase_succeeded(
	chunk_coordinate: Vector2i,
	chunk_id: String,
	chunk_type: String,
	purchase_cost: int,
	remaining_balance: int
)
signal purchase_rejected(
	chunk_coordinate: Vector2i,
	chunk_type: String,
	reason: String
)

const REASON_NOT_INITIALIZED: String = "purchase_system_not_initialized"
const REASON_INVALID_TYPE: String = "unsupported_chunk_type"
const REASON_ALREADY_OWNED: String = "chunk_already_claimed"
const REASON_INVALID_POSITION: String = "chunk_coordinate_out_of_range"
const REASON_CORE_PROPERTY: String = "chunk_belongs_to_core_property"
const REASON_DISCONNECTED: String = "chunk_must_connect_to_existing_property"
const REASON_MAXIMUM_REACHED: String = "maximum_expansion_chunks_reached"
const REASON_BUSINESS_LEVEL: String = "business_level_requirement_not_met"
const REASON_INSUFFICIENT_FUNDS: String = "insufficient_funds"
const REASON_SAVE_UNAVAILABLE: String = "save_session_unavailable"
const REASON_TRANSACTION_FAILED: String = "purchase_transaction_failed"

var _expansion_system: RestaurantExpansionSystem
var _land_catalog: RestaurantExpansionLandCatalog
var _save_session: SaveSession
var _initialized: bool = false


func setup(
	expansion_system: RestaurantExpansionSystem,
	land_catalog: RestaurantExpansionLandCatalog,
	save_session: SaveSession
) -> bool:
	if _initialized:
		return false
	if not is_instance_valid(expansion_system) or not expansion_system.is_initialized():
		return false
	if land_catalog == null or not land_catalog.is_valid():
		return false
	if not is_instance_valid(save_session) or not save_session.is_active():
		return false
	if not save_session.has_restaurant_expansion_system():
		return false
	_expansion_system = expansion_system
	_land_catalog = land_catalog.duplicate(true) as RestaurantExpansionLandCatalog
	_save_session = save_session
	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


func get_available_chunk_types() -> Array[String]:
	if not _initialized:
		return []
	return _land_catalog.get_chunk_types()


func get_chunk_type_data(chunk_type: String) -> Dictionary:
	if not _initialized:
		return {}
	return _land_catalog.get_entry(chunk_type)


func get_purchase_quote(
	chunk_coordinate: Vector2i,
	chunk_type: String
) -> Dictionary:
	var quote: Dictionary = {
		"chunk_coordinate": chunk_coordinate,
		"chunk_type": chunk_type,
		"display_name": chunk_type,
		"description": "",
		"cost": 0,
		"distance_from_core": -1,
		"required_business_level": 1,
		"current_business_level": GameState.get_warung_level(),
		"current_balance": GameState.get_money(),
		"owned_expansion_count": 0,
		"can_purchase": false,
		"reason": REASON_NOT_INITIALIZED
	}
	if not _initialized:
		return quote

	var entry: Dictionary = _land_catalog.get_entry(chunk_type)
	if entry.is_empty():
		quote["reason"] = REASON_INVALID_TYPE
		return quote
	quote["display_name"] = str(entry.get("display_name", chunk_type))
	quote["description"] = str(entry.get("description", ""))
	quote["required_business_level"] = int(entry.get("required_business_level", 1))
	quote["owned_expansion_count"] = _expansion_system.get_expansion_chunk_count()

	var rejection_reason: String = _expansion_system.get_claim_rejection_reason(
		chunk_coordinate,
		chunk_type
	)
	if not rejection_reason.is_empty():
		quote["reason"] = _map_claim_reason(rejection_reason)
		return quote

	var distance: int = _expansion_system.get_chunk_distance_from_core(chunk_coordinate)
	if distance < 1:
		quote["reason"] = REASON_INVALID_POSITION
		return quote
	quote["distance_from_core"] = distance

	var base_cost: int = int(entry.get("base_cost", 0))
	var distance_surcharge: int = int(entry.get("distance_surcharge", 0))
	var owned_surcharge: int = int(entry.get("owned_chunk_surcharge", 0))
	# Calculate in floating point first so an extreme but technically valid
	# catalog value cannot overflow a signed 64-bit integer before the safe
	# JSON integer boundary is checked.
	var cost_estimate: float = (
		float(base_cost)
		+ float(maxi(0, distance - 1)) * float(distance_surcharge)
		+ float(_expansion_system.get_expansion_chunk_count()) * float(owned_surcharge)
	)
	if (
		not is_finite(cost_estimate)
		or cost_estimate <= 0.0
		or cost_estimate > 9007199254740991.0
		or floorf(cost_estimate) != cost_estimate
	):
		quote["reason"] = REASON_TRANSACTION_FAILED
		return quote
	var cost_value: int = int(cost_estimate)
	quote["cost"] = cost_value

	if GameState.get_warung_level() < int(quote["required_business_level"]):
		quote["reason"] = REASON_BUSINESS_LEVEL
		return quote
	if not is_instance_valid(_save_session) or not _save_session.is_active():
		quote["reason"] = REASON_SAVE_UNAVAILABLE
		return quote
	if not GameState.can_afford(cost_value):
		quote["reason"] = REASON_INSUFFICIENT_FUNDS
		return quote

	quote["can_purchase"] = true
	quote["reason"] = ""
	return quote


func try_purchase_chunk(chunk_coordinate: Vector2i, chunk_type: String) -> bool:
	var quote: Dictionary = get_purchase_quote(chunk_coordinate, chunk_type)
	if not bool(quote.get("can_purchase", false)):
		var reason: String = str(quote.get("reason", REASON_NOT_INITIALIZED))
		purchase_rejected.emit(chunk_coordinate, chunk_type, reason)
		return false

	var cost: int = int(quote.get("cost", 0))
	var commit_error: Error = _save_session.commit_expansion_chunk_purchase(
		chunk_coordinate,
		chunk_type,
		cost
	)
	if commit_error != OK:
		var reason: String = _map_transaction_error(commit_error)
		purchase_rejected.emit(chunk_coordinate, chunk_type, reason)
		return false

	var record: Dictionary = _expansion_system.get_expansion_chunk(chunk_coordinate)
	purchase_succeeded.emit(
		chunk_coordinate,
		str(record.get("chunk_id", "")),
		chunk_type,
		cost,
		GameState.get_money()
	)
	return true


func _map_claim_reason(reason: String) -> String:
	match reason:
		"chunk_coordinate_out_of_range": return REASON_INVALID_POSITION
		"chunk_belongs_to_core_property": return REASON_CORE_PROPERTY
		"chunk_already_claimed": return REASON_ALREADY_OWNED
		"chunk_must_connect_to_existing_property": return REASON_DISCONNECTED
		"maximum_expansion_chunks_reached": return REASON_MAXIMUM_REACHED
		_: return reason


func _map_transaction_error(error: Error) -> String:
	match error:
		ERR_BUSY: return "transaction_busy"
		ERR_UNCONFIGURED: return REASON_SAVE_UNAVAILABLE
		ERR_INVALID_PARAMETER, ERR_ALREADY_IN_USE: return "purchase_state_changed"
		_: return REASON_TRANSACTION_FAILED
