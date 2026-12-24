#!/usr/bin/env python3
"""Reviews generated cases for what the fairness check doesn't look at: how alike they are, whether the
circumstances make sense, how often the same words come back, and what a detective has to go on.

    python3 tools/casegen_review.py 1000          generates 1 to 1000 of each crime type, then reviews them
    python3 tools/casegen_review.py 1000 --list   also names some seeds for every oddity

It only reports. Nothing here decides whether a case is accepted.
"""
import collections, datetime, itertools, json, os, random, re, statistics, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CRIMES = ["robbery", "burglary"]
WEIGHT = {"print": 4, "hand": 4, "tail": 3, "vehicle": 2, "firm": 2, "initials": 2, "mark": 2, "blood": 2, "shoe": 2}
CAMPAIGN = 15  # cases in a campaign
DAY = 1440


def load(name):
    with open(os.path.join(ROOT, "data/casegen", name + ".json"), encoding="utf-8") as file:
        return json.load(file)


def generate(count):
    """Dumps the cases in four processes at a time."""
    folder = tempfile.mkdtemp()
    size = -(-count // 2)
    jobs = []
    for crime in CRIMES:
        for start in range(1, count + 1, size):
            path = os.path.join(folder, f"{crime}-{start:06}.jsonl")
            jobs.append((crime, path, subprocess.Popen(
                ["godot", "--headless", "--path", ROOT, "--script", "res://tools/casegen_dump.gd", "--", crime, str(start), str(min(count, start + size - 1)), path],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)))
    cases = {crime: [] for crime in CRIMES}
    for crime, path, job in jobs:
        if job.wait() != 0:
            sys.exit(f"Generating {crime} failed")
        with open(path, encoding="utf-8") as file:
            cases[crime] += [json.loads(line) for line in file]
        os.remove(path)
    os.rmdir(folder)
    return cases


# --- Sentences ---


def pattern(text):
    """A sentence from the data as a pattern that recognizes it with any names filled in."""
    out = "".join(".+?" if part.startswith("{") else re.escape(part) for part in re.split(r"(\{\w+\})", text.replace('"', "'")))
    return re.compile(out + r"\.?$", re.I | re.S)


class Sentences:
    def __init__(self):
        self.speech = {(kind, manner): [pattern(line) for line in lines] for kind, by in load("speech").items() for manner, lines in by.items()}

    def key(self, case, item):
        """Which written sentence a statement came from."""
        manner = case["people"][item["speaker"]]["manner"]
        text = item["text"].replace('"', "'")
        for index, line in enumerate(self.speech[item["kind"], manner]):
            if line.match(text):
                return f"{item['kind']}/{manner}/{index}"
        return f"{item['kind']}/{manner}/?"


# --- What a case is made of ---


def value(person, key):
    car = person["vehicle"]
    if key == "mark":
        return person["mark"]["id"]
    if key == "haunt":
        return person["haunt"]["name"]
    if key == "vehicle":
        return f"{car['color']} {car['kind']}" if car else ""
    if key == "paint":
        return car.get("color", "")
    if key == "tail":
        return car["plate"][-3:] if car else ""
    return str(person[key])


def strength(item, person):
    """The same reckoning as Clues.strength."""
    if item["about"] == person["role"]:
        return item["strength"]
    if not item["fits"] or item["about"]:
        return 0
    if any(value(person, key) != str(want) for key, want in item["fits"].items()):
        return 0
    total = sum(WEIGHT.get(key, 1) for key in item["fits"])
    return 2 if total >= 4 else 1 if total >= 2 else 0


def suspects(case):
    return [role for role in case["people"] if role not in ("victim", "witness")]


def act_of(case, item):
    source = item.get("event") or (item["visit"].split(":")[1] if item["channel"] == "lab" else "")
    for event in case["events"]:
        if event["id"] == source:
            return event["act"]
    return item.get("kind", item["visit"].split(":")[0])


def proof(case):
    """The kinds of evidence that prove the case, whatever the names: how it is solved."""
    offender = case["people"]["offender"]
    return frozenset(f"{act_of(case, item)}/{item['channel']}" for item in case["items"]
                     if set(item["shows"]) & {"there", "goods", "reason"} and not item.get("lie") and strength(item, offender) > 0)


def doings(case):
    """What the offender does, in order."""
    return tuple(event["act"] for event in case["events"] if event["who"] == "offender")


def setup(case):
    """The parts a player would remember a case by."""
    offender = case["people"]["offender"]
    return (case["places"]["site"]["id"], case["item"]["kind"] if case["tags"].get("item") else "cash", offender["link"]["id"], offender["need"]["id"],
            ending(case), "wrong" in case["people"], case["complication"])


def ending(case):
    return next((event["act"] for event in case["events"] if event["act"] in ("pawn", "pass_orders", "give", "keep_item")), "spent")


def shared(a, b):
    return len(a & b) / len(a | b) if a | b else 0


# --- Oddities: circumstances that a careful reader would question ---


def event(case, act, who=None):
    return next((e for e in case["events"] if e["act"] == act and (who is None or e["who"] == who)), None)


def travel(case, role, a, b):
    a, b = case["places"][a], case["places"][b]
    if a["near"] == b["near"]:
        return 0
    return max(3, abs(a["x"] - b["x"]) + abs(a["y"] - b["y"])) * (1 if case["people"][role]["vehicle"] else 2)


def says(case, kind, speaker):
    return [item for item in case["items"] if item.get("kind") == kind and item.get("speaker") == speaker]


def oddities(case):
    """Name -> True for each one this case has."""
    people, tags = case["people"], case["tags"]
    offender, victim, wrong = people["offender"], people["victim"], people.get("wrong")
    robbery = case["crime"] == "robbery"
    knows = "victim" in offender["known_by"]
    month = datetime.datetime.fromtimestamp(case["day"] * DAY * 60, datetime.timezone.utc).month
    seen = says(case, "saw_close", "victim")
    out = {}
    kinds = {item.get("kind") for item in case["items"]}
    explained = kinds & {"press_visit", "press_left"}
    if robbery:
        met = event(case, "quarrel", "offender") or event(case, "look_over", "offender")
        out["The victim knows the robber and saw them that same day, but never says whether it could have been them"] = bool(knows and met) and not kinds & {"familiar", "familiar_no"}
        out["The victim describes something distinctive about a robber they know, but doesn't recognize them"] = bool(knows and any("mark" in item["fits"] for item in seen))
        out["The victim describes the robber and that afternoon's visitor in the same clothes, as if two people"] = bool(
            any("clothes" in item["fits"] for item in seen) and any(item["fits"].get("clothes") == offender["clothes"] for item in says(case, "earlier", "victim")))
        out["The robber doesn't cover up at all"] = not case["kit"]["cover"]["says"]
        out["The robber goes straight to a hiding place, but the money came from the register"] = bool(event(case, "go_straight")) and case["slots"].get("drawer", case["cash"]) == case["cash"]
        out["The victim calls from a neighbor's phone although nothing is wrong with theirs"] = "neighbor's phone" in case["report_text"] and not event(case, "cut_phone")
    else:
        out["The burglar has a job, but nobody asks why they weren't at work"] = not any(item["label"] == "the day off work" or "called in sick" in item["text"] for item in case["items"])
        whereabouts = " ".join(item["text"] for item in says(case, "whereabouts", "offender"))
        out["The burglar says they were looking for work, but has a job"] = "looking for work" in whereabouts
        out["The report says a house was empty, but nobody says who else lives there"] = "household" not in case and ("family" in offender["link"]["text"] or "family" in (wrong or {}).get("link", {}).get("text", ""))
    for role, name in (("offender", "The offender"), ("wrong", "The innocent suspect")):
        if role in people:
            need = event(case, "fall_behind", role)
            out[f"{name} is about to lose a car, but has none"] = bool(need and people[role]["need"]["id"] == "car" and not people[role]["vehicle"])
    out["An innocent person cased the place or walked past twice, and nothing ever says why"] = bool(wrong and not explained and (event(case, "look_over", "wrong") or event(case, "drive_past", "wrong")))
    if wrong:
        alike = [key for key in ("clothes", "vehicle", "height", "build", "smoke", "haunt") if value(wrong, key) and value(wrong, key) == value(offender, key) and value(wrong, key) not in ("average", "medium")]
        planned = case["complication"] == "mistaken_witness"
        out["The innocent suspect happens to wear the same clothes as the offender"] = "clothes" in alike and not planned
        out["The innocent suspect happens to drive the same car in the same color"] = "vehicle" in alike
        out["The innocent suspect shares three or more things with the offender by chance"] = len(alike) >= 3 and not planned
    out["The offender wears the same clothes to the pawnshop or check window the next day"] = any(item["visit"] in ("place:pawnshop", "place:casher") and "clothes" in item["fits"] for item in case["items"])
    big = case["item"]["kind"] in ("recorder", "radio", "silver") and (tags.get("item") or not robbery)
    out["A video recorder, big radio or silver set goes into a paper sack or shopping bag"] = big and case["kit"]["container"] in ("a brown paper sack", "a plastic shopping bag")
    walk = travel(case, "offender", "street", "dump") + travel(case, "offender", "dump", "home:offender") if event(case, "dump") else travel(case, "offender", "street", "home:offender")
    out["The offender walks an hour or more with the loot"] = not offender["vehicle"] and walk >= 60
    out["Gloves inside, but a perfect print on the paper in the bag"] = not tags.get("bare") and any("took a good print" in item["text"] for item in case["items"])
    out["The offender drops something that leads back to them"] = any(event(case, act, "offender") for act in ("drop_stub", "drop_ticket", "drop_matches"))
    out["The address would be in Biscayne Bay"] = bool(re.search(r"^\d+ (Northeast|Southeast) .*Street", case["places"]["site"]["address"])) and int(case["places"]["site"]["address"].split()[0]) > 4200
    # Only what the player can see: the victim's own house in a burglary, whether a suspect smokes, and who lives with whom.
    clash = not robbery and ("whole building" in victim["life"] or "fire escape" in victim["life"])
    for role, person in people.items():
        partners = [other["tie"] for other in people.values() if other.get("tie_to") == role] + [person.get("tie", "")]
        clash = clash or "Got married" in person["life"] and any(re.search("girlfriend|boyfriend|roommate", tie) for tie in partners)
        clash = clash or "quitting cigarettes" in person["life"] and role in suspects(case) and not person["smoke"]
    out["Somebody's line of background clashes with their home or household"] = clash
    out["Two people share a home; searching it finds loot under one name and nothing under the other"] = bool(
        any("turns up nothing" in case["searches"][role] for role in people if people[role].get("tie_to") == "offender") and "turns up nothing" not in case["searches"]["offender"])
    out["The victim was shut in the back room, and nobody says how they got out to call"] = bool(event(case, "shut_in")) and not any(item["label"] == "the wedged door" and case["slots"].get("freed", "?") in item["text"] for item in case["items"])
    out["Nobody the detective talks to ever mentions the offender's tie to the place"] = not any(offender["link"]["text"] in item["text"] for item in case["items"])
    said = " ".join(item["text"] for item in case["items"] if item["channel"] == "talk")
    out["An answer runs into its own ending (\"Ask Clarence, and I remember because...\")"] = bool(re.search(r"Ask \S+, and I remember", said))
    out["Grammar: \"If the prints ... is what you have\""] = bool(re.search(r"If the (prints|money orders|silver dollars|cigarette butts)[^.]* is what", said))
    out["The victim says the window was smashed in, but it was pried open"] = "smashed in" in said and bool(event(case, "pry"))
    hot = [p["name"] for p in people.values() if p["clothes"] in ("a brown leather jacket", "a denim jacket", "a red satin jacket", "an army surplus jacket")]
    out["The offender wears a heavy jacket between June and September"] = month in (6, 7, 8, 9) and offender["name"] in hot
    if case["crime"] == "burglary":
        out["Somebody says \"I didn't rob anyone\" about a burglary"] = any("rob anyone" in item["text"] for item in case["items"])
    return {name: bool(found) for name, found in out.items()}


# --- What there is to go on ---


def leads(case):
    start = {"name:victim", "name:witness"}
    keys, found, rounds = set(start), set(), []
    while True:
        fresh = [item for item in case["items"] if item["id"] not in found and all(any(key in keys for key in group) for group in item["needs"])]
        if not fresh:
            break
        rounds.append(fresh)
        for item in fresh:
            found.add(item["id"])
        for item in fresh:
            keys |= set(item["gives"]) | {"item:" + item["id"]}
            for role in case["people"]:
                if set(item["shows"]) & {"there", "goods"} and not item.get("lie") and strength(item, case["people"][role]) > 0:
                    keys.add("grounds:" + role)
    return rounds


# What a player can compare at a glance: the rest needs a search, the lab or the records.
PLAIN = {"sex", "height", "build", "hair", "mark", "vehicle", "paint", "firm", "initials", "haunt", "smoke", "tail"}


def at_a_glance(item, person):
    if any(value(person, key) != str(want) for key, want in item["fits"].items() if key in PLAIN):
        return 0
    return strength({**item, "fits": {key: want for key, want in item["fits"].items() if key in PLAIN}}, person)


def first_page_guess(case, who="offender"):
    """Picks whoever fits the first page best. True if that is `who`, with nobody level."""
    first = [item for item in case["items"] if item["view"] == "first" and set(item["shows"]) & {"there", "goods"}]
    score = {role: sum(at_a_glance(item, case["people"][role]) for item in first) for role in suspects(case)}
    best = max(score.values())
    return score[who] == best and list(score.values()).count(best) == 1


def lie_caught(case):
    """Whether something shows that the offender wasn't where they said, other than the crime itself."""
    if case["tags"].get("covered_for"):
        return "somebody covers, and can be shown to be lying"
    if any(item["label"] == "the claim that didn't check out" for item in case["items"]):
        return "a record says otherwise"
    if any(item["label"] == "the claim nobody can confirm" and item["view"] == "focus:offender" for item in case["items"]):
        return "nobody can confirm it"
    return "nothing checks it"


# --- Report ---


def percent(part, whole):
    return f"{100 * part / max(1, whole):.0f}%"


def tally(values, top=None):
    count = collections.Counter(values)
    whole = sum(count.values())
    return ", ".join(f"{name} {percent(n, whole)}" for name, n in count.most_common(top))


def uniqueness(cases):
    print("\nUNIQUENESS")
    for crime, group in cases.items():
        proofs, plots, setups = [proof(c) for c in group], [doings(c) for c in group], [setup(c) for c in group]
        dice = random.Random(1)
        print(f"  {crime}: {len(group)} cases")
        print(f"    different setups (place, loot, link, need, ending, innocent suspect, complication): {len(set(setups))}")
        print(f"    different orders of events: {len(set(plots))}; most common one in {percent(collections.Counter(plots).most_common(1)[0][1], len(group))}")
        print(f"    different sets of evidence that solve it: {len(set(proofs))}; the ten most common cover {percent(sum(n for _, n in collections.Counter(proofs).most_common(10)), len(group))}")
        pairs = [shared(proofs[a], proofs[b]) for a, b in (dice.sample(range(len(group)), 2) for _ in range(20000))]
        print(f"    two random cases share {100 * statistics.mean(pairs):.0f}% of the kinds of evidence that solve them")
        common = collections.Counter(kind for one in proofs for kind in one)
        print("    kinds of evidence, by how often they help solve a case: " + ", ".join(f"{kind} {percent(n, len(group))}" for kind, n in common.most_common(24)))
    dice = random.Random(2)
    closest, twins = [], []
    for _ in range(400):
        run = [dice.choice(cases["robbery"]) for _ in range(9)] + [dice.choice(cases["burglary"]) for _ in range(6)]
        scores = [shared(proof(a), proof(b)) for a, b in itertools.combinations(run, 2) if a["crime"] == b["crime"]]
        closest.append(max(scores))
        twins.append(sum(1 for score in scores if score >= 0.75))
    print(f"  in a campaign of {CAMPAIGN} (9 robberies, 6 burglaries), the two most alike share {100 * statistics.mean(closest):.0f}% of their evidence; {statistics.mean(twins):.1f} pairs share three quarters or more")


def sense(cases, listing):
    print("\nCIRCUMSTANCES")
    for crime, group in cases.items():
        found = collections.defaultdict(list)
        each = []
        for case in group:
            odd = [name for name, there in oddities(case).items() if there]
            each.append(len(odd))
            for name in odd:
                found[name].append(case["seed"])
        print(f"  {crime}: {statistics.mean(each):.1f} oddities per case, none in {percent(each.count(0), len(each))}")
        for name, seeds in sorted(found.items(), key=lambda pair: -len(pair[1])):
            print(f"    {percent(len(seeds), len(group)):>4}  {name}" + (f"  (seeds {', '.join(map(str, seeds[:5]))})" if listing else ""))


def dialogue(cases, sentences):
    print("\nDIALOGUE")
    talk = {crime: [[(item, sentences.key(case, item)) for item in case["items"] if item["channel"] == "talk"] for case in group] for crime, group in cases.items()}
    unknown = sum(key.endswith("?") for group in talk.values() for case in group for _, key in case)
    print(f"  written lines: {sum(len(lines) for lines in sentences.speech.values())}; statements not recognized: {unknown}")
    everything = collections.Counter(key for group in talk.values() for case in group for _, key in case)
    cases_total = sum(len(group) for group in cases.values())
    print("  lines heard most: " + ", ".join(f"{key} {percent(n, cases_total)}" for key, n in everything.most_common(6)))
    dice = random.Random(3)
    heard_by = collections.defaultdict(list)
    for _ in range(400):
        run = [dice.choice(talk["robbery"]) for _ in range(9)] + [dice.choice(talk["burglary"]) for _ in range(6)]
        dice.shuffle(run)
        heard = set()
        for index, case in enumerate(run):
            keys = [key for _, key in case]
            heard_by[index + 1].append(sum(key in heard for key in keys) / len(keys))
            heard |= set(keys)
    print("  share of a case's lines the player has heard before, by case number: " + ", ".join(f"{index}: {100 * statistics.mean(heard_by[index]):.0f}%" for index in (2, 3, 5, 8, 11, 15)))
    for crime, group in cases.items():
        voices = [len({person["manner"] for person in case["people"].values()}) / len(case["people"]) for case in group]
        same = sum(1 for case in group if case["people"]["victim"]["manner"] == case["people"]["witness"]["manner"])
        empty = 0
        whole = 0
        for case in group:
            for item in case["items"]:
                if item["channel"] == "talk":
                    whole += 1
                    empty += item["kind"] in ("knows_victim", "press_clean", "saw_nothing", "familiar_no")
        suspect_lines = [len([i for i in case["items"] if i.get("speaker") == "offender"]) for case in group]
        print(f"  {crime}: victim and witness talk in the same manner in {percent(same, len(group))}; {percent(empty, whole)} of statements hold no information; the offender has {statistics.mean(suspect_lines):.1f} lines")


def hooks(cases):
    print("\nLEADS")
    for crime, group in cases.items():
        rounds = [leads(case) for case in group]
        print(f"  {crime}")
        print(f"    people to look into: {tally(len(suspects(case)) for case in group)}")
        print(f"    only the offender is worth suspecting: {percent(sum(suspects(c) == ['offender'] for c in group), len(group))}; with associates and helpers who never look guilty: {percent(sum('wrong' not in c['people'] for c in group), len(group))}")
        print(f"    offender named by the victim or witness in the first round: {percent(sum(any('name:offender' in item['gives'] and item['channel'] == 'talk' for item in r[0]) for r in rounds), len(group))}; anywhere in the first round: {percent(sum(any('name:offender' in item['gives'] for item in r[0]) for r in rounds), len(group))}")
        print(f"    whoever fits the first page best is the offender: {percent(sum(map(first_page_guess, group)), len(group))}")
        print(f"      the same, when there is an innocent suspect: {percent(sum(first_page_guess(c) for c in group if 'wrong' in c['people']), sum('wrong' in c['people'] for c in group))}")
        points = {role: [sum(at_a_glance(i, c["people"][role]) > 0 for i in c["items"] if i["view"] == "first" and set(i["shows"]) & {"there", "goods"}) for c in group if role in c["people"]] for role in ("offender", "wrong")}
        rivals = [sum(first_page_guess(c, role) for c in group if role in c["people"]) for role in ("wrong", "helper", "associate")]
        print(f"    the first page points at somebody innocent: {percent(sum(rivals), len(group))}; at nobody in particular: {percent(len(group) - sum(rivals) - sum(map(first_page_guess, group)), len(group))}")
        print(f"    findings on the first page that fit the offender: {statistics.mean(points['offender']):.1f}; that fit the innocent suspect: {statistics.mean(points['wrong']):.1f}")
        wearing = sum(any(i["channel"] == "search" and i["about"] == "offender" and re.search("^the (weapon|flat bar)|on the hook$", i["label"]) for i in c["items"]) for c in group)
        print(f"    a search that turns up the weapon, the mask or the clothes: {percent(wearing, len(group))}")
        print(f"    rounds of following one thing to the next until everything is known: {tally(len(r) for r in rounds)}")
        opening = [sum(bool(item["gives"]) for item in r[0]) for r in rounds]
        print(f"    things in the first round that lead somewhere: {statistics.mean(opening):.1f} on average, {min(opening)} to {max(opening)}")
        print(f"    where the offender said they were: {tally(map(lie_caught, group))}")
        pressed = [sum(1 for item in case["items"] if item.get("breaks_on")) for case in group]
        print(f"    statements that give way when shown something: {tally(pressed)}")
        dead = collections.Counter()
        for case in group:
            for item in case["items"]:
                if item["channel"] in ("place", "records") and not item["gives"] and not item["shows"] and "puts" not in item and item["view"] == "first":
                    dead[f"{act_of(case, item)}/{item['channel']}"] += 1
        print("    findings on the first page that lead nowhere: " + ", ".join(f"{name} {percent(n, len(group))}" for name, n in dead.most_common(8)))


def main():
    args = [arg for arg in sys.argv[1:] if not arg.startswith("--")]
    cases = generate(int(args[0]) if args else 1000)
    print(", ".join(f"{len(group)} cases of {crime}" for crime, group in cases.items()))
    uniqueness(cases)
    sense(cases, "--list" in sys.argv)
    dialogue(cases, Sentences())
    hooks(cases)


if __name__ == "__main__":
    main()
