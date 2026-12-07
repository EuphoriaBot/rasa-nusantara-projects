
class_name OfflineRewardPersistence
extends RefCounted

const SAVE_KEY: String = "offline_reward"

const MAX_SAFE_INTEGER: int = (
	OfflineRewardClaim.MAX_SAFE_INTEGER
)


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

	var accounted_until: int = _safe_int(
		section.get("accounted_until_unix")
	)

	if accounted_until < 0:
		return _read_error(ERR_INVALID_DATA)

	var pending_raw: Variant = section.get("pending")

	if typeof(pending_raw) != TYPE_DICTIONARY:
		return _read_error(ERR_INVALID_DATA)

	var pending: Dictionary = pending_raw

	if not pending.is_empty():
		pending = _normalize_pending(
			pending,
			accounted_until
		)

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

	return maxi(
		saved,
		int(data["accounted_until_unix"])
	)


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

	# Preserve any existing pending reward.
	if not data["pending"].is_empty():
		return _stage_error(ERR_ALREADY_IN_USE)

	var baseline: int = get_baseline(
		snapshot,
		saved_timestamp
	)

	var current: int = _safe_int(
		current_timestamp
	)

	if baseline < 0 or current <= 0:
		return _stage_error(ERR_INVALID_PARAMETER)

	var duration: Dictionary = (
		OfflineDurationValidator.calculate(
			baseline,
			current
		)
	)

	if duration["error"] != OK:
		return _stage_error(duration["error"])

	if estimate.get("error", FAILED) != OK:
		return _stage_error(ERR_INVALID_DATA)

	var earnings: int = _safe_int(
		estimate.get("earnings")
	)

	var orders: int = _safe_int(
		estimate.get("completed_orders")
	)

	var elapsed: int = _safe_int(
		estimate.get("elapsed_seconds")
	)

	var capped: int = _safe_int(
		estimate.get("capped_seconds")
	)

	if earnings < 0 or orders < 0:
		return _stage_error(ERR_INVALID_DATA)

	# Reject stale or mismatched estimates.
	if elapsed != duration["elapsed_seconds"]:
		return _stage_error(ERR_INVALID_DATA)

	if capped != duration["capped_seconds"]:
		return _stage_error(ERR_INVALID_DATA)

	if (earnings == 0) != (orders == 0):
		return _stage_error(ERR_INVALID_DATA)

	if capped == 0 and earnings > 0:
		return _stage_error(ERR_INVALID_DATA)

	var candidate: Dictionary = (
		snapshot.duplicate(true)
	)

	# Never move the accounting timestamp backwards.
	if current < baseline:
		return {
			"error": OK,
			"snapshot": candidate
		}

	var pending: Dictionary = {}

	if earnings > 0:
		pending = {
			"earnings": earnings,
			"completed_orders": orders,
			"elapsed_seconds": elapsed,
			"capped_seconds": capped,
			"from_unix": baseline,
			"to_unix": current
		}

	candidate[SAVE_KEY] = {
		"accounted_until_unix": current,
		"pending": pending
	}

	# Validate the prepared snapshot.
	var validated: Dictionary = read(candidate)

	if validated["error"] != OK:
		return _stage_error(ERR_INVALID_DATA)

	return {
		"error": OK,
		"snapshot": candidate
	}


# Prepare the pending reward for an atomic claim.
# The original snapshot remains unchanged.
static func prepare_claim(
	snapshot: Dictionary
) -> Dictionary:

	var data: Dictionary = read(snapshot)

	if data["error"] != OK:
		return _stage_error(data["error"])

	var pending: Dictionary = data["pending"]

	if pending.is_empty():
		return _stage_error(ERR_UNAVAILABLE)

	var candidate: Dictionary = (
		snapshot.duplicate(true)
	)

	# Clear pending reward only in the candidate.
	candidate[SAVE_KEY]["pending"] = {}

	if not SaveData.is_valid(candidate):
		return _stage_error(ERR_INVALID_DATA)

	return {
		"error": OK,
		"snapshot": candidate,
		"estimate": pending.duplicate(true)
	}


# Validate and normalize a persisted pending reward.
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
		var value: int = _safe_int(
			pending.get(key)
		)

		if value < 0:
			return {}

		normalized[key] = value

	if normalized["earnings"] <= 0:
		return {}

	if normalized["completed_orders"] <= 0:
		return {}

	if normalized["from_unix"] <= 0:
		return {}

	if normalized["to_unix"] != accounted_until:
		return {}

	var duration: Dictionary = (
		OfflineDurationValidator.calculate(
			normalized["from_unix"],
			normalized["to_unix"]
		)
	)

	if duration["error"] != OK:
		return {}

	if normalized["elapsed_seconds"] != (
		duration["elapsed_seconds"]
	):
		return {}

	if normalized["capped_seconds"] != (
		duration["capped_seconds"]
	):
		return {}

	if normalized["capped_seconds"] <= 0:
		return {}

	# Required by OfflineRewardClaim and UI.
	normalized["error"] = OK

	return normalized


# Accept safe integers and JSON-compatible floats.
static func _safe_int(value: Variant) -> int:
	match typeof(value):
		TYPE_INT:
			var integer: int = int(value)

			if (
				integer >= 0
				and integer <= MAX_SAFE_INTEGER
			):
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


# Preserve offline reward data when capturing
# a new gameplay snapshot.
static func carry_forward(
	fresh_snapshot: Dictionary,
	committed_snapshot: Dictionary
) -> Dictionary:

	# Validate the authoritative saved data.
	var saved_data: Dictionary = read(
		committed_snapshot
	)

	if saved_data["error"] != OK:
		return _stage_error(saved_data["error"])

	# Validate the new gameplay snapshot.
	if not SaveData.is_valid(fresh_snapshot):
		return _stage_error(ERR_INVALID_DATA)

	var candidate: Dictionary = (
		fresh_snapshot.duplicate(true)
	)

	# Remove potentially outdated offline data.
	candidate.erase(SAVE_KEY)

	# Preserve the latest committed offline state.
	if committed_snapshot.has(SAVE_KEY):
		var section: Dictionary = (
			committed_snapshot[SAVE_KEY]
		)

		candidate[SAVE_KEY] = (
			section.duplicate(true)
		)

	# Validate the combined snapshot.
	var validated: Dictionary = read(candidate)

	if validated["error"] != OK:
		return _stage_error(ERR_INVALID_DATA)

	return {
		"error": OK,
		"snapshot": candidate
	}
