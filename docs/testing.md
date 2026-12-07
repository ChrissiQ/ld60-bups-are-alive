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
- A test counts as passed only when its OK line is in its log; the exit status is not read. A script error can leave a test hanging until the timeout.
- `.github/workflows/headless-tests.yml` (`headless-tests`) runs all of them on every push and pull request, after putting the Linux native library in place (cached; built only when its sources change) and importing the project; the logs are kept as an artifact.
- By hand, one test runs as `godot --headless --path . -s tests/<name>.gd` (a scene as `godot --headless --path . res://tests/dialog_test.tscn`).
- Run `godot --headless --path . --import` after adding a `class_name` script or a new asset.
- A headless run is given a 1280 x 720 window and ignores the saved preferences. Its simulation backend is the stub (see [simulation.md](simulation.md#overview)).

## Writing a test

Work out what the answer should be first, from sources or derivation, and use the test to confirm it once. Do not run a test in a loop to discover what is correct: write down the expected number and why, and size the sample so it can tell the effect from noise. Where a test's header lists expected values, a tag beside a figure says where it comes from (`[derived]`, `[measured]`; see [CONTRIBUTING.md](../CONTRIBUTING.md#tests)).

Outcomes are deterministic for a seed ([simulation.md](simulation.md#overview)); timings are noisy on a busy machine, so compare variants in the same sitting.

## Simulation tests

Helpers for the windowed tests in `tests/sim/` are `sim_harness.gd`, `scenario.gd` and `smoke.gd`.

`tools/run_sim_tests.sh [test ...]` runs them (all, or the ones named) one after another through `tools/run_windowed.sh`, with a timeout each. `run_windowed.sh` holds a lock so only one GPU run happens at a time. Nothing else may use the GPU during timings.

- **The shell is the platform's own, in a desktop session.** Terminal on macOS, Git Bash on Windows, a shell on Linux (under `xvfb-run -a -s "-screen 0 1280x720x24"` when there is no display). A Godot started outside the desktop session cannot make its window's swap chain: it logs `swap_chain_resize ... ERR_CANT_CREATE` (a test that only computes on its own device still passes). A shell of another system driving this system's Godot (WSL driving the Windows Godot) is not supported: the lock's process ids, its folder and the paths belong to one system.
- **The driver** is `RUN_SIM_DRIVER`, by default the platform's own: `metal` on macOS, `d3d12` on Windows, `vulkan` on Linux. On Linux with no GPU driver, point `VK_ICD_FILENAMES` at the software driver's file (as `sim-tests.yml` does).
- **The binary** is `RUN_WINDOWED_BIN`, by default the macOS application or `godot` on the PATH. The timeout per test is `RUN_SIM_TIMEOUT` and the logs go to `RUN_SIM_OUT` (see the script's header).

### Goldens

`goldens_test.gd` compares a run of each scenario (`SCENARIOS` in the test) with the golden files of the device it runs on, byte for byte: `validate_dynamics.gd gpu <scenario> 1 6` against `dynamics_pooled_<scenario>_seed1_6h.txt`. It is the check for a refactor that changes no behaviour.

- **A set per kind of device.** A run is deterministic per seed on one machine, but another GPU or driver gives other bits, so the files live in a folder per set, `tools/gpu/golden/<set>/`. The set is `<driver>-<kind>`: the rendering driver Godot is using (`metal`, `d3d12`, `vulkan`) and the device's vendor in lower case (`apple`, `nvidia`, `amd`, `intel`), or for a software driver the driver's own name (`llvmpipe`, the first word of its device name). The driver is in the name because it decides the arithmetic as much as the hardware does. The vendor, not the card, is the unit: two cards of one vendor on one driver are taken to give the same bits, and the first card that does not shows as a failure. The test reads the driver and the device from the `RenderingDevice` the simulation runs on (`get_device_vendor_name()`, `get_device_name()`); only that the adapter is a CPU comes from the main adapter (`RenderingDevice` does not report it).
- **A device with no set skips.** The test prints `SKIP` with the set's name and the folder to commit; it does not fail.
- **Recording a set.** On the device, run the test with `-- record` (`-- record=<folder>` writes the files into that folder instead); it writes the set's files and prints `RECORDED goldens_test`. Windowed, through the run lock:

  ```
  tools/run_windowed.sh <out> -- --path . --rendering-driver <driver> --position 6000,6000 -s tests/sim/goldens_test.gd -- record
  ```

  Record twice in separate runs and compare the files before committing one: a set that differs from run to run is a finding about that device, not a golden.
- **The `vulkan-llvmpipe` set is recorded in CI**, on the pinned software driver (see "The tests on a software GPU"), never by hand: another machine's Mesa gives other bits.
- **What a set checks.** A set checks a refactor against the code it was recorded from. A change that alters behaviour on purpose changes every set, and each is recorded again, on its own kind of device.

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

`isolation_test`, `permutation_test`, `field_padding_test`, `continuation_test`, `conjugation_isolation_test`, `medium_isolation_test`, `near_lists_test`, `invariants_test`, `stats_test`, `faint_view_test`, `picture_steps_test`, `places_before_test`, `stale_read_test`, `size_growth_test`, `husk_room_test`, `core_test`, `fused_test`, `goldens_test`.

- **No values recorded on another machine** (`goldens_test` apart, below). These tests need none: they compare runs made on the one device, or count. `conjugation_isolation_test` also expects a dish's donors to grow in number; `invariants_test` and `stats_test` hold sums to tolerances that were not measured on this driver; `faint_view_test` compares the nutrient picture with a sum it works out itself; `size_growth_test` holds a ratio of doubling times to a bound set between two spreads measured on Apple Silicon, not on this driver; `husk_room_test` counts husks and cloud slots; `core_test` compares runs on the one device and counts and sizes it works out itself; `fused_test` compares the fused passes with the lone kernels on the one device.
- **`goldens_test` and the pinned driver.** It checks against the `vulkan-llvmpipe` set, recorded by the workflow on the same driver, and skips (and so passes) until that set is committed. What decides llvmpipe's bits is fixed in `sim-tests.yml`: the runner image (`ubuntu-24.04`, not `ubuntu-latest`), the exact `mesa-vulkan-drivers` and `libllvm17t64` versions, and `LP_NATIVE_VECTOR_WIDTH=256`. The two packages are the versions of the 24.04 release; Ubuntu's later builds go to its updates, never over the release's, so the pinned versions stay in the package index for the life of the release (a version taken from the updates would leave the index when the next build replaces it). The width is pinned because llvmpipe takes it from the CPU by default (the CPU's widest vector, capped at 256 bits; `util_get_cpu_caps()->max_vector_bits` in Mesa's `lp_bld_init`), the runners' CPUs differ, and a run at 128 bits gives other bits than one at 256 (measured on Mesa 26.0 with `GALLIUM_OVERRIDE_CPU_CAPS=sse4.1`, which makes llvmpipe use 128; the lack of AVX2 and FMA alone changed nothing). The workflow checks that the installed versions are the pinned ones and that the device name reports the width.
- **Recording the set.** Dispatch `sim-tests` from the Actions tab with `record_goldens` ticked: it runs `goldens_test.gd -- record` instead of the tests and uploads the files as the artifact `goldens-vulkan-llvmpipe`. Download it, put the files into `tools/gpu/golden/vulkan-llvmpipe/`, commit. Dispatch twice and compare the two artifacts byte for byte first: runs on runners with different CPUs that agree show the pinned width fixes the bits across them; if they differ, the CPU still reaches the bits and the set cannot be checked there. A new driver pin (a new `MESA_VERSION`, `LLVM_VERSION` or runner image) makes the set stale: record it again.
- **The build.** The workflow builds the Linux debug `LineageStore` itself (at `GODOT_CPP_COMMIT`) and first dispatches one trivial kernel in an empty project (`tools/ci/compute_probe.gd`, `tools/ci/probe_project/`). A failure there is the runner's, not the game's.
- **Passing.** A test counts as passed only when its OK line is in the log.
- **Adding a test.** A test added to `tests/sim/` runs there only when the workflow's list names it.
- **Not run there: `shutdown_order_test`.** It checks that the main device's views hold no import of the simulation's textures once it stops. Only a driver that shares textures (Direct3D 12, Metal) has imports; on the byte path of the software driver the checks hold trivially, so it is meant to run windowed on one of those.
