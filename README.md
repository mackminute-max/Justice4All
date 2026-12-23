# Crime & Justice (working title)

A single-player card game set in 1980s Miami. Investigate a case, make an arrest, then prove it in court.

**Engine:** Godot 4.7.2 stable, standard build, Compatibility renderer. Windows is the first target.

**Status:** the Blue Marlin payroll robbery is playable from the crime scene to the verdict, with placeholder art.

## Play it

Build the test page with `tools/build_html.sh`, then open `export/crime-and-justice.html` in a browser. It is one file and works offline. You can also open the project in Godot and press F5.

## Run it

With `godot` on the PATH, from this folder:

```sh
godot --headless --path . --script res://tests/run_all.gd
godot --headless --path . --script res://tools/simulate.gd -- --trials 2000 --rules tuned --mode standard
```

Whole-run simulator, from crime scene to verdict:

```sh
godot --headless --path . --script res://tools/simulate_runs.gd -- 200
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
| `src/run` | A whole playthrough: case, leads, saves and scoring |
| `ui` | Screens |
| `data/cases` | The Blue Marlin case: places, people, evidence and what really happened |
| `data` | Cards, people and balance numbers |
| `data/trials` | Blue Marlin case files of different strength, used by the simulator |
| `tests`, `tools` | Test runner, simulators and the HTML build |

The conviction odds and the court rules behind them are in [docs/conviction-odds.md](docs/conviction-odds.md).

## Not built yet

Detective and attorney specialties, delayed lab results, sergeants and the other two departments, unlocks between runs, sound and art. Talk to CI, Surveillance and Undercover Contact have no use in this case.
