# The rebuilt courtroom

The Starlite robbery from jury selection to the record that goes in the drawer. What comes before is in [pretrial.md](pretrial.md).

| Where | What |
|---|---|
| `src/prosecution/trial.gd` | The whole trial. Everything goes through `dispatch()`. A save is the case file's name plus the list of commands |
| `src/prosecution/selection.gd` | Ten people, five questions and three to send home for each side |
| `src/prosecution/defense.gd` | What the defense promises, asks and calls. It uses the investigation's own record: threats, bluffs, sworn mistakes, missed evidence |
| `src/prosecution/jury.gd` | What six jurors believe and how they talk it out |
| `data/prosecution/starlite.json` | Every line of testimony, each defendant's defense, and what the lawyers ask |
| `data/prosecution/starlite_b.json`, `starlite_m.json` | Only what is different in the other tellings of the case. Each is laid over the first |
| `data/prosecution/starlite_ready.json` | Eleven finished investigations to try the courtroom with (the last is Manny Delgado). `tools/make_ready.gd` plays and files them again |
| `data/prosecution/rules.json` | Costs, jurors, prosecutors, objections and shared lines |
| `ui/look` | Shared by every new screen: paper boxes, buttons, portraits, comic panels, the Case File |
| `ui/court` | The courtroom's screens |
| `src/io/safe_save.gd` | Keeps the last two saves and uses the older one if the newest is damaged |

## Stages

`selection`, `openings`, `state` with `stand`, `cross`, `repair` and `recess`, then `their_opening` if the defense waited, `direct` and `theirs`, `rebuttal`, `closing`, `closings`, `deliberation`, `verdict`, `over`. `chambers` can come up along the way, and `split` follows a hung jury or a mistrial. The `begin` command starts at the openings with the first six people seated, or at jury selection with `"choose": true`.

## Rules worth knowing

- Everybody hears what is asked in jury selection. The defense sends people home for what they have said out loud, never for who they are, and a test checks that the code doesn't look.
- A defense that can't choose yet between two versions waits with its opening. After the State rests it can choose again, from everything the jury heard, and still only calls the people it had named.
- Between witnesses, Counsel table shows which parts of the charge the jury has heard evidence for. A point to argue means there may be enough to answer the judge in chambers. A check says nothing about how the jury will vote.
- You can also call somebody outside the original list. Pick a name and an introduction or a first subject, then choose who asks. The subject goes on the clipboard. You still have to ask, preparation still costs time and the same three-witness limit applies.
- When the State rests, the trial checks that something proved each part of the charge. If not, the judge asks once, in chambers, and the answer is something the jury heard. `inferred` in the case data lists what comes close enough. Otherwise the charge comes down or the case is dismissed.
- What the judge kept out, or what the State held back, also leads to chambers. The second time the State brings up something that was kept out, it's a mistrial. There is never a second trial.
- A promise from an opening counts against whoever didn't keep it, on both sides.
- The wrap-up says what moved the jury, and opens the thing it was about. It never says if the verdict was right. `record()` is what a campaign can keep.

- Nothing is random. The same choices always give the same trial, also after a save.
- The jury only uses what it heard. One source counts once, however often it is repeated.
- `account.true` in the data says what really happened. The rules never read it, and a test checks that.
- Jurors count and compare in `jury.gd`. No number reaches the screen; prosecutors read the witness and the jury as dots, and can be wrong.
- Panels are data: a moment, an optional crop, a caption, and who says so. A missing picture is a gray box with a description.

## Checks

```sh
godot --headless --path . --script res://tests/run_all.gd -- prosecution rest_ safe_save
godot --headless --path . --script res://tests/prosecution_input.gd
godot --headless --path . --script res://tests/prosecution_walk.gd -- 30 1
godot --headless --path . --script res://tools/prosecution_report.gd -- 20
```

The second checks mouse, touch and keyboard. The third presses random buttons for 30 seconds with seed 1, saving and loading on the way. The last plays every case file well, plainly and at random, and prints how each ended.

## Words

- Every question and answer in court is written, not assembled. `talk` in `data/prosecution/<case>.json` holds them: `own` is what a person says about what they told the detectives, `told` is a detective repeating what the defendant said, and `things` is each exhibit, search find and record, once for the police and once for the laboratory.
- `ask` and `say` are the question and the testimony. `pin` asks for one detail that hasn't come up, and `firm` gives it. A question never contains its answer. `close` is how the State reminds the jury of it at the end. The defense has its own `close` for each claim.
- Pinning down something the jury hasn't heard asks the plain question first, so the words still make sense.
- An objection is the question, the objection and the ruling, each in its own box. Only a witness gets a balloon. Only the judge excuses a witness.
- `tests/test_prosecution.gd` checks that everything a witness can tell has all of these.

- Each prosecutor asks in their own way. `grant`, `cole` or `blake` beside a question holds that person's version of it, and `lines` under a prosecutor in `rules.json` holds the shorter shared lines. The usual wording is Ana Robles's. Cole and Blake have their own version of every question and every closing line, and `tests/test_prosecutors.gd` fails if a new one is missing either. Paul Grant still shares Robles's closing lines.
- A question has to fit the answer that's already written, whoever asks it. An answer that starts with "No" needs a question that can be answered with no.
- Witnesses answer "sir" or "ma'am" by who is asking (`called` in `rules.json`, `_to` in `trial.gd`).
- `talk.small` is each prosecutor's easy first question for each witness.
- `voices` is what each witness says when a question goes nowhere. They run through their own lines before the shared ones in `rules.json`.
- If the lab has finished a comparison that settled something, Dr. Voss is asked about it when she is pinned down on either half.

## Colors and buttons

- Mack's colors: coral #EE8189 is the main button, teal #75C3B3 is chosen, paper #FFFBF0 is everything else, and dark teal #206170 with light lettering is pointed at. Outlines never change.
- What the keyboard is on has the same dark color, but only while the keyboard is in use.
- Openings and closings show the courtroom (`COURT` in `ui/court/pages.gd`), never the evidence.

## Words in court

- A witness never tells the jury something in the same words as in the interview. `talk.own` is written again for court, and `tests/test_dialogue.gd` compares the two.
- Witnesses can push back at a lawyer. When a judge steps in, it is said in the narration ("The judge tells him to answer").
- What a detective says on the stand is written once, for whoever is there. `data/prosecution/detectives.json` has each one's own way of saying it, looked up by the usual words (`in_own_words` in `trial.gd`). Change the usual words and the test says which of these no longer fit. The facts have to be the same in all of them.
- `hall.detectives` in a case is what the two detectives say on the bench outside, by pairing.
- `police.promise` in `rules.json`: a promise a detective made in an interview (`court["said"]`) is read back in cross, once the jury has heard from that person. It has no mark, so it isn't held against the case.
- `fed` in a case: statement -> the things that give it away. If the detective had already told or shown one of them before the statement was made (`first_words[...]["shown"]`), the defense asks who brought it up first, and the statement counts as questioned (`shaken`).
- `data/prosecution/scenes.json` has the prosecutors' scenes between stages: `office` and `hall` by who leads, and `night`, `lunch`, `wait`, `won`, `lost`, `hung` and `plea` by pair. All four people and all six detective pairings are covered. Nothing said there is about who did it. `between` and `meeting` in `ui/court/pages.gd` lay them out, and `_scene` in `ui/court/host.gd` decides when.

## Pictures in court

The trial is testimony. Nothing a witness says is ever drawn. A page in the Case File shows who said it, and a thing shows its black and white photograph, which is also held up beside the witness once somebody has been asked about it. Comic pages in court only show the courtroom, the lawyers and the jury.

A picture of Miami comes before each session of preparation, before the day of the trial and before the sentencing. The days and their weekdays are under `pretrial` in the case's court file.
