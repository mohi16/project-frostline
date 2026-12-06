# Playtests: scripts and checklists

Two playtests use this file: **QOL-G** (the current build, before the Immersion update: is it understandable and enjoyable for a new player?) and the **Phase 7 gate** (passed 2026-12-06; kept for reference and re-runs).

# QOL-G: independent playtest of the current build

Goal: check that the problems from playtest 1 (docs/FEEDBACK_REGISTER.md, FB-01 to FB-18) are gone for a new player, and record a baseline that the Immersion update's playtest (Phase 13G) asks again and compares against. QOL Update 1 passes only when every FB row is resolved or explicitly accepted as a remaining limitation (with the reason, in the register).

The build now has more than the 15-minute slice playtest 1 saw: rescuing survivors, settlers working as lumberjack and fisher, fishing by hand at the frozen lake, the two-column storage panel, objectives with quantities, contextual tips, and saving/loading from the Esc menu. The session runs about 25 minutes so a tester can reach the first worker and the fishing station.

## Who

- At least **one new tester** who has never seen the game, plus the **original playtest-1 tester** in a separate session (to compare with their earlier feedback). More new testers are better.
- One facilitator. **Do not explain gameplay**, not even the controls, unless the tester is completely stuck (more than 2 minutes with no progress); note every time you help and what you said.

## Setup

1. Pull `main` and run the game from Godot 4.7.2 (F5), Mobile renderer (the project setting).
2. Fresh game (no autosave loaded), window 1280x800 or larger. Try one session at 1920x1080 if you can.
3. Debug overlay (F3) off; no debug keys.
4. Keyboard or gamepad, the tester's choice. Note which.
5. Start a timer when the game window appears. Say only: *"Please play as you would at home and think out loud. I can't help, I'm taking notes on the game, not on you. About 25 minutes."*

For the facilitator only, **never tell the tester**:

| Input | Keyboard | Gamepad |
|---|---|---|
| Use the tool (chop, mine, fish) | Left mouse / Space | RT |
| Interact with the highlighted target (hold: deliver, storage, take; press: rescue, inspect) | E | A |
| Backpack and settlers | Tab | Y |
| Heat overlay and details | H | |
| Show where the objective is | O | d-pad up |
| Close a tip | X | X |
| Game menu (save, load, quit) | Esc | |
| Cancel (hold) | C | |

Expected order and the scripted player's times (humans are about 1.3-1.5x slower): campfire, warm shelter (90 s), first cache (159 s), relays and outposts, first survivor rescued (241 s), lumber camp with the first worker (329 s), Cold Surge warning at 7:00, surge 10:00-13:00, then the fishing station opens, geothermal (about 14:25).

## Record during the session (mm:ss)

Write what the tester **says**, in their words, as often as you can. A time without a quote is half a record.

**Milestones** (time, and whether help was given):

| Milestone | Time | Notes |
|---|---|---|
| First resource gathered | | |
| Campfire finished | | |
| First wood put into storage for the fire (did the fuel tip lead there?) | | |
| A fire went out (when, did they notice, what did they do) | | |
| Shelter finished / first time standing in it warm | | |
| First storage panel opened on purpose | | |
| First cache found / emptied | | |
| First survivor rescued (or first refusal: no bed / no food) | | |
| Lumber camp finished / first worker working | | |
| Cold Surge warning: what they did in the next 60 s (quote) | | |
| Surge losses: frozen buildings, lost zones, deaths | | |
| Fishing: first fish by hand / fishing station finished | | |
| First save from the Esc menu (on their own, or never) | | |
| Geothermal opened / finished | | |

**Where they got stuck** (time, what they tried, what the game said, how long until they moved on, help given):

| Time | Stuck on | What they tried / said | Resolved after | Help? |
|---|---|---|---|---|
| | | | | |

**Also note:** accidental transfers (delivered, stored or taken without meaning to); E pressed with nothing happening or a refusal they did not understand; stretches over ~60 s idle or lost (did they use O or the edge arrow?); each tip that appeared (read / followed / closed with X / not noticed); full backpack or unwanted items (did they find drop on Tab, or the storage panel's "Take what open plots need"); text they could not read, overlapping or cut-off text; sounds repeating for no reason; settlers or survivors moving strangely; bugs and visual glitches (time and screenshot); moments of visible enjoyment (time and what triggered it).

**Asked during play:**

- Pointing at two finished buildings (lumber camp, storage expansion, fishing station if built): *"What is that?"*
- Once a settler works: *"What is that person doing?"* Did they open the settlers list (Tab)?
- At 3 random moments: *"What are you trying to do right now, and what do you need for it?"*

## Questions after the session

Ask in this order. Do not lead; write the answer in their words. Each question names what it checks; the same nine are asked again after the Immersion update (13G) and compared.

1. **Storage:** *"What does the storage depot do? Where do the fires and the settlers get what they use?"*
2. **Fuel:** *"What keeps the fires burning? What happens when it runs out?"*
3. **Buildings:** (show screenshots or point in game, labels out of view) *"What is each of these buildings?"* Count how many they name correctly.
4. **Objectives:** *"How did you know what to do next? Was it ever unclear?"*
5. **Gathering:** *"How did chopping, mining and fishing feel? Fun, fine, or a chore?"*
6. **UI:** *"Was anything on screen confusing or hard to use? Too much text?"* Then: *"How did you find the storage and backpack screens?"*
7. **Cold Surge:** *"How did you feel when the Cold Surge warning came, and during it?"*
8. **Atmosphere:** *"How would you describe the look and feel of the game to a friend?"*
9. **Voluntary play:** *"On a scale of 1-5, how much did you want to keep playing when I said stop?"* Then, without prompting: did they keep playing after "stop", or ask to?

Then: *"What was the hardest thing to understand?"* and *"Anything you expected to be able to do but couldn't?"*

For the **original tester**, also: *"Last time you said: too much text, storage unclear, backpack small, fuel unclear, accidental delivery, a repeating sound, survivors moving weird, the cache not working, carrying food was hard, buildings looked the same, no plan. Which of these are better, the same, or worse?"* Write down each one.

## Results template (one per tester)

```
Tester #:          Date:          Input: keyboard / gamepad      Window size:
New tester / original tester      Plays: survival-builder / casual / rarely
Help given (time, what was said):

Milestones (mm:ss): first resource / campfire / first wood stored / fire out / shelter warm /
  storage panel / first cache / first survivor / first worker / surge warning reaction (quote) /
  surge losses / first fish / fishing station / first save / geothermal

Stuck (time, what, tried, resolved after, help):
Accidental transfers:
Failed / rejected interactions:
Idle or lost > 60 s (used O / arrow?):
Tips (read / followed / dismissed / not noticed):
Inventory problems:
Readability / overlap / clipping:
Enjoyment moments (time, trigger, quote):
Bugs and visual glitches:

During play: buildings named (x of y) / worker task understood / next objective (3 asks, quotes)

Q1 storage:            Q2 fuel:              Q3 buildings named (x of y):
Q4 objectives:         Q5 gathering:         Q6 UI:
Q7 Cold Surge:         Q8 atmosphere:        Q9 keep playing (1-5), kept playing after stop:
Hardest:               Missing:
Original tester, per playtest-1 complaint (better / same / worse):
Best quote:
```

## Passing QOL-G

- No accidental transfers and no endless sounds.
- The tester understands storage and fuel within the session without help (Q1, Q2 correct; record when).
- At every "what are you trying to do" ask, they name the goal and roughly what is missing.
- They name at least two finished buildings and say what a working settler is doing.
- No text clipped or overlapping; the tester does not report too much text.
- The original tester rates each playtest-1 complaint better, or it is listed as an accepted limitation in the register.
- No blocking bug.

Q5, Q7, Q8 and Q9 do not pass or fail QOL-G: they are the baseline the Immersion update must beat. Update docs/FEEDBACK_REGISTER.md afterwards: each FB row verified, reopened, or accepted with its reason; new problems get new rows (FB-19 onward). Record milestone medians, every Q answer and the verdict in DEVELOPMENT_LOG.md.

# Phase 7 gate: script and checklist

The Phase 7 gate (spec section 18): the manual-only slice, from a new game through the end of the first Cold Surge (about 13 minutes), must be **fun**. It is not expected to stay fun forever without automation; that is Phase 8's job. Do not start Phase 8 until this gate passes. If it fails, fix the core loop instead of adding content.

Automated checks (balance, pacing, invariants) already pass. They cannot answer whether it is fun. Only people can.

## Who and how many

- At least **5 playtesters**, ideally 8. Mix: 2-3 who play survival/builder games, 2-3 casual players, at least 1 who rarely plays games.
- Nobody who has seen the game or this project before.
- One facilitator per session. The facilitator watches and takes notes and **does not help** unless the tester is stuck for more than 2 minutes (note it if so).

## Setup (facilitator, before each session)

1. Pull `main`, open the project in Godot 4.7.2 and run it (F5). Debug build: F3 shows the developer overlay; keep it **off** for testers.
2. Sound on, headphones or speakers at a normal level. 1280x800 or larger window.
3. Keyboard or gamepad, the tester's choice. Note which.
4. Start a timer when the game window appears. Do not explain anything about the game.
5. Say only: *"Please play as you would at home. Think out loud if you can. I can't help you, but I'm taking notes on the game, not on you. Play until I say stop, about 15 minutes."*

## Session script (about 15 minutes of play)

| Time | What should happen | Facilitator watches for |
|---|---|---|
| 0:00 | Spawn by the stove, goal text at top left | Do they read the goal? Do they move within 10 s? |
| 0:00-1:00 | Gather wood, build the campfire | First resource time, first construction time, confusion about automatic actions |
| 1:00-3:00 | Fuel the fire, build the shelter | Do they notice the campfire needs stored wood? Do they find the warm area? |
| 3:00-7:00 | Relays, outposts, storage expansion, first buried cache revealed by thaw | Reaction to the first thaw and cache. Do they go back for it? |
| 7:00 | Cold Surge warning and countdown | What do they do in the next 30 s? Build reserve fires? Stock wood? Ignore it? |
| 10:00-13:00 | Cold Surge | Do they stay near heat? Do they understand what is being lost (red rings, FROZEN)? Any death? |
| 13:00-15:00 | Recovery report, geothermal opens | Do they read the report? Do they understand the ground thaws back? Do they go for geothermal? |
| 15:00 | Stop | |

Shortcut for a facilitator's own retests only (never with testers): F9 jumps to the warning, F10 to the surge.

## Record during the session

Write times as mm:ss from the timer.

- [ ] First resource gathered
- [ ] Campfire finished (first construction)
- [ ] Campfire lit (stored wood) / first time the fire went out
- [ ] Shelter finished, and first time the tester stood in it while warm
- [ ] First buried cache revealed / collected
- [ ] What the tester did in the first 60 s after the warning (quote them)
- [ ] Reserve campfires built before the surge (yes/no, when)
- [ ] Wood in storage when the surge hit (read from the HUD)
- [ ] During the surge: buildings frozen, zones lost (red rings), deaths
- [ ] After the surge: did they read the report? Recovery noticed?
- [ ] Geothermal opened / started / finished
- [ ] Every moment of confusion (time + what they said or did)
- [ ] Every moment of visible enjoyment (time + what triggered it)
- [ ] Any stretch longer than ~60 s with nothing interesting happening (time + what they were doing)
- [ ] Bugs, visual glitches, unreadable text (time + screenshot if possible)

## Questions after the session

Ask in this order. Do not lead. Write down the answer in their words.

The four gate questions (spec section 18):

1. *"What was the orange/brown ground around your camp, and why did it grow or shrink?"* (Did they understand the frost line without being told?)
2. *"How did it feel when new ground thawed?"* Follow-up only if they mention the caches or the road: *"Did that change what you did next?"* (Was thawing rewarding?)
3. *"What did you do when the Cold Surge warning appeared, and why?"* (Did the warning cause them to prepare?)
4. *"Was there any part where you were bored or waiting?"* (Was any stretch boring?)

Then:

5. *"What was the hardest thing to understand?"*
6. *"On a scale of 1-5, how much did you want to keep playing when I said stop?"*
7. *"Anything you expected to be able to do but couldn't?"*

## Results template (one per tester)

```
Tester #:            Date:            Input: keyboard / gamepad
Experience: survival-builder / casual / rarely plays
First resource:      Campfire:        Shelter warm:        First cache:
Warning reaction (quote):
Reserve fires before surge: yes/no (time)   Wood stored at surge:
Surge losses (frozen / zones / deaths):
Recovery understood: yes/no      Geothermal: opened / started / finished
Q1 frost line:
Q2 thawing:
Q3 warning:
Q4 boring parts:
Q5 hardest:          Q6 keep playing (1-5):          Q7 missing:
Confusion moments:
Enjoyment moments:
Bugs:
```

## Passing the gate

Pass when, across all testers:

- At least **4 in 5** describe the frost line correctly in Q1 without having been told.
- At least **4 in 5** describe thawing positively in Q2.
- At least **3 in 5** took a preparation action (reserve fires, stockpiling wood, moving to heat) within 60 s of the warning.
- No stretch is reported boring by more than **2** testers, and no single stretch of more than 60 s with nothing to do appears in more than 2 sessions.
- Median "keep playing" (Q6) is **4 or higher**.
- No blocking bug (softlock, crash, unrecoverable state).

Fail if any of these does not hold. Then fix the core loop in the area that failed (spec: do not add content to compensate) and run the gate again with new testers.

Also compare the recorded times with the spec 14 pacing table (in ECONOMY.md) and the scripted player's times: humans are expected to be about 1.3-1.5x slower than the scripted player. Record the medians in DEVELOPMENT_LOG.md.
