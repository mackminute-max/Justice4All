extends RefCounted
## Builds the Case File list shared by the field and review screens.

const Kit := preload("res://ui/kit.gd")
const LEVEL_NAMES := ["Uncertain", "Probable", "Strong"]


static func list(run: RefCounted) -> Control:
	var items := Kit.column([], 7)
	var ids: Array = run.cards.keys()
	ids.reverse()  # Newest first.
	for id: String in ids:
		items.add_child(entry(run, id))
	if ids.is_empty():
		items.add_child(Kit.wrapped("Nothing yet. What you learn is filed here.", 15, Kit.MUTED))
	return items


static func entry(run: RefCounted, id: String) -> Control:
	var card: Dictionary = run.case_data["cards"][id]
	var held: Dictionary = run.cards[id]
	var standing: String = "Disputed" if held["disputed"] else LEVEL_NAMES[held["level"]]
	var about := standing
	if card.has("subject"):
		var suspect: String = run.case_data["suspects"][card["subject"]]["name"]
		about += ", %s %s" % ["points to" if card["supports"] else "points away from", suspect]
	return Kit.panel(Kit.column([
		Kit.wrapped(card["title"], 16, Kit.INK, Kit.TYPED),
		Kit.wrapped(card["text"], 15, Kit.INK),
		Kit.wrapped(about, 14, Kit.INK_SOFT, Kit.BOLD),
	], 1), Kit.PAPER_DIM if held["disputed"] else Kit.PAPER, 10)
