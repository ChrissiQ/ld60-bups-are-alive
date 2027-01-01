# The simulation

How the simulation runs, from the commands the game sends to the pictures it draws. Read before changing `gpu/`, `scripts/sim/`, `tests/sim/`, `tools/gpu/` or the views. Tests: [testing.md](testing.md).

- [Overview](#overview)
- [Architecture](#architecture)
- [Time and speed](#time-and-speed)
- [The pool](#the-pool)
- [Memory budget](#memory-budget)
- [Dishes](#dishes)
- [Pictures: from the simulation to the screen](#pictures-from-the-simulation-to-the-screen)
- [Biology in the kernels](#biology-in-the-kernels)
- [The nutrient field](#the-nutrient-field)
- [Changing the simulation](#changing-the-simulation)
- [Measured and not built](#measured-and-not-built)
- [Where the code lives](#where-the-code-lives)

## Overview

The simulation is **one pooled world on the GPU**. Every running dish's bups, nutrient grid, plankton clouds and husks share one set of buffers, and a dish's run does not depend on what else is in the pool. The model lives in the compute kernels, apart from what each dish's world puts into the medium, which the host works out: `DishWorld` (the plankton, the bloom, the sources and their emitters) and `DishGrid` (the grid's landscape and fill, and where a world event lands). The rest of the host code (`scripts/sim/`, one snake_case file a class: `SimCore` is `sim_core.gd`) schedules the kernels, moves data and applies edits.

There is no CPU simulation, no backend setting and no automatic choice between backends. A machine that cannot make a local `RenderingDevice` with the imported `pool_*` shaders, and a headless run, get `CpuSimBackend`, a stub that runs nothing (`can_simulate()` is false, commands are dropped, the snapshot is empty).

An outcome is deterministic for a seed and identical on any thread count. Only timing varies, and the step the `Governor` chooses (see [Time and speed](#time-and-speed)) differs between machines; tools and tests that drive `SimCore` set the step themselves.

```
main thread                      sim thread (SimThread)               ResultWorker thread
-----------                      ----------------------               -------------------
Main, Dish, views                drain commands
  |  commands (WorldClient)  ->  Governor: how many steps, how long
  |                              SimCore.run: steps + answers + pictures
  |  Snapshot, SimReply      <-  (local RenderingDevice, one sync)  ->  stats -> Snapshot (mutex swap)
  |  pictures (Playout)      <-                                  |
  |                                                              |      LineageWorker thread
  |  LineageStore queries,   <-                                  +--->  family events, lineage steps
  |  freeze and save replies                                            -> LineageStore (its one writer)
ViewRenderer (main device): view_* kernels, MultiMesh, picks
```

## Architecture

### The game's settings and the dish's

The settings a game holds once (the game scope of `StartConditions.SETTINGS`: nutrient detail, medium, starvation, both husks, upkeep) are one `StartConditions` object, `Game.settings`, which every `Dish` holds by reference (`Dish.game_settings`) and reads its game settings from; the dish holds no copy of its own. Goal mode's is `StartConditions.new()`, free mode's what the player chose, and a load restores the save's (`SaveGame.settings_of`). Its nutrient detail is held to `MemoryMode` once, when the game begins (`MemoryMode.within_limits`). The upkeep is the game's: a change reaches every running dish (`Game.apply_costs`), and a dish struck, pipetted or thawed later runs with it. A dish with no game set (a test's, the title screen's, the setup screen's preview) makes its own, a copy of the start it is struck with ([why](adr/0007-the-game-holds-its-settings-once-and-each-dish-simulates-its-own-copy.md)).

The simulation keeps each dish's settings per dish: a spec (`DishSpec`) carries all of them, `Dish.settings_spec` builds it from the dish's own and the game's, and no kernel, layout or device parameter knows of the game. A dish's world takes its size, medium, husk switch and bloom from the spec by one function (`DishWorld.configure`), for a new dish and a thawed one alike; the saved world block holds none of them, and a thaw keeps what the world was due (the bloom's clock too).

### Threads and the seam

`SimService` (autoload, `scripts/sim/sim_service.gd`) makes the backend once: `GpuSimBackend` when `available()`, else the stub. `SimBackend` is the seam: it declares everything `WorldClient`, its one caller, asks of a backend (the views and screens ask the client, never the backend), each with the answer of a backend that lacks the ability, and a backend overrides what it can do. `tests/fakes` holds the test doubles.

The main thread talks to the simulation only through `WorldClient` (`scripts/sim/world_client.gd`, `WorldClient.shared()`):

- **Commands** go in a queue: `add_dish`, `remove_dish`, `freeze`, `thaw`, `pipette`, `resize`, `set_params`, `edit_world`, `set_time`, `set_view`, `ask`, `inspect`, `save_all`, `discard_frozen` (the family tree lets go of a frozen dish's claims, in order with the dish's freeze in the lineage worker's queue) and others.
- **`set_params`** carries a copy of the dish's current settings as a `DishSpec` without founders or world (`Dish.settings_spec`, which `strike` also starts the dish with: the dish's own settings, and the game's from `Dish.game_settings`). The simulation takes only the live keys of `StartConditions.SETTINGS` from it, each held to its run range (`DishSpec.take_live`, used by `SimCore.set_params` and the test double alike): the feed, the bloom, the upkeep and the bup limit. The size, the grid, the medium and the three switches are fixed once the dish is in the world, so a spec that differs in them changes nothing, and sending an unchanged setting again changes nothing. The bloom goes to the core's spec and the dish's world (`DishWorld.set_bloom` restarts the bloom's clock only when it turns the bloom on).
- **Answers** come back as a `SimReply`.
- **What the world looks like** is the newest `Snapshot` (`latest()`, `snapshot_changed`).

The sim thread (`SimThread`) owns a local `RenderingDevice`, a `SimCore` and a `DishWorld` per dish. `SimCore` (`scripts/sim/sim_core.gd`) is synchronous and threadless, which is how tests and tools drive it directly. `DishWorld` (`scripts/sim/dish_world.gd`) is a dish's plankton, bloom, sources and emitters on the host; its events (clouds, deposits, husks) are stamped with the step they belong to, and `checkpoint` and `restore` undo a refused window.

### The iteration

`SimThread` loops: drain the commands, ask the `Governor` for steps, run an iteration, hand the result on. An iteration (`SimCore.run`):

1. Records the steps.
2. After them, in the same compute list, records the answers to the questions due and the main dish's pictures.
3. Submits, then syncs once, with one read-back of the dish state, stats, family events, answers and the pictures' bytes.
4. Checks the read-back (below). Hands the family events to `LineageWorker` and the rest of what was read to `ResultWorker` (`SimThread._hand_on`).

An iteration the memory budget refuses (`SimCore._ensure_room`, before any step) runs nothing and puts the dishes' worlds back (`DishWorld.restore`). The next try asks for half the steps, then for one step every `REFUSED_RETRY_MSEC` or at once after a command that may make room (`SimCommand.may_make_room`). The snapshot's `refused_iteration` (the "Waiting for memory" banner) is set until an iteration runs; a paused world, or one with no dish, waits for nothing and says nothing. The world goes on by itself when the working budget rises: the memory watch reads before each try (at most once a second) and, while the world waits (`MemoryWatch.waiting`), takes any rise, not only one of a tenth of the ceiling. `OVERFLOW_BUDGET` only records that a refusal happened. A refusal while a dish that left still owes its gaps (the leaver's record, cloud and husk slots are in the world's counts until a compaction) closes them first, with no step, and asks again (`SimCore._close_gaps`, [Buffers: growing and shrinking](#buffers-growing-and-shrinking)), so freeing a dish makes the room it frees: the next try after a freeze or a trash runs (`tests/sim/refusal_test.gd` covers the rest).

#### A sync that returns early

On Metal a fence wait gives up after one second and `RenderingDevice.sync` carries on without saying so, so a submit that takes longer returns before the device has finished, and every read after it (asynchronous or blocking) is what the staging held before. Direct3D 12 and Vulkan wait without a limit. Every read-back whose results the host uses is therefore held to a completion mark:

- The `pool_mark` kernel is the last command of the work a read-back follows. It writes a number (1 to `SimCore.MARK_MOST`, counting round) into `WORLD[WD_SERIAL]`, and the read-back copies that word, last, to the tail of its scratch buffer. The cost is one thread's write and four bytes copied and compared an iteration; nothing is uploaded.
- A read-back whose tail is not the number it was given is thrown away whole. The host submits and waits again and reads again (`SimCore._wait_marked`) until the mark arrives, counting the sync in `syncs_unfinished` in the debug log. Past `SimCore.CONFIRM_LIMIT_MSEC` (30 s) the world has failed: `SimCore.failure` is set, `SimCore.run` gives nothing, and `SimThread` records the error, sets the status to failed, answers pipettes already waiting for their grids with the reason, and refuses every later command with it. The steps themselves are not run again: they were submitted, and the device finishes them. `WorldClient` reports that running failure once; `Game` lets go of its pending replies and the screen shows the stopped-simulation dialog ([interface.md](interface.md#dialogs)).
- A read-back the device finished is still checked (`SimCore._invariants`): the capacity words are the arena's, the slots, cloud slots and husk slots in use are within them (unless a kernel found a buffer full), and each running dish's step is the step the host held plus the steps that ran. A read that fails these fails the world the same way.
- A submit and wait that nothing is read back after, and after which something is uploaded, calls `SimCore._confirm` with the mark its list ended with. (The field's own submits inside an iteration need none: only dispatches are recorded between them and the iteration's read-back, and its mark covers them.)
- The mark is a kernel's write, not an upload, because a timed-out sync leaves staging blocks the device may still be reading and a later upload could land in one.

### Results and the family tree

Two threads take what an iteration read back, each with its own queue, and neither waits on the other:

- **`ResultWorker`** decodes the stats and builds the `Snapshot` it swaps in under a mutex. Its queue holds at most `MAX_ITERATIONS` (2) iterations; past that the sim thread waits.
- **`LineageWorker`** is the one thread that writes `LineageStore` (the store's threading contract, in `native/src/lineage_store.h`). It takes each iteration's family events and, between them, the lineage steps of the commands, in the order the sim thread asked them: a dish's founders, a dish removed or resized (its deaths), a freeze (export, then the reply with the blob, then release), a thaw (import), a pipette (retarget), a frozen dish discarded, a save (each running dish's export, then the reply). Its queue is bounded by the bytes of family events it holds (`LineageWorker.MAX_BYTES`, 512 MiB: about 4 s of events of a world of two 2-million-bup dishes, by an estimate its comment gives, so a freeze of such a dish on a slower machine does not stop the simulation); past that the sim thread waits.

A reply that needs the store (a freeze's blob, a save's blobs) is completed by the lineage worker after its step. A reply that needs only the sim thread's work (a pipette's, a resize's) is completed by the result worker, after the snapshots of the iterations before it and before the next one's, and does not wait for the family tree. When the world fails, a pipette still waiting for its grid is instead completed by the sim thread with the failure; it never waits for the result worker.

**What lags.** The store runs behind the snapshots by what the lineage worker has queued: usually part of an iteration, and for the length of a freeze's export and release (up to a few seconds for a 2-million-bup dish) while one is done. Each push returns a ticket, each snapshot carries the ticket of every lineage step asked before its iteration (`Snapshot.lineage_ticket`), and `WorldClient.lineage_has(ticket)` says whether the store has done them. Meanwhile:

- a bup a snapshot shows may have no record yet (`Dish.has_record` false): the inspector keeps such a selection and shows nothing of it until the record comes, and lets go of a selection only when its record is still missing after the steps behind what was shown (the record is gone); the hover card and the watch list leave out a bup with no record;
- a thawed dish runs and shows at once, and its bups' records come when the lineage worker has imported its part;
- a pipette's bups keep the old dish as their home in the store until the retarget is done: `WorldClient.moved` (from the pipette's answer) and `home_of` give their new dish meanwhile (`Dish.has_bup`, `bup_ids`, `lineage_info`), and counts by home (`Dish.living_descendants_of`, the lineage panel's "alive elsewhere") are not shown until `WorldClient.homes_known`.

The snapshot's timing carries the lineage worker's figures (`lineage_ms`: the last iteration's events it applied; `lineage_queue`, `lineage_queue_bytes`, `lineage_behind_s`: how far the store is behind the snapshot), which the F12 log reports.

The lineage worker applies the events in calls of at most `LineageWorker.APPLY_PART` events (`apply_in_parts`: a step at a time, its births before its deaths, so the store ends as one call would leave it). The store holds its lock through a call, and the main thread looks a bup up every frame. One call for the events of two 2-million-bup dishes would hold the lock for tens of ms: about 8% of frames at 60 Hz were late, against under 1% in parts (measured on an NVIDIA card, Direct3D 12).

**Shutdown.** `SimThread.stop` stops the loop, lets both queues take pushes without waiting (so the sim thread cannot hang on a full one), joins the sim thread, then lets each worker finish what is queued and joins it: every lineage step runs and every reply waiting on one is completed, so stopping with a long backlog takes as long as the backlog. Leaving a game does not stop the threads: the menu's backdrop runs in the same world, and the steps of the dishes the game left (`release_dish`, `discard_frozen`) run in order behind it.

### Questions

The screen asks questions of the simulation (`WorldClient.ask`: shares, tracked bups, probes, husks). A dish's questions are answered at most every `SimThread.ANSWER_MSEC` (`_due_questions`), from the state after the iteration's steps.

- A dish out of the main view asks nothing (`Dish.park` takes its questions back, and the dish in view asks again at once): only the screen of the dish in view reads the answers, and the sets below are few, so a parked dish asking would take the room of the dish in view.
- Each dish whose questions need the card takes a set of the question buffers (`GpuLayout.ANSWER_SETS`; set 0 is the publish's tracked bups), in the order the dishes came into the world. A dish past the last set is answered in the next list.
- The answer kernels bound their loops by what the card holds when they run, not by counts the host knew when it recorded them (`pool_track` reads the dish's segment from `DSTATE`).
- The tracked bups' places become probe points on the card (`pool_track_points`), so the steering at each comes from the same list.
- `SimCore.answer` (and `track`, `probe`, `husk_near`, `fraction_with_gene_at_least`) runs the same kernels in a list of their own, for tests and tools. `WorldClient.probe` asks `SimCore.probe` once, with a reply, for many points at a time (the debug log's nutrient profile); a dish's own probe follows one point and answers a frame later.

## Time and speed

Every dish shares one world clock ([why](adr/0001-all-dishes-share-one-world-clock.md)). `Game.frame` sends `WorldClient.set_time(speed, paused, real_dt)`, and the `Governor` (`scripts/sim/governor.gd`) turns it into steps. If the machine cannot keep up, the whole world slows together (`achieved_speed`).

### Step length

A step is the shortest that reaches the asked speed: `clamp(speed / R, speed x frame, MAX_STEP)`, with `MAX_STEP` 20 s at most.

- `frame` is the display's frame (`FALLBACK_STEPS_PER_SECOND`, 120 a second, while the display's rate is not known).
- `R` is the steps a second the machine sustains, sized to `HEADROOM` of what an iteration of the usual k costs: its fixed cost plus k times the cost of a step (`step_cost_ms`, a slow mean that one slow iteration moves by a few percent), plus the duty's rest.

While the machine keeps up with steps of a display frame of simulated time, the step is exactly that. Otherwise it is longer by a `stretch` that is the machine's alone: x100 on a machine managing 37 steps a second takes steps of about 3 s in place of 0.83 s.

The step changes only between iterations, and gradually:

- It moves half the way, in logarithm, to the stretch `R` asks for, and only when that stretch is more than `STRETCH_RAISE_BAND` above the current one or `STRETCH_LOWER_BAND` below it.
- Not before `WARMUP_ITERATIONS` iterations, and not again for `SETTLE_ITERATIONS`.
- A change restarts the pair the cost of a step is learned from and makes the next iteration a probe, because a step's cost can grow with its length (a small dish in water needs more diffusion rounds for a longer step).

### Steps per iteration

An iteration takes as many owed steps as fit `T_ITER_MS` at the measured cost of a step and `MAX_STEPS` (`GpuLayout.MAX_STEPS_PER_BATCH`). Owed time is capped, and a duty cycle backs off when frames run long.

`T_ITER_MS` bounds the steps' time alone. The fixed cost (the GPU wait, the pictures and answers recorded after the steps, the read-back, the tail) comes on top, so a pause or an edit waits at most that plus `T_ITER_MS`.

### Learning the cost of a step

An iteration takes `fixed_ms + k x step_ms`, learned apart. `step_ms` is the slope between an iteration and the one before it at another k. Until a slope is known it is an iteration's time over its steps, which charges the fixed cost to the steps and holds k at 1 whenever `T_ITER_MS` over that is 1.

- **Probe.** When no iteration of another k has come for `PROBE_EVERY` iterations, the next one is a probe: half the usual k or, at k = 1 or before a slope is known, up to what twice `T_ITER_MS` allows at the pessimistic cost and at least one step more. That is at most the fixed cost plus twice `T_ITER_MS`, or plus two steps where one step takes longer than `T_ITER_MS`. A probe never falls within the per-frame split.
- **A rising cost** (a dish filling) is taken at once. An iteration longer than `T_ITER_MS` whose steps took more than `GROWTH_TOLERANCE` times what the known cost predicts sets the cost to what they took, restarts the pair and leaves the fixed cost as it was. The next iteration is shorter, and a filling dish's iterations stay within about the fixed cost plus twice `T_ITER_MS`.

### Pictures within an iteration

An iteration that spans several display frames publishes the main dish's bups' picture after several of its steps (`SimThread._pictures_for`, `SimCore._record_shot`): one for each display frame the last iteration took (beginning to beginning), at most `GpuLayout.PICTURES_MOST` (6) and at most its steps, evenly spaced with the last step always among them. Only the last while the interface's frames run long (the duty under 1), because each picture shown costs the main device a build of the view. Haze, steer and the thumbnails come once an iteration.

Below `MAX_STEP`, a display frame owes `frame_steps` steps (its simulated time over the step, at least 1) and every iteration publishes one picture. After a late iteration the catch-up runs a frame's worth at a time, each with its own publish, while the simulation keeps up on its slow mean (`keeping_up`) and at most `SPLIT_OWED_MOST` frames' worth are owed; past that the owed steps merge into one iteration.

### Waiting for the next tick

With nothing owed, the sim thread waits for the next command. At one step a frame, with iterations that fill at least `SPIN_SHARE` (half) of the display's frame, it spins instead (`SimThread._wait_for_tick`, at most two frames after the last `set_time`). A thread that slept runs the next iteration's GPU wait slower (a one-step sync of about 4.3 ms against 3.0 at 100,000 bups, Apple Silicon, Metal) and the picture misses its frame. Spinning costs the same CPU as sleeping: about half a core either way (0.51 against 0.47-0.53).

## The pool

A dish takes a row of the `DISHP` and `DSTATE` tables (`GpuLayout.D_MAX`, 1024 rows), a 256-aligned segment of record slots, a 256-aligned block of field grid squares and its cloud-list bins.

### Buffers: growing and shrinking

`SimArena` holds the buffers by unit class.

**Growth.** A class grows by 1.5 when a batch would pass 90% of a buffer, never past the most that class can need: for record slots, the dishes' caps over the fill share; for the event ring, the births bound ([Room for births](#room-for-births)).

**A growth never makes a class smaller.** When the growth by 1.5 does not fit the budget:

- An ask within the capacity held is answered true and the capacity stays (`slot_cap_for`, `ensure_clouds`, `ensure_husks` and `ensure_entries` all keep it). Only a shrink makes a class smaller.
- An ask past the capacity grows the class once to the most that fits: a multiple of 256 slots for the slots, any count for the clouds, husks and entries, between the ask and the growth by 1.5 (`SimArena._most_that_fits`, a bisection on the budget). When not even the ask fits, the growth is refused and nothing changes.
- One growth to the most that fits ends the growing against a budget: a class held there is not made again for an ask a little over it, as a fit to each ask would. Stepped factors (1.25, then 1.1) would remake the class several times on the way and still leave room unused. `pre_grow_slots` does not search, because it runs every loop of the sim thread: it grows by 1.5 or, when that does not fit, to the ask.
- The slots are grown first in an iteration, so their search leaves room for the classes that grow after them: `SimCore._ensure_room` passes `caps_for(room)` as a `reserve` for the clouds, husks and entries the dishes need. When the budget cannot hold that reserve at all, the ask itself is taken (a reserve never refuses what the budget alone would grow). The buffer limit `BUFFER_MOST` bounds the search as it bounds a growth.

**Two paths for a remake.** `SimArena._remake` takes one of two on the sim thread's own (local) device. On a local device `free_rid` only queues the release, which the device carries out at its next submit and wait, so a freed buffer stays allocated until then. `SimArena._pending_free` counts the bytes freed since the last wait (`_flush` and `SimArena.synced`, which `SimCore` calls after a wait whose read back carried its completion mark, set it to 0: a missed call only makes the arena more cautious).

- **Unflushed (`fast_remakes`).** Each buffer is made, copied into when it is kept, and its old one freed as it is replaced, with no wait, as on the main device. Taken when the device can hold everything at once within the budget: the bytes held now (`bytes_now`, the class's old buffers and the pictures' textures included) plus `_pending_free` plus every new buffer of the class is at most `memory_budget_bytes` (`SimArena._fits_unflushed`). It makes no flush, so a growth where there is room pays none of the ordered path's waits.
- **Ordered (`ordered_remakes`).** Taken when both copies would pass the budget. The buffers are made again in this order:

  1. Free the buffers that are not kept (their contents are made again from nothing), then flush.
  2. For each kept buffer: make the new one, copy the old into it, free the old, then flush.
  3. Make the buffers that are not kept at their new size, then flush.

  The device never holds a class's old and new copies of everything at once: each step ends in `SimArena._flush` (a submit and a wait), without which the old buffers would still be held while the new ones are made and the peak would be the old total plus the new one. The most the device holds is the largest of: the bytes now less the buffers freed first; then, for each kept buffer, the bytes so far plus its new copy (its old one is still held until its flush); and the new total. For a class that grows the last is the largest, so the peak is the final total (`SimArena._sequence_peak`; `tests/sim/pool_remake_test.gd` reads it from the device). The slot classes take 6 flushes (one, the four kept buffers, one), the entries 2, a husk class 3. The first flush also releases what earlier unflushed remakes freed, so `_pending_free` is 0 before the first buffer is made.

Both paths stay within the budget. `fits` bounds the ordered path's peak before a growth is made; the unflushed path is taken only when its own peak, which `_pending_free` includes, is within the budget. Every unflushed remake leaves held plus pending at most the budget it was checked against, and the next remake adds its new buffers to both, so remakes stacked with no wait between never pass it: the one that would goes the ordered way. The budget is a bound on the pool, not a promise about the card. On a card that reports a live budget and usage, `PoolLimits.working_budget_for` sets it to what the pool holds plus `CARD_SHARE` of the card's unused budget, and `budget_for` caps it at `CARD_SHARE` of the card's budget, so the pool stays under the card's budget by at least the share left to the interface's drawing, the engine and other programs, and a peak within the budget is within the card's by that margin. A buffer freed and not yet released is still allocated and so is in the card's usage when the watch reads it. The bound does not hold where the budget is not read from the card (the floor `BUDGET_FLOOR` can be above a nearly full card's unused budget, and a machine whose card does not report usage uses the system's free memory), nor against memory other programs take after a reading. A budget that falls between remakes (the watch lowers it at once) is met by the ordered path, which frees before it allocates.

- **Only a local device is flushed.** The main device's frame submits, and a submit or a wait there would break it: when `SimArena.local` is false the buffers are made one by one and freed as they are replaced, as a frame allows, and nothing waits.
- **Every wait of a remake is `SimArena._flush`,** so a backend that needs more than a submit and a wait to know the work is done has one place to put it. On a backend whose fence wait can time out (Metal's does) the wait can return with the work unfinished: a flush there needs its completion confirmed before the next buffer is made, so `_flush` records a completion mark after its commands (`SimArena.mark`) and waits for it (`SimArena.confirm`), the same mark an iteration's read-back is held to ([A sync that returns early](#a-sync-that-returns-early)).
- **The memory watch is never read in the middle of a remake.** `SimArena.fits` reads it (`before_growth`, at most once a second) before room is made and not while `_remaking`, so a reading cannot fall between a release and the last make. `fits` also checks the peak of the sequence against the budget, not only the final total.
- **The counts.** `growths` counts growths, per class, and nothing else; `shrinks` counts the shrinks apart (a shrink is never a growth and the reverse). Neither is touched in the step's path: they change when a class is made again, and the pool's figures in the timing and the debug log report both. `flushes` is the number of waits the arena made, for tests. `fast_remakes` and `ordered_remakes` count the remakes of a local device by path, and the pool's figures in the timing and the debug log report them too.

**Shrinking.** A class shrinks when it used under a quarter of its slots for a minute, never below room for the most it was asked for in that time (`asked`: room made ahead for a step's worst case is not shrunk and grown back). The event ring shrinks at the start of the next iteration, because an iteration's events are read after it.

**A dish that leaves the world** (`SimCore.remove_dish`: a freeze, a trash) gives back at once. A resize is not a leave: the dish keeps its row, its record slots and its cloud and husk slots; only its field block is another, freed to the arena's free lists and taken again (`SimCore.resize`, `SimArena.field_growth`). In the next pass, a quiet one included (so paused too), `SimCore._give_back` and `SimArena.give_back` shrink each class that holds more than 1.5 times what the running dishes need (`SimCore.room_needed`, the room an iteration is given) down to that. A class never goes under what the world still counts (the leaver's slots count until a step closes the gap, so they go the rest of the way after the next step) and never under the starting sizes. A step is not the only way the gap closes: an ask for room that is refused while a gap is owed (a leaver's, or the cloud and husk slots emptied by a shrinking resize) closes it at once, with no step (`SimCore._close_gaps`: the pipette's pass over the records moving nothing, then the cloud compaction and the husk cull a step's cadence makes). The ask may be an iteration's, a dish's added or thawed, a pipette's, or a resize's field-block ask. The close gives back the rest (an iteration's ask down to exactly what it needs, with none of the 1.5 the ordinary give-back keeps, which may be what holds the ask up), then asks again. It costs a step nothing: only an ask that would be refused pays it, and once for a leave or a shrink that emptied slots.

**Counted in the budget.** The pictures' draw buffers and the textures made for the main device count against the memory budget: `SimArena.TEXTURES_SHARED` or `TEXTURES_HANDED`, by the path in use (the shared textures on the simulation's device, or on the byte path the read-back buffer and the main device's textures and staging buffers). A refused growth publishes no picture and shows as the stalled-memory banner (the timing's `refused_iteration`). The memory warning follows the need, not the bytes held ([Memory budget](#memory-budget)).

### Room for births

The room an iteration is given is the bound `SimCore.births_series` gives, from each dish's count and the sum of its bups' masses (word 12 of a STATS sample, `ST_MASS`; unknown after an edit, and then a bup is taken to divide every step).

The bound holds because a bup divides at most once a step and only with a mass of at least `division_mass_min` (2), and mass grows at most `growth_factor_max` a step (1.0147 at the longest step). The births of a step are at most min(its bups, its mass / 2). From 5,000 bups of mass 7 that is about 240,000 bups after 14 steps, where plain doubling would give 82 million.

`tests/births_bound_test.gd` computes the bound from the constants and checks the kernel text it rests on. A change to the growth or division rule must re-derive it.

### Room for clouds and husks

An iteration appends cloud slots (a death's cloud with death husks off, a plankton's, a world event's, and the pieces the husks let go) and husk slots, and a kernel that finds one of these buffers full raises the overflow flag and keeps inside it, so `SimCore.room_needed` gives the room before the steps:

- **Small pools: a bound.** While the births bound is under `EVENT_EXACT_MOST` and the cloud slots it gives under `HARD_BOUND_MOST`, the room is a hard bound: each death and each plankton husk makes at most a slot, and a husk lets go at most `SimCore.husk_pieces_in` pieces in the iteration (its thresholds are a quarter of `Biology.HUSK_SECONDS` apart, so one in any span under 2,700 s).
- **Large pools: an estimate.** The slots in use, the deaths the steps until the next compaction make (twice the last iterations' most, and at least a fiftieth of the bups a step), the world's events, and the husks' pieces. The husks' pieces are counted, not estimated: `pool_husk_due` runs once after an iteration's last step and puts into `WORLD[WD_HUSK_DUE]` onward how many pieces fall due within `Governor.MAX_STEP` x 2^b seconds (bucket b, `GpuLayout.HUSK_DUE_BUCKETS` of them), which the host reads with the iteration's other words (`SimCore._husk_due`) and adds the husks it puts in itself (`load_dish`, by `GpuKernelsHusks.due_buckets`). An iteration of `steps` steps of `delta` seconds asks for the buckets that reach `steps` x `delta` seconds. A husk made in the iteration lets no piece go before it is `Biology.HUSK_SECONDS` / 8 old, so the count is exact for an iteration shorter than that and the buckets' reach (640 s); for a longer one every husk the iteration can hold is taken to let go the most a husk can.
- **A refusal names its limit.** An iteration whose room would pass the memory budget is refused with the budget's figure; one that would make a single buffer pass `SimArena.BUFFER_MOST` (the entries' buffer, 384 bytes a cloud slot, is the first to: 5,592,405 cloud slots) with that limit's.

`tests/husk_bound_test.gd` checks the bound against a model of the husk kernels on random husks and the kernels' text; `tests/sim/husk_room_test.gd` checks the count against the device and the room an iteration is asked for.

### Cloud lists

A cloud that reaches several squares takes 25-56 entries of its dish's cloud lists. The entries (`ENT`, `ENTD`, 36 B each) are a class of their own:

- **Sizing.** The class starts at 12 entries a cloud slot and grows from the entries a cloud was measured to take. The room kernel leaves the peak and the density in `WD_ENTRIES_PEAK` and `WD_ENTRY_DENSITY`, taken from the entries every square would hold (`WD_ENTRIES_FULL`, summed whether a square is listed or not), so the room does not depend on which squares are listed. `SimArena.ensure_entries` asks for it with `SimCore.ENTRY_MARGIN` (1.25) of room.
- **Cuts.** The kernels cut a dish's lists at the real capacity (`WD_ENTRY_CAPACITY`) and at `ENTRIES_PER_CLOUD_MOST` (256) entries for a cloud of its quota. A cut still raises the overflow flag.
- **No reach, no list.** A cloud whose peak is under its cut, so that no bup can sense it or take from it, is in no list.

### Lists near bups only

When it pays, the lists cover only the squares near bups.

1. `pool_bin_mark` marks each bup's own square of a dish.
2. `pool_bin_wide_x` and `pool_bin_wide_y` widen the marks by the squares a bup can swim in a step (`SimCore._list_margin_um`: `0.25 v delta + 4 v sqrt(3 delta)` at the fastest speed a gene can reach).
3. The count and the scatter skip an unmarked square. A cut square still reads as empty, and the overflow flag still rises.

**A bup's read of an unlisted square** (`bin_list` false: a bup made or moved past the margin) takes its clouds from the cloud slots in index order, with the entry's test and values (`slot_entry`), and sums what the list would have given, byte for byte. `pool_bin_misses` counts these bups in `WD_FALLBACKS` (zero in the game's runs; a count since the world was made). It is a kernel of its own, not an `atomicAdd` in the reader, because on Metal a never-taken `atomicAdd` on `WORLD` in the reader changed the readers' results.

**A probe on an unlisted square** (far from every bup, or on a dish no step has listed yet) takes the same clouds but adds them in `pool_probe_slots`' tree order, so its answer can differ from the list's in the last bits. Probes are answers for the screen and take no part in the run.

**When the marks pay.** Only while a dish pool has few bups to a cloud and few squares to a cloud slot (`SimCore._marks_pay`: record slots under 2 a cloud slot, squares at most 100 a cloud slot, from the last read-back). Otherwise the step lists every square:

- `pool_bin_clear` writes the mark of every square, and the three marking passes and `pool_bin_misses` do not run.
- The readers (`pool_swim`, `pool_demand`, `pool_swim_demand`, `pool_apply`, `pool_apply_count`) run as their `_all` variants, the same code with `LISTED_ALL` defined, which have no code for an unlisted square.

The marking passes cost a pass over every square, and the reader's fallback code costs it a few percent where a bup always stands on a listed square. At 1.7M bups, or at 100 dishes of 10,000, that is more than the lists save (measured on Apple Silicon, Metal: 3.2 against 2.0 ms a step at 22,000 bups with the marks, 40 ms either way at 1.7M bups).

`SimCore.list_margin_override` is for checks only: -2 forces the unmarked mode. `tests/sim/near_lists_test.gd` compares dishes run with every square listed, only the bups' own squares, and the default.

### The nutrient picture and probes

The nutrient picture shows every cloud and reads no list. `pool_view_faint` adds every cloud that has a reach, with the mass it had when the lists were built, in fixed point, to the grid's concentration (`tests/sim/faint_view_test.gd`). The probes add the same back for an unlisted square. What the bups took is counted by cloud slot, so the compaction of the cloud slots comes first in a step (`SimCore._record_cloud_compact`): the clouds then keep their slots from one step's lists until the next step.

`pool_probe_full` answers a probe on a listed square alone; `pool_probe_slots` takes an unlisted one, a workgroup of 64 threads to a probe that strides over the cloud slots and adds its partial sums in a fixed tree. One thread scanning every slot costs tens of ms a pass with millions of bups' clouds, and a dish no step has listed yet (one a pipette has just made) has every probe on an unlisted square while a paused world answers each move of the pointer.

## Memory budget

The pool is bounded by what the machine can give the GPU. The pieces:

| Piece | Role |
|---|---|
| `MachineMemory` (`scripts/sim/machine_memory.gd`) | The one meaning of the machine's physical and free memory on every platform (the engine's own figures differ by system). |
| `GpuMemory.query` (`native/src/gpu_memory.cpp`) | The card's own figures: DXGI on Windows, Vulkan's device-local heaps and `VK_EXT_memory_budget` on Linux, not known on macOS (the graphics memory is the system's there). |
| `PoolLimits` | The starting sizes, the ceiling (`budget_for`), `classify` (enough, low, below the minimum) and `warning_state`. |
| `MemoryWatch` (`scripts/sim/memory_watch.gd`) | Sets the working budget `memory_budget_bytes`. |
| `MemoryMode` (`scripts/memory_mode.gd`) | The game's low-memory mode. |

**The card's figures.** `MachineMemory.card_handles()` reads the driver handles `GpuMemory` needs on the main thread and passes them to every later read, so the sim thread can read the card too. Godot's Vulkan driver may not enable `VK_EXT_memory_budget`, in which case the budget and usage read as 0 and count as not given.

**The ceiling** (`PoolLimits.budget_for`):

- Shared graphics memory: 0.4 of the physical memory.
- A card with its own: `CARD_SHARE` (0.75) of the card's OS budget, else of its dedicated memory, never over 0.4 of the physical memory, and 2 GiB when the card's size could not be read.
- Never under 1 GiB, and with no upper cap.
- No single buffer may pass `SimArena.BUFFER_MOST`, 2 GiB: the largest resource Direct3D 12 documents, and under the 4 GiB - 1 of a Vulkan storage range and of a `RenderingDevice` buffer's 32-bit size. `SimArena.fits` refuses a growth that would pass it as it refuses one past the budget.
- **The budget holds during a remake too.** `fits` checks the budget against the total after the growth and against the peak of the remake (`_sequence_peak`, [Buffers: growing and shrinking](#buffers-growing-and-shrinking)): with the release-before-allocate order the transient is the final total, so a growth that fits does not pass the budget on the way. A growth that does not fit by 1.5 goes to the most that fits, and a class is never made smaller to make room.

**The working budget.** `MemoryWatch` sets `memory_budget_bytes` every 5 s and before a growth. It is what the pool holds plus what it may still take: half the free system memory or, on a card that reports a live budget and usage, `CARD_SHARE` of the card's unused budget, between the floor and the ceiling. It falls at once and rises with hysteresis, and the arena shrinks sooner while the machine is short.

**The warning follows the need, not the bytes held.**

- `SimCore.need_bytes` is what the buffers and textures would take at the capacities the running dishes ask for (`SimArena.need_bytes`, `caps_for`: what is in use plus the room their next iteration asks for, with the `FILL` share).
- The timing's `memory_need_fraction` is its share of the budget, and `PoolLimits.warning_state` warns "near" at 0.9 of it. The banner therefore goes with a freeze and not with the shrink.
- A refused iteration is still "stalled". The held share, `memory_fraction`, is only in the debug log.

**Room for a new dish.** A dish added, unfrozen, loaded or pipetted is taken when the slots in use, its bups and its limit fit the budget (`SimCore._grow_for_dish`), but the slots are grown only for the bups it starts with, and grow with the dish after that. The ask includes the dish's field block: `SimArena.field_growth` says the squares and bins the arena lacks for it (0 where a free block or the room under the capacity holds it), and the block is taken before the slots, clouds and husks, given back if any of those is refused. A load into an empty world asks for the bups only, not the limit: a limit raised while the dish ran (`set_params` asks for no room) could otherwise refuse the dish for ever, and a dish must be able to come back. Reserving each dish's limit when it is added would bring a refusal forward to the add, but it would take about 1 GB at once for a dish of a 2,000,000 limit however few bups it holds (its cap, `SimCore.cap_for`, over the fill share, at three records and thirteen words a slot), and a running dish could still be refused: its clouds, husks and list entries grow with what it does, not with its limit.

**Low-memory mode.** `MemoryMode` says whether the game is in low-memory mode: the machine is low or below the minimum, and nothing the player sets changes it. With no rendering device, or the stub backend, there is no pool to protect and the mode is off. The mode limits a dish to `PoolLimits.LOW_BUPS` (500,000 bups), `LOW_DISHES` (10 running dishes) and `LOW_GRID` (200 grid squares across); a loaded or thawed dish over a limit runs as it is and cannot be raised.

**What the player sees.** A notice after the start (after the tutorial) says when the machine is below the minimum or the mode is on (`MemoryNoticeDialog` in `scenes/main.tscn`, once a run for each text). A refused growth shows `banner.memory_budget`. There is no standing memory gauge.

**Tests and tools.** `PoolLimits.new()` keeps a fixed 6 GiB for tests. `tools/gpu/mem_check.gd` probes all of this on any machine.

## Dishes

### Dishes in the game

`Game` keeps `dishes` (every running `Dish`) and `Game.add_dish(start)` joins one. `Main` makes a `DishView` node for each as the game says it was added (`Game.dish_added`), and has `dish` and `view`, the ones in the main view (`Game.in_view` is told); `Main.set_main_dish(d)` brings a dish into view (graph, watch list, layers and camera follow it; a selection or lineage open on the old one is closed).

**The view moves by itself only** when the dish in view goes (frozen, trashed, died out) and to a dish that dies out (and back once play resumes). A late answer never moves it off a dish the player chose; a pipette's answer follows the bups only if the player is still on the dish it was made in. The player expects their own action, so its late result must not override a choice made since; an event they did not cause (an extinction) is a surprise and is shown. `tests/view_choice_test.gd` holds it.

**Numbers and handles.** `Dish.number` is the world's number and is never reused within a world, but a new game's first dish and the menu's backdrop have the same one. The seam therefore names a dish by its handle (`Dish.handle`), a number `WorldClient` gives out once ([ADR 0008](adr/0008-a-dish-is-named-by-a-handle-that-is-never-given-out-again.md)). What a snapshot or a picture has under a handle is that dish's, so what a pipeline still holds of a dish that left is never shown by another (`tests/sim/leave_game_test.gd`). `SimThread` maps each handle to a row of the core, which `SimCore` picks itself and gives out again. The number the player sees (`Game._take_label`, 1 to 999, then the lowest free among running and frozen dishes) is a label that a thaw keeps.

**A dish the simulation refuses.** A dish added, unfrozen, loaded or pipetted with no room in the budget is listed in `Snapshot.refused` (`SimThread._refuse_dish`), in every snapshot until one that carried it is acknowledged. `WorldClient.poll` lets go of its handle and emits `refused` once: a refusal of a handle it no longer holds (taken before, or the dish was trashed since) is passed over. The refused `Dish` clears its own `handle` and emits `refused` itself, and the `Game` hears it from the dish (`Game.register` connects every dish's signal). An ordinary new dish goes without a RemoveDish (the world never had it), and its number is given back if no dish took a later one. An unfreeze keeps its entry in the freezer. A running dish of a save being continued is represented by a `FrozenDish` in `thawing` until the world shows it; a refusal puts that entry in `frozen` under its shown number and names the refused saved dishes in `banner.memory_freezer` for one or `banner.memory_freezer_many` for several. The freezer section is available in a goal game whenever it holds a dish, even while the other mechanics are locked. If the last running dish is refused, it stays as the empty last dish while a frozen dish can take its place; with none, the game ends. The screen uses `hud.end_memory` rather than the extinction text when the viewed dish has no handle, and `_write_save` keeps pending entries in the save, writing one saved entry as running on its old clock when no running blob remains so Continue can try it again (`tests/game_test.gd`, `tests/freezer_test.gd`, `tests/refused_dish_test.gd`, `tests/command_queue_test.gd`, `tests/sim/refusal_test.gd`).

**The dish strip** (`ui/dish_strip.gd`, `DishStrip`) shows each running dish's tile of the thumbnails' atlas (`ThumbAtlas`, `DishThumb`, written once a second by the simulation) and is hidden with one dish.

**Dishes not in view** keep their history from the snapshots they are handed. Each holds at most `Dish.BACKLOG_MAX` samples waiting to be recorded; more are thinned between the oldest and the newest and the gaps filled when the samples are taken, so its graph keeps its time span. `Game.record_parked_history` records them inside a time allowance each frame.

**A dish's plankton and sources** reach it as a `DishWorldCopy`, made when its world changed in an iteration. The plankton array is the `DishWorld`'s own, shared and never changed in place; each plankton is an immutable entry whose `id` stays with it while it floats. `Dish` keeps only the newest copy (`_hold_world`) and unpacks it into `Plankton` and `NutrientSource` objects, kept by id so a pick survives, when `plankton` or `sources` is read. A dish that is not drawn, or whose layers are hidden, costs no unpacking however many plankton float (about 2,000 on a 90 mm dish at bloom 2, a few ms to unpack).

**Extinction.** A dish that dies out pauses the game on it (`Game.died_out`; more that die meanwhile wait their turn in `Game.extinct`); resuming deletes it (`Game.retiring`) unless it is the last running one. A pipette that takes every bup of a dish makes it extinct too, but the question about it (Keep, Freeze, Trash) comes first and nothing is said of the extinction meanwhile: Freeze or Trash say no more, and Keep running announces it then. The game ends (`Game.ended`, which the screen shows as `EndDialog`) whenever no running dish has a bup alive and the freezer is empty (`Game._settle`, once a frame). While the last running dish is empty and a dish is frozen, the game stays paused and cannot be played (`Game.set_left_empty`), so its clock stands still, until a frozen dish is unfrozen.

A freeze reads the dish whole on the simulation thread and takes it out of the world at once; its reply (the `DishBlob` with the dish's part of the family tree) comes from the lineage worker, which exports the dish's lineage in order with the events before it and answers with it before it releases the dish from the store, so with that worker behind it comes late. The screen does not wait for it, and a trash or the end of the game puts `discard_frozen` in the same queue after it. The other dishes, the snapshots, a pipette's answer and an unfrozen dish's showing do not wait for it either ([Results and the family tree](#results-and-the-family-tree)); only the family tree runs behind meanwhile.

A goal game stays single until its last experiment is complete (`Game.all_unlocked`): the pipette, the freezer and a dish's size and bup limit are locked until then, and free mode has them from the start. A goal game's save holds every running and frozen dish and the game's settings once (`SaveGame`; a dish's saved spec holds no game setting, and a load puts the game's into it, `DishCodec.read_blob`). A failed save leaves the last good file unchanged; an asynchronous failure emits `hud.save_failed_notice`, and leaving offers the dialog described in [interface.md](interface.md#dialogs). A load renumbers past every saved dish and keeps the frozen dishes' blobs as saved (`Game.begin`). Freezing and thawing: [interface.md](interface.md#the-freezer). Tests and tools: `tests/dishes_test.gd`, `tools/gpu/dishes_check.gd`, `tools/gpu/dishes_perf.gd`.

### The pipette

`Dish.pipette(at, radius)` asks the simulation for a retarget: a zero-step iteration that moves the bups in the circle to a new row, with the same ids (`SimCore.pipette`, kernels `pool_pip_*`). The new dish's grid is made ahead on the worker pool.

- The waiting pipette is refused if its source dish has left the world by the time the grid is ready; it looks the dish up then, because `SimCore` gives a freed core row out again at once (`tests/sim/pipette_row_reuse_test.gd`).
- A game left before the answer is taken waits for it for at most 10 s, takes it and then saves both dishes (`Game.save`). If no answer comes by then, the save is `FAILED` and the screen offers the failed-save dialog. If the player leaves without saving, `Game.leave` removes the new dish as it goes (`SimReply.new_dish`): no `Dish` has adopted it, so nothing else would.
- `Game.frame` takes the answer and adopts the new `Dish` (`adopt`); the screen then asks Keep, Freeze or Trash about the old one (`Game.pipette_answered`, `Game.answer_old_dish`).
- The family tree stays in `LineageStore` under the same ids; the lineage worker gives the moved bups their new home (`retarget_ids`), which the reply's `lineage` ticket tells (`WorldClient.moved`).

The watch list is one for all dishes (`WatchList`), the layer buttons are one choice for every dish, and each dish keeps the zoom and position the camera had when it was last looked at (`DishView.view_zoom`). With the timer on (`tool_options.pipette_timer_changed`), the game pauses every so many simulated hours until a pipette moves bups (`Game.resume_locked`).

### Husks

The game's `plankton_husks` and `death_husks` (`StartConditions`, advanced options) make a dying plankton or bup leave a husk instead of a cloud (`pool_husk_*` kernels, a husk buffer in the pool, `Biology.HUSK_SECONDS`).

**In the interface.** Husks have a layer (`Layer.HUSKS`, default key M) and a mode of the select tool, both there only while the dish in view can have husks (`Dish.has_husks`; `LayersPanel.sync_from`, `ToolOptions.set_husks_available`). The select tool's Husks mode (and Inspect all) finds a husk by its place, because a husk has no id (`SimCore.husk_near`, `DishView.husk_at`, `husk_details`).

**The husk list is read at most once a hundred milliseconds, while the layer is shown.** `pool_husk_view` packs every live husk of the dish as a 2D MultiMesh transform (8 floats) into the husk cull's scratch buffer and counts them. When the list is due (`ViewRequest.want_husks`, set by `SimThread._view_request`), the kernel runs in the iteration's own list after the steps and the pictures, and the count and list come back in the iteration's one read-back (`SimCore.run`'s `husk_list`), with no submit or wait of its own. `SimCore.husk_view` reads it alone for tests and tools.

A list of its own, downloaded asynchronously ahead of the next iteration, makes the interface's frames irregular: at 999 dishes in water with husks and a step's diffusion rounds in one submit, frame p95 was about 16 ms against about 12.8 with the read in the iteration's list (measured on Apple Silicon, Metal). The read alone costs about 1.5 ms for 200,000 husks (same set-up) and is bound by the bytes moved, not by the kernel.

## Pictures: from the simulation to the screen

The simulation publishes the bups' payload, haze, steer and the thumbnails (`SimCore.publish`). The main device takes them (`ViewRenderer`, `scripts/sim/view_renderer.gd`), runs the `view_*` kernels, draws the bups into a MultiMesh and answers picks.

### Handover: shared textures or bytes

How the main device takes a publish depends on the driver (`ViewRenderer.cpu_handover()`).

| Path | Drivers | How it works |
|---|---|---|
| Shared textures | Metal, Direct3D 12 | Every `RenderingDevice` shares the system's device: the simulation shares textures and the main device imports them. |
| Byte path | Vulkan | Each local `RenderingDevice` is a `VkDevice` of its own, so a native handle means nothing on the main device. The simulation reads back only the bytes in use and the main device puts them into textures it owns (`hand_over_picture`, no `take_bound` bookkeeping). |

`ViewRenderer.force_cpu_handover`, or the user argument `--cpu-handover`, takes the byte path on any driver, so it can be tested on Metal.

On the byte path (`SimCore._publish_parts`) the read-back is the payload and its places before (as far as the dish is expected to reach), the pictures' pixels and the atlas's rows of tiles in use. Each part is requested with `buffer_get_data_async` before the iteration's submit, and the one sync completes them with no intermediate host copy. A dish past the expected count has the rest of its payload read after, with a wait. The payload and places before reach the main device through two buffers and `pool_copy_handed`.

**Stopping the simulation.** The simulation frees the textures it made when it stops (`SimCore.release`, on the sim thread), and the main device's imports hold their native handles without owning them, so a view that still imports them, or imports them again from a handle the old textures had, uses freed memory. On Direct3D 12 that crashes the NVIDIA driver (an access violation in the driver's user-mode module, in the main device's next submit or in its teardown at exit), and a process started right after such a crash can fail to make its device (`ERR_CANT_CREATE`). So `GpuSimBackend.shutdown` makes every main-device view let go of its imports first (`ViewRenderer.let_go_all`) and hands out no texture handle after it (`texture_handles`). A caller that keeps running frames frees its dish nodes and waits `frame_queue_size` + 2 frames before it stops the backend, so the main device's frames in flight have finished (`tests/sim/perf_gates_test.gd`, the 1M pipette); the game's quit frees the screen before the autoload stops the world. `tests/sim/shutdown_order_test.gd` checks the order.

### Publishing in the iteration's list

The pictures are recorded in the iteration's list after its steps (`SimCore._publish_record`), so they cost no wait of their own. A bups' picture before the last (`SimCore._record_shot`) follows the step it comes after. Each is a publish of its own, with its own number and simulated time and its own shared texture or, on the byte path, its own slot of PAYLOAD, IDTEX and PREVXY (`SimArena.picture_slots`). The slots also keep the previous picture's slot, its count (written by `pool_payload` into PICN) and its tracked bups (a TR set of its own, `GpuLayout.TRACK_SETS`).

Buffers and textures are made before the list, for the count the dish is expected to reach (`SimCore._expected_count`: its count, its last births a step with a quarter more, a sixteenth of its count and a row of texels). The payload kernels run over the count the card holds and write no further than the buffers hold. A dish that outgrew them in the steps is not drawn that time; the next publish is made for its count.

**Ids do not cross.** The simulation keeps the ids of its last `SimCore.ID_RING` publishes on its own device. A pick or hover answer carries the bup's index and the publish it was asked on, and `DishDrawing` asks `WorldClient.ids_at` (`SimCore.ids_at`) for that bup's id, so an id arrives a few frames after the pointer rests on a bup.

**The payload is not packed:** x and y are full floats in the picks, the density, the instances and the places before.

### Skipping pictures that are current

A pass of no steps makes only the pictures that are out of date. Each kind (bups', field's, husks', thumbnails') remembers the key of what its newest one was made of (`SimThread._current`): the view's dish, `SimCore.version` (raised by every change to what a picture shows), whether edits wait, and for the field how it is drawn. A key that still holds is not made again.

So an answer, a pointer moving over a paused dish, or a camera that only moved (a `ViewRequest` without a changed want) costs the answers and nothing of the pictures, however many bups the dish has (`SimThread._take_view`, `_view_request`). A paced picture that is out of date wakes the thread when its pace has passed (`_owed_msec`). The bups' picture is made again when the screen let go of what it held (`ViewRequest.fresh`) and when a bup the screen holds (selected or pointed: `DishQuestions.pinned`) has no place in the newest picture.

### Between pictures

Every bup is drawn part of the way from its place in the picture before to its place in the picture shown, so a crowd whose pictures are held several frames (about 19 new pictures a second at 2 million bups) moves on every frame, about one picture behind the newest.

**Where the place before comes from.** The simulation provides it on either path. `pool_payload` looks each bup up by id in the last bup picture made, still in its slot of IDTEX and PAYLOAD. The pictures take the slots in turn (`SimCore._picture_slots`), so a picture never writes the one before it; SLOTHEAD says which dish and how many texels each slot holds.

- The search starts from the bup's own texel (a bup that was in it was there or further on: those still here come first, in order), gallops to its id and halves the last stretch.
- It works because a dish's bups lie in rising id order. Compaction keeps the survivors' order and puts the newborns, whose ids are past every older one, after them; a pipette into a new dish and a thaw keep the order (`tests/sim/places_before_test.gd`).
- The place found goes into PREVXY. A bup in no picture before (a newborn, or the first picture of a dish: SLOTHEAD is cleared when the dish is not the last picture's, `SimCore._pic_dish`) gets its place in this picture. A bup out of order (only a pipette into a dish that has bups of its own, which the game does not do) is not found and is drawn without moving for that picture.

**A picture made with no step since the last** (an edit, a question, the view asked again: `SimCore._moved_since_pic`) shows the bups where they were. Each found bup takes that picture's place before instead, and the playout puts a publish at the same simulated time as the newest in that one's place, so the motion does not stop.

**The ids texture** (RGBA32UI) carries each bup's id and place before (`GpuLayout.IDS_*`). On the byte path the places before are handed over with the payload (8 bytes a bup) and `pool_copy_handed` writes them into the main device's own ids texture, which holds no ids. A tracked bup's answer in a picture (`pool_track_picture`) carries its place before in `R_PX` and `R_PY`, and `PayloadInfo.places_before` holds them.

**The share of the way** comes from the playout (`WorldClient.shown_share`: where its clock is between the picture before's simulated time and the shown one's; 1 while paused). `DishDrawing.share` gives it to the view (`ViewRenderer.draw_frame`), whose kernels draw, pick and look up every bup there (`place_at`). The rings and the camera's follow take the same place (`DishDrawing.view_ring`), so a followed bup stays in the middle. A frame between pictures builds the view again (the instances, and the density picture when on); a held picture builds nothing.

**Smoothing as a machine setting.** The Options panel's Smoothing preference (`UserSettings.smoothing`, On by default; `DishDrawing.share` reads it every frame) turns this drawing off. With it Off, `share` is 1 whatever the playout says: every redraw shows the current picture as it is, a held picture builds nothing, and the bups move from picture to picture. On Apple Silicon the simulation runs faster with it Off. The simulation still finds each bup's place before (above); stopping that would need the setting passed down to the kernels, and its saving is unmeasured. `share_override` stays ahead of the setting: it is the checks' tool.

Tests: `tests/sim/between_pictures_test.gd` (paced as on a 60 Hz display; its last case checks that with smoothing On frames between pictures occur and with Off none does) and `tests/sim/slide_test.gd` (at the played settings, 2 million bups at x10,000 with 20 s steps: drawing does not stall or jump, the density picture and the capsules change on every frame between two pictures, and the bups whose place before differs from their place are the ones that moved).

### Playout

The display plays the publishes out on a clock of simulated time of its own (`WorldClient.Playout`). The picture shown is the first at or past the clock.

- The clock runs at the pace the publishes arrive at: their smoothed simulated span over the smoothed real time between arrivals.
- At each arrival it is trimmed toward a lead of `LEAD_SPANS` (2) arrivals' worth of simulated time behind the newest, and never more than `WAITING_MOST` - 1 publishes. An arrival up to about twice the usual time apart is met by the lead, so the bups move at an even speed instead of stopping at each picture. An iteration's burst of pictures is spread over the time to the next.
- That lead is the display's lag behind the simulation: about 170 ms, 1.5 pictures, at 2 million bups at x10,000 on Apple Silicon, Metal (`WorldClient.lag`).
- It keeps at most `WorldClient.WAITING_MOST` (`PICTURES_MOST` + 2) waiting past the one shown, brings a clock left `SNAP_SPANS` arrivals' worth behind up to the lead, and drops the publishes of a dish that left the main view.

`tests/playout_test.gd` covers it.

### Texture rings

- **Shared-texture path:** `SimCore.PAYLOAD_TEXTURES` (`WAITING_MOST` + 8) is the ring of payload and id textures. The main side holds at most `WAITING_MOST` + 6, so an iteration's last picture always finds one; with fewer free than it asks, an iteration publishes fewer pictures before its last. Haze, steer and the thumbnails have `SimCore.TEXTURES` (10) each.
- **Byte path:** the ids ring is `SimCore.ID_RING` (`WAITING_MOST` + `PICTURES_MOST` + 6) payloads.

### Density view

A bup shorter on screen than `Bup.MIN_VISIBLE_LENGTH_PX` is not a capsule. Those bups are one picture in which each texel takes the colour of one bup that covers it (the winner, never a mean, so a crowd keeps the bups' own colours). The `view_*` density kernels build it (`ViewRenderer.set_density`, turned on by `DishDrawing._ensure_view`) and `DishDrawing.density_sprite` shows it under the capsules once it has been built for the dish in view. A bup at or over that length is a capsule, and if the density kernels do not build, every bup is a capsule.

`tests/sim/winner_view_test.gd` checks it; `tools/gpu/den_shots.gd` shoots both drawings side by side.

## Biology in the kernels

The model is the kernels (`gpu/src/life/` and its neighbours); the constants it uses are in `scripts/model/biology.gd` and `Genome`.

### Nutrient intake

A bup takes in at most `Bup.UPTAKE_PER_MASS x mass x metabolism` of nutrient a second, Monod-limited by the concentration it stands in (`Bup.HALF_SATURATION`) and by the room left in its reserve (`pool_demand`, `pool_apply`; acetate uses the same factor). The energy it gains is that intake times its yield, `exp(-harm) / sqrt(metabolism)`. Intake is proportional to mass because a bup keeps its width as it lengthens, so its membrane area and its volume both follow its length; growth is proportional to mass too, so the ratio of intake to the growth it feeds is the same at every size: 1.5 x saturation / sqrt(metabolism) at saturation. The law is derived from the body's shape, not measured: no study of one growing rod's uptake against its size is in `docs/sources.md`, and `Bup.UPTAKE_PER_MASS`'s comment gives the surface-area view and the measured counterpoints. With intake proportional to the square root of mass the biggest bups are the slowest to double: the slowest founders take 1.55 times the fastest across sizes 2.5 to 6.5 at metabolism 2 (Apple Silicon, Metal), against 1.12 times with intake proportional to mass. `tests/sim/size_growth_test.gd` checks that the doubling time at saturation does not depend on size.

### What a trait costs

The F factor, raised ceilings and the acetate key each take a share of a bup's growth (`Genome.DONOR_COST`, `REACH_COST` a raise, `KEY_COST`). What they leave, multiplied together, is `share` in `include/upkeep_growth.glsl`. It lowers the fastest growth, and each unit of body costs the bup `Bup.COST_PER_MASS / share`, so the bup loses nearly the same share when food is short, which is most of the time: the reserve floor (`Bup.FLOOR_PER_MASS` per unit of mass) does not shrink with `share`, so a food-limited carrier keeps slightly more than `share` of a plain bup's growth. Taken from the fastest growth alone the traits would cost nothing there. `tests/sim/upkeep_growth_test.gd` checks the growth of each.

### Death returns nutrient

A bup that starves or dies by chance returns `Biology.DEATH_RELEASE` of its body (mass at `COST_PER_MASS`) as a cloud where it died (`pool_death_clouds`, `pool_death_count`). One displaced at its dish's limit (the trim) or removed by an edit returns nothing. With `death_husks` a death leaves a husk instead and makes no cloud.

### Starvation

The game's `stationary_phase` (`StartConditions.stationary_phase`, an advanced option in free mode; the `DPF_STATIONARY` flag of each dish) changes what happens to a bup whose reserve is at the floor. The floor is `Bup.FLOOR_PER_MASS` times the mass, below which growth never spends the reserve, with or without the option.

- It stops growing and pays `Biology.STARVE_MAINTENANCE` from its reserve and then from its mass, so it shrinks. That replaces the upkeep of a fed bup, swimming and sensing included, but it still swims: `STARVE_SWIM_SHARE` of it goes with the square of the speed gene, so a fast bup starves sooner.
- It dies at a constant rate that grows with its metabolism gene (`Biology.STARVE_DEATH_RATE`, `STARVE_DEATH_GROWTH_HOURS`) and, as a choice of the game, with its speed as the maintenance does, or when it has shrunk to `STARVE_MIN_MASS_SHARE` of its birth mass.
- Without the option, a bup dies when the reserve is gone instead.

The shrinking is at the end of `swim` (`gpu/src/include/upkeep_growth.glsl`), the deaths are in `life_slot` (`include/life.glsl`).

### Conjugation

A bup's record word 14 is its donor flag (0 or 1; the drag cost is worked out from the speed gene). A donor (`Genome.DONOR_*`, `CONJ_*`) copies a run of its genes into a non-donor it touches. The chance that a touch transfers in a step is `CONJ_RATE` times the step, not `1 - exp(-rate x step)`: a touch lasts less than a second and is tested once a step, so only a chance in proportion to the step gives the same transfers at every playback speed (`tests/sim/conjugation_rate_test.gd`).

The kernels `pool_conj_clear`, `pool_conj_count`, `pool_conj_scan`, `pool_conj_scatter` and `pool_conj_apply` run before `pool_life`. They keep a hashed table of donors by 20 µm grid square for each dish; each recipient looks at the grid squares as far round it as the largest donor could touch it, and changes only itself. `tests/sim/conjugation_isolation_test.gd` checks that dishes do not touch.

### Raised ceilings

A bup's record word 12 is its `reach`: two bits a gene, speed the lowest, counting how many times that gene's ceiling has been raised (`Genome.REACH_*`). It is not the bup's yield, which is `exp(-harm) / sqrt(metabolism)` worked out where it is read. A division raises one at `REACH_RATE` times the bup's mutator fold. A raise multiplies the gene's `gene_max` in the mutation clamp (in `pool_life`), costs growth ([What a trait costs](#what-a-trait-costs)), and travels with the genes in a conjugation.

### Acetate: the second nutrient

A bup that takes in more than its growth can use lets go of acetate besides (`Biology.ACETATE_*`: threshold-linear in the growth rate its intake could sustain, its own gain not reduced). A bup with room in its reserve takes acetate up from the cell it is in, at up to 0.45 of its glucose rate and less while there is glucose.

Acetate is a second field in the pool: the main field's grid and medium, no clouds, diffused with it (`DPF_ACETATE`). The kernels are `pool_ac_squares` and `pool_ac_apply`, `pool_diffuse2_a` and `pool_diffuse2_b`, and the fused `pool_ac_conj_life`.

Not modelled: inhibition by acetate (not significant at neutral pH), the glucose of clouds in the repression, and a view of acetate in the game.

### The acetate key

`Genome.key_level(reach)` reads bits 8-9 of the `reach` word: 0 none, 1 potentiated, 2 the key. The gene-ceiling code reads only the low eight bits. A division potentiates a level-0 line at `KEY_POTENTIATION_RATE`, and a level-1 line makes the key at `KEY_RATE`, both times the bup's mutator fold. The key multiplies acetate uptake by `KEY_FACTOR` and costs `KEY_COST` of growth. The stats pass sums it as a ninth value (`key`, a graph series).

### Divisions and generation

A bup has `divisions` (record word 20), the divisions in its line since its founder. A division adds one to the parent, lethal daughter or not, and the daughter starts at the parent's new count, because both products of a fission are one step further on.

A bup also has `R_GENERATION` (record word 28): the divisions of its line since it entered its dish. It starts at 0 when the bup is founded or pipetted in, is added to on each division like `divisions`, and is copied to the daughter. A pipette zeroes it for the bups it moves (`pool_pip_scatter`), so divisions before the move do not count.

A dish's generation is `DS_GENERATION`, the most `R_GENERATION` any of its bups has had since the dish began, kept as an `atomicMax` by the division (`pool_life`) and only ever raised. Deaths do not lower it. A new dish starts at 0, and the source dish keeps its own. The stats pass writes it to the sample's `ST_GENERATION` word. A bup has no generation of its own.

### Limits

A dish's bups are held at `DP_LIMIT` with a hard cap `DP_CAP`. The trim expects the step's growth plus a margin of `CAP_SIGMAS` standard deviations, at most 1/`CAP_LIMIT_PARTS` of the limit, so the count stops a little short of the limit and is over it in a small share of frames (`tests/sim/cap_test.gd`).

**A low limit.** A dish of one neighbourhood (below) loses exactly the number of bups the trim asks for, drawn evenly, and never its last one. With a chance for each bup the number lost would vary, and in a dish of ten it would sometimes be all of them. The cap on the margin matters here too: after a single birth the standard deviations alone come to six bups, however few the dish may hold. At the least limit there is no margin: the dish makes room for one birth, and is over its limit only when two come together (`tests/sim/small_limit_test.gd`).

**Where the trim takes its bups** ([ADR 0010](adr/0010-a-dish-at-its-limit-loses-bups-near-where-the-bups-grow.md)). The size of the trim is what `include/life.glsl` expects the step to carry over the limit (`DS_COUNT + DS_GROWTH - DP_LIMIT`); only its share between bups depends on where they are. What is already over the limit (`DS_COUNT - DP_LIMIT`) is taken evenly. The rest is taken by neighbourhood: a bup's chance of it is the dish's times (its neighbourhood's growth per bup / the dish's growth per bup), and the two chances add up to the one `trim` a bup draws against with the same single random number (in a dish of one neighbourhood `trim` is above every draw for the bups taken and 0 for the others). With no growth counted (`DS_NEARBY_SUM` 0) it is all even.

- **Growth, not births.** A bup's growth is the step's gain in mass over its mass before it, divided by `P_GROWTH_RATE` and the step (a share of its next division, whatever its size), to the nearest 1/`NEARBY_UNIT`; a bup that shrank counts 0.
- **A neighbourhood** is one of `DP_NEARBY` x `DP_NEARBY` equal blocks of the dish's nutrient grid (`DishGrid.neighbourhoods_across`: about `Biology.NEIGHBOURS` bups each at the limit, one block at a limit below 95, never finer than a grid square). The host writes `DP_NEARBY` with the rest of the dish's row, so a change of the limit follows.
- **The count.** `NEARBY` holds two words a neighbourhood (its bups and their growth), numbered row by row and packed at the dish's first field squares. `pool_snapshot` clears them; after the swim every bup of a dish that will trim this step adds itself (`include/nearby.glsl`, called from `pool_swim_demand` and the lone `pool_swim`, never from `include/swim.glsl`, whose text the motion table and `tests/births_bound_test.gd` cover); `pool_squares` adds the growth into `DS_NEARBY_SUM`, which `pool_finalize` clears, so nothing is kept from one step to the next and nothing is saved. `tests/sim/displacement_test.gd` shows the effect; `tests/sim/fused_test.gd` compares the count on the fused and the lone path with a dish at its limit.

### Medium and grid

A dish's medium is an advanced option (`StartConditions.medium_thickness`, water or thicker). A thicker medium makes plankton clouds last longer so they can be climbed; that is a stopgap for playability, not a realism choice.

The nutrient grid's squares across come from `StartConditions.nutrient_resolution`, not from the dish's size (`DishGrid.squares_across`), so a big dish keeps a plankton's burst as a Gaussian cloud until it has spread to `Medium.CLOUD_HANDOVER` of a square ([why](adr/0002-clouds-stay-off-the-grid-until-it-resolves-them.md)).

## The nutrient field

The field pass is fused. `pool_fdiff` (`gpu/src/field/pool_fdiff.glsl`) does the feed and the diffusion of glucose and acetate in 16x16 shared-memory tiles with a halo of 3, in rounds of at most 3 iterations; the feed is added in the first. The count of rounds is odd, so the result always lands in `EFF` and `CONC2B`. The fixed `TILES` buffer, built by `SimCore._sync_tiles`, lists the tiles with the dishes that need the most rounds first.

- `pool_dep_land` copies `EFF` to `CONC` with the deposits added. `pool_clear` is out of the step (`pool_squares` zeroes the owner squares' sums).
- `pool_snapshot` copies `CONC` into `EFF`, the grid swimming and demand read, and clears the dish's neighbourhood counts ([Limits](#limits)); `pool_grad` then packs each square's concentration with its central differences in x and y into `EFF4` (a vec4 a cell; a neighbour with no owner is left out, one-sided, so the dish's wall gives no gradient), so swimming and the probes read the field and its gradient in four vector taps and no divisions.
- `pool_apply`, `pool_apply_count` and `pool_ac_squares` read the acetate from `CONC2B`; `pool_ac_squares` writes `CONC2`.
- The arithmetic and its order are the unfused pass's, so the goldens hold byte for byte. `SimCore.lone_field` runs the unfused path (`pool_feed`, `pool_diffuse_*`, `pool_dep_apply`, `pool_clear`, `pool_land_copy`) for `tests/sim/fused_test.gd`.
- Field traffic is about 74 B a grid square a step at 2 iterations.
- Per-kernel profiles of small dispatches are unreliable here: compare paths by interleaved wall-time batches.

**Splitting the rounds into submits.** The iterations are D x the step / (a grid square's width)^2, so a 300 µm dish in water at 20 s steps runs 129 rounds. Many such dishes give a step of a hundred milliseconds or more of rounds (999 such dishes: about 140 ms), and one submit that long leaves the interface's frames late. `SimCore._record_step` therefore splits the rounds into submits of at most `FIELD_SUBMIT_MS` (4 ms, under half a display frame at 120 Hz), judging by the time a round's tile took in the field's own earlier submits, so the frames get the card between them.

At 999 such dishes this gave a frame p95 of 8.7 ms against 12.7 in one submit, at 2-3% of the speed (measured on Apple Silicon, Metal). A step whose rounds take under 4 ms in all is never split; that includes any dish of about 9 mm or more in water at 100 grid squares across, which runs one round.

## Changing the simulation

### The kernels

Every kernel is a GLSL file, `gpu/src/<folder>/<kernel>.glsl`, and `gpu/src/include/` holds what kernels share:

| Folder (`gpu/src/`) | Kernels |
|---|---|
| `field/` | The nutrient field: feed, diffusion of nutrient and acetate, swimming, the bups' demand on grid squares and clouds, the grid squares' shares, what each bup takes and lets go. |
| `life/` | Bup lives: conjugation, division, death and mutation, the scans that place kept bups and newborns, the trim at the limit. |
| `clouds/` | Plankton clouds: the clouds and deposits a dish's world sends, spreading, going to the grid, lists by place, slot compaction, clouds of the dead. |
| `husks/` | Husks: what a death or a plankton leaves, and the slow leak. |
| `game/` | The game's side: family events and stats. |
| `draw/` | The main view's payload, haze and steering pictures, and the dishes' thumbnails. |
| `core/` | Host operations of `SimCore`: clearing a row, edits, ids, copies into the shared textures. |
| `view/` | The `view_*` and `density_*` kernels of the main device. |

A kernel's file starts with what it does, then:

- `#pragma buffers P WORLD BUPS`: the buffers it binds, in the order of their bindings. Their types are in `GpuKernels.TYPES`. A Metal kernel has 31 buffer slots and its push constants (every kernel has them) take one; `tests/gpu_shaders_test.gd` fails on a kernel that binds more. Images take no buffer slot.
- `layout(local_size_x = 64) in;`: the threads of a group, as a number or a name the host shares (below, [Layouts](#layouts)).
- `#include "include/pool.glsl"`: the shared files, as paths from `gpu/src/`. Each is taken once. `pool.glsl` has the loops over the pooled world and the dish tables' macros. A kernel that does what another does with one difference defines a macro and includes it: `pool_swim_all.glsl` is `#define LISTED_ALL` and `#include "field/pool_swim.glsl"`.
- The code, which ends with `main` or one of `pool.glsl`'s loops.

`tools/gen_gpu_shaders.gd` joins the files (`tools/kernel_sources.gd`), adds the declarations of the buffers and of the shared names the code uses, and writes `gpu/shaders/<kernel>.glsl`, which the game imports, and `gpu/kernel_table.gd` (`GpuKernelTable`): each kernel's buffers, group size and images, which is all the game reads about a kernel besides its compiled code. `gpu/shader_set.gd` (`ShaderSet`) loads the imported shaders, or compiles `gpu/shaders/*.glsl` at run time for tools (`GPU_FROM_SOURCE=1` in `fused_test` and `validate_dynamics.gd`: after an edit that still needs the generator, but no import). Why the files are joined by a tool of the project: [ADR 0006](adr/0006-kernels-are-glsl-files-joined-by-the-generator.md).

What the host shares with the kernels of a folder (constants, the order of a step's kernels, how a buffer is laid out) is in `gpu/kernels_<folder>.gd`; what it shares with all of them in `gpu/kernels.gd` (`GpuKernels`).

The game runs the `pool_*` kernels (and `ev_deposits`, and `view_*` and `density_*` on the main device). The motion table's code hash covers `include/swim.glsl` and `include/random.glsl`, which every kernel that moves the bups includes ([The motion table](build-and-release.md#the-motion-table)). What a bup pays and how it grows is the end of the same function but a file of its own, `include/upkeep_growth.glsl`, which the hash leaves out: it moves no bup.

After editing a kernel, regenerate the shaders and import ([Generated files](build-and-release.md#generated-files)). The importer reports success even when a shader fails to compile; `tests/gpu_shaders_test.gd` reads the errors and fails on stale files.

### Layouts

Every word of the bup record (the 64-bit id as two uint words, `R_ID_LO` and `R_ID_HI`; `R_FAST` to `R_TUMBLING` are the chemotaxis memory), the family events, the `DISHP` and `DSTATE` rows, `WORLD`, and every slot of P is named once in `gpu/gpu_layout.gd` (`GpuLayout`). A slot of P has a kind:

| Kind | Meaning |
|---|---|
| `const` | From `SimConstants.build()` (`scripts/sim/sim_constants.gd`), set at the load. |
| `array` | An array. |
| `dish` | Set for each dish. |
| `batch` | Set for each iteration. |

The generator declares the names a kernel uses at the top of its shader file, so the GLSL and the host code read names, never numbers: those of `GpuLayout` and the number constants of the `gpu/kernels_*.gd` files (`CONSTANT_SCRIPTS` in `tools/kernel_sources.gd`), each name in one of them only. An int is a `uint` in the GLSL, so a kernel that needs it signed writes `int(NAME)`; a slot of P is a signed `int`. A new record word, counter or slot goes in `GpuLayout`. Records move through the integer views, never as floats (`scripts/sim/record_codec.gd` is the host's codec). `tests/sim_layout_test.gd` (headless) checks the table. The C++ lineage store reads the family events through `native/src/gpu_layout.h`, which `tools/gen_native_layout.gd` writes from `GpuLayout` ([Generated files](build-and-release.md#generated-files)): a word the store reads is added to that generator's lists, never typed in the C++.

### A dispatch runs whole workgroups

A kernel dispatched for fewer threads than its `local_size_x` (one thread runs a group of 64 invocations) must bound its index. A single-thread kernel begins with `if (gl_GlobalInvocationID.x != 0u) return;`; the others return past their count. Without it a second SIMD group sometimes applied an update again under GPU load: deposits and clouds doubled, and the step counter and next id advanced twice.

### The main RenderingDevice

The game's views run on it (the simulation runs on its own local device).

- Every call goes through `RenderingServer.call_on_render_thread`.
- Never `submit()` or `sync()`: the frame submits.
- Results come back with `buffer_get_data_async` a few frames later. The stalling `buffer_get_data` is only for where a stall is meant: a save.
- Every `buffer_update` of a batch comes before its `compute_list_begin`, because the device refuses updates while a compute list is open.
- Never set `multimesh.buffer` or a per-instance setter on the GPU-drawn MultiMesh: a CPU copy would overwrite the GPU's.

### Constants and the motion table

A new constant in `SimConstants.build()` that the GPU reads is a `const` slot of `GpuLayout`, filled by name ([Layouts](#layouts)), and must be classified for the motion table (`MOTION_INPUTS` or `OTHER_CONSTANTS`; [build-and-release.md](build-and-release.md#the-motion-table)).

## Measured and not built

**Dispatching by the live count** (measured on one-dish kernels, M1 Pro). The kernels ran over every slot, each returning past the count, at about 0.1 ms a step per 100,000 empty slots. An indirect dispatch (`compute_list_dispatch_indirect`) does not see a kernel's write made earlier in the same submit, but does see a `buffer_copy` between two lists. A copy per step needs a new compute list per step, which cost 60-85 µs a step: the net was zero at a 106,000 limit and a loss at a full dish. The pooled kernels have not been measured this way.

## Where the code lives

The folders are the code's layers ([AGENTS.md](../AGENTS.md#conventions-the-tests-enforce)): the model below, the simulation on it, the screens above.

| Class | File | Role |
|---|---|---|
| `Biology`, `Bup`, `Genome`, `Medium`, `Plankton`, `NutrientSource`, `StartConditions`, `BupNames`, `Validate`, `MotionTable` | `scripts/model/` | The model's numbers and value classes: what a bup is, the medium, a dish's start. |
| `SimConstants`, `MotionFingerprint`, `DishHistory`, `FrameRecord` | `scripts/sim/` | What the kernels are handed, the guard of the motion table, a dish's history of samples (the graph's data), the record of frames and iterations. |
| `SimService` | `scripts/sim/sim_service.gd` | Autoload; makes the backend. |
| `WorldClient` | `scripts/sim/world_client.gd` | The main thread's only way to the simulation: commands, answers, snapshots, `Playout`. |
| `SimBackend`, `GpuSimBackend`, `CpuSimBackend` | `scripts/sim/` | The seam, the GPU backend, the stub. |
| `SimThread` | `scripts/sim/` | The loop of the sim thread. |
| `Governor` | `scripts/sim/governor.gd` | Time into steps. |
| `SimCore` | `scripts/sim/sim_core.gd` | Synchronous, threadless: records and runs iterations, answers, publishes. |
| `SimArena` | `scripts/sim/` | The pool's buffers and textures. |
| `DishWorld` | `scripts/sim/dish_world.gd` | A dish's plankton, bloom, sources and emitters on the host. |
| `ResultWorker` | `scripts/sim/` | Stats, snapshots, the replies in order with them. |
| `LineageWorker` | `scripts/sim/` | The family tree's thread: family events and lineage steps into `LineageStore`. |
| `ViewRenderer` | `scripts/sim/view_renderer.gd` | The main device's side of the pictures. |
| `PoolLimits`, `MachineMemory`, `MemoryWatch` | `scripts/sim/` | The memory budget. |
| `MemoryMode` | `scripts/memory_mode.gd` | The game's low-memory mode. |
| `LineageStore`, `GpuMemory` | `native/src/` | The only C++. |
| `GpuLayout`, `GpuKernels`, `GpuKernelTable`, `ShaderSet` | `gpu/` | Layouts, the buffers' types, what each kernel binds, the shader set. |
