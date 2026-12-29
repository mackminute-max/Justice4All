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
| `ui/case/report_screen.gd` | The first report, and the two detectives who take it. `data/campaign/opening.json` names them |
| `ui/case/scene_screen.gd` | The scene: who searches and who talks, the rooms, examining, marking, and releasing it |
| `ui/case/floor_plan.gd` | The floor plan, drawn from `scene.plan` like a courtroom exhibit |
| `ui/case/room_view.gd` | One room. It uses `art/rooms/<room>-scene.png` once that is drawn, and gray boxes until then |
| `ui/case/notebook_sheet.gd` | What the partners share while they're away from the District |
| `ui/case/lab_sheet.gd` | The lab's request form and its answers |
| `ui/case/talk_screen.gd` | Interviews and interrogations |
| `ui/case/hub_screen.gd` | The District desk: one button with a picture for every station action |
| `ui/case/board_side.gd`, `affidavit_sheet.gd` | The board inside the Case File, and the form in the typewriter |
| `ui/case/end_screen.gd` | The arrest, or nobody charged |
| `ui/look` | Shared with the courtroom |

- The exact words are shown before they are said. With a finger, the first tap shows them and the second says them.
- Comic panels are data in the case file: `intro`, `arrives`, `later` and `versions`. A panel only shows what somebody has said or found, and one that comes from a person says whose version it is. `tests/test_case.gd` checks this.
- Panels are black and white: a panel uses `name_ink.png` if there is one, and `name.png` if not. The newspaper is set in type by `ui/look/front_page.gd`, so its headline is data.
- Comic pages show a panel each second. A click or the button shows the rest of the page, and the next one turns it.
- Balloons and captions follow Mack's lettering standard: VTC Letterer Pro at 21 pixels, sized to the words, with a short pointer toward the speaker. `balloon` and `tip` place one in a panel.
- Photographs are `art/photos/<item>.png`. Without one, that part of the scene picture is used, or a gray box.

## Rules

**Time.** The case has eight four-hour blocks. The first scene, each trip to talk, each wait, each in-person lineup, each polygraph and each refused affidavit costs one. Reading and pinning are free. A trip always takes both detectives. When more than one person is at the place, each detective picks who to talk to there.

**The desk.** Every action can always be pressed. A request for something that doesn't exist gets a plain no.

| Action | Cost and limit | Comes back |
|---|---|---|
| Photo lineup | Free. Records must have sent a booking record for that person | At once, as a card to show in interviews |
| In-person lineup | A block, if the suspect will stand in it | Same block |
| Patrol broadcast | Free | Next block, or at once for a favor |
| Subpoena phone or bank records | One a block | Two blocks later |
| Polygraph | A phone call the block before, then a whole block. Never goes to court | When the test ends |
| Call an informant | A phone call. A favor too, if their detective isn't on the case | At once. Never goes to court |
| Old case files | One of Records' two a day | Next morning |

**The scene.** One partner searches and the other talks to up to four people. If nobody is there, both search. A room is listed first, and everything in it is there from the start, under a plain name. There is time to examine 20 things, or 25 with both searching. Examining something photographs it for the Case File. Markers are free, on anything listed. On release, Forensics takes what has a marker to the District and the rest is gone, except in the photographs. Interviews never add things to a room.

**Two tellings.** A new game quietly picks one of two versions of the case, with a different person responsible in each. `starlite_b.json` holds only what differs, and is laid over the first. Nothing on screen says which one is being played.

**Searches.** A place is searched with a judge's order, or because somebody who lives or works there agreed. Each is its own four hours, with its own rooms. An owner who was warned may have cleaned up first, and a yes that follows a threat can be fought in court.

**Phone calls.** Between shifts there is time for two short calls, to anybody with a telephone. They use the same written conversations as an interview.

**The notebook.** The Case File stays at the District. Anywhere else, the partners have one notebook without pictures.

**The lab.** Nothing is tested until the player fills in a form and ticks tests. The tests on one thing are done in the order they were ticked, and some spoil the thing for the next one. Each section has its own pile. A pointless test gets an honest, empty answer. A favor brings one thing back in the next block, and Records shares the favors.

**Fingerprints.** The lab says whose a print is only once that person's fingerprints are on file: they agreed, a judge ordered it, Records had an old set, or they were arrested.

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

**The affidavit.** It is blank until a board is committed. Lines can be left out. An arrest goes to the State Attorney's Office. A search, or an order for fingerprints, goes to a judge. Each needs enough support, and something that ties the person to the scene or the place. Claiming more than a thing shows, or a result the lab hasn't given, counts against it. An approved arrest ends the investigation, whoever it is.

**No random rolls.** The same choices always give the same case.

## Files

| Part | Where |
|---|---|
| Rules engine | `src/investigation/investigation.gd` |
| The lab and fingerprints | `src/investigation/forensics.gd` |
| Interviews written as conversations | `src/investigation/exchanges.gd`, `data/investigation/interviews/` |
| Board to affidavit, and the decision | `src/investigation/affidavit.gd` |
| Numbers, detectives, relationships, wording shared by all cases | `data/investigation/rules.json` |
| The case | `data/investigation/starlite.json` |
| The second telling, only what differs | `data/investigation/starlite_b.json` |
| What happened, read only by the closed door and the report | `data/investigation/starlite_truth.json`, `starlite_truth_b.json` |
| Screens | `ui/case/` |

The engine takes commands through `dispatch()`, which returns an empty string or the reason it refused. A save is the setup and the list of commands. After a rule or case change, an old save may not replay to the same place.

`court` in the record holds what the trial needs: threats, bluffs and whether they were true, lost evidence, the submitted affidavit and what was left out of it.

## Case data

Everything about a case is in its JSON file. The code never names a person or an item.

| Key | Contents |
|---|---|
| `report`, `start`, `closed_text` | The first page, the ids known from the start, and the ending if nobody is charged |
| `places` | `search: true` means a judge can be asked for a warrant |
| `scene` | `people` who are there and `areas`, each with named `fixtures` as `[name, x, y, width, height]` in parts of the picture. `plan` holds the floor plan |
| `items` | `area`, `box`, `seen` (its name on the list), `title`, `text`, and `tests`: what each test finds, whose `prints`, and `solid` if that settles it. `plain` things need no test. `points_to` decides if a bluff was true |
| `compares` | What the lab says about two things side by side |
| `cards` | Topics, people, statements and records. `kind` says which. `ask` and `pin` are the questions |
| `people` | See below |
| `words` | How each statement, thing and record is spoken of: `the` in the middle of a sentence, `you` for a statement told back to its speaker, and `press`, the Pin Down question about one detail of it with its answer. A question never reads somebody's words back to them, and never holds the answer |
| `records` | What Records returns for a person or statement |
| `pictures`, `lineups`, `showups`, `lineup_refusals` | Which record gives a booking photo, and what each witness makes of each face |
| `broadcasts`, `subpoenas`, `old_files`, `tips`, `polygraph` | What the other desk requests turn up. Anything not listed gets a negative answer |
| `searches`, `finds` | What a search turns up. `finds_warned` is used if the owner saw it coming |
| `conflicts` | Pairs that don't agree |
| `support` | For each possible subject, what each card is worth and for which relationships. `lab` is the extra worth of the result, `needs` lists what it depends on, `same` stops two cards from counting twice, `undercut` lowers it |
| `pairs` | Worth of a string between two things |
| `nexus`, `place_of` | What ties a search to a place, and whose place it is |

A person has `at` (people with the same one are seen on the same trip), `type`, `patience` and `law` (in half dots), `answers` by card and action, `breaks` (which cards break which statement), `explains`, `bluffs`, `intimidate` and `small` by how it lands, and optionally `false_confession` and `confession`. A person with `interview` has a file of short conversations instead, and none of them is said twice. An answer can be a list, where the first entry whose `when` holds is used.

To add a case, write its two files. `ui/case/host.gd` names the one that is played.

## Checks

```sh
godot --headless --path . --script res://tests/opening_input.gd
godot --headless --path . --script res://tests/run_all.gd -- investigation case
godot --headless --path . --script res://tests/case_input.gd
godot --headless --path . --script res://tests/case_walk.gd -- 40 1
godot --headless --path . --script res://tools/investigation_report.gd -- 16
```

The first goes from the title to the scene by mouse, finger and keyboard. The third does the same in an interview. The fourth presses random buttons for 40 seconds with seed 1, saving and loading on the way, and goes on into court after an arrest. The last plays the case in different ways. Add `b` for the second telling. Every pair of detectives, 12 games each, in the first telling:

| Way of playing | Right person | Wrong person | Nobody | Strong affidavit | Average block of arrest |
|---|---|---|---|---|---|
| Careful | 100% | 0% | 0% | 100% | 4.9 |
| Mark everything | 100% | 0% | 0% | 100% | 4.9 |
| Mark nothing | 42% | 58% | 0% | 42% | 6.4 |
| Threaten everyone | 50% | 50% | 0% | 50% | 6.3 |
| Confront first | 42% | 58% | 0% | 42% | 6.4 |
| Careful, but never bluff | 100% | 0% | 0% | 100% | 4.9 |
| Bluff often | 100% | 0% | 0% | 100% | 5.4 |
| Release the scene before talking | 75% | 0% | 25% | 75% | 7.0 |
| Random | 0% | 0% | 100% | 0% | 8.0 |

The second telling is harder on purpose, because its evidence points at the wrong person first. There the same player arrests the right one half of the time at best, by marking everything or by bluffing, and never by careful play alone.

How to read it:

- The player in this report knows which proof breaks which story and what each thing is worth on a board. A person doesn't, so real results will be lower. Use it to compare rows.
- **Bluffing pays in the second telling, and not in the first.**
