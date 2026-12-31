# Art

Put a PNG here with the right name and it replaces the gray placeholder. Nothing in the code changes.

| What | File name | Size |
|---|---|---|
| A person | `people/<person>_<expression>.png` | Head and shoulders, about 1024 wide, transparent background, same position in all six. The middle two thirds of the width is always visible |
| An empty room | `rooms/<room>.png` | 1920 x 1080 |
| A thing in a room | `props/<thing>_<state>.png`, or `props/<thing>.png` if it has only one state | Transparent background, trimmed to the object |
| A comic panel's moment | `panels/<moment>.png`, for example `panels/jury-room-early.png` | 1920 x 1080. The game crops it |
| A black figure for a panel | `figures/<figure>.png` | Transparent background |

Expressions: `calm`, `nervous`, `angry`, `upset`, `guarded`, `broken`. If an expression is missing, the calm picture is used. Jurors have three: `calm`, `attentive`, `doubtful`.

`python3 tools/art_list.py` prints every file name the game looks for, and which ones are still missing. Add `blue_marlin` for the older case.

Rooms and the spots where things stand are in `data/inquiry/rooms.json`. What is in each room is under `places` in the case file. Draw rooms without markers or people. The game adds both.

## Starlite additions for Manny

The search rooms use `rooms/<name>-scene.png`. An optional `-m` or `-b` before the extension replaces the common picture. Keep the same camera and the item positions in the case data. The game draws markers. Leave the loose yellow slip out of the painted hall.

- Manny Delgado is 21, about 5 feet 7, in a mechanic's work shirt, turning a valve stem between blackened fingertips. Artie Reyes is 56, on a low rolling stool with a penlight. He stops working when he realizes what the spare key means.
- Hilda Cabrera has a pencil in her hair at the register, with a folding steel gate behind her. Sgt. Ed Varney works the District desk, telephone and radio within reach.
- `reyes-service` has a lift, a trail of brake fluid and the rear of a white Palmetto Bakery Dodge in Bay 4. `reyes-counter` has a key register and work orders. `flat-bedsit` has a sofa bed and rent envelope above a dry cleaner. `flat-nook` has a workbench, toolbox, worn shoes and a roll of black tape on a hook. Interview backgrounds use `reyes-bay.png` and `delgado-flat.png`.
- Under `photos/`, `ticket.png` is a folded yellow carbon, with Bay 4 and M.D. visible. `dodge.png` has intact amber lenses. `dodge-m.png` has a broken lens and fresh green scrape. In `repair-m.png` the scrape remains below a new lamp. `r_photos-m.png` shows a birthday girl holding the door open at 4:30 with a bare latch. The common `r_photos.png` shows black tape there. These are the developed pictures, separate from the blurry snapshot in the snack bar.
