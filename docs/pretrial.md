# Pretrial

Everything between the arrest and the first witness: the State Attorney's review, the charge, who tries the case, the State's story, the preparation, plea talks and the motions hearing. Then it goes on to [the courtroom](courtroom.md).

| Where | What |
|---|---|
| `src/prosecution/pretrial.gd` | The rules. `trial.gd` passes it every command first, so there is one list of commands and one save |
| `pretrial` in `data/prosecution/rules.json` | Sessions, plea terms, rulings and shared wording |
| `pretrial` in `data/prosecution/<case>.json` | Dates, the handoff, depositions, how witnesses prepare, and what each defendant would accept |
| `ui/court/office_screen.gd` | Choosing two of the four prosecutors, and which of them asks the questions |
| `ui/court/charge_screen.gd` | The State Attorney's review of the file, and the charge sheets |
| `ui/court/hub_screen.gd` | The State Attorney's Office, with its papers: the defense, preparation, plea talks, motions and news |
| `ui/court/story_screen.gd` | The easel pad |
| `ui/court/hearing_screen.gd` | The motions hearing |

## Stages

`charge`, `handoff`, `office`, then `hearing` if the defense has filed a motion, then `office` once more, then jury selection. A plea goes to `plea` and ends the case. The `begin` command skips all of it and lets the office decide. With `"choose": true` it stops at jury selection, which is what the "Straight to court" button does.

## Rules worth knowing

- The State Attorney reads the file first and says in a few words what is missing. A charge can be filed if the file has something for every part of it. If none can, the case is declined.
- Strings tied to the defendant on the detectives' board are already on the pad, right or wrong, with nobody chosen to tell them. The game never comments on where something is put.
- Only somebody with a real connection to a thing can bring it in. Asking somebody new to tell something puts them on the list, up to three.
- A promise in the opening only goes into detail if something behind it is in the story. Otherwise it stays general.
- The two sessions (the court side never says shift) buy a prepared witness, prepared questions for a defense witness, a detective's errand, or an answer to a motion. Everything else is free. Whatever the lab and Records still had arrives after the first one.
- The defense knows what it was sent, what witnesses say under oath, and what comes out in court. It picks its version from that. What was held back can't be used, and if it helps the defendant it comes out when somebody who knows about it testifies.
- Depositions happen whether or not the player sits in. The questions fit the defense's version, and nobody says so.
- An offer is weighed against how the file looks to the defense, which includes only what it was sent. `accepts` pairs a file's strength with the heaviest offer the defendant would take. Three offers, and one more after a deposition, a lab result or a ruling. A very generous first offer makes them hold out for more.
- After a hung jury or a mistrial they hear one more offer. How the jury split counts, and if they name a figure the State can take that or leave it.
- The judge won't go to the low end when the charge has come down two steps, and says so before the offer is made. The defendant can then take the plea back.
- A search is judged by what was true and known when it was sworn. An answer to the motion makes the judge easier to convince.
- Something taken that the warrant didn't name is challenged by itself. It stays in if it was in the open, or if it was small enough to be where the named things could be. Papers stay in only if the State answers the motion.
- A search somebody agreed to is only challenged if they had been threatened first. An answer to the motion saves it, unless the threat was personal.
- If a witness picked the defendant's photograph and already knew the defendant, the defense asks to keep the pick out. `photo_pick` in the case names who and which statement. An answer to the motion keeps it in.
- Somebody a detective goes back to never repeats an answer they gave before the arrest.
- Nothing is random, and nothing here reads what really happened.

## Checks

```sh
godot --headless --path . --script res://tests/run_all.gd -- pretrial
godot --headless --path . --script res://tests/pretrial_input.gd
godot --headless --path . --script res://tests/prosecution_walk.gd -- 40 7
godot --headless --path . --script res://tools/prosecution_report.gd -- 10 fair
```

The second plays the office with clicks at every text size. The report takes `fair` or `cheap` to offer pleas, and `court` to skip these stages.
