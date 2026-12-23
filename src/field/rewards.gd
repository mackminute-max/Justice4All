extends RefCounted
## Scene rewards. Offers favor abilities the player does not own yet. A duplicate appears only
## when there are not enough new abilities left to fill the offer.

const RngStream := preload("res://src/core/rng_stream.gd")


## open_questions: visible tags such as "dead_lead" or "reluctant_witness"
static func offer(deck: Dictionary, unlocked: Array, actions: Dictionary, open_questions: Array,
		rules: Dictionary, rng: RngStream) -> Array[String]:
	var fresh := unlocked.filter(func(id: String) -> bool: return deck.get(id, 0) == 0)
	var useful := fresh.filter(func(id: String) -> bool:
		return actions[id]["answers"].any(func(tag: String) -> bool: return tag in open_questions))
	var duplicates := deck.keys().filter(func(id: String) -> bool:
		return deck[id] > 0 and deck[id] < rules["copies_cap"])
	var offers: Array[String] = []
	_draw(offers, useful, 1, rng)  # One offer answers something the player can already see.
	_draw(offers, fresh, rules["offers"], rng)
	_draw(offers, duplicates, rules["offers"], rng)
	return offers


static func _draw(offers: Array[String], pool: Array, size: int, rng: RngStream) -> void:
	var left := pool.filter(func(id: String) -> bool: return id not in offers)
	left.sort()  # Same seed, same offers, whatever order the pool was built in.
	while offers.size() < size and not left.is_empty():
		var index := rng.below(left.size())
		offers.append(left[index])
		left.remove_at(index)
