# Instructions for coding agents

Bups Are Alive is a realistic bacteria-evolution simulation and game: Godot 4.7 with GDScript, GPU compute shaders for the simulation; the only C++ is the family-tree store (`LineageStore`) and the graphics-memory query (`GpuMemory`). [README.md](README.md) says how to build and run it, [CONTRIBUTING.md](CONTRIBUTING.md) what a good change looks like, the table below where to read next.

## What the project is for

A laboratory for watching real evolution: bups eat, swim toward nutrient, divide, mutate and compete at real scales (micrometres, seconds), at playback speeds from real time to x10,000. When goals conflict, in this order:

1. **Watchable and fun at speed.** x10,000 is the most important performance target and anything adding per-step cost is measured there. A little speed can be traded for clear accuracy, not a large chunk.
2. **Accurate to real evolution.** A realistic *life* simulator, not an E. coli one: prefer the realistic mechanism over a gamey one and say where realism was scaled for playability (mutation *rates* are raised well above a real microbe's; the *shape* of the spectrum stays realistic). A feature borrowed from another organism is fine if the combined organism is plausible and keeps its real costs and trade-offs.
3. Everything else.

**The interface never locks up**, at any number of dishes or however slow the simulation: the simulation slows or something is turned off instead, and a message appears only where the player must act.

**No setting as a workaround.** A setting the player must change for the game to work is a bug: get what the game needs another way (the graphics-memory budget is read natively, `GpuMemory`), never from a setting or a fixed guess.

**Platform.** Windows with a desktop gaming GPU is first-class and the performance targets are judged there; a cost in speed or smoothness elsewhere (Apple Silicon, for example) and NVIDIA-only features are acceptable. Say what a figure was measured on, generically ("Windows, Direct3D 12"; "Apple Silicon, Metal").

**Clocks and units.** Two clocks only: real time and the simulation clock (playback speed multiplies it). No scaled "game clock"; show times with `SimClock.format`. Units are µm and seconds. "Metabolism" is a gene, nothing else.

## Where to read next

| Read | When |
|---|---|
| [docs/simulation.md](docs/simulation.md) | Changing `gpu/`, `scripts/sim/`, `tests/sim/`, `tools/gpu/`, the views, dishes, memory limits or the kernels' biology. Holds the kernel rules (shaders, layouts, workgroups, the main `RenderingDevice`). |
| [docs/interface.md](docs/interface.md) | Changing a scene, the theme, a control, a dialog or a panel. Holds the design-system rules. |
| [docs/encyclopedia.md](docs/encyclopedia.md) | Changing what a gene, mechanism, rate, cost or range does, or adding a term the player meets. |
| [docs/testing.md](docs/testing.md) | Running or writing tests, especially windowed (GPU) simulation tests, goldens and the software-GPU CI. |
| [docs/debugging.md](docs/debugging.md) | Diagnosing a report: the F12 debug log and the F3 timing overlay. |
| [docs/build-and-release.md](docs/build-and-release.md) | Rebuilding the native library, regenerating a generated file, exports, the release. |
| [docs/sources.md](docs/sources.md) | Before researching or citing a fact from published work. |
| [docs/adr/README.md](docs/adr/README.md) | Recording a decision (an ADR), or changing one an ADR holds. |

## Every change

Part of the change, done without asking:

- **Docs.** Rewrite every doc, comment, test header, encyclopedia entry and `GLOSSARY.md` term the change makes untrue. One source per rule and value: delete a restatement rather than update it. Tracked text is for any reader, in the present tense: no person, machine, session, plan or history (git holds that). Keep only what helps the next reader act; a replaced choice stays only where it stops a repeat (an ADR's Considered options).
- **Decisions.** Check the change against the three tests in [docs/adr/README.md](docs/adr/README.md#when-a-decision-gets-one); if it meets them, write its ADR or rewrite the ADR it changes.
- **Knowledge.** What the game does, why, and the figures that show it go in the repo (a doc, an ADR, a code comment, `GLOSSARY.md`), never only in an agent's own memory or working notes.
- **Tests and CI.** Add or update the test for changed behaviour; a new convention gets a test that fails when it is broken (check that it can fail). A new or renamed simulation test that fits the software-GPU list ([testing.md](docs/testing.md#the-tests-on-a-software-gpu)) goes into that list and `.github/workflows/sim-tests.yml`.
- **Clean up.** Leave nothing behind: temporary files and scripts, output outside the test folders, worktrees, branches, processes and scheduled tasks you started.
- **Report** what was not verified (a test not run, a platform or the software GPU not tried) and when the C++ changed (the other platforms' libraries come from `build-native.yml`). Pushing and running workflows are the maintainer's.

## Hard rules

- **Never edit a generated file** — `scenes/menu_theme.tres`, `docs/design-system.html`, `gpu/shaders/*.glsl`, `native/src/gpu_layout.h`, `scripts/model/motion_table.gd`. Edit its source and run the generator; the sources, commands and stale checks are in [docs/build-and-release.md#generated-files](docs/build-and-release.md#generated-files).
- **Saves are not stable.** The game is unreleased: write no code that reads old save formats (saves from before a format change may simply be rejected, and old-save handling weighs on no design or review), and do not back up, protect or report on the real `save.json` or `free_settings.json` in the user data folder, let alone edit them. Tests use scratch paths; generic tolerance of corrupt or odd values stays (it is tested).
- **Commit messages** are one short line in the present tense, third person ("Fixes source selection"), with no body and no attribution trailer.

## Conventions the tests enforce

- **All player-facing text** lives in `text/strings.cfg`: `Strings.t("section.key", args)` in code, `"@section.key"` in scenes, a comment above each key. `tests/strings_test.gd` checks that every key exists and that every raw file the game reads is covered by each export preset's `include_filter` (a raw file missing from an export makes the game show keys instead of words).
- **UI styling lives in the theme.** No per-node overrides, no styles or colours built in code, two typefaces, numeric settings through `ui/setting_row.tscn`. `tests/ui_lint_test.gd` fails on any of it; rules in [docs/interface.md](docs/interface.md#styling-rules).
- **A bup's name has one source** (`bup_names.gd`); build names nowhere else.
- **Facts from published work are cited by key** (`@Key`, as in `[search: @Biselli2020]`); `docs/sources.md` holds every source with its DOI and the facts taken from it — look there first, and a new source gets its entry in the same change (`tests/sources_test.gd` fails on a key with no entry and an entry nothing cites). Every new fact gets a key; some older lines name their source in prose or carry `[memory]`. An entry is written only from the verified source, never from recall: no author list, volume or locator typed from memory ("et al." or leave it out).
- **Free-mode defaults are goal mode's settings.** `StartConditions.new()` holds the defaults; goal mode's dish is `dish.strike(null)`, which uses it, so free mode differs only in letting them be changed (`tests/free_mode_test.gd`). A feature on in goal mode and a toggle in free mode is on by default there, and "reset to defaults" restores `StartConditions.new()`'s value.
- **GPU data layouts** are named once in `gpu/gpu_layout.gd`, never as numbers (`tests/sim_layout_test.gd`); see [docs/simulation.md](docs/simulation.md#layouts).
- **The code's layers point one way.** *Model* (`scripts/model/`): the biology's and the medium's value classes and constants, with no node, no `RenderingDevice` and no kernel or layout class. *Sim* (`scripts/sim/`, `gpu/`): the pooled world, its thread, backends, kernels, layouts and view rendering. *Screen* (`scripts/`, `ui/`, `scenes/`): the dish nodes, game flow, saving, screens and widgets. A script names the classes of its own layer and lower layers only, so a number the model or the sim reads is a constant of a model class, never of a dish or a screen. `tests/` and `tools/` may name anything. `tests/layer_lint_test.gd` fails on a breach and lists the few allowed exceptions with their reasons.

## The encyclopedia

Kept true, complete and to concepts: a change to what an entry says (a constant, cost, rate, mechanism, name or range) updates the entry in the same change, checked against the code, and a new gene, flag, mechanic, dish thing or term the player meets gets an entry (`scripts/encyclopedia.gd`, `[encyclopedia]` in `text/strings.cfg`). Entries never say what to click or press. The rest, including the two-part shape, is in [docs/encyclopedia.md](docs/encyclopedia.md).

## Running things

- How to run tests: [docs/testing.md](docs/testing.md#headless-tests). After adding a `class_name` script or a new asset run `godot --headless --path . --import`.
- After an interface change run the suite in [docs/interface.md](docs/interface.md#checks-after-a-change).
- Simulation tests are slow and windowed ([docs/testing.md](docs/testing.md#simulation-tests)).

## Gotchas

- GDScript: `%g` is not a supported format. Comparing a `String` to a `bool` with `==` is an error (check `is bool` first).
- `.uid` files are tracked.

## Agent skills

### Issue tracker

GitHub Issues in `ChrissiQ/ld60-bups-are-alive`, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default triage labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
