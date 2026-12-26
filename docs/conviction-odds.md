# Conviction odds

Each figure is 6,000 simulated trials (seed 1), spread evenly over the six prosecutor pairs and four defense lawyers. The same decision-making code plays both sides. Sampling error is about one point either way.

| Case brought to court | Build document, Standard | Tuned, Story | Tuned, Standard | Tuned, Expert |
|---|---:|---:|---:|---:|
| Airtight: every correct source, all strong | 5.9% | 91.3% | 81.4% | 65.8% |
| Solid: the document's ideal route, all strong | 3.5% | 89.0% | 78.2% | 64.4% |
| Mixed: same sources, two only probable | 3.3% | 52.6% | 36.8% | 22.4% |
| Thin: no film, two sources only probable | 2.4% | 50.5% | 32.5% | 18.8% |
| One source identifies the defendant | 0% | 0% | 0% | 0% |
| Innocent defendant, alibi can be found | 1.2% | 16.1% | 4.5% | 1.1% |
| Innocent defendant, no alibi exists | 2.3% | 42.6% | 27.8% | 16.0% |

Without any defense play, the document's rules give the ideal route 14.0% at a +2 advantage and 36.2% at +4. Cross-examination and challenges take it down to about 3.5%.

## What changed from the document

Changes 1 to 8 are settings in `data/court_rules.json`, which also keeps the original set as `document`. Change 9 is in the case file, so it applies to both columns.

1. **Two credible, independent sources prove an issue.** The document also asked for 3 points.
2. **Strong police work carries into court.** Evidence rated strong is always worth at least 1 point when first presented, even on a poor roll.
3. **A tied question earns 1 point.** The document gave 0.
4. **The defense needs a loose end.** Each recorded weakness gives it one good attack. Clean evidence is tested once, at -2, and strong clean evidence needs a margin of 3 to shake.
5. **Preparing a witness settles nerves or a personal connection.** It cannot fix a poor view or a wrong assumption.
6. **A failed question can be asked once more** in the same scene, by the other prosecutor.
7. **Closing arguments matter.** Winning one adds a point where two sources already agree. The defense can press damaged or contradicted evidence, and the state can reply.
8. **Contrary evidence that survives raises the bar by 2,** on top of its own weight.
9. **An accused person's own workplace is easy for the defense to locate.**

## Whole playthroughs

`tools/simulate_runs.gd` plays a case from the first scene onwards. Each figure is 150 games with no career cards.

| Automatic player | Case | Story | Standard | Expert |
|---|---|---:|---:|---:|
| Knows the right leads, convicts the culprit | Blue Marlin | 91% | 83% | 53% |
| | Coral Court | 88% | 57% | 14% |
| Chases the wrong suspect, convicts an innocent person | Blue Marlin | 0% | 2% | 1% |
| | Coral Court | 9% | 4% | 1% |

## Limits

- These are computer players. A person may do better or worse.
- The case files in the first table are set by hand.
- Attorney specialties, expert witnesses, Limit Inference, Establish Alternative, Defend Procedure and Reassess Charge are not built yet.
- Ana Robles is on every one of the three best prosecutor pairs, so attorneys need their own balance pass.
- Story mode convicts an innocent person with an available alibi in about 16% of trials. That is above the document's 5% review line.
