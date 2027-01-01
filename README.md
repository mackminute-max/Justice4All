# Dade 84 (working title)

A single-player game set in Miami in 1984. You are a county police district and its prosecutors. Investigate a case, make an arrest, then prove it in court.

**Engine:** Godot 4.7.2 stable, standard build, Compatibility renderer. Windows is the first target.

**Status:** the whole game is being rebuilt around one robbery at the Starlite roller rink. The investigation is playable from the crime to the arrest ([docs/investigation.md](docs/investigation.md)), and an arrest leads to the State Attorney's Office ([docs/pretrial.md](docs/pretrial.md)) and then the courtroom ([docs/courtroom.md](docs/courtroom.md)). Both can also be tried by themselves, with eleven finished case files. Most pictures are gray placeholders; [art/README.md](art/README.md) says how to replace them.

**Older parts, still here:** Blue Marlin ([docs/inquiry.md](docs/inquiry.md), [docs/trial.md](docs/trial.md)) and version 2, the design with dice, are no longer on the title page.

## Play it

Build the test page with `tools/build_html.sh`, then open `export/Dade84_<version>.html` in a browser. The version is `config/version` in `project.godot`, and the pause menu shows it. It is one file and works offline. You can also open the project in Godot and press F5.

## Saves, music and controls

The game saves after every action. Esc opens the pause menu, which has three save slots of its own (save, load, delete all), text size, full screen (also on F11, anywhere), music volume and mute, a stand-in radio, and Close Game, which saves first (in a browser it says the tab is safe to close). Space opens the notebook when the detectives are out, and the Case File at the District and in court. The theme (`audio/dade-84-theme.ogg`) starts with a new game and repeats after a three second pause. Tracks are listed in `ui/look/music.gd`.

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
| `src/investigation`, `data/investigation`, `ui/case` | The investigation: rules, case and screens. |
| `src/prosecution`, `data/prosecution`, `ui/court`, `ui/look` | The rebuilt courtroom, and the look every new screen shares |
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
