
class_name OfflineDurationValidator
extends RefCounted

# Numeric safety
const MAX_SAFE_TIMESTAMP: int = 9007199254740991

# Validation statuses
const STATUS_VALID: String = "valid"
const STATUS_CAPPED: String = "capped"
const STATUS_NO_BASELINE: String = "no_baseline"
const STATUS_CLOCK_ROLLBACK: String = "clock_rollback"
const STATUS_INVALID: String = "invalid"


# Calculate elapsed offline duration.
static func calculate(
	saved_timestamp: Variant,
	current_timestamp: Variant
) -> Dictionary:

	# Validate timestamps before converting to integers.
	if not _is_valid_timestamp(saved_timestamp):
		return _make_result(
			ERR_INVALID_PARAMETER,
			STATUS_INVALID
		)

	if not _is_valid_timestamp(current_timestamp):
		return _make_result(
			ERR_INVALID_PARAMETER,
			STATUS_INVALID
		)

	var saved: int = int(saved_timestamp)
	var current: int = int(current_timestamp)

	if current <= 0:
		return _make_result(
			ERR_INVALID_PARAMETER,
			STATUS_INVALID
		)

	# No previous save timestamp.
	if saved == 0:
		return _make_result(
			OK,
			STATUS_NO_BASELINE
		)

	# Detect backward clock movement.
	if current < saved:
		return _make_result(
			OK,
			STATUS_CLOCK_ROLLBACK
		)

	# Calculate actual elapsed duration.
	var elapsed_seconds: int = current - saved

	var capped_seconds: int = mini(
		elapsed_seconds,
		OfflineEarningsCalculator.MAX_OFFLINE_SECONDS
	)

	var status: String = STATUS_VALID

	if elapsed_seconds > capped_seconds:
		status = STATUS_CAPPED

	return _make_result(
		OK,
		status,
		elapsed_seconds,
		capped_seconds
	)


# Calculate using the current device clock.
static func calculate_from_system_clock(
	saved_timestamp: Variant
) -> Dictionary:

	var current_timestamp: float = floor(
		Time.get_unix_time_from_system()
	)

	return calculate(
		saved_timestamp,
		current_timestamp
	)


# Validate integer-compatible timestamps.
static func _is_valid_timestamp(
	value: Variant
) -> bool:

	match typeof(value):
		TYPE_INT:
			var integer: int = int(value)

			return (
				integer >= 0
				and integer <= MAX_SAFE_TIMESTAMP
			)

		TYPE_FLOAT:
			var number: float = float(value)

			if not is_finite(number):
				return false

			return (
				number >= 0.0
				and number <= float(MAX_SAFE_TIMESTAMP)
				and number == floor(number)
			)

		_:
			return false


# Standard duration result.
static func _make_result(
	error: Error,
	status: String,
	elapsed_seconds: int = 0,
	capped_seconds: int = 0
) -> Dictionary:

	return {
		"error": error,
		"status": status,
		"elapsed_seconds": elapsed_seconds,
		"capped_seconds": capped_seconds,
		"was_capped": status == STATUS_CAPPED,
		"clock_rollback": status == STATUS_CLOCK_ROLLBACK
	}
