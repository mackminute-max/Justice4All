# Crime & Justice (working title)

A single-player card game set in 1980s Miami. Investigate a case, make an arrest, then prove it in court.

**Engine:** Godot 4.7.2 stable, standard build, Compatibility renderer. Windows is the first target.

**Status:** core rules and trial simulation. There is no playable screen yet.

## Run it

With `godot` on the PATH, from this folder:

```sh
godot --headless --path . --script res://tests/run_all.gd
godot --headless --path . --script res://tools/simulate.gd -- --trials 2000 --rules tuned --mode standard
```

Simulator options:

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
| `data` | Cards, people and balance numbers |
| `data/trials` | Blue Marlin case files of different strength, used by the simulator |
| `tests`, `tools` | Test runner and simulator |

The conviction odds and the court rules behind them are in [docs/conviction-odds.md](docs/conviction-odds.md).
