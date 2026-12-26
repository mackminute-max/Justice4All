# The investigation

One small robbery, from the crime to the arrest. An arrest goes straight on to the rebuilt courtroom in [courtroom.md](courtroom.md). Blue Marlin and the case generator still use the older rules.

This page has no spoilers. `data/investigation/starlite.json` and `starlite_truth.json` do.

## Play it

A click on the title screen opens the main menu, and "New Game" starts. The opening pages and roll call come first, from `data/campaign/opening.json`. "Test tools" in the menu starts Starlite without them. It saves after every choice, and "Continue" brings it back to the same screen.

## Screens

| Where | What |
|---|---|
| `ui/case/host.gd` | Holds the case, sends commands, saves, and plays the comic pages one after another |
| `ui/case/pages.gd` | Which comic page follows which moment |
| `ui/case/roll_call_screen.gd` | The roll call sheet, after the opening |
| `ui/case/report_screen.gd` | The first report, and choosing two detectives |
| `ui/case/scene_screen.gd` | The scene: who does what, the rooms, looking closely, marking, and releasing it |
| `ui/case/talk_screen.gd` | Interviews and interrogations |
| `ui/case/hub_screen.gd` | The District, where each object in the room opens something |
| `ui/case/board_side.gd`, `affidavit_sheet.gd` | The board inside the Case File, and the form in the typewriter |
| `ui/case/end_screen.gd` | The arrest, or nobody charged |
| `ui/look` | Shared with the courtroom |

- The exact words are shown before they are said. With a finger, the first tap shows them and the second says them.
- Comic panels are data in the case file: `intro`, `arrives`, `later` and `versions`. A panel only shows what somebody has said or found, and one that comes from a person says whose version it is. `tests/test_case.gd` checks this.
- Panels are black and white: a panel uses `name_ink.png` if there is one, and `name.png` if not. The newspaper is set in type by `ui/look/front_page.gd`, so its headline is data.
- `ui/investigation` holds the first test's screens. They are off the title page and only the older tests open them.

## Rules

**Time.** The case has six half-day blocks. The first scene, each trip to talk, each wait and each refused affidavit costs one. Reading and pinning are free.

**The scene.** Each of the two partners is Canvassing Witnesses or Working the Scene. Some things only show up after somebody has mentioned them, and some things found are worth asking about. The player decides what to mark. On release, marked things go to the lab and the rest are gone, except in the photos. Holding the scene costs a block.

**The lab.** Results come back in groups, in an order the player can't choose. More marked things mean a longer wait. A favor brings one thing back at once. Lab and records share the favors, and a flooded lab grants none.

**People.** Everyone has patience and a point where they ask for a lawyer. Each detective sees both as dots, and each misreads them in their own steady way. What the person says and does always follows the true count.

**Six actions, always offered.**

| Action | What it does |
|---|---|
| Ask | An open question. Cheap |
| Pin Down | Exact times and places. This makes a story that can be broken later |
| Confront | Holds something against a story. The right proof breaks it. The wrong one costs a lot |
| Bluff | Claims something the player doesn't have. It may be known to be false, and the lab may later prove it wrong |
| Intimidate | Depends on who is threatening whom. A threat can close off things a person would have said, and too much pressure can bring a false confession |
| Small Talk | Depends on the pair. It can restore patience |

Nothing says whether a person is honest. The detectives give opinions, with their own bias, and the player marks a statement as believed or doubted.

**The board.** The subject, or John Doe, is at the top. The player pins things and picks the relationship. A string shows its color even if the connection is wrong.

**The affidavit.** It is blank until a board is committed. Lines can be left out. An arrest goes to the State Attorney's Office and a search to a judge. Each needs enough support, and something that ties the person to the scene or the place. Claiming more than a thing shows, or a result the lab hasn't given, counts against it. An approved arrest ends the investigation, whoever it is.

**No random rolls.** The seed only sets the lab's order. The same choices always give the same case.

## Files

| Part | Where |
|---|---|
| Rules engine | `src/investigation/investigation.gd` |
| Board to affidavit, and the decision | `src/investigation/affidavit.gd` |
| Numbers, detectives, relationships, wording shared by all cases | `data/investigation/rules.json` |
| The case | `data/investigation/starlite.json` |
| What happened, read only by the closed door and the report | `data/investigation/starlite_truth.json` |
| Screens | `ui/case/` |

The engine takes commands through `dispatch()`, which returns an empty string or the reason it refused. A save is the setup and the list of commands. After a rule or case change, an old save may not replay to the same place.

`court` in the record holds what the trial needs: threats, bluffs and whether they were true, lost evidence, the submitted affidavit and what was left out of it.

## Case data

Everything about a case is in its JSON file. The code never names a person or an item.

| Key | Contents |
|---|---|
| `report`, `start`, `closed_text` | The first page, the ids known from the start, and the ending if nobody is charged |
| `places` | `search: true` means a judge can be asked for a warrant |
| `scene` | `people` who are there and `areas`, each with named `fixtures` as `[name, x, y, width, height]` in parts of the picture |
| `items` | `area`, `box`, `title`, `text`, the `lab` result and `lab_gives`. `lead` lists what must be known before it shows. `slow` items come back later. `points_to` decides if a bluff was true |
| `cards` | Topics, people, statements and records. `kind` says which. `ask` and `pin` are the questions |
| `people` | See below |
| `words` | How each statement, thing and record is spoken of: `the` in the middle of a sentence, `you` for a statement told back to its speaker, and `press`, the Pin Down question about one detail of it with its answer. A question never reads somebody's words back to them, and never holds the answer |
| `records` | What Records returns for a person or statement |
| `searches`, `finds` | What a search turns up. `finds_warned` is used if the owner saw it coming |
| `conflicts` | Pairs that don't agree |
| `support` | For each possible subject, what each card is worth and for which relationships. `lab` is the extra worth of the result, `needs` lists what it depends on, `same` stops two cards from counting twice, `undercut` lowers it |
| `pairs` | Worth of a string between two things |
| `nexus`, `place_of` | What ties a search to a place, and whose place it is |

A person has `type`, `patience` and `law` (in half dots), `answers` by card and action, `breaks` (which cards break which statement), `explains`, `bluffs`, `intimidate` and `small` by how it lands, and optionally `false_confession` and `confession`. An answer can be a list, where the first entry whose `when` holds is used.

To add a case, write its two files. `ui/case/host.gd` names the one that is played.

## Checks

```sh
godot --headless --path . --script res://tests/opening_input.gd
godot --headless --path . --script res://tests/run_all.gd -- investigation case
godot --headless --path . --script res://tests/case_input.gd
godot --headless --path . --script res://tests/case_walk.gd -- 40 1
godot --headless --path . --script res://tools/investigation_report.gd -- 16
```

The first goes from the title to the scene by mouse, finger and keyboard. The third does the same in an interview. The fourth presses random buttons for 40 seconds with seed 1, saving and loading on the way, and goes on into court after an arrest. The last plays the case in different ways. With 16 lab orders and all six pairs of detectives, 96 games each:

| Way of playing | Right person | Wrong person | Nobody | Strong affidavit | Average block of arrest |
|---|---|---|---|---|---|
| Careful | 100% | 0% | 0% | 100% | 3.8 |
| Mark everything | 78% | 22% | 0% | 78% | 4.7 |
| Mark nothing | 75% | 25% | 0% | 75% | 5.0 |
| Threaten everyone | 58% | 25% | 17% | 58% | 4.6 |
| Confront first | 50% | 33% | 17% | 50% | 4.7 |
| Careful, but never bluff | 100% | 0% | 0% | 100% | 3.8 |
| Bluff often | 95% | 5% | 0% | 78% | 4.2 |
| Release the scene before talking | 100% | 0% | 0% | 8% | 5.0 |
| Random | 0% | 0% | 100% | 0% | 6.0 |

How to read it:

- The player in this report knows which proof breaks which story and what each thing is worth on a board. A person doesn't, so real results will be lower. Use it to compare rows.
- Results move a lot with the order of questions. Half of the games ask about the night and the door first. With that order alone, marking everything or nothing still finds the right person, only later.
- **Bluffing doesn't pay in this case.** Never bluffing does as well as careful play, and a clever bluff mostly warns people. This is open, and worth settling before the rules go into bigger cases.
