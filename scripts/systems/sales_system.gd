extends RefCounted

const ICED_TEA_PRICE: int = 5000


static func sell_iced_tea() -> void:
	GameState.add_money(ICED_TEA_PRICE)