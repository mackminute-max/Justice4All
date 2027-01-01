extends Control
## The jury couldn't agree, or was sent home. The other side will hear one more offer, and otherwise the State lets the case go.

const Look := preload("res://ui/look/look.gd")
const TalksSheet := preload("res://ui/court/talks_sheet.gd")

var host: Control
var _charge := ""
var _rec := "middle"
var _focus: Button


func _init(on: Control) -> void:
	host = on
	_charge = on.trial.charge


func _ready() -> void:
	_build()


func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_focus = null
	var trial = host.trial
	add_child(Look.backdrop("res://art/rooms/courtroom.png", "The courtroom, almost empty: the judge's bench, and six empty chairs in the jury box"))
	add_child(Look.title_card("No verdict", "State Attorney", host.when(), Look.GOLD))
	host.signs(self)
	var words: Array = trial.rules["split"][trial.split]
	var brief := Look.column([Look.wrapped("A HUNG JURY" if trial.split == "hung" else "A MISTRIAL", 32, Look.TITLE), Look.line()], 10)
	for text: String in words:
		_say(brief, text, 16)
	_say(brief, "%s was charged with %s." % [trial.title_of(trial.defendant), trial.rules["charges"][trial.charge]["short"]])
	var out := Look.button("Let the case go", func() -> void:
		host.note("Let the case go?", "%s goes home, and can't be tried for this again. The file stays in the records." % trial.title_of(trial.defendant), [{"text": "Let it go", "call": host.send.bind({"type": "drop"})}]), Look.PAPER, 20)
	out.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(Look.place(Look.box(Look.column([Look.scroll(brief), out], 10), Look.PAPER, 16), 16, 146, 400, 556))
	var page := Look.column([], 10)
	var foot := Look.row([], 12)
	TalksSheet.fill(self, page, foot)
	add_child(Look.place(Look.box(Look.column([Look.wrapped("THE LAST OFFER", 32, Look.TITLE), Look.line(), Look.scroll(page), foot], 8), Look.PAPER, 16), 432, 84, 830, 618))
	Look.focus(_focus if _focus != null else out)


func _say(page: VBoxContainer, words: String, points := 15.0) -> void:
	page.add_child(Look.wrapped(words, points))


func _send(command: Dictionary) -> void:
	if host.send(command, true):
		if host.trial.stage == "split":
			_build()
		else:
			host.refresh()


## What's here that may be new to the player. See tutorials.gd.
func lessons() -> Array:
	return ["last_offer"]
