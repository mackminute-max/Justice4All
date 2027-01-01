extends RefCounted
## Turns moments of the investigation into comic pages. The case's own panels come from its data, and the shared ones are the same for every case.

const Investigation := preload("res://src/investigation/investigation.gd")

const ARRIVE := {"moment": "moment-arrive-day", "see": "A police car outside, seen across an empty parking lot"}
const FORENSICS := {"moment": "moment-forensics", "see": "A row of paper evidence bags, sealed and labeled"}
const LIGHTS_OFF := {"moment": "moment-lights-off", "see": "The empty place, with the last light going off"}
const DAY := {"mood": "mood-city-day", "see": "Miami's skyline in the morning, behind palm trees"}
const NIGHT := {"mood": "mood-city-night", "see": "Miami at night, all lit windows"}
const KNOCK := {"moment": "moment-knock", "see": "A fist about to knock, and a folded paper"}
const DOOR := {"moment": "moment-door", "see": "A door standing open"}
const RECORDER := {"moment": "moment-recorder", "see": "A tape recorder on a table, both reels turning"}
const LAWYER := {"moment": "moment-lawyer", "see": "A telephone, slid across a table"}
const HANDCUFFS := {"moment": "moment-handcuffs", "see": "Handcuffs, closed"}
const BACK_SEAT := {"moment": "moment-back-seat", "see": "The back seat of a police car, through the wire"}
const STATION := {"moment": "moment-station", "see": "The station doors at night"}
const DRAWER := {"moment": "moment-drawer", "see": "A file drawer, sliding shut on a folder"}
const FILE_LANDS := {"moment": "moment-file-lands", "see": "A thick folder landing on a desk"}


static func intro(data: Dictionary) -> Array:
	var half := ceili(data["intro"].size() / 2.0)
	return [{"title": data["title"], "note": "", "panels": data["intro"].slice(0, half)}, {"title": data["title"], "note": "", "panels": data["intro"].slice(half)}]


## The five pages after New Game. The front page is looked up once here, so a panel only holds what it draws.
static func opening(campaign: Dictionary) -> Array:
	var pages: Array = campaign["pages"].duplicate(true)
	for page: Dictionary in pages:
		for panel: Dictionary in page["panels"]:
			if panel.has("front_page"):
				panel["front_page"] = campaign["front_pages"][panel["front_page"]]
	return pages


static func arrival(inv: Investigation) -> Array:
	var panels: Array = inv.data.get("drive", [ARRIVE]).duplicate(true)
	if not panels[0].has("words"):
		panels[0]["words"] = "%s. %s." % [inv.time_name(), inv.data["places"][inv.data["scene"]["place"]]["name"]]
	for by: String in inv.setup["detectives"]:
		panels.append({"person": [by, "calm"], "see": inv.detective(by)["name"], "who": inv.detective(by)["name"], "says": inv.data["arrives"][by]})
	return [{"title": inv.time_name(), "note": "", "panels": panels}]


static func release() -> Array:
	return [{"title": "The scene is released", "note": "", "panels": [FORENSICS.merged({"words": "Forensics takes what has a marker to the District."}), LIGHTS_OFF.merged({"words": "The rest is swept up and gone."})]}]


static func shift(inv: Investigation) -> Array:
	var morning: bool = inv.first_half()
	var words: String = "%d half shift%s left%s." % [inv.blocks_left(), "" if inv.blocks_left() == 1 else "s", "" if inv.arrest.is_empty() else " before the first appearance"]
	if inv.blocks_left() <= 0:
		words = "The lieutenant wants an arrest tonight, or the case goes in a drawer." if inv.arrest.is_empty() else "The State Attorney's Office is waiting for the file."
	return [{"title": inv.time_name(), "note": "", "panels": [(DAY if morning and inv.blocks_left() > 0 else NIGHT).merged({"words": words})]}]


static func interrogation(inv: Investigation, person: String) -> Array:
	return [{"title": "The interview room", "note": "", "panels": [RECORDER.merged({"words": "%s. %s is brought up from the cells." % [inv.time_name(), inv.card(person)["title"]]})]}]


## The sergeant on the front desk.
static func _varney(inv: Investigation, says: String) -> Dictionary:
	var name_: String = inv.rules["squad"]["varney"]["name"]
	return {"person": ["varney", "calm"], "see": name_, "who": name_, "says": says}


## Nobody is under arrest, so nobody reads them anything.
static func sits_down(inv: Investigation, person: String) -> Array:
	var pressed: bool = inv.court["voluntary"].back()["how"] == "pressure"
	var here: Array = inv.rules["varney"]["visitor"]
	return [{"title": "The interview room", "note": "", "panels": [_varney(inv, here[(inv.court["voluntary"].size() - 1) % here.size()]), RECORDER.merged({"words": "%s. %s came in%s. Nobody is under arrest, and the door isn't locked." % [inv.time_name(), inv.card(person)["title"], " after some pressure" if pressed else ""]})]}]


static func walks_out(inv: Investigation, person: String) -> Array:
	return [{"title": "The door isn't locked", "note": "", "panels": [DOOR.merged({"words": "%s gets up and leaves. Nobody can say no." % inv.card(person)["title"]})]}]


static func wants_lawyer(inv: Investigation, person: String) -> Array:
	return [{"title": "No more questions", "note": "", "panels": [LAWYER.merged({"words": "%s has asked for a lawyer. Nobody asks anything else." % inv.card(person)["title"]})]}]


static func admission(inv: Investigation, person: String) -> Array:
	return [{"title": "On tape", "note": "", "panels": [RECORDER.merged({"who": "%s's version" % inv.card(person)["title"], "words": "The reels keep turning. It's all on tape, and %s signs the statement." % inv.card(person)["title"]})]}]


static func warrant(inv: Investigation, place: String) -> Array:
	return [{"title": "The search warrant", "note": "", "panels": [KNOCK.merged({"words": "%s. The judge has signed." % inv.data["places"][place]["name"]}), DOOR.merged({"words": "\"Police. We have a warrant.\""})]}]


static func consent(inv: Investigation, place: String) -> Array:
	return [{"title": "With permission", "note": "", "panels": [DOOR.merged({"words": "%s. %s has said the detectives may look around, and signs a form that says so." % [inv.data["places"][place]["name"], inv.card(inv.consents[place])["title"]]})]}]


## The cuffs, the ride and the booking desk.
static func arrest(inv: Investigation) -> Array:
	var who: String = inv.card(inv.arrest["person"])["title"]
	return [
		{"title": "The arrest", "note": "", "panels": [HANDCUFFS.merged({"words": "%s. %s is under arrest." % [inv.arrest["when"], who] if inv.arrest["how"] == "go" else "%s. A patrol car picks up %s and calls in a 39." % [inv.arrest["when"], who]}),
			BACK_SEAT.merged({"words": "Nobody says anything on the way in."}), STATION.merged({"words": "Photograph, fingerprints, property envelope."}), _varney(inv, inv.rules["varney"]["booking"][0])]},
	]


## The judge, about a day later, who only wants to know one thing.
static func first_appearance(inv: Investigation, hearing: Dictionary) -> Array:
	var who: String = inv.card(hearing["person"])["title"]
	var bench: Array = [{"room": "courtroom", "see": "A courtroom, nearly empty", "who": "The judge", "words": inv.rules["first_appearance"]["held" if hearing["held"] else "released"].format({"who": who})}]
	if not hearing["held"]:
		bench.append(DOOR.merged({"words": "%s walks out beside a public defender. From now on, the police talk to the lawyer." % who}))
	return [{"title": "First appearance", "note": "", "panels": bench}]


## The file goes across town.
static func handed_over(_inv: Investigation) -> Array:
	return [{"title": "The State Attorney", "note": "", "panels": [FILE_LANDS.merged({"words": "The file lands on a desk across town."}), {"room": "state-attorney-day", "see": "The State Attorney's Office: tall windows, law books, wood paneling", "words": "From here, somebody has to prove it."}]}]


## One of them stays at the door, and the other drives back.
static func secured(inv: Investigation, place: String) -> Array:
	var two: Array = inv.setup["detectives"].map(func(by: String) -> String: return str(inv.detective(by)["name"]).get_slice(" ", 0))
	return [{"title": "Nobody touches anything", "note": "", "panels": [DOOR.merged({"words": "%s stays at %s. Nobody goes in, and nothing comes out." % [two[1], inv.data["places"][place]["short"]]}), {"mood": "mood-city-day", "see": "Miami's skyline, behind palm trees", "words": "%s drives back to write it up." % two[0]}]}]


static func unsolved(inv: Investigation) -> Array:
	return [{"title": "Unsolved", "note": "", "panels": [DRAWER.merged({"words": "Nobody is charged. The file goes in a drawer, and stays open."})]}]


## The newest thing a person has said in each part of their story: [statement, panel].
static func story(inv: Investigation, person: String) -> Array:
	var out := []
	for part: Array in inv.data["versions"].get(person, []):
		for entry: Array in part:
			if entry[0] in inv.case_file and not inv.replaced.has(entry[0]):
				out.append(entry)
				break
	return out


## A person's version, drawn from what they have said. Black still means nobody has described it.
static func version(inv: Investigation, entries: Array, changed: bool) -> Array:
	var who: String = inv.card(inv.card(entries[0][0])["by"])["title"]
	return [{"title": "%s, again" % who if changed else "%s's version" % who, "note": "", "panels": entries.map(func(entry: Array) -> Dictionary:
		return (entry[1] as Dictionary).merged({"who": "%s says" % who, "says": inv.card(entry[0])["text"]}))}]
