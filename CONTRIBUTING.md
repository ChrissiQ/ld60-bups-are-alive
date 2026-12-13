# Contributing

Thanks for wanting to help. Bug reports, ideas and pull requests are all welcome.

## Reporting a problem or suggesting something

Open an issue. For a bug, say what you did, what you expected, and what happened; the platform, the game version (the release tag) and, for anything about the simulation, the dish settings (size, nutrient, bloom, feed) help a lot. A screenshot is worth a paragraph.

## Setting up

Follow "Build and run from source" in the [README](README.md). The C++ lineage store must be compiled once for your platform before the game will run from the editor.

## What a good change looks like

- **Keep it small and focused.** One change per pull request. If it is big, open an issue first so we can agree on the approach.
- **The simulation aims to be realistic.** Prefer the real mechanism over a gamey one, and say in the pull request where something was scaled for playability. Speed matters too: the top playback speed (x10,000) is a feature, so a change that adds per-step cost should come with a measurement.
- **Player-facing text** goes in `text/strings.cfg` (`Strings.t("section.key")` in code, `"@section.key"` in scenes; `text/names.txt` holds random names), never as a literal. If a built game shows raw keys like `menu.title`, those files are missing from the export: the export presets' `include_filter` must contain `text/*`.
- **The encyclopedia** (`[encyclopedia]` in `text/strings.cfg`, order in `scripts/encyclopedia.gd`) explains the game's terms: what a thing is in real life, and how it works in the game. It does not say what to click (that is the tutorial's). A change that alters what an entry says updates the entry, a new feature or term gets one, and anything about real biology is checked against sources and says where the game departs from it.
- **Interface styling** goes through the theme in `scenes/menu_theme.tres` (use a `theme_type_variation`, or add one there). No per-node overrides, no colours or styles in code. The theme is generated from `design/tokens.json`: edit the token there, run `python3 tools/gen_theme.py` and `python3 tools/gen_design.py` (which Python to run: [docs/build-and-release.md](docs/build-and-release.md#generated-files); the second rewrites the design system page, `docs/design-system.html`), then `godot --headless --path . --import`. Never edit the generated files; `design_tokens_test` fails when one is stale.
- **Match the code around you:** naming, comment density and idiom. Comments say why, not what.
- **Tests:** add or update a test for behaviour you change. The interface tests are quick and catch most slips (`ui_lint_test`, `strings_test`, `fonts_test`, `screens_test`, `settings_test`, `toolbar_test`, `free_mode_test`, `tutorial_test`); the simulation tests need a GPU and are slow, so run the ones your change can affect. How to run them is under "Tests" below. Please do not leave temporary test files behind.
- **Model changes:** where the model lives is in `docs/simulation.md` (Overview); after a kernel change (`gpu/src/`) regenerate the shaders and run the windowed tests under `tests/sim/`.
- **Motion table:** `scripts/model/motion_table.gd` is generated (`tools/gen_motion_table.gd`: windowed runs of many seeds, hours of GPU time, then a headless combine; its header has the commands). Regenerate it when `motion_table_test` says it is stale.
- **C++ changes** (only `LineageStore` and `GpuMemory` are C++): rebuild for your platform and say in the pull request that the C++ changed; the other platforms' libraries come from the release workflow.

`AGENTS.md` has the full list of project conventions and gotchas (it is written for coding agents, but it is just as useful for people).

## Tests

Headless scripts in `tests/`, each prints an OK line or the failures. `tools/run_headless_tests.sh [test ...]` runs all of them, or the ones named; CI runs all of them on every push (`.github/workflows/headless-tests.yml`):

```
tools/run_headless_tests.sh ui_lint strings dialog
```

The quick ones cover the interface (`ui_lint_test`, `strings_test`, `fonts_test`, `screens_test`, `settings_test`, `toolbar_test`, `free_mode_test`, `tutorial_test`, `dish_codec_test`). The simulation ones (`tests/sim/`, run by `tools/run_sim_tests.sh`) open a window, need a GPU and are slow (a release runs some of them on a software Vulkan driver first: `.github/workflows/sim-tests.yml`); `motion_table_test` checks the generated motion table. Run `godot --headless --path . --import` after adding a `class_name` script.

Where a test's header lists expected values, a tag beside a figure says where it comes from: `[derived]` is worked out from the code's rules and constants, `[measured]` was read from a run (the text beside it says of what, and on what where that matters). Work out what a test should find before it first runs; do not fit an expectation to the test's own output.

A fact taken from published work is cited by its key in [docs/sources.md](docs/sources.md) (`[search: @Biselli2020]`), which says how to cite and what each tag means; a new source gets its entry there in the same change, and `tests/sources_test.gd` checks the keys. Some older lines still name their source in prose.

## Commits and pull requests

- Commit messages are one short line in the present tense, third person: "Fixes source selection", "Adds a layers panel".
- In the pull request, say what changed and why, and how you checked it.

## License

By contributing you agree that your contribution is licensed under the project's [MIT License](LICENSE).
