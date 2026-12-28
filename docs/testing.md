# Testing

How the project's tests are run, what kinds there are, and how to run windowed (GPU) runs safely. What each simulation test checks is in the section it belongs to in [simulation.md](simulation.md); the interface suite is listed in [interface.md](interface.md#checks-after-a-change).

## Kinds of test

| Kind | Where | Needs | Speed |
|---|---|---|---|
| Headless | `tests/*_test.gd` | Nothing | Quick |
| Windowed simulation | `tests/sim/*_test.gd` | A window and a GPU | Slow |
| Software-GPU simulation | A subset of `tests/sim/` | Linux, the software Vulkan driver (lavapipe) | Slow; run in CI |
| Ad hoc checks | `tools/gpu/*.gd` | A window and a GPU | Varies; not exported |

`motion_table_test` is headless even though it checks simulation data.

## Headless tests

Each test is a script that prints an OK line or the failures. `tools/run_headless_tests.sh` runs them:

```
tools/run_headless_tests.sh                  # every test (logs in .godot/headless-tests, or HEADLESS_TEST_OUT)
tools/run_headless_tests.sh toolbar strings  # only these (a name with or without _test)
```

- It finds the tests by file name (`tests/*_test.gd`; `dialog_test` has a scene of the same name and runs as that scene), so a new test is picked up with no list to edit. Each runs as its own Godot process (`GODOT` names the binary, default `godot` on the PATH) with a timeout (`HEADLESS_TEST_TIMEOUT`, seconds), and writes its log to the folder named. It prints a line per test and a summary, and exits non-zero if any failed.
- A test counts as passed only when its log has its OK line and no `SCRIPT ERROR` line; the exit status is not read. A failed test's reason is the timeout, else its first `SCRIPT ERROR` line, else the first line that says what failed. A script error can leave a test hanging until the timeout.
- `.github/workflows/headless-tests.yml` (`headless-tests`) runs all of them on every push and pull request, after putting the Linux native library in place (cached; built only when its sources change) and importing the project; the logs are kept as an artifact.
- By hand, one test runs as `godot --headless --path . -s tests/<name>.gd` (a scene as `godot --headless --path . res://tests/dialog_test.tscn`).
- Run `godot --headless --path . --import` after adding a `class_name` script or a new asset.
- A headless run is given a 1280 x 720 window and ignores the saved preferences. Its simulation backend is the stub (see [simulation.md](simulation.md#overview)).

## Writing a test

Work out what the answer should be first, from sources or derivation, and use the test to confirm it once. Do not run a test in a loop to discover what is correct: write down the expected number and why, and size the sample so it can tell the effect from noise. A test's header does not repeat what its checks say: it gives an expected value only when the reason for the number is not obvious from the check. A tag beside a figure says where it comes from (`[derived]`, `[measured]`; see [CONTRIBUTING.md](../CONTRIBUTING.md#tests)).

Outcomes are deterministic for a seed ([simulation.md](simulation.md#overview)); timings are noisy on a busy machine, so compare variants in the same sitting.

## Simulation tests

Helpers for the windowed tests in `tests/sim/` are `sim_harness.gd`, `scenario.gd` and `smoke.gd`.

`tools/run_sim_tests.sh [test ...]` runs them (all, or the ones named) one after another through `tools/run_windowed.sh`, with a timeout each. A test passes when its run exits 0 and its log has no `SCRIPT ERROR` line (the OK line is not read). `run_windowed.sh` holds a lock so only one GPU run happens at a time. Nothing else may use the GPU during timings.

- **The shell is the platform's own, in a desktop session.** Terminal on macOS, Git Bash on Windows, a shell on Linux (under `xvfb-run -a -s "-screen 0 1280x720x24"` when there is no display). A Godot started outside the desktop session cannot make its window's swap chain: it logs `swap_chain_resize ... ERR_CANT_CREATE` (a test that only computes on its own device still passes). A shell of another system driving this system's Godot (WSL driving the Windows Godot) is not supported: the lock's process ids, its folder and the paths belong to one system.
- **The driver** is `RUN_SIM_DRIVER`, by default the platform's own: `metal` on macOS, `d3d12` on Windows, `vulkan` on Linux. On Linux with no GPU driver, point `VK_ICD_FILENAMES` at the software driver's file (as `sim-tests.yml` does).
- **A test with arguments** (its header lists them), or a script that is not a `*_test.gd`, runs as `tools/run_windowed.sh <log> -- --path . --rendering-driver <driver> -s tests/sim/<name>.gd -- <args>`.
- **The binary** is `RUN_WINDOWED_BIN`, by default the macOS application or `godot` on the PATH. The timeout per test is `RUN_SIM_TIMEOUT` and the logs go to `RUN_SIM_OUT` (see the script's header).

### Goldens

`goldens_test.gd` compares a run of each scenario (`SCENARIOS` in the test) with the golden files of the device it runs on, byte for byte: `validate_dynamics.gd gpu <scenario> 1 6` against `dynamics_pooled_<scenario>_seed1_6h.txt`. It is the check for a refactor that changes no behaviour.

- **A set per kind of device** ([why](adr/0005-goldens-are-compared-exactly-against-a-set-for-each-kind-of-device.md)): `tools/gpu/golden/<set>/`, the set named `<driver>-<kind>` by the test's `_device_set` (`metal-apple`, `d3d12-nvidia`, `vulkan-llvmpipe`).
- **A device with no set skips.** The test prints `SKIP` with the set's name and the folder to commit; it does not fail.
- **Recording a set.** On the device, run the test with `-- record` (`-- record=<folder>` writes the files into that folder instead); it writes the set's files and prints `RECORDED goldens_test`. Windowed, through the run lock:

  ```
  tools/run_windowed.sh <out> -- --path . --rendering-driver <driver> --position 6000,6000 -s tests/sim/goldens_test.gd -- record
  ```

  Record twice in separate runs and compare the files before committing one: a set that differs from run to run is a finding about that device, not a golden.
- **The `vulkan-llvmpipe` set is recorded on a software driver**, in CI on the pinned one or on another machine's lavapipe (see "The tests on a software GPU" for both, and why two recordings are compared): the pinned driver is the one CI checks the set against.
- **What a set checks.** A set checks a refactor against the code it was recorded from. A change that alters behaviour on purpose changes every set, and each is recorded again, on its own kind of device.

### Compiled kernels

`tools/compiled_kernels.gd` shows, with no GPU, whether an edit changed the compiled code of any compute kernel. It covers every kernel, where the goldens cover the ones a run uses, so it is the first check for an edit that should change nothing: record before it, then generate, import and compare.

```
godot --headless --path . -s tools/compiled_kernels.gd -- record=<file>
godot --headless --path . -s tools/compiled_kernels.gd -- compare=<file>
```

It prints each kernel that differs, then `COMPILED KERNELS OK` or `COMPILED KERNELS DIFFER`; `COMPILED KERNELS NOT READ` names kernels that are still to be generated or imported. What it leaves out and what it cannot see are in its header. A difference is not yet a changed result: an unused constant is one too. `goldens_test` judges that.

### Ad hoc checks

The checks in `tools/gpu/` (`game_check.gd`, `mem_check.gd`, `dishes_check.gd` and others) are not exported. On macOS run:

```
godot --path . --rendering-driver metal --position 6000,6000 -s tools/gpu/<script>.gd -- <args>
```

and send the output to a file.

### Windowed runs

Windowed runs for screenshots should be short, self-quitting and off-screen (`--position 6000,6000`). That position is off-screen only on a desktop that reaches that far; on a smaller one the system moves the window to a corner, partly in view.

The game manages its own window (full screen, or the project's maximized mode) unless it is headless, run from a script (`-s`), or given `--windowed` or `--resolution` (`UserSettings._window_is_managed`). A game started from the editor is managed, so the editor's `--position` does not leave it small.

A window that is not managed is kept as it was started for the run's first 10 s (`UserSettings.hold_windowed`, asked each frame by `PreferencesHook`). A window manager that lays windows out may resize a new window just after it opens, and a run measured in a window of another size, or with the pointer over the dish, is not the scene it claims. `tests/sim/interface_gate.gd` fails such a run.

### The tests on a software GPU

`.github/workflows/sim-tests.yml` runs these on a hosted Linux runner with no GPU, on the software Vulkan driver (lavapipe) under a virtual display (`xvfb-run`), by hand or as a job of the release:

`isolation_test`, `permutation_test`, `field_padding_test`, `continuation_test`, `conjugation_isolation_test`, `conjugation_rate_test`, `medium_isolation_test`, `near_lists_test`, `invariants_test`, `stats_test`, `faint_view_test`, `picture_steps_test`, `places_before_test`, `stale_read_test`, `size_growth_test`, `upkeep_growth_test`, `mutator_test`, `husk_room_test`, `core_test`, `fused_test`, `displacement_test`, `small_limit_test`, `goldens_test`.

- **No values recorded on another machine** (`goldens_test` apart, below). These tests need none: they compare runs made on the one device, or count. `conjugation_isolation_test` also expects a dish's donors to grow in number; `conjugation_rate_test` compares the transfers counted in long and in short steps; `invariants_test` and `stats_test` hold sums to tolerances that were not measured on this driver; `faint_view_test` compares the nutrient picture with a sum it works out itself; `size_growth_test` holds a ratio of doubling times to a bound set between two spreads measured on Apple Silicon, not on this driver; `upkeep_growth_test` compares a bup's growth and reserve, and what starving bups lose and how many die, with figures worked out from the constants; `mutator_test` counts the rare changes in mutators' daughters against the rates; `husk_room_test` counts husks and cloud slots; `core_test` compares runs on the one device and counts and sizes it works out itself; `fused_test` compares the fused passes with the lone kernels on the one device; `displacement_test` counts a slower line's bups far from a faster one against the count it started with, within bounds set between the runs with and without the local trim, compares the deaths of single steps with the count and growth over the limit, and compares what a cut limit takes from the two lines; `small_limit_test` counts the bups dishes with low limits hold against those limits and each step's deaths against the trim's number.
- **`goldens_test` and the pinned driver.** It checks against the `vulkan-llvmpipe` set. The runner image, the Mesa and LLVM packages and llvmpipe's vector width are pinned at the top of `sim-tests.yml` ([why](adr/0005-goldens-are-compared-exactly-against-a-set-for-each-kind-of-device.md)), and the workflow checks that it got them.
- **Recording the set.** Dispatch `sim-tests` from the Actions tab with `record_goldens` ticked: it runs `goldens_test.gd -- record` instead of the tests and uploads the files as the artifact `goldens-vulkan-llvmpipe`. Download it, put the files into `tools/gpu/golden/vulkan-llvmpipe/`, commit. Dispatch twice and compare the two artifacts byte for byte first: if runs on different runners differ, the CPU still reaches the bits and the set cannot be checked there. A new driver pin (a new `MESA_VERSION`, `LLVM_VERSION` or runner image) makes the set stale: record it again.
- **Recording it off CI.** CI records only a pushed branch, so a branch that is not pushed records the set on its own machine's lavapipe, windowed (`-- record=<folder>`, the driver in `VK_ICD_FILENAMES`, and `LP_NATIVE_VECTOR_WIDTH` as `sim-tests.yml` sets it), twice into separate folders. Only if the two agree byte for byte may they be committed, and the `sim-tests` run after the merge is what shows that the pinned driver gives the same bits. Another Mesa can differ: if it does, that run fails and the set is recorded again from it.
- **The build.** The workflow builds the Linux debug `LineageStore` itself (at `GODOT_CPP_COMMIT`) and first dispatches one trivial kernel in an empty project (`tools/ci/compute_probe.gd`, `tools/ci/probe_project/`). A failure there is the runner's, not the game's.
- **Passing.** A test counts as passed only when its OK line is in the log.
- **Adding a test.** The tests are split over jobs that run at once (the matrix in the workflow). A test added to `tests/sim/` runs there only when one of the parts names it; put it in the one that takes the least time.
- **Not run there: `motion_test`.** It takes many minutes on a software GPU and only has something new to say when the motion table or the code that brings the nutrient and the table to the swimming changes. `motion_table_test`, which CI runs on every push, fails until `motion_test` has passed with both as they are ([build-and-release.md](build-and-release.md#the-motion-table)).
- **Not run there: `shutdown_order_test`.** It checks that the main device's views hold no import of the simulation's textures once it stops. Only a driver that shares textures (Direct3D 12, Metal) has imports; on the byte path of the software driver the checks hold trivially, so it is meant to run windowed on one of those.
