# Dade 84 · Pass 2

Open `export/dade-84-codex-manny.html`. Normal play keeps the culprit hidden. In Test tools, 1 is Manny, 2 Dutton and 3 Skip. Trial test → More files has two Manny cases, with and without a confession.

## What changed

I kept pass 1 and added Manny, Artie, Raúl and Ida, the garage and apartment, the ticket, wax, tape, shoe, van, alibi and money trails. You can ask for consent, seek a warrant, test the evidence and prosecute the case. Saturday changes what you can prove about the lamp. Salas can argue mistaken identity or dispute the gun. If the State leaves out Nora's doubts or the threat, he can bring them out on cross.

I revised interviews, phone and squad scenes, court dialogue, tooltips and interview endings, and installed Nora's six supplied pictures. Questions back now vary by speaker. You still get choices in every interview.

The ticket was invisible on the painted floor, leads were easy to lose between shifts, and a torn edge could count as a thumbprint. I added a yellow slip, clickable desk reminders and separate lab credit. I invented the receipts in the toolbox, shop details and the cost of Nora's promise. Calling Varney costs one call. Breaking the promise costs her two composure dots.

## What I checked

- The full run had one failure in 218 tests. I fixed defense references crossing versions and expanded that check to all three. It passed on rerun, as did the later targeted checks. Logs are in `export/tests-pass2.log`, `finalchecks.log` and `lastcheck.log`.
- In 48 scripted Cruz and Price runs through verdict, careful play found the right person 12 times out of 12. Collecting nothing got 10 wrong arrests, all ending in convictions. Marking everything still worked very well. In a separate one-seed check of all six detective pairs, careful play solved six Manny, six Skip and four Dutton cases. Human difficulty remains open.
- I ran screen walks in every version, input and save checks, and all 12 ready trials. I verified the HTML's embedded pack byte for byte, replayed six complete cases from it and clicked the ticket and patrol request in a rendered Godot window at all three text sizes.

## Still open

Chrome and Edge crashed at graphics startup, including with software rendering. I couldn't play through in a browser, check its console or assess audio by ear. Godot still logged certificate and shutdown warnings. Play was scripted. I sampled voices and read a conversation silently. I didn't finish a line-by-line rewrite of every shared and older branch, the full blind comparison or an aloud reading.

Gray art includes Manny, Artie, Hilda, Varney, several witnesses and jurors, the new rooms, item photos including the ticket, damaged van and bare latch, and some figures and panels. See `art/README.md`.

The brief's unconfirmed choices are in place. They are the bakery van, the threat in all three versions, no “Chino” nickname, Ocampo, the broken candy case and $36, “don't you lock that?” and a car at closing.
