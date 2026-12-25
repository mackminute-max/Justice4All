# The rebuilt courtroom

The first part of the full rebuild: the Starlite robbery from the last meeting before trial to the verdict. Plea talks, motions and jury selection come later, so each case file starts with those already settled.

| Where | What |
|---|---|
| `src/prosecution/trial.gd` | The whole trial. Everything goes through `dispatch()`. A save is the case file's name plus the list of commands |
| `src/prosecution/defense.gd` | What the defense promises, asks and calls. It uses the investigation's own record: threats, bluffs, sworn mistakes, missed evidence |
| `src/prosecution/jury.gd` | What six jurors believe and how they talk it out |
| `data/prosecution/starlite.json` | Six finished investigations and every line of testimony |
| `data/prosecution/rules.json` | Costs, jurors, prosecutors, objections and shared lines |
| `ui/look` | Shared by every new screen: paper boxes, buttons, portraits, comic panels, the Case File |
| `ui/court` | The courtroom's screens |
| `src/io/safe_save.gd` | Keeps the last two saves and uses the older one if the newest is damaged |

## Rules worth knowing

- Nothing is random. The same choices always give the same trial, also after a save.
- The jury only uses what it heard. One source counts once, however often it is repeated.
- `account.true` in the data says what really happened. The rules never read it, and a test checks that.
- Jurors count and compare in `jury.gd`. No number reaches the screen; prosecutors read the witness and the jury as dots, and can be wrong.
- Panels are data: a moment, an optional crop, a caption, and who says so. A missing picture is a gray box with a description.

## Checks

```sh
godot --headless --path . --script res://tests/run_all.gd -- prosecution safe_save
godot --headless --path . --script res://tests/prosecution_input.gd
godot --headless --path . --script res://tests/prosecution_walk.gd -- 30 1
godot --headless --path . --script res://tools/prosecution_report.gd -- 20
```

The second checks mouse, touch and keyboard. The third presses random buttons for 30 seconds with seed 1, saving and loading on the way. The last plays every case file well, plainly and at random, and prints how each ended.
