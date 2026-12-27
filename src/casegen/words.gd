extends RefCounted
## Turns case data into text: slots, times, dates and descriptions.

const WEEKDAYS := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const DAY := 1440


## Replaces {slots}. A slot with a capital first letter that has no value of its own gets the value of the lowercase one, capitalized.
static func fill(text: String, slots: Dictionary) -> String:
	for depth in 4:
		var start := text.find("{")
		if start < 0:
			break
		var out := ""
		var from := 0
		while start >= 0:
			var stop := text.find("}", start)
			if stop < 0:
				break
			var key := text.substr(start + 1, stop - start - 1)
			out += text.substr(from, start - from)
			if slots.has(key):
				out += str(slots[key])
			elif slots.has(key.left(1).to_lower() + key.substr(1)):
				out += capital(fill(str(slots[key.left(1).to_lower() + key.substr(1)]), slots))
			else:
				out += "{" + key + "}"
			from = stop + 1
			start = text.find("{", from)
		text = out + text.substr(from)
	return text.replace("..", ".")


## $1,170
static func money(amount: int) -> String:
	@warning_ignore("integer_division")
	return "%d,%03d" % [amount / 1000, amount % 1000] if amount >= 1000 else str(amount)


static func capital(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


static func minutes(clock_text: String) -> int:
	var parts := clock_text.split(":")
	return int(parts[0]) * 60 + int(parts[1])


## 9:18 p.m.
static func clock(t: int) -> String:
	var m := posmod(t, DAY)
	return "%s %s" % [short_clock(t), "a.m." if m < 720 else "p.m."]


static func short_clock(t: int) -> String:
	var m := posmod(t, DAY)
	@warning_ignore("integer_division")
	var hour := (m / 60 + 11) % 12 + 1
	return "%d:%02d" % [hour, m % 60]


## How a person gives a time: to the nearest five minutes.
static func around(t: int) -> String:
	return "around " + short_clock(roundi(t / 5.0) * 5)


## The calendar day that is `offset` days after the crime.
static func date_of(case: Dictionary, offset := 0) -> Dictionary:
	return Time.get_datetime_dict_from_unix_time((case["day"] + offset) * 86400)


static func weekday(case: Dictionary, t := 0) -> String:
	return WEEKDAYS[date_of(case, floori(t / float(DAY)))["weekday"]]


static func date_text(case: Dictionary, t := 0) -> String:
	var date := date_of(case, floori(t / float(DAY)))
	return "%s %d, %d" % [MONTHS[date["month"] - 1], date["day"], date["year"]]


## Tue, Apr 24
static func short_date(case: Dictionary, t: int) -> String:
	var date := date_of(case, floori(t / float(DAY)))
	return "%s, %s %d" % [WEEKDAYS[date["weekday"]].left(3), MONTHS[date["month"] - 1].left(3), date["day"]]


static func listing(names: Array) -> String:
	if names.size() < 2:
		return "".join(names)
	return ", ".join(names.slice(0, -1)) + " and " + names[-1]


## "a tall, thin man with a limp in a denim jacket". Only the attributes in `seen` are used.
static func describe(seen: Dictionary, person: Dictionary, cover := "") -> String:
	var shape: Array[String] = []
	for key: String in ["height", "build"]:
		if seen.has(key):
			shape.append(seen[key])
	var text := ", ".join(shape)
	text = ("a %s " % text if text != "" else "a ") + ("man" if person["sex"] == "m" else "woman")
	var features: Array[String] = []
	if seen.has("hair"):
		features.append(person["hair"])
	if seen.has("mark"):
		features.append(person["mark"]["text"])
	if not features.is_empty():
		text += " with " + " and ".join(features)
	if seen.has("clothes"):
		text += (", in " if not features.is_empty() else " in ") + str(seen["clothes"])
	if cover != "":
		text += ", " + cover
	return text


static func vehicle(car: Dictionary) -> String:
	return "%s %s" % [car["color"], car["kind"]]


## The slots that describe one person.
static func person_slots(person: Dictionary) -> Dictionary:
	var man: bool = person["sex"] == "m"
	return {
		"P": person["name"], "F": person["first"],
		"he": "he" if man else "she", "him": "him" if man else "her", "his": "his" if man else "her",
		"job": person["job"], "firm": person["firm"], "firm_has": person["firm_has"], "initials": person["initials"],
		"garment": person["clothes"].split(" ")[-1], "clothes": person["clothes"], "errand": person.get("errand", ""), "own_thing": person.get("own_thing", ""), "own_price": person.get("own_price", 0), "paid": person.get("paid", 0),
		"need_does": person.get("need", {}).get("does", ""), "smoke": person["smoke"], "blood": person["blood"], "shoe": person["shoe"], "life": person["life"],
		"haunt": person["haunt"]["name"], "haunt_staff": person["haunt"]["staff"],
		"vehicle": vehicle(person["vehicle"]) if not person["vehicle"].is_empty() else "car",
		"link": person.get("link", {}).get("text", ""), "room": person["home"]["room"],
	}
