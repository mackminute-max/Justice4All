extends RefCounted
## Opposed d10 contest shared by the investigation and the courtroom.

const BONUS_CAP := 3


## Situational bonuses are capped per side. Difficulty is added outside the cap.
static func capped(bonus: int) -> int:
	return clampi(bonus, -BONUS_CAP, BONUS_CAP)


static func band(margin: int) -> String:
	if margin <= -5:
		return "unresolved"
	if margin < 0:
		return "uncertain"
	if margin == 0:
		return "inconclusive"
	if margin <= 2:
		return "probable"
	if margin <= 5:
		return "strong"
	return "conclusive"


## Exact chance that d10 + advantage - d10 is at least margin.
static func chance_at_least(advantage: int, margin: int) -> float:
	var pairs := 0
	for difference in range(-9, 10):
		if difference + advantage >= margin:
			pairs += 10 - absi(difference)
	return pairs / 100.0
