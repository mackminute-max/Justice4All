extends RefCounted
## Everything a character says, in the comic lettering and in a round balloon. What they do is told on square paper in the typed face.
## Every piece has a fixed size, so a conversation can be cut into pages before it's on the screen.

const Look := preload("res://ui/look/look.gd")

const LETTERS := 21.0
const GAP := 10.0
const _WHO := "(?:he|she|they|the [a-z]+|somebody|(?:M(?:r|rs|s)\\. )?(?:[A-Z][a-z]+ ?){1,3})"

static var _tag: RegEx


## Cuts "Red," she says. "It's blue." She sits down. into [[true, Red. It's blue.], [false, She sits down.]].
## The balloon already shows who is talking, so "she says" goes. A quote in the middle of a sentence is part of the telling.
static func pieces(text: String) -> Array:
	if _tag == null:
		_tag = RegEx.create_from_string("^\\s*(%s)?\\s*(?:says|asks)( at last)?(?: (?:[A-Z][a-z]*\\.? ?){1,4}?)?([.,])\\s*(and )?" % _WHO)
	var parts := text.split("\"")
	var out := []
	var telling := ""
	var joined := false  # the next quote carries on with the last one
	for i in parts.size():
		var part: String = parts[i]
		if i % 2 == 0:
			if not out.is_empty() and out[-1][0] and telling == "":
				var found := _tag.search(part)
				if found != null:
					var rest := part.substr(found.get_end())
					if found.get_string(4) != "":
						rest = found.get_string(1).left(1).to_upper() + found.get_string(1).substr(1) + " " + rest
					if found.get_string(3) == "." and out[-1][1].ends_with(","):
						out[-1][1] = out[-1][1].trim_suffix(",") + "."
					elif rest != "" and out[-1][1].ends_with(","):
						out[-1][1] = out[-1][1].trim_suffix(",") + "."
					part = rest
					joined = rest.strip_edges() == ""
			telling += part
			continue
		var before := telling.strip_edges()
		if i == parts.size() - 1 or part == "" or before != "" and before.right(1) not in [".", "!", "?", ":"]:
			telling += "\"" + part + ("\"" if i < parts.size() - 1 else "")
			continue
		if before != "":
			out.append([false, before])
		telling = ""
		if joined and before == "" and not out.is_empty():
			out[-1][1] += " " + part
		else:
			out.append([true, part])
		joined = false
	if telling.strip_edges() != "":
		out.append([false, telling.strip_edges()])
	return out


## Cuts words that would be taller than `most` into several balloons, between sentences.
static func portions(words: String, points: float, width: float, most: float, font: Font = Look.LETTERER) -> Array:
	var out := []
	var now := ""
	for sentence: String in _sentences(words):
		var longer := sentence if now == "" else now + " " + sentence
		if now != "" and Look.measure(longer, points, width, font).y > most:
			out.append(now)
			now = sentence
		else:
			now = longer
	out.append(now)
	return out


static func _sentences(words: String) -> Array:
	var out := []
	var from := 0
	for i in words.length() - 1:
		if words[i + 1] == " " and (words[i] in [".", "!", "?"] or words[i] == "\"" and i > 0 and words[i - 1] in [".", "!", "?"]):
			out.append(words.substr(from, i + 1 - from))
			from = i + 2
	out.append(words.substr(from))
	return out


## A balloon as wide as its words. `room` is the most it may take, with the tail.
static func balloon(words: String, room: float, tail := Vector2(-1, 0), points := LETTERS) -> Control:
	return Look.balloon(words, room, tail, points, 1000)


## What somebody does, on square paper.
static func told(words: String, room: float, points := 15.0) -> Control:
	var inner := room - 34
	var paper := Look.box(Look.fitted(words, points, Vector2(inner, Look.measure(words, points, inner).y + 2)), Look.PAPER, 14, 4, 3)
	paper.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return paper


## The balloons and papers for what a person in the picture says and does, each at most `most` tall.
static func shown(text: String, room: float, most: float) -> Array:
	var out := []
	for piece: Array in pieces(text):
		out.append_array(says(piece[1], room, most) if piece[0] else [told(piece[1], room)])
	return out


## The balloons for one person's words.
static func says(words: String, room: float, most: float, tail := Vector2(-1, 0), points := LETTERS) -> Array:
	var out := []
	for part: String in portions(words, points, room - 58, most - 32):
		var margin := MarginContainer.new()
		margin.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		margin.add_theme_constant_override("margin_left", 22 if tail != Vector2.ZERO else 0)
		margin.add_child(balloon(part, room - 22, tail, points))
		out.append(margin)
	return out


## What somebody out of the picture says, so the balloon has a name instead of a tail.
static func voice(name_: String, words: String, room: float, most: float) -> Array:
	var out := says(words, room - 14, most - 28, Vector2.ZERO, 19)
	out[0] = Look.column([Look.row([Look.box(Look.title(name_, 14), Look.PAPER, 5, 0, 2)]), out[0]], 1)
	return out


## Words and telling one under the other, for a note.
static func lines(text: String, points := 16.0) -> Control:
	var all := Look.column([], 10)
	for part: String in text.split("\n\n", false):
		for piece: Array in pieces(part):
			all.add_child(Look.wrapped(piece[1], points + 4, Look.LETTERER) if piece[0] else Look.wrapped(piece[1], points))
	return all


## Puts the pieces of each answer on as few pages as it takes. An answer always starts a page of its own.
static func pages(answers: Array, tall: float) -> Array:
	var out := []
	for answer: Array in answers:
		out.append([])
		var first := out.size()
		var used := 0.0
		for piece: Control in answer:
			var need := piece.get_combined_minimum_size().y
			if used > 0 and used + GAP + need > tall:
				out.append([])
				used = 0.0
			used += need + (GAP if used > 0 else 0.0)
			out[-1].append(piece)
		# Nobody should have to turn the page for one last line, so another comes along with it.
		if out.size() > first and out[-1].size() == 1 and out[-2].size() > 2 and height(out[-2].slice(-1) + out[-1]) <= tall:
			out[-1].push_front(out[-2].pop_back())
	return out


static func height(pieces_: Array) -> float:
	return pieces_.reduce(func(sum: float, piece: Control) -> float: return sum + piece.get_combined_minimum_size().y + GAP, -GAP)
