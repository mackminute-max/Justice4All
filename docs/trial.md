# The trial

The rules are in `src/inquiry/trial.gd` and the case is in `data/inquiry/blue_marlin_court.json`. There are no dice. The Case File from the investigation is the State's file. The setting is Dade County, 1984, and the people and offices are fictional.

Anybody the player arrests can be tried. The court file has a shared part and one entry per person under `defendants`: their alibi, what the defense says, and what counts as proof against them. An innocent defendant's trial plays by the same rules and nothing on screen tells the two apart.

## Stages

1. **Charge.** Armed robbery, robbery or grand theft. Each part needs a planned witness or exhibit. The plan is a reminder, not evidence. Choose two prosecutors, each with one technique.
2. **Before trial.** Four weeks. Preparing a witness, checking the alibi and answering the motion to suppress cost one week each. One plea offer. The defense must get everything that helps its side. Holding one back undoes a conviction later.
3. **Jury.** Ten people, five questions, three strikes. The defense strikes one. Six sit.
4. **Opening.** Promise up to three points the Case File says something about.
5. **The State's case.** Five witnesses, four questions each. Witnesses can only say what they know, and an exhibit needs someone who can identify it. The defense makes up to two attacks on each witness. Object, let it go, then use one more question to repair the damage.
6. **The judge's test.** With no robbery proved, or too little pointing at the defendant, the case is dismissed. An unproved firearm or threat reduces the charge.
7. **Defense.** The alibi witness testifies. The defendant testifies only if four points are proved. Pin a statement down before confronting it, or the witness changes the answer.
8. **Closing and verdict.** Pick six things the jury has heard. All six jurors must agree. A hung jury allows one new trial, a plea or dropping the case.

## What the investigation changes

- A warrant is judged on the grounds used to get it. Two strong ones are safe. One is safe only if the motion is answered, and only for a search on or after July 5, 1984, when the good-faith rule began. None loses what the search found.
- A story pinned down before the defendant saw proof can be used against him on the stand.
- A wrong confrontation gives the defense an attack on the detective.
- A witness nobody reached in time can't be called.
- Statements made by someone else are hearsay. The defendant's own words can come in through the detective.
- Telling the jury he asked to stop talking costs the judge's patience and the jury's trust.

## Scoring

The player never sees these numbers. The judge, the jury and the time left are described in words. Each of the seven points in `strands` is worth 0 to 3 from what is in evidence. A point left out of the closing counts for at most 1. Trust moves the total by up to 2, and each other suspect not ruled out takes away 2. A juror votes guilty if the total, plus or minus 2 for their own question, reaches their `bar`. Five jurors can bring round a sixth who is within 2.

Pinned to 1984: six jurors for a non-capital case, a unanimous verdict, 175 days to trial, notice of an alibi, and the good-faith rule for searches under a signed warrant from July 5 on. Simplified: one motion, one defense lawyer and a short list of objections.
