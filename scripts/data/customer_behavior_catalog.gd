class_name CustomerBehaviorCatalog
extends Resource

@export var profiles: Array[CustomerBehaviorProfile] = []


func validate() -> String:
	if profiles.is_empty():
		return "Customer behavior catalog cannot be empty."

	var seen_ids: Dictionary = {}
	var total_weight: int = 0
	for profile in profiles:
		if profile == null:
			return "Customer behavior catalog contains a missing profile."
		var profile_error: String = profile.validate()
		if not profile_error.is_empty():
			return "%s: %s" % [profile.behavior_id, profile_error]
		if seen_ids.has(profile.behavior_id):
			return "Customer behavior catalog contains a duplicate ID."
		seen_ids[profile.behavior_id] = true
		total_weight += profile.spawn_weight

	if total_weight <= 0:
		return "Customer behavior catalog must have a positive total spawn weight."
	return ""


func is_valid() -> bool:
	return validate().is_empty()


func get_profile(behavior_id: String) -> CustomerBehaviorProfile:
	for profile in profiles:
		if profile != null and profile.behavior_id == behavior_id:
			return profile
	return null


func choose_profile(rng: RandomNumberGenerator) -> CustomerBehaviorProfile:
	if rng == null or not is_valid():
		return null

	var total_weight: int = 0
	for profile in profiles:
		total_weight += profile.spawn_weight
	if total_weight <= 0:
		return null

	var roll: int = rng.randi_range(1, total_weight)
	var accumulated_weight: int = 0
	for profile in profiles:
		accumulated_weight += profile.spawn_weight
		if roll <= accumulated_weight:
			return profile

	return null
