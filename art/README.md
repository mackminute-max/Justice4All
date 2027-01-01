# Art

Put a PNG here with the right name and it replaces the gray placeholder. Nothing in the code changes.

| What | File name | Size |
|---|---|---|
| A person | `people/<person>_<expression>.png` | Head and shoulders, about 1024 wide, transparent background, same position in all six. The middle two thirds of the width is always visible |
| An empty room | `rooms/<room>.png` | 1920 x 1080 |
| A thing in a room | `props/<thing>_<state>.png`, or `props/<thing>.png` if it has only one state | Transparent background, trimmed to the object |
| A comic panel's moment | `panels/<moment>.png`, for example `panels/jury-room-early.png` | 1920 x 1080. The game crops it |
| A photograph of a piece of evidence | `photos/<thing>.png`, and `photos/<thing>-b.png` or `-m.png` where a telling has its own | Black and white with a white edge, 642 x 492. `tools/more_photos.py` cuts one from the scene picture |
| Miami, between half shifts and court days | `transitions/<name>.png`, and a line in `data/transitions.json` with its light, `day` or `night` | 1920 x 1080, color, quiet at the bottom left where the day and time go |
| A black figure for a panel | `figures/<figure>.png` | Transparent background |

Expressions: `calm`, `nervous`, `angry`, `upset`, `guarded`, `broken`. If an expression is missing, the calm picture is used. Jurors have three: `calm`, `attentive`, `doubtful`.

`python3 tools/art_list.py` prints every file name the game looks for, and which ones are still missing. Add `blue_marlin` for the older case.

Rooms and the spots where things stand are in `data/inquiry/rooms.json`. What is in each room is under `places` in the case file. Draw rooms without markers or people. The game adds both.

Panels are black and white and use a room's `_ink.png`. The exported game leaves out the ink of rooms no panel shows; the list is `exclude_filter` in `export_presets.cfg`.
