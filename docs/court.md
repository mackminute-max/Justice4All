# The trial after the investigation test

The Starlite robbery goes on from the approved arrest to a verdict, for whoever was arrested. The trial reads the finished investigation and gets no second chance to change it. Blue Marlin keeps its own older trial, described in [trial.md](trial.md).

This page has no spoilers about the case. It does give away how the prosecutors differ, in the last section. `data/trial/starlite.json` and `starlite_ready.json` have spoilers.

## Play it

Finish the investigation and press "Go to court". Or press "Play the test" and then "Skip to the Starlite trial", which opens one of six finished investigations and doesn't say if the arrest was right.

## Rules

**Same ideas as the interview room.** Two partners, six actions that are always offered, dots that one partner may misread, and the board. No random rolls. The seed only picks which ten people are called for the jury.

**The charge.** Armed robbery, robbery or grand theft. A heavier charge has more to prove. The player picks two of four prosecutors. One asks the questions while the other watches the jury. Each has one ability, once in the trial.

**Before the trial.** Four half days. Each can prepare a witness, add somebody the detectives never listed, ask Records, or answer a motion. A leftover favor asks Records for free. The lab and Records finish what they still had. The defense must get everything exculpatory. The player can hold some back, and it comes out if the person who said it testifies. One plea can be offered. The charge can be dropped.

**Motions follow from the investigation.**
- What a defendant said after a threat, in the same block, is challenged. A hard threat can't be defended. A lighter one has to be answered.
- The search warrant is read again, with what the affidavit left out put back in. If it is too thin, everything the search found is gone.
- A prior record is never allowed.

**The jury.** Ten people, five questions, three strikes, six seats. Each juror is waiting for one thing. The defense sends home the first one your file already suits.

**Opening.** Up to three promises. Keeping them all earns trust, and each one broken costs some.

**The State's witnesses.** Up to five.
- People can only say what they know themselves. A detective can repeat what the defendant said, and can bring in objects and records. Only the lab can say what a result means.
- An open question can bring out something nobody asked about before. The jury hears it when the player does.
- Pin Down fixes a statement so the defense can't shake it. Bluffing in court angers the judge. Threatening your own witness costs trust.

**Cross-examination.** The defense reads the whole investigation record: threats, bluffs that weren't true, things sworn to that weren't so, what an affidavit left out, and what was left at the scene and shows in the photos. The player can object, or let the witness answer, and then ask one more question. Somebody added late is questioned less.

**The judge's test.** The State has to prove the parts of the charge and tie the defendant to it. An unproven gun or threat lowers the charge. Too little ends the case.

**The defense.** The defendant can't slide away from something the detectives have in the notebook. Anything else has to be pinned down first. What the defense says fits what is in the file it was given.

**Closing.** The board from the arrest affidavit comes back with only what the jury has heard. Up to eight strings. A string that claims more than the evidence shows costs trust.

**The verdict.** Six votes, with reasons. Several proofs of the same kind count for less than proofs of different kinds. Five jurors can bring round a sixth who is close. A split jury allows one more trial.

**Afterward.** The last screen lists what the investigation did to the trial. It doesn't say if the verdict was right. The closed door does.

## Files

| File | What is in it |
|---|---|
| `src/trial/trial.gd` | The rules. Everything goes through `dispatch()`, and a save is the investigation's save plus the trial's commands |
| `data/trial/rules.json` | Costs, prosecutors, charges, jurors and shared words, for any case |
| `data/trial/<case>.json` | What one case adds: the defense's questions, what the defendant says, extra witnesses, plea limits |
| `ui/trial` | The screens |
| `tools/trial_player.gd`, `tools/trial_report.gd` | A computer player, and the table below |

What evidence is worth isn't in the trial's data. It comes from the `support` lists that already power the affidavit.

In a case file, `cross` holds the defense's questions for each possible defendant and each witness. `if` says when one is asked, `hurt` and `shakes` what it does, `repair` what answers it, and `objection` the rule it breaks. `draws` holds the questions that bring out exculpatory things. `testifies` lists, for each part of the defendant's story, the versions in order of preference.

## How it plays

`godot --headless --path . --script res://tools/trial_report.gd -- 3` plays finished investigations through several ways of trying them. `write` at the end refreshes `starlite_ready.json`.

- With the right person and a good file, a careful trial always ends in a conviction. The computer player knows what breaks each story, so a person will do worse.
- Skipping preparation and never objecting convicts in about one case in eight.
- Overstating the closing, hiding evidence or bluffing all lose cases a careful trial wins.
- With the wrong person, most trials end in an acquittal or a split jury. A few end in a conviction, most often when evidence was hidden.
- Random questions almost never get past the judge.

`tests/starlite_trial_walk.gd` presses random buttons on the real screens.

## Spoiler: how the prosecutors differ

`reads` in `data/trial/rules.json` sets how each prosecutor misreads dots: `true`, `high`, `low` or `late`.
