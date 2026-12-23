"""Prints every picture the Blue Marlin case looks for, and which files are missing.

python3 tools/art_list.py
"""

import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
EXPRESSIONS = ["calm", "nervous", "angry", "upset", "guarded", "broken"]


def read(name: str) -> dict:
    return json.loads((ROOT / "data/inquiry" / name).read_text(encoding="utf-8"))


def wanted() -> list[str]:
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


if __name__ == "__main__":
    for name in wanted():
        print(("have     " if (ROOT / "art" / name).exists() else "missing  ") + name)
