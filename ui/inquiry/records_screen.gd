extends Control
## The closed door: finished cases and what really happened. A development tool.
## Opening one marks its record, so a later version can show that the player looked.

const Catalog := preload("res://src/io/catalog.gd")
const Kit := preload("res://ui/kit.gd")
const Signs := preload("res://ui/inquiry/signs.gd")

const OUTCOMES := {"none": "Nobody was arrested", "guilty": "Convicted", "overturned": "Convicted, then thrown out", "acquitted": "Found not guilty", "dismissed": "Dismissed by the judge",
	"plea": "Took a plea", "dropped": "Charge dropped"}

var _main: Control
var _open := -1


func _init(main: Control) -> void:
	_main = main


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var records: Array = _main.records
	var list := Kit.column([], 10)
	for i in range(records.size() - 1, -1, -1):
		list.add_child(_record(i, records[i]))
	if records.is_empty():
		list.add_child(Kit.wrapped("No finished cases yet.", 17, Kit.MUTED))
	add_child(Kit.page(Kit.column([Kit.label("Behind the closed door", 32, Kit.WHITE, Kit.HEAD),
		Kit.wrapped("What really happened in each finished case. Opening one leaves a mark (*) on its record.", 16, Kit.MUTED), Kit.scroll(list),
		Kit.row([Kit.button("Close the door", _main.show_title, true, 18)])], 12)))


func _record(i: int, record: Dictionary) -> Control:
	var case: Dictionary = Catalog.load_json("res://data/inquiry/%s.json" % record["case"])
	var who: String = "" if record["arrested"] == "" else case["cards"][record["arrested"]]["title"] + ". "
	var parts := [Kit.wrapped(record["title"] + ("*" if record.get("opened", false) else ""), 20, Kit.INK, Kit.BOLD), Kit.wrapped("%s. %s%s." % [Signs.long_date(record["date"]), who, OUTCOMES[record["outcome"]]], 16, Kit.INK_SOFT)]
	if _open != i:
		parts.append(Kit.row([Kit.button("Show what really happened", func() -> void:
			_open = i
			_main.open_record(i)
			_build(), false, 16)]))
	else:
		parts.append(Kit.wrapped(case["truth"]["text"], 17, Kit.INK, Kit.TYPED))
		var missed: Array = record["truth"]["missed"].map(func(id: String) -> String: return case["cards"][id]["title"])
		parts.append(Kit.wrapped("Never found: %s." % ", ".join(missed) if not missed.is_empty() else "You found everything that mattered.", 16, Kit.INK_SOFT))
	return Kit.panel(Kit.column(parts, 8), Kit.PAPER, 16)
