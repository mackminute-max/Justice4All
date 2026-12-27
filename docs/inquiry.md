# The investigation

The rules are in `src/inquiry/inquiry.gd` and the case is in `data/inquiry/blue_marlin.json`. There are no dice: the same play always gets the same answer.

## What the player sees

- There is no hand of cards. Everything learned goes into the Case File, sorted into people, places, evidence, statements and subjects. In the data each entry is still called a card.
- Actions come from the situation. One that can't apply isn't shown. One that is possible but won't pay off is shown like any other.
- No numbers, odds or bars. The only exception is the patience dots. Everything else is described in words, and the date and the shifts left stay visible.
- An expression shows how somebody feels, never whether they are guilty. No rule depends on it.
- Icons, colors and trade words live in one place, `ui/inquiry/signs.gd`. Teal is the investigation, gold is the court, coral is new or needs attention.

## Rooms and markers

A room is put together from `data/inquiry/rooms.json` (an empty base room and its spots) and the props listed under each place in the case. See `art/README.md` for pictures.

- Hovering over a thing names it plainly. Nothing says whether it matters.
- Marking a thing as evidence gives it the next number. That number is its marker in the room, its number in the Case File and its exhibit number in court.
- Marking is free and unlimited. The limit is lab time.
- A crime scene is released after the first shift. What wasn't marked by then may be gone.

## Talking to people

| Action | Works with | Patience |
|---|---|---:|
| Ask about it | Anything in the Case File except their own statements | 1 |
| Pin down | A subject, a person, or one of their own statements ("How do you know that?") | 1 |
| Confront | One of their statements, plus evidence or someone else's statement | 0 if it contradicts them, 2 if it doesn't |

Evidence and other people's statements show the person what you have. Some answers change once they've seen something. A suspect asks for a lawyer after two failed confrontations. Someone who has run out of patience talks again in a later shift if you've learned something since.

## Time

Six shifts. Each shift has one visit per detective, two requests to the lab or Records, one hearing with a judge and one reading by the prosecutor. The loading dock closes after shift 2 and the photographer leaves after shift 4. Film takes two shifts to enlarge.

## Theory board

The prosecutor asks up to three questions about gaps and weak points, and says how strong the file is. She never says whether the theory is right. She has no questions left when the board has 4 points for the window and 2 for the car, and it rules out everyone else the file points at. The points are in `support` and `clears`, and the player never sees them.

## The arrest

Anybody on the board can be arrested if the file meets the arrest standard: 2 points for the window and 1 for the car (`arrest` in the case). A thinner file comes back with a reason, and the shifts that are left stay. She won't read the same file twice. An arrest that holds always goes to trial, described in `trial.md`, whether or not it is the right person.

## After the case

`record()` returns what a campaign will need to store: the department, the arrest, the charge, the verdict, each juror's vote, what was proved and what was lost. The truth is kept apart from it. The last screen doesn't say who did it. The title screen has a closed door that opens the truth of a finished case, and a record that was opened gets an asterisk.

## Writing a case

- Cards say what was seen or said, never what it means.
- A person needs specific answers for cards that matter, and a `misc` reply for every other kind.
- `breaks` lists every card that contradicts a statement. If a card reasonably contradicts it, it belongs there.
- Every fact the case depends on needs two ways to find it. `tests/test_inquiry.gd` checks this, and checks that random play doesn't solve the case.
