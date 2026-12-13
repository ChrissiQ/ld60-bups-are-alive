# Instructions for coding agents

Bups Are Alive is a realistic bacteria-evolution simulation and game: Godot 4.7 with GDScript, GPU compute shaders for the simulation; the only C++ is the family-tree store (`LineageStore`) and the graphics-memory query (`GpuMemory`). [README.md](README.md) says how to build and run it, [CONTRIBUTING.md](CONTRIBUTING.md) what a good change looks like, the table below where to read next.

## What the project is for

A laboratory for watching real evolution: bups eat, swim toward nutrient, divide, mutate and compete at real scales (micrometres, seconds), at speeds from real time to x10,000. When goals conflict, in this order:

1. **Watchable and fun at speed.** x10,000 is the most important performance target: measure anything that adds per-step cost there. A little speed may be traded for clear accuracy, not a large chunk.
2. **Accurate to real evolution.** A realistic *life* simulator, not an E. coli one: prefer the realistic mechanism over a gamey one, and say where realism was scaled for playability (mutation *rates* are raised, the *shape* of the spectrum stays realistic). A feature may come from another organism if the combined one is plausible and keeps its real costs.
3. Everything else.

- **The interface never locks up**, however many dishes or slow the simulation: slow the simulation or turn something off instead. Show a message only where the player must act.
- **No setting as a workaround.** If the player must change a setting for the game to work, that is a bug: get the value another way (graphics memory is read natively, `GpuMemory`).
- **Platform.** Performance is judged on Windows with a desktop gaming GPU. A cost elsewhere (Apple Silicon) and NVIDIA-only features are acceptable. Say what a figure was measured on, generically ("Windows, Direct3D 12").
- **Clocks and units.** Only real time and the simulation clock (playback speed multiplies it); show times with `SimClock.format`. Units are µm and seconds. "Metabolism" is a gene, nothing else.

## Where to read next

Some docs are long: list the headings (`grep -n '^#' <doc>`) and read only the sections your change touches.

| Read | When |
|---|---|
| [docs/simulation.md](docs/simulation.md) | Changing `gpu/`, `scripts/sim/`, `tests/sim/`, `tools/gpu/`, the views, dishes, memory limits or the kernels' biology. For shaders and layouts: "Changing the simulation". |
| [docs/interface.md](docs/interface.md) | Changing a scene, the theme, a control, a dialog, a panel or interface text. Run its [checks](docs/interface.md#checks-after-a-change) afterwards. |
| [docs/encyclopedia.md](docs/encyclopedia.md) | Changing what a gene, mechanism, rate, cost or range does, or adding a term the player meets. |
| [docs/testing.md](docs/testing.md) | Running or writing tests, goldens, the software-GPU CI. |
| [docs/debugging.md](docs/debugging.md) | Diagnosing a report: the F12 debug log, the F3 timing overlay. |
| [docs/build-and-release.md](docs/build-and-release.md) | The native library, generated files, exports, the release. |
| [docs/sources.md](docs/sources.md) | Before researching or citing published work. |
| [docs/adr/README.md](docs/adr/README.md) | Recording or changing a decision (an ADR). |

## Every change

Part of the change, done without asking:

- **Docs.** Rewrite every doc, comment, test header, encyclopedia entry and `GLOSSARY.md` term the change makes untrue. One source per rule and value: delete a restatement rather than update it. Write for any reader, in the present tense: no person, machine, session, plan or history. A replaced choice stays only where it stops a repeat (an ADR's Considered options).
- **Decisions.** If the change meets the three tests in [docs/adr/README.md](docs/adr/README.md#when-a-decision-gets-one), write its ADR or rewrite the one it changes.
- **Knowledge.** What the game does, why, and the figures that show it go in the repo, never only in an agent's notes.
- **Tests and CI.** Add or update the test for changed behaviour. A new convention gets a test; check that it can fail. A new or renamed simulation test that fits the software-GPU list ([testing.md](docs/testing.md#the-tests-on-a-software-gpu)) goes there and in `.github/workflows/sim-tests.yml`.
- **Clean up** what you started or made: temporary files, output outside the test folders, worktrees, branches, processes, scheduled tasks.
- **Report** what was not verified (tests not run, platforms not tried), and whether the C++ changed (`build-native.yml` builds the other platforms' libraries). Pushing and running workflows are the maintainer's.

## Hard rules

- **Never edit a generated file** — `scenes/menu_theme.tres`, `docs/design-system.html`, `gpu/shaders/*.glsl`, `gpu/kernel_table.gd`, `native/src/gpu_layout.h`, `scripts/model/motion_table.gd`. Edit its source and run the generator; the sources, commands and stale checks are in [docs/build-and-release.md#generated-files](docs/build-and-release.md#generated-files).
- **Saves are not stable.** The game is unreleased: write no code that reads old save formats, and give old saves no weight in a design or review. Never edit, back up or report on the real `save.json` or `free_settings.json` in the user data folder. Tests use scratch paths. Tolerance of corrupt or odd values stays (it is tested).
- **Commit messages** are one short line in the present tense, third person ("Fixes source selection"), with no body and no attribution trailer.

## Conventions the tests enforce

- **All player-facing text** lives in `text/strings.cfg`: `Strings.t("section.key", args)` in code, `"@section.key"` in scenes, a comment above each key. `tests/strings_test.gd` checks that every key exists and that every export includes the raw files the game reads ([build-and-release.md](docs/build-and-release.md)).
- **UI styling lives in the theme.** No per-node overrides, no styles or colours built in code, two typefaces, numeric settings through `ui/setting_row.tscn`. `tests/ui_lint_test.gd` fails on any of it; rules in [docs/interface.md](docs/interface.md#styling-rules).
- **A bup's name has one source** (`bup_names.gd`); build names nowhere else.
- **Facts from published work are cited by key** (`@Key`, as in `[search: @Biselli2020]`); every source has its entry in `docs/sources.md`, whose rules say how to cite and add one (`tests/sources_test.gd` fails on a key with no entry and an entry nothing cites).
- **Free-mode defaults are goal mode's settings.** `StartConditions.new()` holds them; goal mode's dish is `dish.strike(null)`, which uses it, and "reset to defaults" restores it (`tests/free_mode_test.gd`). A feature on in goal mode and a toggle in free mode is on by default there.
- **Each dish setting is named once**, in the table `StartConditions.SETTINGS`. Its key is the `StartConditions` var; its row holds the run range (what `Dish`'s setters, `set_params` and the codec accept), the chosen range (what a player can choose: setup screens, `from_dict`, `free_settings.json`), the scope (game, dish or start) and whether a running dish takes a change. `tests/settings_table_test.gd` checks the keys and every entry point's range; `tests/sim/core_calls_test.gd` checks `set_params`, which needs a GPU.
- **GPU data layouts** are named once in `gpu/gpu_layout.gd`, never as numbers (`tests/sim_layout_test.gd`); see [docs/simulation.md](docs/simulation.md#layouts).
- **The code's layers point one way.** A script names classes of its own layer and lower ones only, so a number the model or the sim reads is never a constant of a dish or a screen. `tests/` and `tools/` may name anything. `tests/layer_lint_test.gd` fails on a breach and lists the allowed exceptions. From the lowest:
  - *Model* (`scripts/model/`): value classes and constants of the biology and the medium; no node, `RenderingDevice`, kernel or layout class.
  - *Sim* (`scripts/sim/`, `gpu/`): the pooled world, its thread, backends, kernels, layouts, view rendering.
  - *Screen* (`scripts/`, `ui/`, `scenes/`): dish nodes, game flow, saving, screens, widgets.

## Gotchas

- After adding a `class_name` script or a new asset, run `godot --headless --path . --import`.
- GDScript: `%g` is not a supported format. Comparing a `String` to a `bool` with `==` is an error (check `is bool` first).
- `.uid` files are tracked.

## Agent skills

### Issue tracker

GitHub Issues in `ChrissiQ/ld60-bups-are-alive`, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default triage labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
