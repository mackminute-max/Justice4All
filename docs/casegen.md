# The case generator

Makes a complete case from a crime type, a seed and a choice of complication. The same three always give the same case, on the desktop and in the browser. Nothing is written by AI while the game runs.

## Try it

- In the game: "Case generator (development tool)" on the title page. Type a seed and press Enter. "Copy settings" gives a line that brings the same case back.
- As text, for seeds 1 to 5: `godot --headless --path . --script res://tools/casegen_print.gd -- robbery 1 5`. Add `none` or a complication's id at the end to choose one.
- A large check, with the reasons for discarded tries and how alike the cases are: `godot --headless --path . --script res://tools/casegen_report.gd -- 2000 random burglary`
- A review of what the fairness check ignores: how alike the cases are, circumstances a careful reader would question, repeated dialogue, and what there is to go on. `python3 tools/casegen_review.py 1000 --list` takes about a minute and names seeds for each oddity. It only reports. When you add a kind of oddity to look for, add it to `oddities` in that file.
- The sample documents: `godot --headless --path . --script res://tools/casegen_samples.gd -- <folder>`

## How a case is made

| Step | File in `src/casegen` | What it does |
|---|---|---|
| 1 | `cast.gd` | Picks the date, places, people, objects, links and needs |
| 2 | `timeline.gd` | Plays the steps of the crime out. Each becomes an event with a minute, a place and an actor. This list is the truth |
| 3 | `clues.gd` | Works out what each event left behind, who saw it, and what people say |
| 4 | `check.gd` | Decides whether the case is fair |
| 5 | `generator.gd` | Tries again with new parts if it isn't, and keeps the reasons |
| 6 | `writer.gd` | Turns the case into pages: the first view, a closer look at one person, the truth |

Evidence is never made up on its own. To get a new clue, add something that somebody does.

### What fair means

- Nobody is in two places at once, and everybody has time to travel.
- The offender fits the evidence clearly better than anybody else.
- The checker works the case shift by shift, within the crime's limit of actions, with lab results arriving a shift later. It does this once with everything, and once for each source of evidence taken away. Every key fact must survive each loss, so each has two independent ways to be found.
- An innocent person the file points at can be cleared in at least two ways.
- Innocent people leave real evidence behind, usually during an earlier visit, and have an explanation when asked about it. About four cases in five have one such person (`wrong`, with its `chance` in the crime file).

About six tries in ten are thrown out. That is normal. A seed fails outright only after 400 tries, and none did in 2,000 cases of each type.

### Things that must stay true

- The first view never names a complication or hints at the offender. Anything only the offender would have is a giveaway, so the innocent people sometimes have it too: a quarrel, a debt, a vague answer, a relative, a bandage.
- A name, race, origin or immigration status is never a clue. Names are drawn without looking at the role, and descriptions leave them out.
- Raise `VERSION` in `generator.gd` when a change gives old seeds new cases, once cases have been saved or shared. `tests/test_casegen.gd` notices such changes.

## Data

Everything is in `data/casegen`. Text in `{braces}` is filled in; the names available are set in `cast.gd` (`_set_slots`), `words.gd` (`person_slots`) and `clues.gd` (`_slots`). A tag such as `"if": ["vehicle", "!bare"]` means "only with a car, and only in gloves".

| File | Contents |
|---|---|
| `crimes/*.json` | One crime type each |
| `actions.json` | What people can do, and the traces it leaves |
| `complications.json` | Changes laid over a crime type |
| `people.json`, `places.json`, `things.json`, `links.json` | The parts to pick from |
| `speech.json` | Lines for each kind of statement, in each of the manners |

### Add an action

Add an entry to `actions.json`, then use it as a step in a crime. A small one:

```json
"lose_button": {
	"text": "{P} tears a button off on the door.",
	"traces": [{"in": "place", "text": "A button on the floor, with the thread still in it.", "label": "the button", "fits": ["clothes"], "shows": ["there"]}]
}
```

- `text` is the line in the truth. `claim` is how somebody says they were doing it. `lasts` is in minutes.
- `visible` lets people who can see the place describe the actor. `seen` is what it looked like, and `loud` is what it sounded like nearby.
- `traces` say where it is found (`place`, `records`, `search` or `talk`) and which key facts it `shows`.
- A trace points at somebody through `fits`, a list of things it shows about them, or through `strength` 1 or 2 if it names them outright. The weights are in `clues.gd` (`WEIGHT`).
- `lab` adds a result a shift later, `compare` a comparison with each person, and `lookup` a list of names.
- `sets` turns a tag on once it happens, so that a later step can avoid it. A step can have its own `sets` too. `why` is the innocent reason for doing it, used on the truth page.
- `puts` makes it an alibi. `breaks_on` makes it something a person only says once shown certain facts.

A new thing for traces to show about a person needs a value for each person in `cast.gd` and a weight in `clues.gd`. A new kind of statement needs lines for every manner in `speech.json`.

### Add a crime type

1. Copy `crimes/burglary.json` to a new file and change it.
2. Add its id to `CRIMES` in `generator.gd`. The test screen, the tests and the report pick it up from there.
3. Add its places to `places.json` and its links, quarrels, errands and insiders to `links.json`.
4. Add actions that are missing.
5. Run the report with 200 cases. The most common reason for a discard says what is thin. "Only one way to find: goods" means the crime needs another trace that shows `goods`.

The engine expects these:

- Places `site` (where it happens), `street` (just outside) and `view` (where the witness is).
- Roles `victim`, `witness` and `offender`. `wrong` (an innocent person who looks guilty), `associate` and `helper` are optional.
- `facts`: what has to be proven. `enough` is how much support it needs, `person` ties it to the offender, and `grounds` lets it support a search.
- `steps`: what everybody does. Steps with `after` follow each other, with travel added. Steps with `at` have a fixed day and time, and steps with `rel` are timed from the one marked `anchor`. A step with `follows` happens during the event with that `id`, such as something dropped during a visit. `pick` and `of` choose among alternatives.
- `claims`: what the offender says about the time of the crime. Each has a `check`, the record that shows it's false. In one case in four it can't be settled, and a line from `unconfirmed` is used instead. `vague` is for innocent people who won't say.
- `like`: what the innocent person has in common with the offender. `share` always applies. `maybe` gives the chance of each other thing, in percent.
- `report`: the ways to open the case. One written as `{"if": [tags], "text": …}` is only used when the tags fit.
- `households`, for crimes in a home: who else lives there and why they were out.
- `shifts`, `actions_per_shift` and `people`: the size of the case.
- `opens`: when the detectives start. Nothing may happen after it.

In a homicide the victim can't talk, so whoever found the body would be the `victim` role's voice. That is the first thing the engine would need changed for it: statements by the victim are wired to that role in a few actions.

### Add a complication

Add an entry to `complications.json`. It is laid over the crime: lists are added to, groups are merged and single values are replaced. It needs a `name` and a `truth` for the truth page, and usually a `fact` that the player has to be able to find. `requires` makes sure a role is present, and `tags` switch on steps that are already in the crime. One case in four gets one (`COMPLICATED`).

Two are planned and have room:

- **The repeat offender.** An earlier case would be generated first, and its offender passed into `cast.gd` instead of a new person, with the same habits: demand, weapon, container. The records would hold the traces of the older case. This needs a list of finished cases, which the campaign will keep.
- **The owner who made it up.** The victim and the offender are the same person. The crime's steps would be replaced by the owner's, and the facts by "nothing was taken" and "there was a reason to say so". The fairness check already works on whatever facts it is given. The witness who saw nobody come out is the `saw_nothing` line that exists today.

## Turning a generated case into a playable one

The playable format is the one in `data/inquiry/blue_marlin.json`. No converter exists yet. What lines up, and what is missing:

| Playable case | From a generated case | Missing |
|---|---|---|
| `date`, `briefing`, `shifts`, `suspects` | Direct | |
| `cards` for evidence | `items`: `label` is the title, `text` the text | A short question and a pin-down question for each |
| Topic cards | | A fixed set per crime type: what was taken, the time, the robber, the car |
| `places` and their finds | Items with the visit `place:…` | Room pictures and props, what stands out at a glance, and places that close after a shift |
| `requests` to the lab and records | Items with the visits `lab:…` and `records:…`, and what they `needs` | An answer for a request that leads nowhere |
| `warrants` | Items with the visit `search:…`. Grounds are the items that show a fact marked `grounds` | The text of a refusal |
| `people` and `answers` | Items with the visit `person:…`, with the manner | An answer to every topic and every card worth showing, patience, silence, and lines for being pressed. This is the largest gap |
| `breaks` | Items with `breaks_on` | |
| `board`, `support`, `clears` | `facts`, the strength of each item for each person, and `puts` | Clearing by a mismatch, such as a print that isn't theirs |
| `truth`, `debrief` | The events and the truth page | |
| The court file | The victim, witnesses, exhibits and key facts | Weak points for the defense, jurors, and the law for each crime |

The best order is topics and answers first, since a case can be played with plain rooms but not with silent people.
