extends Control
## The game's vocabulary: one icon, one word and one color for everything that comes up again and again.
## Every screen takes them from here, so a sign always means the same thing. Each has its own shape as well as a color.

const Kit := preload("res://ui/kit.gd")

const INVESTIGATION := Kit.AQUA
const COURT := Kit.GOLD
const NEW := Kit.CORAL
const GOOD := Color("7fcf9a")
const BAD := Color("ff8f7d")

## icon -> [color, what it means]. The meaning is also its tooltip.
const MEANING := {
	"person": [Kit.WHITE, "A person"],
	"place": [Kit.WHITE, "A place"],
	"evidence": [Kit.WHITE, "Evidence. The number is on its marker, in the Case File and in court"],
	"statement": [Kit.WHITE, "Something a person told you"],
	"topic": [Kit.WHITE, "A subject to ask about"],
	"new": [NEW, "New since you last looked"],
	"shown": [Kit.WHITE, "They'll see what you have"],
	"broken": [BAD, "They've taken this back"],
	"asked": [Kit.MUTED, "You've already asked them"],
	"sent": [Kit.MUTED, "Sent to the lab or Records"],
	"pinned": [INVESTIGATION, "On your theory board"],
	"heard": [GOOD, "The jury has heard this"],
	"doubt": [BAD, "The jury has heard this and doubts it"],
	"out": [BAD, "The judge has kept this out"],
	"clock": [Kit.GOLD, "This won't wait"],
	"done": [Kit.MUTED, "Done"],
	"lab": [Kit.WHITE, "The crime lab"],
	"records": [Kit.WHITE, "The Records room"],
	"judge": [COURT, "A judge"],
	"talk": [Kit.WHITE, "Talk"],
	"look": [Kit.WHITE, "Look closely"],
	"technique": [Kit.GOLD, "A technique. It works once in the case"],
}
const SECTIONS := {"person": "People", "place": "Places", "evidence": "Evidence", "statement": "Statements", "topic": "Subjects"}

## Words of the trade. They open a summary wherever they appear in a text, the same way names do.
const TERMS := {
	"patience": ["Patience", "How long someone will keep talking to you. Most questions use some up. A detective who can slow things down gives it back."],
	"pin down": ["Pin down", "Get one exact detail, or ask how they know. Someone who has been pinned down can't quietly change the story later."],
	"confront": ["Confront", "Put proof against something they said. If it contradicts them, the story breaks. If it doesn't, they lose patience and know what you have."],
	"warrant": ["Search warrant", "A judge's permission to search a place. The defense can attack it later, so the grounds matter."],
	"motion": ["Motion to suppress", "The defense asks the judge to keep something out because of how the police got it. A thin warrant can lose what it found."],
	"hearsay": ["Hearsay", "Repeating what somebody else said. The jury has to hear it from the person who said it. What the defendant told the police is allowed."],
	"exhibit": ["Exhibit", "Evidence shown to the jury. A witness who can identify it has to bring it in."],
	"alibi": ["Alibi", "Proof that someone was somewhere else. The defense has to name the witness before the trial, so you can check."],
	"plea": ["Plea", "The defendant admits a lesser charge and there is no trial."],
	"objection": ["Objection", "Asking the judge to stop a question that breaks a rule. A bad objection uses up the judge's patience."],
	"technique": ["Technique", "Something a detective or prosecutor does well. Each one works once in the case."],
	"theory board": ["Theory board", "Who you think did it, and what you'd show a prosecutor to prove it. Nobody will tell you if you're right."],
}
const NUMBERS := ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

var _kind := ""
var _color := Color.WHITE


static func icon(kind: String, size := 18, color := Color.TRANSPARENT) -> Control:
	var node: Control = load("res://ui/inquiry/signs.gd").new()
	node._kind = kind
	node._color = MEANING[kind][0] if color.a == 0 else color
	node.custom_minimum_size = Vector2(size, size)
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func word(count: int) -> String:
	return NUMBERS[count] if count < NUMBERS.size() else "many"


## "two shifts", "one shift"
static func count(number: int, thing: String) -> String:
	return "%s %s%s" % [word(number), thing, "" if number == 1 else "s"]


static func capital(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


static func sentence(text: String) -> String:
	return capital(text) + "."


## "1984-10-30" -> "October 30, 1984"
static func long_date(date: String, days := 0) -> String:
	var time := Time.get_unix_time_from_datetime_string(date) + days * 86400
	var when := Time.get_datetime_dict_from_unix_time(time)
	return "%s %d, %d" % [MONTHS[when["month"] - 1], when["day"], when["year"]]


func _draw() -> void:
	var s := minf(size.x, size.y)
	var at := func(x: float, y: float) -> Vector2: return Vector2(x, y) * s
	var w := maxf(1.6, s * 0.1)
	var path := func(points: Array, closed := false) -> void:
		var line := PackedVector2Array(points.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]) * s))
		if closed:
			line.append(line[0])
		draw_polyline(line, _color, w, true)
	match _kind:
		"person":
			draw_circle(at.call(0.5, 0.3), s * 0.2, _color)
			draw_arc(at.call(0.5, 0.95), s * 0.34, PI, TAU, 16, _color, w * 1.6, true)
		"place":
			draw_arc(at.call(0.5, 0.38), s * 0.27, PI * 0.85, TAU + PI * 0.15, 16, _color, w, true)
			path.call([[0.26, 0.5], [0.5, 0.94], [0.74, 0.5]])
			draw_circle(at.call(0.5, 0.38), s * 0.09, _color)
		"evidence":
			path.call([[0.3, 0.12], [0.7, 0.12], [0.9, 0.88], [0.1, 0.88]], true)
			path.call([[0.5, 0.35], [0.5, 0.68]])
		"statement":
			path.call([[0.08, 0.14], [0.92, 0.14], [0.92, 0.66], [0.46, 0.66], [0.26, 0.9], [0.26, 0.66], [0.08, 0.66]], true)
		"talk":
			path.call([[0.08, 0.14], [0.92, 0.14], [0.92, 0.66], [0.46, 0.66], [0.26, 0.9], [0.26, 0.66], [0.08, 0.66]], true)
			path.call([[0.28, 0.4], [0.72, 0.4]])
		"topic":
			path.call([[0.5, 0.08], [0.92, 0.5], [0.5, 0.92], [0.08, 0.5]], true)
		"new":
			for i in 4:
				var turn := Vector2.from_angle(i * PI / 4) * s * 0.42
				draw_line(at.call(0.5, 0.5) - turn, at.call(0.5, 0.5) + turn, _color, w, true)
		"shown", "look":
			path.call([[0.05, 0.5], [0.3, 0.26], [0.7, 0.26], [0.95, 0.5], [0.7, 0.74], [0.3, 0.74]], true)
			draw_circle(at.call(0.5, 0.5), s * 0.13, _color)
		"broken":
			path.call([[0.62, 0.05], [0.34, 0.42], [0.62, 0.5], [0.36, 0.95]])
			path.call([[0.08, 0.5], [0.24, 0.5]])
			path.call([[0.76, 0.5], [0.92, 0.5]])
		"asked", "done", "heard":
			path.call([[0.14, 0.54], [0.4, 0.8], [0.88, 0.22]])
			if _kind == "heard":
				path.call([[0.1, 0.95], [0.9, 0.95]])
		"doubt":
			path.call([[0.06, 0.55], [0.22, 0.35], [0.4, 0.4], [0.6, 0.62], [0.78, 0.66], [0.94, 0.45]])
			path.call([[0.1, 0.92], [0.9, 0.92]])
		"out":
			draw_arc(at.call(0.5, 0.5), s * 0.4, 0, TAU, 24, _color, w, true)
			path.call([[0.24, 0.24], [0.76, 0.76]])
		"sent":
			path.call([[0.08, 0.5], [0.88, 0.5]])
			path.call([[0.6, 0.22], [0.9, 0.5], [0.6, 0.78]])
		"pinned":
			draw_circle(at.call(0.5, 0.3), s * 0.22, _color)
			path.call([[0.5, 0.45], [0.5, 0.95]])
		"clock":
			draw_arc(at.call(0.5, 0.5), s * 0.4, 0, TAU, 24, _color, w, true)
			path.call([[0.5, 0.24], [0.5, 0.52], [0.7, 0.62]])
		"lab":
			path.call([[0.4, 0.08], [0.4, 0.4], [0.12, 0.9], [0.88, 0.9], [0.6, 0.4], [0.6, 0.08]])
			path.call([[0.28, 0.66], [0.72, 0.66]])
		"records":
			path.call([[0.08, 0.84], [0.08, 0.2], [0.4, 0.2], [0.5, 0.34], [0.92, 0.34], [0.92, 0.84]], true)
		"judge":
			path.call([[0.3, 0.14], [0.68, 0.5]])
			path.call([[0.16, 0.44], [0.46, 0.12]])
			path.call([[0.48, 0.32], [0.92, 0.76]])
			path.call([[0.08, 0.92], [0.6, 0.92]])
		"technique":
			path.call([[0.58, 0.05], [0.2, 0.56], [0.5, 0.56], [0.42, 0.95], [0.8, 0.42], [0.5, 0.42]], true)
