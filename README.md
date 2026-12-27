# Dade 86 (working title)

A single-player card game set in 1986 Miami. Investigate a case, make an arrest, then prove it in court.

**Engine:** Godot 4.7.2 stable, standard build, Compatibility renderer. Windows is the first target.

**Status:** the page opens on a prototype without dice for the Blue Marlin case. It runs from the first visit to the verdict. The rules are in [docs/inquiry.md](docs/inquiry.md) and [docs/trial.md](docs/trial.md). Version 2 is still there: two cases, a hotel robbery and a motel homicide, are playable from the crime scene to the verdict, with placeholder art.

## Play it

Build the test page with `tools/build_html.sh`, then open `export/dade-86.html` in a browser. It is one file and works offline. You can also open the project in Godot and press F5.

## Run it

With `godot` on the PATH, from this folder:

```sh
godot --headless --path . --script res://tests/run_all.gd
godot --headless --path . --script res://tools/simulate.gd -- --trials 2000 --rules tuned --mode standard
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
| `src/inquiry`, `data/inquiry`, `ui/inquiry` | The investigation prototype: rules, case and screens |
| `src/run` | A whole playthrough: case, leads, saves and scoring |
| `ui` | Screens |
| `data/cases` | The two cases: places, people, evidence and what really happened |
| `data` | Cards, people and balance numbers |
| `data/trials` | Blue Marlin case files of different strength, used by the simulator |
| `tests`, `tools` | Test runner, simulators and the HTML build |

The prototype's rules are in [docs/inquiry.md](docs/inquiry.md). The version 2 investigation rules are in [docs/rules.md](docs/rules.md). The conviction odds and the court rules behind them are in [docs/conviction-odds.md](docs/conviction-odds.md).

## Not built yet

Detective and attorney specialties, delayed lab results, sergeants, the Vice department, sound and art.
