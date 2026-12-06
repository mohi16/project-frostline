# Playtests: scripts and checklists

Two playtests use this file: **QOL-G** (next: did QOL Update 1 fix what playtest 1 found?) and the **Phase 7 gate** (is the manual slice fun?). They can run in the same session: QOL-G's records come from the first 15 minutes, the gate's questions follow.

# QOL-G: independent playtest after QOL Update 1

Goal: check that the problems from playtest 1 (docs/FEEDBACK_REGISTER.md, FB-01 to FB-16) are gone for a new player. QOL Update 1 passes only when every one of them is resolved or explicitly accepted as a remaining limitation (with the reason, in the register).

## Who

- At least **one new tester** who has never seen the game, plus the **original playtest-1 tester** in a separate session (to compare with their earlier feedback). More new testers are better.
- One facilitator. **Do not explain gameplay**, not even the controls, unless the tester is completely stuck (more than 2 minutes with no progress); note every time you help and what you said.

## Setup

1. Pull `main` and run the game from Godot 4.7.2 (F5). It uses the **Mobile renderer** (the project setting): this session is also the first visual check of QOL-D, E and F, so note anything that looks wrong.
2. Fresh game, window 1280x800 or larger. Try one session at a 16:9 size (1280x720 or 1920x1080) if you can, to see the layout at both shapes.
3. Debug overlay (F3) off; no debug keys.
4. Keyboard or gamepad, the tester's choice. Note which.
5. Start a timer when the game window appears. Say only: *"Please play as you would at home and think out loud. I can't help, I'm taking notes on the game, not on you. About 15 minutes."*

What is new since playtest 1 (for the facilitator, **not** to tell the tester): E (gamepad A) acts on the highlighted target only, hold to deliver, release stops; E at the depot opens the storage panel; Tab (gamepad Y) shows the backpack (24) and the settlers; H shows heat coverage and details; O (gamepad d-pad up) shows where the goal is; X (gamepad X) closes a tip; the goal lists what is still missing; tips appear at the bottom left.

## Record during the session (mm:ss)

| What | FB | Record |
|---|---|---|
| **Time to understand storage**: first time they open the storage panel on purpose, and first time they say or show they know storage is shared with the fires and settlers | FB-04, FB-05 | |
| **Time to understand fuel**: first time they put wood into storage for the fire (and whether the fuel tip led them there); did a fire go out, when | FB-08 | |
| **Accidental resource transfers**: anything delivered, stored or taken that they did not mean to (time, what) | FB-07, FB-11 | |
| **Failed or rejected interactions**: pressing E with nothing happening, refusals they did not understand (time, what they tried, what the game said) | FB-09, FB-14 | |
| **Unwanted idle time**: any stretch over ~60 s waiting or not knowing what to do (time, what they were doing) | FB-15 | |
| **Navigation confusion**: lost, cannot find a plot, the depot, a survivor or a cache; did they use O or the edge arrow | FB-15 | |
| **Tutorial comprehension**: for each tip that appeared, did they read it, do what it said, or close it with X (note which tips) | FB-08, FB-15 | |
| **Inventory management problems**: full backpack, unwanted items, did they find drop (Tab) or "Take what open plots need" | FB-06, FB-12 | |
| **Identifying buildings**: ask while pointing at two finished buildings, *"What is that?"* (lumber camp, storage expansion or fishing station if built) | FB-13 | |
| **Understanding worker tasks**: once a settler works, ask *"What is that person doing?"* Did they open the settlers list (Tab)? | FB-10, FB-16 | |
| **Identifying the next objective**: at 3 random moments ask *"What are you trying to do right now, and what do you need for it?"* | FB-15 | |
| Screen readability: text they could not read, overlapping or cut-off text, too much on screen (screenshot if possible) | FB-01, FB-02, FB-03 | |
| Sounds that repeat without reason | FB-07 | |
| Settlers or survivors moving strangely | FB-10 | |
| Bugs, visual glitches (time + screenshot) | | |

## Questions after the session

1. *"What was the hardest thing to understand?"*
2. *"How did you know what to do next?"*
3. *"What does the storage depot do? And where do the fires get their wood?"*
4. *"Were the tips at the bottom left helpful, annoying, or did you not notice them?"*
5. *"Was there ever too much text on screen?"*
6. *"Did anything happen that you did not want to happen?"*
7. *"On a scale of 1-5, how much did you want to keep playing when I said stop?"*

For the **original tester**, also: *"Last time you said: too much text, storage unclear, backpack small, fuel unclear, accidental delivery, a repeating sound, survivors moving weird, the cache not working, carrying food was hard, buildings looked the same, no plan. Which of these are better, the same, or worse?"* Write down each one.

## Results template (one per tester)

```
Tester #:          Date:          Input: keyboard / gamepad      Window size:
New tester / original tester      Help given (time, what):
Storage understood at:            Fuel understood at:            Fire went out: yes/no (time)
Accidental transfers:
Failed / rejected interactions:
Idle stretches > 60 s:
Navigation confusion (used O / arrow?):
Tips (read / followed / dismissed / not noticed):
Inventory problems:
Buildings identified (asked):     Worker tasks understood (asked):
Next objective (3 asks):
Readability / overlap / clipping:
Bugs and visual glitches:
Q1-Q7:
Original tester, per playtest-1 complaint (better / same / worse):
```

## Passing QOL-G

- No accidental transfers and no endless sounds.
- The tester understands storage and fuel within the session without help (record when).
- At every "what are you trying to do" ask, they name the goal and roughly what is missing.
- They identify at least two finished buildings and say what a working settler is doing.
- No text clipped or overlapping; the tester does not report too much text.
- The original tester rates each playtest-1 complaint better, or it is listed as an accepted limitation in the register.
- No blocking bug.

Update docs/FEEDBACK_REGISTER.md afterwards: each FB row verified, reopened, or accepted with its reason; new problems get new rows (FB-17 onward). Record medians and the verdict in DEVELOPMENT_LOG.md.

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
