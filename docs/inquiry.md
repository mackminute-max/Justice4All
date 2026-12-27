# Investigation prototype

The rules are in `src/inquiry/inquiry.gd` and the case is in `data/inquiry/blue_marlin.json`. There are no dice: the same play always gets the same answer.

## Playing cards on people

| Play | Works with | Patience |
|---|---|---:|
| Ask about | Any card except their own statements | 1 |
| Pin down | A subject, a person, or one of their own statements ("How do you know that?") | 1 |
| Confront | One of their statements, plus evidence or someone else's statement | 0 if it contradicts them, 2 if it doesn't |

Evidence and other people's statements show the person what you have. Some answers change once they've seen a card. A suspect asks for a lawyer after two failed confrontations. Someone who has run out of patience talks again in a later shift if you've learned something since.

## Time

Six shifts. Each shift has one visit per detective, two requests to the lab or Records, one hearing with a judge and one reading by the prosecutor. The loading dock closes after shift 2 and the photographer leaves after shift 4. Film takes two shifts to enlarge.

## Theory board

The prosecutor asks up to three questions about gaps and weak cards. She never says whether the theory is right. Arresting the wrong person ends the case with a dropped charge. Arresting the right one starts the trial, described in `trial.md`. She has no questions left when the board has 4 points for the window and 2 for the car, and it rules out everyone else the file points at. The points are in `support` and `clears`.

## Writing a case

- Cards say what was seen or said, never what it means.
- A person needs specific answers for cards that matter, and a `misc` reply for every other kind.
- `breaks` lists every card that contradicts a statement. If a card reasonably contradicts it, it belongs there.
- Every fact the case depends on needs two ways to find it. `tests/test_inquiry.gd` checks this, and checks that random play doesn't solve the case.
