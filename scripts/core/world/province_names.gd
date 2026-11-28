class_name ProvinceNames
extends RefCounted
## Fantasy place names from syllables (deterministic with the given rng). Language-neutral on purpose.

const START := ["Al", "Bel", "Cor", "Dar", "El", "Fen", "Gal", "Hal", "Ir", "Kar", "Lor", "Mor", "Nor", "Or",
		"Pel", "Quel", "Ran", "Sil", "Tor", "Ul", "Val", "Wen", "Yr", "Zar", "Ash", "Bran", "Cal", "Dun", "Eld",
		"Gry", "Hel", "Iva", "Kel", "Lin", "Mir", "Ost", "Riv", "Sto", "Thal", "Vey"]
const MIDDLE := ["a", "e", "i", "o", "an", "en", "ar", "or", "el", "il", "ra", "ri", "do", "va", "ne", "the"]
const END := ["dor", "mar", "wyn", "heim", "gard", "ford", "vale", "moor", "fell", "wick", "ston", "dell", "ria",
		"lia", "nor", "rath", "mont", "burg", "holm", "reach", "mere", "fall", "crest", "ven", "tal"]


static func generate(rng: RandomNumberGenerator, count: int) -> PackedStringArray:
	var out: PackedStringArray = []
	var used := {}
	while out.size() < count:
		var n: String = START[rng.randi() % START.size()]
		if rng.randf() < 0.45:
			n += MIDDLE[rng.randi() % MIDDLE.size()]
		n += END[rng.randi() % END.size()]
		if used.has(n) and used.size() < 3000:
			continue
		used[n] = true
		out.append(n)
	return out
