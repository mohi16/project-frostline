# Phase 7 playtest: script and checklist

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
