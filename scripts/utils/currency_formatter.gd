
extends RefCounted


static func format_rupiah(amount: int) -> String:
	var digits: String = str(amount)
	var prefix: String = "Rp "

	if digits.begins_with("-"):
		digits = digits.substr(1)
		prefix = "-Rp "

	var formatted: String = ""

	for i in range(digits.length()):
		if i > 0 and (digits.length() - i) % 3 == 0:
			formatted += "."

		formatted += digits[i]

	return prefix + formatted
