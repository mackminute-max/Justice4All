# Dade 84 (working title)

A single-player game set in Miami in 1984. You are a county police district and its prosecutors. Investigate a case, make an arrest, then prove it in court.

**Engine:** Godot 4.7.2 stable, standard build, Compatibility renderer. Windows is the first target.

**Status:** the page opens on the Blue Marlin case in the current structure. It runs from the first visit to the verdict without dice, and any suspect can be tried. The pictures are gray placeholders. [art/README.md](art/README.md) says how to replace them. The rules are in [docs/inquiry.md](docs/inquiry.md) and [docs/trial.md](docs/trial.md). Version 2, the older design with dice, is still there: two cases, a hotel robbery and a motel homicide, are playable from the crime scene to the verdict.

**Newest:** a test of the newer design, one small robbery from the report to the verdict. It is the first button on the title page. The rules and the case format are in [docs/investigation.md](docs/investigation.md) and [docs/court.md](docs/court.md).

## Play it

Build the test page with `tools/build_html.sh`, then open `export/dade-84.html` in a browser. It is one file and works offline. You can also open the project in Godot and press F5.

## Run it

With `godot` on the PATH, from this folder:

```sh
godot --headless --path . --script res://tests/run_all.gd
godot --headless --path . --script res://tools/simulate.gd -- --trials 2000 --rules tuned --mode standard
```

The screens have their own checks. The first presses random buttons through whole cases, and the second uses the mouse, a finger and the keyboard:

```sh
godot --headless --path . --script res://tests/ui_walk.gd -- 0 3
godot --headless --path . --script res://tests/ui_input.gd
```

Generated cases, as text and as a large check:

```sh
godot --headless --path . --script res://tools/casegen_print.gd -- robbery 1 3
godot --headless --path . --script res://tools/casegen_report.gd -- 2000 random robbery
```

Whole-run simulator, from crime scene to verdict:

```sh
godot --headless --path . --script res://tools/simulate_runs.gd -- coral_court 200
```

Trial simulator options:

- `--rules document` uses the court rules from the original build document.
- `--mode` takes `story`, `standard` or `expert`.
- `--teams 1` adds the rate for each pair of prosecutors.
- `--seed` changes the dice.
- `--set proof_needed=3` tries one rule change without editing a file. Separate several with commas.

## Layout

| Folder | Contents |
|---|---|
| `src/core` | Dice contest and seeded random streams |
| `src/field` | Investigation scene, arrest support, scene rewards |
| `src/court` | Trial state machine, verdict, computer-controlled lawyer |
| `src/inquiry`, `data/inquiry`, `ui/inquiry` | The current structure: rules, case and screens |
| `src/investigation`, `data/investigation`, `ui/investigation` | The investigation test: rules, case and screens |
| `src/casegen`, `data/casegen`, `ui/casegen` | The case generator and its test screen |
| `art` | Pictures, found by file name |
| `src/run` | A whole playthrough: case, leads, saves and scoring |
| `ui` | Screens |
| `data/cases` | The two cases: places, people, evidence and what really happened |
| `data` | Cards, people and balance numbers |
| `data/trials` | Blue Marlin case files of different strength, used by the simulator |
| `tests`, `tools` | Test runner, simulators and the HTML build |

The current rules are in [docs/inquiry.md](docs/inquiry.md). How cases are generated, and how to add a crime type, is in [docs/casegen.md](docs/casegen.md). The version 2 investigation rules are in [docs/rules.md](docs/rules.md). The conviction odds and the court rules behind them are in [docs/conviction-odds.md](docs/conviction-odds.md).

## Not built yet

Playing a generated case: the generator makes complete cases as text, but they aren't turned into playable ones yet. The campaign: a year of cases, staff and linked cases. Final art and sound.
