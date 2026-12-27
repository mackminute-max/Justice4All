extends "res://ui/look/stage.gd"
## What both halves of the game share on top of the stage: the paper buttons at the top right, the text size, and comic pages.

const ComicPage := preload("res://ui/look/comic_page.gd")
const SafeSave := preload("res://src/io/safe_save.gd")

signal left


## Opens the Case File. Each half shows its own.
func open_file() -> void:
	pass


## What that is called where the player is now.
func file_name() -> String:
	return "Case File"


## The two paper buttons at the top right of every screen, and the text size.
func signs(on: Control, main := "", action := Callable(), icon := "done") -> void:
	var right := 19.0
	if main != "":
		var big := Look.sign_button(main, icon, action, Look.CORAL, right)
		on.add_child(big)
		right += big.custom_minimum_size.x + 9
	var file := Look.sign_button(file_name(), "file", open_file, Look.TEAL, right)
	on.add_child(file)
	right += file.custom_minimum_size.x + 9
	var letters := Look.button("", bigger, Look.PAPER)
	letters.tooltip_text = "Larger text"
	letters.add_child(Look.place(Look.symbol("letters", 28), 10, 10))
	on.add_child(Look.place(letters, Look.STAGE.x - right - 48, 15, 48, 49))


## Text size goes round three steps.
func bigger() -> void:
	Look.text_scale = Look.SIZES[(Look.SIZES.find(Look.text_scale) + 1) % Look.SIZES.size()]
	theme = Look.theme()
	if screen.has_method("_build"):
		screen._build()


## A comic page as a whole screen. "after" runs when it ends or is skipped.
func play(pages: Array, last: String, after: Callable) -> void:
	var page := ComicPage.new(pages, last)
	page.finished.connect(after)
	show_screen(page)


## A comic page over the screen, to look at again.
func replay(pages: Array, last: String, after := close_sheet) -> void:
	var page := ComicPage.new(pages, last)
	page.finished.connect(after)
	open_sheet(page)
