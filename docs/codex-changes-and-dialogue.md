# Dade 84: Codex's account of its changes and how it wrote the dialogue

Written by Codex on the codex/test branch. Pass 1 is commit 51c3fba, pass 2 is commit 124551e.

## Pass 1

I checked the changes recorded in Git commit `51c3fba` against my original testing notes and report. This account covers Pass 1 only, before the subsequent Manny update.

### 1. How I approached the game

I was given permission to change whatever I thought would make the game more engaging and interactive. I started by trying to understand what the game was asking the player to do and where those decisions stopped being interesting.

I read the README and the investigation, pretrial, courtroom and character voice guides. I examined the rules behind those systems and ran the existing tests, automated players, simulations and screen checks.

I also wrote temporary scripts that played both existing versions of Starlite, making specific choices about evidence collection, interviews, laboratory examinations and courtroom strategy. I used the game's existing computer players to handle portions of those investigations and trials.

I captured screenshots from a running Godot window and used them to inspect the actual presentation.

The original 211 tests passed. My main findings concerned decisions available to the player and how the game communicated their consequences.

### 2. Changes to the investigation

#### A. Giving the player a reason to collect selectively

**What I found**

The rink contained 58 objects. The player had time to examine 20, but could put markers on all 58 without examining any of them. Forensics would collect everything marked.

I compared the results of different automated investigation strategies.

| Strategy | First telling — correct arrests | Second telling — correct arrests |
|---|---:|---:|
| Careful collection | 24 of 24 | 16 of 24 |
| Mark everything | 24 of 24 | 24 of 24 |

The automated players also made different laboratory choices, so this was not a controlled experiment. Nevertheless, the underlying collection rules confirmed that taking additional evidence carried no immediate collection penalty.

I thought this weakened the incentive to study the scene and decide what mattered.

**What I changed**

I introduced a **rush laboratory examination**.

If the detectives collect 12 items or fewer at the original crime scene, they can request one examination of a marked item they have personally examined. The result is available when they return to the District.

The player can still collect everything. Doing so means the forensic crew spends its available time packing the evidence.

The player must now weigh the advantage of collecting additional material against the advantage of getting an early result.

I invented the rush slip, the explanation involving the forensic crew's workload and the 12-item cutoff. Twelve was my design choice. It was not derived from historical research, real police procedure or a statistical determination of the ideal game balance.

**Files changed**

- `data/investigation/rules.json`
- `src/investigation/investigation.gd`
- `ui/case/scene_screen.gd`

#### B. Making the departure from the crime scene interactive

**What I found**

The original departure screen summarized what had been marked in each room. The player could keep working or release the scene.

During my playthroughs, I could identify something potentially important, such as the tape covering the back-door latch, but had to leave the scene and find the laboratory request form before ordering a test.

I thought the final review was a good opportunity to give the player another meaningful decision.

**What I changed**

The departure screen now allows the player to:

- Select an item from the room-by-room inventory.
- Review its photograph and description.
- Examine a marked item if examination time remains.
- Remove a marker.
- Put a marker on something previously examined and photographed.
- Choose, replace or cancel a rush examination.
- See whether the collection exceeds the rush limit.
- Review the selected examination before releasing the scene.

I added visual distinctions between examined items, marked items and items represented only by photographs.

If the player exceeds the collection limit after choosing a rush test, the request goes on hold. Reducing the collection restores it. Removing the marker from the selected evidence cancels the request.

I initially used a more compact arrangement of evidence buttons. Screenshots showed that longer evidence names overlapped at the largest text size. I replaced that arrangement with individual rows that could accommodate the lettering.

**Files changed**

- `ui/case/scene_screen.gd`
- `src/investigation/investigation.gd`

#### C. Keeping the consequences of laboratory decisions

I deliberately used the existing laboratory rules to determine what the rush examination finds.

The player can still choose an unsuitable test and receive an unhelpful result. A chemical treatment can still interfere with a later examination. A recovered fingerprint still requires a comparison before the laboratory identifies its owner.

The rush request costs no favor. It is available only at the original crime scene, and comparisons requiring two objects remain ordinary laboratory requests.

The chosen examination is recorded with the player's other decisions so that saving and loading preserves it.

**Files changed**

- `src/investigation/investigation.gd`
- `ui/case/scene_screen.gd`

### 3. Changes to the courtroom

#### A. Showing the prosecutor what the jury has actually heard

**What I found**

The court already distinguished between evidence in the police file and evidence presented to the jury. It also checked whether the State had established each required part of the charge.

The player could see a list of what needed to be proved, but that list did not change as witnesses testified.

I deliberately took cases to court with Nora as my only planned witness. She could establish important circumstances of the robbery, but the State still needed an adequate connection between the crime and the defendant.

When I rested with only Nora's testimony, both versions of the case were dismissed.

I thought the player needed a better opportunity to recognize that problem while there was still time to act.

**What I changed**

I added a **Counsel table** screen between witnesses.

It reviews the charge against the testimony already given and uses three descriptions.

| Description | Meaning |
|---|---|
| On the record | The jury has heard evidence meeting the game's requirement for that part of the charge. |
| A point to argue | Something heard by the jury might support an argument to the judge. |
| Still open | The necessary connection has not been established. |

The player can open the relevant evidence from this screen.

I also added check marks and clock symbols to the existing charge list and expanded the confirmation shown when the State rests. If something is missing, the confirmation identifies what the judge may ask about.

The existing courtroom rules still determine whether the evidence is sufficient. The player receives no prediction of the jury's verdict.

**Files changed**

- `src/prosecution/trial.gd`
- `ui/court/easel_screen.gd`

#### B. Allowing the prosecutor to change course during trial

**What I found**

The trial rules already permitted the prosecution to call eligible witnesses outside its original list. The computer player could exercise that option.

The courtroom screen presented only the witnesses originally selected.

That meant my scripted player could take an action that a person using the screen could not easily take.

In my preliminary experiments, calling Detective Price after Nora changed the first case from a dismissal to a conviction. The second case still fell short.

This was the clearest structural gap I found in the courtroom.

**What I changed**

The Counsel table now presents eligible witnesses who have not testified.

The player can see:

- Who was originally listed.
- Who was prepared.
- Who is available outside the original list.
- How many witness positions remain.
- What subjects each witness can address.
- Which subjects the jury has already heard.

The player can select an unexpected witness and bring that person to the stand.

The existing three-witness limit remains in force. Calling an unexpected witness uses one of those positions.

**Files changed**

- `ui/court/easel_screen.gd`
- `src/prosecution/trial.gd`

#### C. Choosing the first question before calling a witness

I wanted the decision to call a witness to include some thought about what that witness was supposed to accomplish.

The player can now choose an introductory question or select a particular subject before calling the witness. The selected subject appears on the courtroom clipboard and is selected when the examination begins.

The player still has to ask the question.

Choosing a subject does not give the witness a preparation bonus. The prosecution must still have invested preparation time to receive that benefit.

The game rejects an attempt to assign a subject that the witness cannot properly address. The chosen subject survives saving and loading.

**Files changed**

- `src/prosecution/trial.gd`
- `ui/court/easel_screen.gd`
- `ui/court/court_screen.gd`

### 4. Ideas I considered and did not pursue

I considered several other directions during the investigation of the game.

- **An arrest review or probable cause assessment.** I examined how arrests were evaluated and considered giving the player more feedback before committing to one. I left the arrest rules and interface unchanged.
- **Additional work with contradictions and the evidence board.** I investigated how relationships between evidence affected warrants and arrests. I decided the crime scene and courtroom offered clearer opportunities for this pass.
- **Stronger penalties for collecting everything.** I chose to reward a smaller collection with an early examination. I did not prohibit players from collecting additional evidence.
- **More extensive courtroom intervention.** I considered additional ways to redirect the prosecution's case. I concentrated on making existing witness choices accessible and explaining what remained to be proved.

I did not change the identity of either offender, rewrite the cases, introduce a new suspect, change the underlying verdict calculations or develop the Manny version.

### 5. How I created dialogue and player-facing language

**I did not write or rewrite character dialogue during Pass 1.**

This distinction matters because the game contains extensive authored conversations, and the subsequent Manny update involved substantial dialogue work.

The Pass 1 Git record confirms that I changed no interview files, witness testimony files, character dialogue files or character voice guide.

My writing consisted of instructions, menu labels, explanations, warnings and confirmations associated with the new mechanics.

#### What I read

I read the existing `docs/voices.md` guide, including its descriptions of the characters, their speech patterns, examples of their dialogue and the recommended checks for writing new material.

I also read the investigation and courtroom documentation and inspected existing screen wording, laboratory descriptions, evidence descriptions and courtroom questions.

That gave me examples of the game's existing vocabulary and presentation.

#### How I wrote the new language

I generated the new wording directly while implementing the features. I used the existing screen language as a reference and tried to keep the instructions short, direct and understandable within the space available.

For the investigation, examples of my new wording include:

> Pick an item to review it. A check means examined. Only numbered items go to the District.

> The crew needs the whole shift to pack them.

> No rush test. You can order tests at the District.

> This spoils later writing tests.

I reused the existing names and descriptions of laboratory procedures wherever possible. I did not invent new laboratory findings.

Some instructions change according to the player's choices. The game inserts the number of markers, the collection limit, the remaining examinations and the selected item into sentences I wrote.

For the courtroom, examples include:

> Check the charge against the testimony. Jurors can still doubt it.

> Picking a subject doesn't prepare the witness.

> The judge may ask about this.

> This uses one of your witness slots.

I wrote the new status descriptions, including “On the record,” “A point to argue” and “Still open.”

I reused existing character names, evidence titles, charge descriptions and subject wording to fill out the screens.

When the player chooses a first question, the game draws the actual question and subsequent testimony from its existing authored material. My change determines which subject appears first.

#### How I checked the wording

I reviewed the words as they appeared in the running game.

I used screenshots and automated mouse clicks to examine the new screens at all three available text sizes. I checked that the controls worked, that their consequences matched their descriptions and that the player could complete the intended actions.

The overlapping evidence labels were one concrete presentation problem I found and corrected.

#### What I did not do

I did not:

- Conduct outside research into 1984 Miami speech, police procedure or courtroom practice.
- Consult the original interviews, books, films or recordings referenced in the voice guide.
- Conduct a formal comparison of newly written character voices against the guide.
- Read conversations aloud.
- Perform the guide's character identification exercise with names removed.
- Produce alternate dialogue drafts for comparison.
- Conduct a human playtest or ask a player to evaluate the wording.
- Listen to or evaluate spoken audio.

Since I did not create character dialogue, I did not carry out the character-writing exercises described in the voice guide. My wording was evaluated primarily for clarity, consistency with the existing interface and fit on the screen.

### 6. Testing and documentation

I added four automated tests covering the new behavior.

| File | What the new tests check |
|---|---|
| `tests/test_investigation.gd` | Rush examination selection, replacement, save recovery, collection limits, marker removal and unsuitable test choices. |
| `tests/test_prosecution.gd` | Calling an unplanned witness, rejecting an unsuitable subject, preserving the first question and tracking which parts of the charge have been established. |

I did not remove or weaken any of the original tests.

| Test | Result |
|---|---|
| Original tests before editing | 211 passed |
| Complete tests after editing | 215 passed |
| Screen and input scripts | All nine passed |
| Investigation simulations | Completed for both tellings |
| Prosecution simulations | Completed, including plea strategies |
| Other existing simulations and case-generation reports | Completed |
| Scripted investigations through trial | Completed for both tellings |
| Rendered checks of the new screens | Completed at all three text sizes |

In the final scripted playthroughs, I obtained an early thumbprint from the tape in one telling and two sets of prints from the folded note in the other.

I tried three prosecution strategies for each investigation.

| Strategy | First telling | Second telling |
|---|---|---|
| Nora alone | Dismissed | Dismissed |
| Nora and Price, with a selected subject | Convicted as charged | Convicted on a lesser charge |
| Full witness strategy | Convicted | Convicted |

These were individual scripted runs with assistance from the game's expert computer players. They demonstrate that the choices can affect the outcome. They do not establish how difficult or enjoyable the game will be for a first-time human player.

I updated three documentation files.

- `docs/investigation.md` — explains the new collection and rush examination rules.
- `docs/courtroom.md` — explains the Counsel table and additional witness choices.
- `docs/codex-pass1.md` — records the original findings, changes, tests and limitations.

### 7. Playable build and limitations

I produced the one-file playable build at `export/dade-84-codex-pass1.html`.

I verified that the game data embedded in the HTML matched the exported game pack byte for byte. I also launched the exported pack independently in Godot and operated both new features successfully.

Chrome and Edge could not render the HTML successfully in the restricted environment. I therefore could not verify browser play directly.

Godot continued to report certificate and resource-cleanup warnings that I had also encountered before making changes.

### 8. My assessment

The most important discovery was that the game already contained useful mechanics that the player could not fully exercise through the available screens.

My aim was to make the player responsible for more of the decisions a detective or prosecutor would face.

At the rink, the player can decide whether an early answer is worth leaving evidence behind. In court, the player can recognize a weakness in the prosecution's case and change the next witness or question while there is still time.

Those were the two opportunities I chose to develop in Pass 1.

## Pass 2

**Dade 84 — The Manny Delgado update**

I built this pass on top of my first pass, retaining the improvements to evidence collection, rush laboratory work and the courtroom counsel table.

For this account, I checked the actual difference between the pass 1 and pass 2 versions of the game, the surviving scripts I used, the dialogue files, the test results and the two builds' recorded history.

The comparison is between `51c3fba` and `124551e`. It covers 71 changed files. Those figures include considerable reformatting of the game data, so the number of changed lines in Git considerably overstates the amount of new writing.

### 1. The third version of Starlite

#### What the brief requested

I built the third playable explanation of the Starlite robbery, with Manny Delgado as the perpetrator.

The three versions are now available through Test tools.

| Version | Actual perpetrator |
|---|---|
| 1 | Manny Delgado |
| 2 | Cal Dutton |
| 3 | Skip Lanier |

Normal play chooses between them without identifying the version to the player.

I added four people to the investigation.

| Person | Purpose |
|---|---|
| Manny Delgado | A young mechanic with money problems, knowledge of the rink and access to a customer's van. A suspect in all three versions. |
| Artie Reyes | Manny's employer. He can establish who had access to the garage and explain what happened to the van. |
| Raúl Delgado | Manny's cousin. His account can establish whether Manny's story about moving furniture holds up. |
| Ida Fine | Manny's landlady. She can establish his rent situation and whether he suddenly acquired money. |

I added two searchable locations.

- **Reyes Auto & Tire**, including the service bay and counter, with access through Artie's consent.
- **Manny's apartment**, including the living area and work corner, accessible through a search warrant.

Both locations have floor plans, searchable objects, examination descriptions and connections to the evidence system.

I also added the underlying case information that makes these people and places work with the existing game. That includes records requests, witness statements, contradictions, forensic comparisons, search grounds, probable cause, evidence relationships, arrest decisions and the information used to explain the case afterward.

**Why:** Manny needed to be a complete investigation with several possible routes to the truth. Adding another suspect and a confession would have made him considerably less interesting to investigate than Dutton or Skip.

### 2. Evidence and the investigation

#### What the brief requested

I implemented the evidence trail from the Manny plan.

| Evidence | What it establishes |
|---|---|
| Yellow work ticket | Connects the rink to Reyes Auto & Tire. The condition of its underside helps establish when it fell. |
| Tape on the back door | Can yield Manny's thumbprint in his version. |
| Roll of tape in the apartment | Can be compared with the torn strip on the latch. |
| Birthday photographs | Establish whether the tape was already on the door at 4:30 that afternoon. |
| Footprint in the wax | A smooth size eight with brake fluid in Manny's version. |
| Lamp fragments and paint | Connect the collision at the dumpster to a possible vehicle. |
| Bakery van | A broken rear lamp and fresh green scrape in Manny's version. |
| Garage documents and gate keys | Establish who had permission and opportunity to use the van. |
| Cash in the toolbox | Accounts for $1,310 of the robbery proceeds. |
| Rent and outstanding tabs | Account for another $600 and $230 respectively. |
| Raúl's recollection | Tests the day of Manny's supposed alibi. |
| The chair under the knob | Gives Manny an opportunity to reveal knowledge that he should not possess. |

The money adds up to the original $2,140.

Manny's gun is never recovered. That matters later in court.

I also carried the appropriate people, locations and evidence into the other two versions. An innocent Manny can still lie about something embarrassing or potentially damaging to his employment. The player has to separate that lie from evidence of robbery.

The three versions share the initial leads. The distinguishing information comes through investigating them.

#### What I decided myself

**I made the bakery van a time-sensitive opportunity.**

The brief specified that Artie replaces the lamp by Saturday. I implemented this by changing which examination is available at the start of Saturday.

An early search can recover stronger evidence. A late search can still recover the paint evidence and establish that a replacement took place.

I wanted a delayed search to have a consequence without making the entire case impossible to solve.

**I separated a physical tape comparison from fingerprint identification.**

During testing, I found that the game could give the tape credit for a conclusive laboratory result when a successful comparison actually established that two torn edges fitted together.

That could allow the courtroom to treat a physical match as evidence of whose thumbprint was on the tape.

I changed how the game credits that result, including laboratory work completed after the investigation ends. I applied this correction across all three versions.

**I made the work ticket visible on the painted floor.**

The original back-hall picture existed before the work ticket was added. Consequently, the game could offer a clickable object that the player could not actually see in the picture.

I added a small yellow paper representation at its location. It is a temporary graphical stand-in pending finished artwork.

### 3. Interviews and player interaction

#### What the brief requested

I added playable interviews for Manny and Artie, together with telephone conversations for Raúl and Ida.

Manny's interview includes:

- His account of Wednesday evening.
- His relationship with Nora.
- His earlier trouble at the rink.
- His knowledge of the cash drawer.
- His rent and employment.
- His work ticket.
- His shoes and the wet floor.
- His unauthorized use of the bakery van.
- His cousin's couch.
- The door and the tape.
- Explanations, denials and contradictions.
- Small talk, bluffs and intimidation.
- Opportunities to respond to questions he asks the detectives.
- A possible confession.
- A route to prosecution without a confession.

Artie can initially protect Manny, particularly over who has access to the garage. Evidence can force him to reconsider his account.

I added relevant material to the existing interviews, particularly those involving Nora, Denny, Tina, Dutton, Skip and Mrs. Pruitt.

I also changed several underlying conversation mechanics.

- Asking about something and following up on it can produce different exchanges.
- Certain exchanges depend on whether evidence has been properly established.
- Price and Cruz can have different fallback questions.
- A person running out of patience has a different interview ending from someone requesting counsel.
- The four detectives have separate assessments of those outcomes.
- Pressuring Nora can prevent her from disclosing the threat.
- The game remembers certain promises and responses for later use.

**Why:** I wanted good interviewing to produce useful opportunities that a player could miss through impatience, poor questioning or a failure to follow up.

#### What I decided myself

I expanded the consequences of the interview endings so the player gets a distinct assessment for each detective and interviewee.

There are 22 interview files, four detectives and two adverse endings. I checked the completed data for all **176 combinations** of lost patience and requests for counsel.

I also added specific responses for bluffing and pressuring Artie, including reactions involving the lamp, the ticket, the tape and the footprint.

During the final review, I added questions about the replaced lamp for players who arrive at the garage on Saturday.

### 4. Nora Pell

#### What the brief requested

I retained Nora's approved conversational style as the starting point for her characterization.

Her account can now develop from the original six-foot description into uncertainty about what she could actually see from the floor.

She is ashamed of being frightened. The robber's threat gives her a reason to withhold information.

The detectives can learn more through their own questioning or through their discovery of what Denny heard.

I implemented the following additional consequences.

- Nora can ask for a police car at closing.
- The detective can promise it or give a more qualified answer.
- The player can contact Sgt. Varney to arrange it.
- A broken promise affects Nora's composure in court.
- A promise about reopening the rink by Monday is remembered.
- If the prosecution has not brought out Nora's uncertainty or the threat, Salas can bring them out during cross-examination.

I installed all six supplied replacement portrait files, covering Nora's guarded, upset and broken expressions and their ink versions.

#### What I decided myself

I chose to make arranging the car consume one available call.

I assigned the broken promise a penalty of four internal half-points of composure, equivalent to two visible dots.

I also added an opportunity for Nora to raise the patrol request when the player is preparing to finish her interview, provided the appropriate information has been established.

**Why:** A promise should be a decision that survives the conversation. The patrol request gives the player an opportunity to spend a limited resource on the welfare of a witness, with a later consequence.

The precise cost and penalty are my balance decisions. They were not supplied by the owner.

### 5. The District, radio and follow-up work

#### What the brief requested

I added or revised material involving:

- Squad-room conversations.
- Sgt. Varney.
- Radio requests.
- Records and laboratory work.
- Informants.
- Telephone witnesses.
- Reports and search descriptions.
- Affidavit language.
- Interview summaries.

Four additional squad scenes concern information being withheld by Nora, the requested police car, the yellow ticket and the detectives' encounter with Manny.

I retained the arrangement in which other squad members engage the active detectives.

I also changed the displayed name of the existing informant Manny Ocampo to **Ocampo**, avoiding confusion with Manny Delgado.

#### What I decided myself

**I added a follow-up pad to the District desk.**

During playtesting, I found that the investigation could generate a useful lead and then leave the player to remember it while dealing with other reports, interviews and searches.

The pad offers relevant follow-up actions as the case develops.

Examples include:

- Call Varney about Nora's car.
- Follow up before the bakery's Saturday pickup.
- Check Manny's couch story.
- Check Skip's station call.
- Check Dutton's card game.

The buttons take the player into the appropriate existing action or carry out the requested call.

This benefits all three versions. I wanted to reduce the work involved in finding the next action while leaving the decision about whether to pursue it with the player.

### 6. Prosecution and trial

#### What the brief requested

I built the case against Manny through the prosecution system.

This includes evidence and witness subjects, examination questions, answers, challenges to testimony, defense arguments, preparation, motions, plea possibilities, openings, closing arguments and the information used to reach a verdict.

Salas has two principal approaches.

| Circumstances | Defense |
|---|---|
| Manny has not confessed | Mistaken identity. Nora described a much taller man, other people had access, and other suspects had motives. |
| Manny has confessed | Challenge the armed-robbery allegation. The State has no recovered gun. |

The second approach allows the investigation to establish responsibility for the robbery without automatically establishing every element of the more serious charge.

I added courtroom material for Artie, Raúl and Ida, as well as detectives and laboratory witnesses presenting the new evidence.

I also implemented or revised the following.

- Nora's uncertainty and the threat can emerge under cross-examination.
- Information already disclosed to the jury is taken into account.
- A broken promise about patrol affects Nora on the stand.
- Information supplied by detectives can give the defense grounds to challenge the reliability of a statement.
- Dolan and Ortega identify themselves and their occupations.
- The juror material concerning Dutton's knowledge of the closet was adjusted.
- The judge, prosecutors and jurors received dialogue revisions.
- Manny's case can end in conviction as charged, a lesser conviction, acquittal or dismissal, depending on the evidence and how the case is conducted.

#### What I decided myself

I rewrote a number of evidence questions that had become too generic during my own initial implementation.

I also separated the way Manny recounts something himself from the way a detective describes what Manny said.

I expanded the individual question styles for Nina Cole and Theo Blake, alongside the existing distinctions between the prosecutors.

During testing, I discovered that some defense arguments referenced evidence that existed only in another version of the robbery. I moved those references into the appropriate versions and expanded the test so it checks all three cases.

**Why:** The player should be able to lose a case because of a genuine weakness in the evidence or advocacy. A missing or incorrectly referenced piece of game data should not decide the result.

### 7. Interface, artwork and testing tools

#### What the brief requested

I implemented the following interface changes.

- Hover explanations for interview actions.
- Hover explanations for detective abilities such as Sharp Eye.
- Separate interview-ending assessments.
- Nora's updated portraits.
- A general system for retrieving version-specific pictures, with a common picture available when a version-specific one is missing.
- Test-tool access to all three versions.
- Removal of the dedicated Nora interview shortcuts from the normal test menu.

I expanded the ready-made trial files from ten to twelve. The additional two files provide Manny prosecutions with and without a confession.

I added a second page to the trial selection screen to accommodate the additional files.

I updated the computer investigation player, the case-walking tools, the trial-walking tools, evidence checks and other automated tests to cover the third version.

I also updated the artwork listing tool, the art descriptions, the voice guide's review notes and the export configuration.

#### What I decided myself

I added regression tests for several things I considered especially vulnerable to future changes.

- The availability of the bakery van before and after Saturday.
- The distinction between matching torn tape and identifying a fingerprint.
- Nora's patrol request surviving a saved game.
- The appropriate cost of arranging patrol.
- Manny's two different defenses.
- The effect of the patrol promise on Nora in court.
- The defense disclosing only the relevant information the jury has not already heard.

I ensured that the game export includes the separate interview files and excludes temporary export material.

### 8. What I invented

The Manny plan supplied the central facts of the crime. I filled in details that were needed to turn those facts into playable evidence and conversations.

My additions included:

- Palmetto Bakery as the bakery's name.
- Details of the garage work order and yellow carbon copy.
- The appearance and arrangement of the garage and apartment.
- The positioning of their searchable objects.
- Details of the gate-key register and repair paperwork.
- The replacement lamp's $11 invoice.
- The receipts accompanying the money in the toolbox.
- Various details of people's work, habits, families and surroundings.
- Specific dialogue choices and reactions.
- Sgt. Varney's explanation of who would provide the patrol car.
- The follow-up pad.
- The precise patrol cost and courtroom composure penalty.
- Numerical evidence strengths, relationships and other balance decisions needed by the existing game systems.

There are also seven decisions supplied by the brief that the owner had not yet confirmed. I implemented them as requested.

1. The bakery van.
2. The threat in all three versions.
3. Leaving out the nickname Chino.
4. Displaying the informant as Ocampo.
5. The broken candy case and the $36 payment.
6. The question “don't you lock that?”
7. Nora's request for a car at closing.

Those seven decisions came from the supplied plan and brief. I would keep them separate from my own inventions when reviewing the story.

---

### How the dialogue was made

This is the part of the process where I think the distinction between what I accomplished and what the brief originally envisioned matters most.

**I used a combination of individually composed dialogue, structured batches of writing, programmatic insertion, reusable templates and selective rewriting of existing conversations.**

I did not rewrite every existing line individually. I also did not conduct the complete independent voice-comparison exercise described in the brief.

#### Step 1. I read the supplied material

The starting material included:

- `00-build-brief.md`
- `Starlite version 1 Manny Delgado.md`
- `Why the dialogue reads clipped.md`
- `Starlite Geminis notes and the third version.md`
- `Dade 84 next build list.md`
- `Dade 84 character bible.md`
- `Starlite dialogue review.md`
- `metro-dade-radio-codes.md`
- `docs/voices.md`
- The existing investigation, pretrial and courtroom documentation.
- The existing interview files and prosecution dialogue.
- The supplied playtest screenshots.

The character bible took precedence where the supplied material differed.

The existing voice guide was particularly important. It already contained descriptions of speech patterns, suggested influences, character backgrounds and sample lines.

I worked from that guide and the supplied writing material. I did not independently obtain interviews, recordings, oral histories, books or film transcripts. The session had no network access, and the instructions expressly directed me to use the existing guide.

Consequently, when the voice guide referred to a character in a film or a person interviewed in an oral history, I was working from the guide's description of that person's speech.

I did not personally verify the original source speech.

#### Step 2. I studied how a conversation works inside the game

The game's dialogue is stored in structured text files. An interview is considerably more complicated than a single conversation written from beginning to end.

For example, one subject might need:

- A question from Cruz.
- A different question from Price.
- An initial answer.
- A different answer when pressed.
- A description of something the person does.
- An opportunity for the player to reply.
- A response to each available reply.
- A different answer if the witness was threatened.
- A contradiction that can be challenged with evidence.
- A statement that is added to the Case File.
- A version-specific answer.

I examined how existing interviews handled these possibilities, particularly how questions, replies, evidence and contradictions were connected.

This was necessary because an apparently harmless improvement to an answer can inadvertently reveal information the player was supposed to discover later.

#### Step 3. I used existing voices as working instructions

I treated the voice guide as a set of writing directions for each person.

The principal distinctions I aimed for were:

| Character | Approach I used |
|---|---|
| Nora | Explains herself at length, remembers an additional detail, corrects herself and worries about what people will think. |
| Denny | Can talk extensively about his work. Becomes considerably less forthcoming about himself. |
| Dutton | Friendly, practiced and persuasive. Supplies explanations that can sound rehearsed. |
| Skip | Thinks and talks through music, records and radio. Can become defensive about seemingly ordinary questions. |
| Tina | Tells stories through other people, telephone calls, family reactions and small social details. |
| Manny | Helpful and eager to please. Explains mechanical things readily and becomes evasive over dates or personal responsibility. |
| Artie | Talks while working, interrupts himself and keeps attending to other people. His stopping work becomes significant. |
| Cruz | Fuller questions that begin with the person and leave room for an answer. |
| Price | Shorter questions that often begin with the object or fact being investigated. |
| Vega | More conversational, with an interest in personal and neighborhood connections. |
| Bell | Precise wording, with particular attention to what was said and when. |
| Salas | Short questions that establish one fact at a time. |
| Cole | Gives witnesses room and asks for explanations of difficult or technical subjects. |
| Blake | More deliberate phrasing that builds toward a particular point. |

I tried to give characters different reasons for talking.

A mechanic might explain a problem in a vehicle. A woman running a rink might start talking about the people she has to pay. A disc jockey might remember the point in a record where he heard bad news.

That was more useful to me than assigning a different catchphrase to every character.

I did not achieve that distinction equally well throughout the material.

#### Step 4. I wrote and inserted dialogue in batches

Most of the actual editing was performed through temporary Python scripts.

The main working script was:

`export/work.py`

I repeatedly replaced its contents with the next editing operation. I ran it using the supplied Python installation.

The script contained reusable operations for:

- Reading the existing dialogue data.
- Finding a particular subject or exchange.
- Replacing a line.
- Adding new exchanges.
- Adding replies and conditions.
- Creating or changing evidence records.
- Writing the resulting data back into the game.

I also used temporary dialogue-building functions to turn compact blocks of text into the individual lines required by the game's conversation system.

For example, I could supply a block containing the subject, the information it should reveal, Cruz's question, Price's question and the witness's response. The helper would put each part into the correct place in the interview file.

Other batches used tables of questions and answers separated by a character such as `|`. Python divided each row into its component parts and assigned those parts to the correct courtroom questions, answers, follow-ups and closing arguments.

I composed the contents of those tables as part of the writing process.

The distinction is significant. A script inserting 30 individually composed answers is different from a script producing 30 answers by substituting a person's name into one sentence. I used both approaches.

The surviving copy of `export/work.py` contains the final documentation-writing operation and the common editing functions. Earlier versions were overwritten as I proceeded. There is no complete historical collection of every temporary writing script.

For that reason, I cannot honestly provide an exact line-by-line count of everything written individually versus everything produced by a template.

The script names mentioned in the original Claude build brief, including `apply.py`, `make_m.py` and `m4.py`, were not available here. I did not use them.

#### Step 5. I created the new conversations

Manny and Artie were built as new interview files, with additional material specific to the third version.

Raúl and Ida were also given separate conversation files.

I have now counted the actual dialogue entries in those four new base files.

| Interview | Detective questions | Spoken answers | Narration entries | Total |
|---|---:|---:|---:|---:|
| Manny | 172 | 136 | 4 | 312 |
| Artie | 70 | 62 | 3 | 135 |
| Raúl | 10 | 9 | 0 | 19 |
| Ida | 10 | 9 | 0 | 19 |
| **Total** | **262** | **216** | **7** | **485** |

These figures count stored dialogue entries, including alternative questions for the detectives and conditional responses. A player will not encounter every one of these entries in a single interview.

Additional responses are stored in the version-specific case files. When I included the Manny-specific additions in my earlier count, Manny had approximately 151 spoken responses and Artie had 64.

For comparison, Skip's base interview has 203 spoken responses.

Manny therefore has a substantial interview, although it remains smaller than Skip's. Artie's interview is substantially larger than Whitaker's and smaller than Tina's, as requested.

The questions and answers were predominantly composed in batches specifically for these characters. Some structures were reused, particularly the organization of phone interviews and less important follow-up questions.

Raúl and Ida are the clearest examples of that reuse.

#### Step 6. I revised existing interviews selectively

I added material concerning Manny and the new evidence to the existing interviews. I also revised selected opening answers, story passages, reactions and follow-ups to make the established characters sound more natural.

However, checking the actual files against pass 1 shows that the scope of this rewriting was considerably smaller than a complete rewrite.

I compared the stored spoken lines, questions and narration in the existing 18 interview files, accounting for lines that remained identical despite changes in file formatting.

| Existing interview material | New or changed entries | Entries retained verbatim |
|---|---:|---:|
| Witness answers | 125 | 1,778 |
| Detective questions | 83 | 2,637 |
| Narration | 8 | 99 |
| **Total** | **216** | **4,514** |

This comparison counts occurrences of identical text. It does not establish that every retained line remained in exactly the same conversational position.

It does establish that **most of the previously written interview dialogue was retained**.

Some individual examples make this clearer.

| Existing file | Total stored dialogue entries in pass 2 | New or changed entries |
|---|---:|---:|
| Nora | 949 | 112 |
| Denny | 873 | 18 |
| Dutton | 724 | 18 |
| Skip | 487 | 16 |
| Tina | 429 | 17 |
| Lloyd Gaines | 54 | 2 |

The three case files containing shared and version-specific investigation material have approximately another 144 new or changed question, answer and narration entries relative to pass 1.

Those counts are separate from the new interview files, the interview-ending assessments, squad-room scenes, radio reports and courtroom dialogue.

**My assessment:** I completed a substantial expansion of the case and a targeted dialogue revision. The requested comprehensive rewrite of every existing interview remains unfinished.

#### Step 7. I wrote the ancillary conversations and summaries

I worked on the conversations surrounding the investigation as well as the direct interviews.

This included the squad, the radio, the telephone witnesses, informants, the detective's fallback questions and their assessments of an interview.

Some of the first versions of the interview-ending assessments were heavily templated.

For instance, I initially had structures along the lines of:

> “I've worn Denny out.”

> “I've worn Skip out.”

> “I've worn Artie out.”

The computer could fill in the correct name and subject, but the resulting assessments were too interchangeable.

I returned to this material near the end of the pass.

I wrote a structured batch of **160 replacement assessments**, covering 20 people, four detectives and two adverse outcomes. Nora and Manny already had separate material.

The script then assigned the individually supplied assessments to the appropriate character and detective.

Here are examples from the finished writing.

**Cruz after wearing Denny out**

> “The boy's afraid of something and I went right on asking until he shut down.”

**Price after wearing Denny out**

> “Rusk is done. Give him air.”

**Cruz after wearing Artie out**

> “He was trying to keep this place going and answer me at the same time. I lost him.”

**Bell after Artie requests counsel**

> “Reyes asked for an attorney. I closed my book.”

This is one area where I identified a weakness in my own earlier work and made a second writing pass to correct it.

There is still a degree of repetition in the lawyer-request assessments. The event itself has a limited number of ways to describe it, and some of the final wording remains fairly mechanical.

#### Step 8. I constructed and revised the courtroom dialogue

For Manny's trial, I initially used structured data and repeated sentence patterns to establish courtroom coverage.

That made it possible to connect the evidence and statements to the trial mechanics relatively quickly.

It also produced some weak writing.

For example, my early working version used questions such as:

> “What do you recall about getting home?”

And follow-ups such as:

> “Is that what you told the detectives?”

Another early repeated structure for exhibits was:

> “What did you find when you examined [object]?”

The corresponding laboratory witnesses could repeatedly answer:

> “I repeated the examination and checked it against the photographs taken on receipt.”

These examples are from intermediate versions I produced during this session. They should be distinguished from the pass 1-to-pass 2 examples below.

During my review, I rewrote 14 sets of Manny testimony. Each set included seven separately supplied pieces of courtroom writing.

- An initial question.
- Manny's answer.
- A follow-up question.
- His firmer answer.
- A closing argument.
- A question for the detective.
- The detective's version of the answer.

That batch supplied approximately **98 individual courtroom text entries**.

I also rewrote nine sets of police and laboratory exhibit questions, contributing approximately **72 additional text entries**, followed by further adjustments to the laboratory evidence specific to Manny's case.

For example, here is how the finished case handles Manny's account of his arrival home.

**Manny questioned directly**

> “Where did you say you spent the rest of that evening?”

> “I told them I was in by ten. I remember saying ten because they asked me twice and I thought I'd better be sure.”

**The detective questioned about the same statement**

> “What time did he give you?”

> “Ten at the latest. He said he stayed in after that.”

The information agrees, but the speakers have different reasons for remembering it and different ways of expressing it.

The existing prosecution dialogue also received selective changes. The comparison with pass 1 shows how much was retained.

| Shared courtroom material | Pass 2 entries | Unchanged from pass 1 |
|---|---:|---:|
| Witnesses giving their own accounts | 138 | 107 |
| Detectives reporting statements | 62 | 53 |
| Objects and exhibits | 127 | 117 |

An entry here can contain several spoken lines.

The Skip-specific courtroom file was retained almost entirely in these categories. Its 14 witness-account entries include 13 unchanged entries. All ten of its existing detective-report entries and all 18 exhibit entries were retained.

This further confirms that the older trials did not receive the complete voice rewrite requested in the original brief.

#### Step 9. I checked the lengths and conversational patterns

I measured the lengths of the available spoken responses.

Some figures from the completed interview files and Manny additions are:

| Character | Approximate average words per response | Longest response |
|---|---:|---:|
| Nora | 24 | 55 |
| Manny | 18 | 46 |
| Artie | 18 | 37 |
| Pruitt | 16 | 49 |
| Carol | 15 | 31 |
| Skip | 13 | 41 |
| Tina | 13 | 49 |
| Dutton | 13 | 48 |
| Denny | 12 | 54 |
| Moss | 11 | 25 |

These measurements helped establish whether the available material allowed for substantial variation in answer length.

Denny, for example, can have a much shorter average than Nora and still have a long answer when discussing a subject he knows well.

I also changed the automated conversation test.

The earlier test expected a question back in at least 30 percent of a person's exchanges. That encouraged every character to develop the same conversational habit.

I replaced it with different minimum amounts for different speakers, together with a requirement that every interview provide an opportunity for the player to answer.

The current expectations include six questions back for Nora, five for Manny and Dutton, four for Tina and Skip, three for Denny and two for Artie. Some of the smaller witnesses require only one.

These are implementation choices. The counts are not scientifically established measurements of how those individuals would speak.

#### Step 10. I ran automated checks on the writing

The automated checks are principally in `tests/test_dialogue.gd`, with additional courtroom checks in `tests/test_prosecution.gd`.

The following checks were useful.

| Check | What it can catch | What it cannot establish |
|---|---|---|
| Period vocabulary | Certain specified modern expressions and incorrect terminology. | Whether every expression would actually have sounded natural in Miami in 1983. |
| Repeated interview lines | Exact duplication of longer answers across speakers. | Near-duplicates, repeated sentence structures or the same joke expressed differently. |
| Questions and replies | Interviews that lack opportunities for two-way conversation. | Whether a question is interesting or whether the player's choices feel meaningful. |
| Interview versus testimony | Certain identical longer quotations reused in both places. | Whether testimony sounds like the same person in a different setting. |
| Squad conversations | Missing speakers, some repeated material, length problems and inappropriate combinations. | Whether the scene has personality or dramatic value. |
| Courtroom coverage | Missing questions, answers, follow-ups and closing material for playable subjects. | Whether the available material is engaging or persuasive. |
| Evidence references | Certain references to evidence that does not exist in the current version. | Every possible factual contradiction or premature disclosure. |
| Scripted play | Broken conversation routes, game-state errors and some consequences that fail to carry forward. | How confused, intrigued or emotionally involved a human player will be. |

I extended the dialogue checks to cover all 22 interview files and the third case version.

However, the automated repetition checks do not examine every form of writing equally. Some generated fallback questions, shorter responses and version-specific text receive less scrutiny than ordinary interview answers.

Passing these tests is useful evidence that the dialogue works inside the game. It does not establish that it is good dialogue.

#### Step 11. I reviewed samples by ear in the sense of reading their rhythm

I sampled writing with speaker names concealed and compared it with the patterns in the existing guide.

I also followed a complete Price conversation in sequence, including a selected reply concerning the couch.

I read that conversation silently.

I did not literally perform it aloud. I did not finish the proposed comparison of ten to fifteen lines from every single speaker across interviews, ancillary conversations and court.

I recorded those limitations in `docs/voices.md`.

### Actual dialogue examples from before and after

The examples below come from the actual pass 1 and pass 2 versions of the interview files. I checked the stored text against Git.

#### Denny Rusk

**Before**

> Mrs. Pell told me, Thursday, when I got in. I wasn't here.

**After**

> Mrs. Pell told me when I got in Thursday. She was sitting down and I had to come all the way around the desk because she was talking so low. I wasn't here when it happened.

**Why I changed it:** Denny remembers where he was standing, what Nora was doing and why he had to move closer. His denial comes after that recollection. It gives him an opportunity to sound like someone remembering an uncomfortable encounter.

#### Cal Dutton

**Before**

> It was on the radio. Poor Nora. I had to pull over.

**After**

> I got the radio going in the van, same as I always do because there's a rattle I can't find, and they come on with this thing about Nora. I had to pull over, I was that upset.

**Why I changed it:** Dutton supplies a small unnecessary detail about his van. I wanted him to sound practiced at making an account seem ordinary and believable.

The owner should decide whether “I was that upset” makes his performance too obvious.

#### Skip Lanier

**Before**

> My cousin's wife had the radio on. "Bird Road roller rink." I thought, that's my rink.

**After**

> I'm having breakfast and here comes the local news, right over the last eight bars of the record, and I hear Bird Road roller rink. And you know what went through my head? That's my rink. I still call it that.

**Why I changed it:** Skip notices where the news interrupts a record. That makes his work and his attachment to the rink part of the way he tells the story.

There is also a small continuity consideration here. The rewritten answer drops the original reference to his cousin's wife having the radio on. That is the sort of detail a final factual review should check.

#### Skip confronted with the call log

**Before**

> Every night. Huh.

**After**

> Every night. You got a law now about calling a radio station?

**Why I changed it:** This was one of the specific Gemini corrections. Skip now objects to the implication behind the question.

#### Tina Moreau

**Before**

> Mrs. Pell called my house, Thursday. She never calls. She said, "Don't come in the back." That was all, and I thought, what'd I do?

**After**

> So Thursday the phone rings and it's Mrs. Pell, and she never calls the house because she knows my mother has to get up early, and all she says is don't come in the back. And I'm standing there in my slip thinking, God, what did I do?

**Why I changed it:** Tina locates the event in her home, remembers her mother's habits and immediately worries that she has done something wrong. The sentences run into one another in a way that suits her.

#### Lloyd Gaines, the bus driver

**Before**

> The bird lady? That was back in October. That's a parrot. He told me my own route.

**After**

> Now that lady was riding with me in October. Had a parrot under there. That bird told me my own route.

**Why I changed it:** The original pronoun was ambiguous. Naming the bird also makes the recollection sound more like a story Lloyd has told before.

### Dialogue quality the owner should review

There are several areas where I would particularly value a human reading.

#### 1. Repeated fallback questions

Some of the individual answers have character, but the questions leading into them can still sound mechanical.

For example, Price's fallback questions include:

> Nora Pell. Know them?

> Denny Rusk. Know them?

> Marcy Dutton. Know them?

I checked the current case data. There are 48 Price-specific fallback Ask entries. Twenty-two use the ending “Know them?” and eleven use “What about it?”

That is a clear example of template-generated dialogue surviving in the finished build.

It distinguishes Price from Cruz to a degree, but Price is capable of greater variety than this.

#### 2. The telephone witnesses

Raúl and Ida have different occupations and personal circumstances, but their interviews were built using similar structures.

Examples include:

| Raúl | Ida |
|---|---|
| “Can you send a car to my house?” | “Can you send a car to the store?” |
| “You got the spelling of Raúl?” | “You got the spelling of Fine?” |
| “How sure are you of that?” | “How sure are you of that?” |
| “Sure of the date?” | “Sure of the date?” |

These conversations are playable and provide the necessary evidence. They would benefit from more individual construction.

#### 3. The older witnesses

Denny, Dutton, Skip and Tina have some substantially improved passages. Many of their existing answers remain exactly as they were.

The same applies to the smaller witnesses, sometimes to an even greater degree.

The owner may hear a character give a natural, substantial answer and then return immediately to the older pattern of very short replies.

That inconsistency is a consequence of the selective rewriting process.

#### 4. Courtroom language

I made a second pass over Manny's testimony and the new exhibits after recognizing that my initial courtroom material relied too much on repeated questions.

The older prosecutions still include a great deal of their previous wording.

I would particularly review:

- How often a prosecutor asks essentially the same question.
- How readily a detective sounds interchangeable with another detective.
- Whether a witness who was distinctive during an interview retains that personality in court.
- Whether the defense is asking short, purposeful questions or simply delivering information to the player.
- Whether witnesses explain evidence that they could realistically understand.

#### 5. The quantity of dialogue compared with the experience of playing

A large number of stored lines can be misleading.

Many are alternative detective questions, reactions to unusual actions or branches that a particular player will never reach.

A character with 200 available responses might still feel repetitive during the fifteen responses that a player actually encounters.

This is why I would treat the current line counts and automated dialogue checks as useful development information rather than a verdict on the quality of the writing.

---

### How I tested and played the game

I used Godot 4.7.2, the existing automated tests and the game's computer players.

I ran investigations with different approaches, including careful investigation, collecting everything, collecting nothing and intimidation.

I followed those investigations into court.

In one set of 48 complete scripted cases using Cruz and Price, the results were:

| Investigation style | Manny version | Dutton version | Skip version |
|---|---:|---:|---:|
| Careful | 4/4 correct arrests | 4/4 | 4/4 |
| Mark everything | 4/4 | 4/4 | 4/4 |
| Mark nothing | 0/4 | 2/4 | 0/4 |
| Intimidate | 4/4 | 1/4 | 0/4 |

I also ran a separate comparison using all six combinations of the four detectives.

With one seed for each pair, careful investigation produced the correct arrest in six Manny cases, six Skip cases and four Dutton cases. The other two Dutton investigations ended without an arrest.

These are small samples of scripted play. I also adjusted the computer investigator's priorities during development, including which leads it pursued when it discovered particular laboratory results.

The improved performance therefore reflects changes to the computer player's decision-making as well as the game itself.

#### Two important remaining balance concerns

**Collecting everything is still extremely effective.**

The rush laboratory advantage from pass 1 gives a player a reason to be selective. The scripted investigator was nevertheless able to succeed consistently by marking everything in the comparison above.

That suggests the game could still reward indiscriminate evidence collection more than intended.

**An innocent person can be convicted quite readily.**

The computer investigator made ten incorrect arrests in the twelve runs where it collected nothing. All ten resulted in convictions when the prosecution was played effectively.

The possibility of convicting the wrong person is appropriate for the game. The frequency with which it happened in that sample deserves examination.

I did not change the court rules to guarantee that an innocent defendant would be acquitted.

#### Automated tests

The complete suite contained 218 tests after my additions.

The full run produced one failure. It concerned references in the defense data to evidence belonging to another case version.

I fixed the references, expanded the check to cover all three versions and reran it successfully.

Later targeted runs produced:

- 19 tests, zero failures.
- 5 tests, zero failures.

I did not rerun the entire 218-test suite after every subsequent writing adjustment. The original brief specifically requested one complete run followed by focused testing.

#### Visual and interactive testing

I ran automated screen walks through the investigation and prosecution interfaces.

I also used temporary Godot scripts in the export folder. These included:

- `probe.gd` for investigation-to-verdict comparisons.
- `mwindow.gd` for rendered interface checks.
- `verify.gd` for replaying completed cases using the exported game pack.
- `pwindow.gd` for checking the rendered interface from that pack.

These were testing scripts. They did not write the game's dialogue.

I used a rendered Godot window to click the work ticket, examine and mark it, contact Varney from the desk and inspect Nora's courtroom appearance at all three text sizes.

I checked screenshots of the rendered interfaces.

I then verified six complete case replays from the exported pack, including both approaches to Manny's defense.

The results included an armed conviction for Manny and a lesser conviction following the alternative gun defense.

I also verified that the HTML file contains the exact exported Godot game pack.

### What I could not complete or verify

**Browser play:** Chrome and Edge both failed during graphics startup in the available environment. I attempted software rendering as well. I could not complete the requested browser playthrough from new game to verdict or verify a clean browser console.

**Human playtesting:** My playtesting was scripted, including actual button clicks in a rendered Godot window. I did not play the whole game as an unaided human detective discovering the answers for the first time.

**Audio:** I did not assess the game by listening to it.

**Dialogue:** The exhaustive rewrite, complete per-character comparison, full blind review and literal reading aloud were unfinished.

**Historical speech research:** I relied on the supplied voice guide. I did not independently research or verify its source examples.

**Artwork:** I used the supplied replacement Nora pictures. I did not create finished illustrations for the new characters and locations.

Remaining gray or provisional artwork includes:

- Manny Delgado.
- Artie Reyes.
- Hilda Cabrera.
- Sgt. Varney.
- Raúl and Ida.
- Several other witnesses and jurors.
- Reyes Auto & Tire.
- Manny's apartment.
- The finished work-ticket photograph.
- The bakery van before and after repair.
- The birthday photograph without tape.
- Various other object photographs, silhouettes and comic panels.

The game also continued to report certificate-store and shutdown warnings in the development environment.

### My assessment of Pass 2

I consider the **playable third investigation and prosecution** the strongest accomplishment of this pass.

Manny can be investigated through physical evidence, timing, money, personal relationships, witness testimony and contradictions. The player can pursue the wrong person, overlook the significance of the van, mishandle Nora, obtain a confession or take a circumstantial case into court.

The additions also give the original two investigations more opportunities for misdirection and follow-up.

The largest unfinished area is the **comprehensive dialogue rewrite**.

The new material contains individually written passages that I think substantially improve the characterization. It also contains repeated structures, mechanically generated fallback questions and a considerable amount of inherited dialogue that I did not revise.

If the owner considers the approved Nora conversation the standard for the entire game, I would not claim that every character has reached that standard.

The delivered pass establishes the playable case, its evidence and its consequences. A further dedicated editorial pass would be needed to bring the writing throughout all three versions to a consistent standard.