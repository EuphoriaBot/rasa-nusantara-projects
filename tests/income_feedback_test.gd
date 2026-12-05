
extends Node2D


func _ready() -> void:
	var initial_money: int = GameState.get_money()

	# Create the first income effect.
	var income := FloatingIncomeText.new()
	income.position = Vector2(640, 360)

	add_child(income)

	var started: bool = income.play(5000)

	assert(started)

	print("[PASS] Income feedback initialized")

	# Validate currency formatting.
	assert(income.get_display_text() == "+Rp5.000")

	print("[PASS] Rupiah formatting")

	# Prevent duplicate animation.
	var duplicate: bool = income.play(5000)

	assert(not duplicate)

	print("[PASS] Duplicate animation prevention")

	# Validate invalid amount.
	var invalid_income := FloatingIncomeText.new()

	add_child(invalid_income)

	var invalid_started: bool = invalid_income.play(0)

	assert(not invalid_started)

	invalid_income.queue_free()

	print("[PASS] Invalid income validation")

	# Create a second independent effect.
	var second_income := FloatingIncomeText.new()

	second_income.position = Vector2(900, 360)

	add_child(second_income)

	var second_started: bool = (
		second_income.play(1250000)
	)

	assert(second_started)

	assert(
		second_income.get_display_text()
		== "+Rp1.250.000"
	)

	assert(
		income.get_display_text()
		== "+Rp5.000"
	)

	print("[PASS] Independent income instances")

	# Validate movement and fade.
	var initial_position: Vector2 = income.position

	await get_tree().create_timer(0.6).timeout

	assert(is_instance_valid(income))
	assert(income.position.y < initial_position.y)

	print("[PASS] Floating movement")

	assert(income.modulate.a < 1.0)
	assert(income.modulate.a > 0.0)

	print("[PASS] Fade animation")

	# Validate automatic cleanup.
	var deadline: int = Time.get_ticks_msec() + 5000

	while (
		is_instance_valid(income)
		or is_instance_valid(second_income)
	):
		assert(Time.get_ticks_msec() < deadline)

		await get_tree().process_frame

	print("[PASS] Automatic income feedback cleanup")

	# Visual effects must never change the economy.
	assert(GameState.get_money() == initial_money)

	print("[PASS] Economy isolation")

	print(
		"[SUCCESS] All IncomeFeedback tests passed!"
	)
