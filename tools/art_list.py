"""Prints every picture the game looks for, and which files are missing.

python3 tools/art_list.py
python3 tools/art_list.py blue_marlin   (the older Blue Marlin case)
"""

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
EXPRESSIONS = ["calm", "nervous", "angry", "upset", "guarded", "broken"]
JUROR = ["calm", "attentive", "doubtful"]
FOLDERS = {"room": "rooms", "mood": "panels", "moment": "panels", "figure": "figures", "prop": "props"}


def read(name: str) -> dict:
    return json.loads((ROOT / "data/inquiry" / name).read_text(encoding="utf-8"))


def blue_marlin() -> list[str]:
    case, court = read("blue_marlin.json"), read("blue_marlin_court.json")
    people = set(case["people"]) | {"cruz", "bell", "price", "vega", "foster", "det", "lab"}
    people |= set(court["prosecutors"]) | {juror["id"] for juror in court["jurors"]}
    for own in court["defendants"].values():
        people |= set(own["defense_witnesses"])
    names = [f"people/{person}_{face}.png" for person in sorted(people) for face in EXPRESSIONS]
    for place in case["places"].values():
        names.append(f"rooms/{place['room']['base']}.png")
        for prop in place["room"]["props"]:
            names.append("props/" + prop["id"] + (f"_{prop['state']}" if "state" in prop else "") + ".png")
    return names


def starlite() -> list[str]:
    case = json.loads((ROOT / "data/investigation/starlite.json").read_text(encoding="utf-8"))
    rules = json.loads((ROOT / "data/investigation/rules.json").read_text(encoding="utf-8"))
    court = json.loads((ROOT / "data/prosecution/starlite.json").read_text(encoding="utf-8"))
    trial = json.loads((ROOT / "data/prosecution/rules.json").read_text(encoding="utf-8"))
    people = set(case["people"]) | set(rules["detectives"]) | {court["judge_id"]}
    people |= {one["id"] for one in trial["prosecutors"]} if isinstance(trial["prosecutors"], list) else set(trial["prosecutors"])
    names = {f"people/{person}_{face}.png" for person in people for face in EXPRESSIONS}
    jurors = trial["jurors"]
    names |= {f"people/{one['id'] if isinstance(one, dict) else one}_{face}.png" for one in jurors for face in JUROR}
    # Panels name their pictures in the data, or in the screens for the pages every case shares. Screens name their own rooms.
    sources = [ROOT / "data/investigation/starlite.json", ROOT / "data/prosecution/starlite.json", ROOT / "data/prosecution/rules.json"]
    for path in sources + [path for folder in ("case", "court", "look") for path in (ROOT / "ui" / folder).glob("*.gd")]:
        text = path.read_text(encoding="utf-8")
        for key, name in re.findall(r'"(room|mood|moment|figure|prop)": "([\w-]+)"', text):
            if key != "mood" or "-" in name:  # a person's mood is one word, and is their expression
                names.add(f"{FOLDERS[key]}/{name}.png")
        names |= set(re.findall(r'res://art/([\w/-]+\.png)', text))
    names |= {f"rooms/{room[0]}.png" for room in list(case["rooms"].values()) + list(case["sits"].values())}
    names |= {f"props/{item.removeprefix('i_')}.png" for item in case["items"]}
    return sorted(names)


if __name__ == "__main__":
    for name in blue_marlin() if "blue_marlin" in sys.argv else starlite():
        print(("have     " if (ROOT / "art" / name).exists() else "missing  ") + name)
