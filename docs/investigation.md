# The investigation

One small robbery, from the crime to the arrest. An arrest goes straight on to the rebuilt courtroom in [courtroom.md](courtroom.md). Blue Marlin and the case generator still use the older rules.

This page has no spoilers. `data/investigation/starlite.json` and `starlite_truth.json` do.

## Play it

A click on the title screen opens the main menu, and "New Game" starts. The opening pages come first, from `data/campaign/opening.json`, then the call that night. Roll call is the next morning, once the scene's half shift is over. "Test tools" in the menu starts Starlite without the opening or roll call. It saves after every choice, and "Continue" brings it back to the same screen.

## Screens

| Where | What |
|---|---|
| `ui/case/host.gd` | Holds the case, sends commands, saves, and plays the comic pages one after another |
| `ui/case/pages.gd` | Which comic page follows which moment |
| `ui/case/roll_call_screen.gd` | The roll call sheet, the morning after the case comes in |
| `ui/case/report_screen.gd` | The first report, and the two detectives who take it. `data/campaign/opening.json` names them |
| `ui/case/scene_screen.gd` | The scene: who searches and who talks, the rooms, examining, marking, and releasing it |
| `ui/case/floor_plan.gd` | The floor plan, drawn from `scene.plan` like a courtroom exhibit |
| `ui/case/room_view.gd` | One room. It uses `art/rooms/<room>-scene.png` once that is drawn, and gray boxes until then |
| `ui/case/notebook_sheet.gd` | What the partners share while they're away from the District |
| `ui/case/lab_sheet.gd` | The lab's request form and its answers |
| `ui/case/talk_screen.gd` | Interviews and interrogations |
| `ui/case/hub_screen.gd` | The District desk: one button with a picture for every station action |
| `ui/case/ask_in_sheet.gd` | Asking somebody to come in, by telephone or face to face |
| `ui/case/board_side.gd`, `affidavit_sheet.gd` | The board inside the Case File, and the form in the typewriter |
| `ui/case/end_screen.gd` | The arrest, or nobody charged |
| `ui/look` | Shared with the courtroom |

- The exact words are shown before they are said. With a finger, the first tap shows them and the second says them.
- Comic panels are data in the case file: `intro`, `arrives` and `later`. `tests/test_case.gd` checks them.
- After an interview comes one typed page of what was said in it, for the eight people in `starlite_summaries.json`. That file has one plain sentence for every statement, the order by paragraph, and the sentences that differ in the other tellings (`versions`). `src/investigation/summary.gd` puts a page together: after a later interview only what's new, what changed (before and now) and what was taken back; in the Case File the whole story in the newest words. It never says what's true. A new statement by one of them needs a sentence there, and a test checks.
- Panels are black and white: a panel uses `name_ink.png` if there is one, and `name.png` if not. The newspaper is set in type by `ui/look/front_page.gd`, so its headline is data.
- Comic pages show a panel each second. A click or the button shows the rest of the page, and the next one turns it.
- Balloons and captions follow Mack's lettering standard: VTC Letterer Pro at 21 pixels, sized to the words, with a short pointer toward the speaker. `balloon` and `tip` place one in a panel.
- Photographs are `art/photos/<item>.png`. Without one, that part of the scene picture is used, or a gray box.

## Rules

**Time.** The case has eight half shifts. A shift is a day, and the screen calls its halves Morning and Afternoon. The case comes in at night, so the first is "Wednesday, Night" and the last is "Sunday, Morning". Because of that, code asks `first_half()` or `daylight()` rather than counting odd and even. Between half shifts there's a full-screen picture of Miami with the new day and time on it (`ui/look/transition.gd`, pictures in `data/transitions.json`). None comes back until all have been seen, and a picture whose `light` is `night` is used for nights as soon as there is one. The first scene, each trip to talk, each wait, each in-person lineup, each polygraph and an arrest made in person costs one. Reading and pinning are free. A trip always takes both detectives. When more than one person is at the place, each detective picks who to talk to there.

**The desk.** Six menu buttons sit at the bottom right: What has come in, Go out, Interview room, Telephone, Records and lab, and Legal. The Case File and the end button are at the top right. The end button reads Signal 12 in the morning and Signal 06 in the afternoon, and the counters for half shifts, calls and favors are in the District's title card. Every action can always be pressed. A request for something that doesn't exist gets a plain no.

| Action | Cost and limit | Comes back |
|---|---|---|
| Search warrant | Free, written at the desk ahead of time | Next half shift |
| Arrest in person | A half shift, booking included. Can also be made on the last evening | Same half shift |
| Ask somebody in | A phone call, or nothing if a detective is already talking to them. The interview takes a half shift | At once. A yes holds through the next half shift |
| BOLO | Free | Under arrest by the next half shift |
| Photo lineup | Free. Records must have sent a booking record for that person, or they are under arrest | At once, as a card to show in interviews |
| In-person lineup | A half shift, if the suspect will stand in it. Somebody under arrest has no choice | Same half shift |
| Patrol broadcast | Free | Next half shift, or at once for a favor |
| Subpoena phone or bank records | One a half shift | Two half shifts later |
| Polygraph | A phone call the half shift before, then a whole half shift. Never goes to court | When the test ends |
| Call an informant | A phone call. A favor too, if their detective isn't on the case | At once. Never goes to court |
| Old case files | One of Records' two a day | Next morning |

**The scene.** One partner searches and the other talks to up to four people. If nobody is there, both search. A room is listed first, and everything in it is there from the start, under a plain name. There is time to examine 20 things, or 25 with both searching. Examining something photographs it for the Case File. Markers are free, on anything listed. On release, Forensics takes what has a marker to the District and the rest is gone, except in the photographs. Interviews never add things to a room.

**Three tellings.** A new game quietly picks one of three versions of the case, with a different person responsible in each: Cal Dutton (the base files), Skip Lanier (`_b`) and Manny Delgado (`_m`). The later files hold only what differs, and are laid over the first. Nothing on screen says which one is being played. Test tools numbers them 1 Manny, 2 Dutton, 3 Skip.

**Searches.** A place is searched with a warrant, or because somebody who lives or works there agreed. A search is its own half shift, with its own rooms. When somebody agrees during a visit, the search can start then and there. When they refuse, one partner can stay at the door while the other goes to the judge: the answer is immediate, and an approved search happens in the same half shift. An owner who was warned may have cleaned up first, and a yes that follows a threat can be fought in court.

**What a warrant covers.** The affidavit names up to three things to look for, each with a card from the board behind it. The judge strikes the ones the card doesn't back up. Anything found can still be taken. What wasn't on the warrant is marked, and the defense can challenge it as outside plain view. A refused application can't go in again until the board has something new.

**The radio.** Each trip has one call to the District, which counts as one of the phone calls. It can ask Records for something, put out a broadcast or a BOLO, call in a favor or book the polygraph examiner. `radio` in the rules lists them.

**Phone calls.** Between shifts there is time for two short calls, to anybody with a telephone. They use the same written conversations as an interview.

**The notebook.** The Case File stays at the District. Anywhere else, the partners have one notebook without pictures.

**The first collection.** Choose Release the scene to review the markers and photographs. You can still examine a marked item if there's time, put a marker on something photographed or remove a marker. If there are at most 15 markers (`scene.rush_limit`), the crew can run one test on a marked, examined item. Pick a test on the rush slip. The result appears in What has come in on your first return, without using a favor. Going over the limit puts the slip on hold until you're back under it. Removing that item's marker cancels the slip. Later searches have no rush slip.

**The lab.** The tests on one thing are done in the order they were requested, starting with any rush test, and some spoil the thing for the next one. Each section has its own pile. A pointless test gets an honest, empty answer. A favor brings one thing back in the next half shift, and Records shares the favors.

**Fingerprints.** The lab says whose a print is only once that person's fingerprints are on file: they agreed, Records had an old set, or they were arrested. An arrest puts them on file at the start of the next half shift.

**People.** Everyone has patience and a point where they ask for a lawyer. Each detective sees both as dots, and each misreads them in their own steady way. What the person says and does always follows the true count.

**Asking somebody in.** Anybody who isn't under arrest can say no, and answers once in a half shift. Persuade costs nothing but may fail. Pressure works more often, brings them closer to asking for a lawyer, and counts as a threat on the record. The answer depends on their type, how accused they feel, and who is asking (`ask_in` in the rules, `willing()` in the engine). It never depends on who did it, and a test compares both tellings. In the interview room nobody is under arrest, so no rights are read, and they walk out when their patience is gone. A confession, true or false, can come there as well as after an arrest. If the defendant was pressured in, the defense asks the judge to keep out everything said that day, and it stays out unless the State answers the motion.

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

**Flags and sorting.** The player's own notes, in `ui/look/flags.gd`. No rule reads them, apart from the statement stances, which the affidavit already used. Statements are believed, doubted or contradicted; evidence and subjects relevant or not; people involved, not involved or witness. Each has a color and a symbol, and evidence with no flag shows where the lab is with it. The Case File, the notebook and the interview's subjects can be sorted and filtered by them, and flags can still be changed during the trial.

**The board.** The subject, or John Doe, is at the top. The player pins things and picks the relationship. A string shows its color even if the connection is wrong.

**The affidavit.** It asks for a search, and nothing else. It is blank until a board is committed, and lines can be left out. It needs enough support, and something that ties the person to the place. Claiming more than a thing shows, or a result the lab hasn't given, counts against it.

**The arrest.** There is no paperwork before it, and the desk only says that it takes probable cause. `probable_cause()` in `affidavit.gd` weighs the whole Case File, not one board. After the booking there are two more half shifts of police work, even if the arrest came at the very end. Then comes the first appearance, where a judge weighs everything found by then. With probable cause the person is held, and the file goes to the State Attorney. Without it they're released with a lawyer, the case stays open, and they can be arrested again. A judge never ends a case there. Once the week is over, a second release past it leaves only closing the case. The file can be sent early: if there isn't enough in it yet, the two half shifts pass anyway and the judge decides then.

An arrest made without probable cause is never pointed out at the time. The engine keeps what there was (`arrest.strength`), and if that person is charged, the defense files a motion against what came from it: what they said in custody, an in-person lineup, and a match with prints taken at that booking. With an answer from the State, prints and lineups stay in and the statements can only be used to test the speaker. Without one, all of it is kept out (`from_bad_arrests()` and `rule_on_arrest()` in `trial.gd`). An arrest can be of the wrong person.

**Outside events.** Two things happen in the county during each case, chosen from `data/investigation/events.json` by the seed and never by who did it. Most add a half shift to what a lab section, Records or patrol is doing, including what's already waiting, and one speeds a section up. Varney calls when one starts, roll call mentions the one that starts that morning, and a note stays on that desk's page. A favor gets around it. Subpoenas, old case files and a BOLO aren't affected.

**Tutorials.** `data/tutorials.json` holds the short notes that pop up over a screen the first time it's met, and that the pause menu keeps under Help with an index, a search and bookmarks. A screen names its own in `lessons()`, and `ui/look/table.gd` shows whichever is new. What has been seen belongs to the player, in `user://options.cfg`, and not to a save. They explain how something works and what it costs, never what matters in the case. Tests check the numbers in them against the rules. When a rule changes, change its tutorial.

**No random rolls.** The same choices always give the same case.

### Talking back

- An exchange can end with `replies`. The person waits, and nothing else can be said until one is picked (`reply {person, choice}`). Ending the interview is allowed. `only` keeps a reply to one detective. A reply has `say` and `lines`, and may have `patience`, `law`, `gives`, `tells` (a detail of the case it gives away), `record` (`promise` or `lie`, kept in `court["said"]`) and more `replies`.
- Nothing needed for the case is behind a single reply, and no reply is marked as the right one.
- The detectives' shared lines are in `rules.json` under `lines`, and take turns so the same words don't come back. A person's own invitation is in their `asked_in.by`.
- The rights warning is spoken: `warning` in `rules.json`, and the person's `rights`.

### How people talk

Everybody has an entry in [voices.md](voices.md): read it first. The numbers here describe somebody who talks as much as Nora. The entry says who does, and who stays short.

- "What happened?" gets a story of 60 to 120 words over two to four balloons, with the detective nudging in between. "What time?" gets a plain answer.
- Sentences are joined with "and", "so", "because" and "but". A story has one small detail in it that nobody needs.
- An answer ends on the thought, not on a joke. A short answer means something.
- A longer answer never gives away what another question is for.
- The end of an interview has a line for each detective: `opinions`, or `opinions_lost` once patience is gone, or `opinions_lawyer` once they ask for a lawyer.
- A site with `cleans_from` counts as cleaned from that half shift on, with nobody warned of anything. Artie fits the van's new lamp this way.
- How each person talks is in [voices.md](voices.md).

### The squad

- `squad.json` has the scenes at the start and end of half shifts, and `squad.gd` picks one by what has happened. Park, Sgt. Varney and the two detectives who aren't on the case ask; the two who are answer them, never each other. The case doesn't change. From the second day Park passes on the pressure from above in three steps (`push_first`, `push_who`, `push_win`): the Major wants the first robbery closed, then it's Hale who wants it, then why. Each pairing has its own, and each step waits for the one before. `"when": {"promised": [person, word]}` holds once somebody was promised something with that word in it; in an interview it is `"promised": word`.
- Every pairing has its own scenes: `"pair": ["vega", "bell"]`, or Cruz and Price without one. `"at": "car"` is the two of them alone on the way somewhere, up to three times in a case. They never talk about the case there.
- Park's report (`report_screen.gd`) is where the player picks any two of the four. They stay partners for the whole case.
- A topic, a person or a personal card can have `ask_` and `pin_` with a detective's id beside `ask` and `pin`, which are Cruz's. They are what that detective says when nothing is written for the person being asked. `bluff_` and `threat_` work the same way.
- In an interview, the third part of a line is the detective it belongs to, and a fourth is the partner who has to be in the room: `["p", words, "vega", "price"]`.
- `opinions_lost` and `opinions_lawyer`, beside `opinions`, are what the detectives say when the interview ended because patience ran out or a lawyer was asked for.
- Sgt. Varney answers the radio, sends patrol out, puts out a BOLO and books people in: `varney` in `rules.json` and `broadcasts` in the case file.

## Files

| Part | Where |
|---|---|
| Rules engine | `src/investigation/investigation.gd` |
| The lab and fingerprints | `src/investigation/forensics.gd` |
| Interviews written as conversations | `src/investigation/exchanges.gd`, `data/investigation/interviews/` |
| Board to affidavit, what a judge says, and probable cause | `src/investigation/affidavit.gd` |
| What else the county has going on | `src/investigation/events.gd` |
| Tutorials and the help pages | `ui/look/tutorials.gd`, `ui/look/help_page.gd` |
| Numbers, detectives, relationships, wording shared by all cases | `data/investigation/rules.json` |
| The case | `data/investigation/starlite.json` |
| The other tellings, only what differs | `data/investigation/starlite_b.json`, `starlite_m.json` |
| What happened, read only by the closed door and the report | `data/investigation/starlite_truth.json`, `starlite_truth_b.json`, `starlite_truth_m.json` |
| Screens | `ui/case/` |

The engine takes commands through `dispatch()`, which returns an empty string or the reason it refused. A save is the setup and the list of commands. After a rule or case change, an old save may not replay to the same place.

`court` in the record holds what the trial needs: threats, bluffs and whether they were true, lost evidence, each affidavit, what its warrant covered, what was taken from outside it, and what was left out.

## Case data

Everything about a case is in its JSON file. The code never names a person or an item.

| Key | Contents |
|---|---|
| `report`, `start`, `closed_text` | The first page, the ids known from the start, and the ending if nobody is charged |
| `places` | `search: true` means a judge can be asked for a warrant |
| `wants` | What a warrant can name, the items each covers, and the cards that back it at each place |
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

A person has `at` (people with the same one are seen on the same trip), `type`, `patience` and `law` (in half dots), `answers` by card and action, `breaks` (which cards break which statement), `explains`, `bluffs`, `intimidate` and `small` by how it lands, and optionally `false_confession` and `confession`. `asked_in`, in the interview file, is what a suspect says when asked to come in: two ways of saying each answer, how they arrive, and how they walk out. A person with `interview` has a file of short conversations instead, and none of them is said twice. An answer can be a list, where the first entry whose `when` holds is used.

To add a case, write its two files. `ui/case/host.gd` names the one that is played.

## Checks

```sh
godot --headless --path . --script res://tests/opening_input.gd
godot --headless --path . --script res://tests/run_all.gd -- investigation case
godot --headless --path . --script res://tests/case_input.gd
godot --headless --path . --script res://tests/tutorial_input.gd
godot --headless --path . --script res://tests/case_walk.gd -- 40 1
godot --headless --path . --script res://tests/desk_walk.gd
godot --headless --path . --script res://tools/investigation_report.gd -- 16
```

The first goes from the title to the scene by mouse, finger and keyboard. The third does the same in an interview, and the fourth with the tutorials and the help pages. The fifth presses random buttons for 40 seconds with seed 1, saving and loading on the way, and goes on into court after an arrest. The sixth goes through every tile on the desk, asking somebody in, a refused search, a warrant and an arrest. The last plays the case in different ways. Add `b` or `m` for another telling. How often the right person is arrested, over eight games for each pair of detectives:

| Way of playing | Dutton | Skip | Manny |
|---|---|---|---|
| Careful | 98% | 38% | 100% |
| Mark everything | 98% | 71% | 100% |
| Mark nothing | 46% | 2% | 0% |
| Threaten everyone | 52% | 0% | 8% |
| Confront first | 46% | 0% | 0% |
| Careful, but never bluff | 98% | 38% | 100% |
| Bluff often | 98% | 83% | 100% |
| Release the scene before talking | 96% | 19% | 100% |
| Random | 0% | 0% | 0% |

The Skip telling is harder on purpose, because its evidence points at the wrong person first. The test player also calls on everybody it knows of in turn, so Manny and Artie take half shifts from it there. Left to skip them, it finds Skip about 62% of the time when careful.

How to read it:

- The player in this report knows which proof breaks which story and what each thing is worth on a board. A person doesn't, so real results will be lower. Use it to compare rows.
- **Bluffing pays in the Skip telling, and not in the others.**

### People from outside the case

Hilda Cabrera (robbed in October, her market can be visited), Marcy Dutton (Cal's daughter, by phone) and Lloyd Gaines (drives the 11:05, by phone) fill in the road around the rink. Nothing they say points at anybody, both tellings have them saying the same things, and their cards carry `no_court`, so the prosecution never sees them. Mrs. Cabrera's portrait and market are gray until they are drawn. Marcy says her mother has been in Ocala since Easter, which is why Cal says "she used to" about his wife.
