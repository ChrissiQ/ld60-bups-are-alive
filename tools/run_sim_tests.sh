#!/bin/bash
# Runs the windowed simulation tests (tests/sim/*_test.gd, needing a GPU) one after another,
# each through tools/run_windowed.sh (the run lock) with a timeout each.
# A test passes when its run exits 0 and its log ($out_dir/<test>.txt) has no SCRIPT ERROR line; a run that exits 0 with
# one is reported as failed. The OK line is not read.
# Usage: tools/run_sim_tests.sh [test ...]
#   A test is named with or without "_test"; with none named, every test runs.
# Run it from a shell of the platform the Godot binary is for, in a session that has a desktop: Terminal
# on macOS, Git Bash on Windows, a shell on Linux (with no display, under
# `xvfb-run -a -s "-screen 0 1280x720x24"`, and with the software driver's file in VK_ICD_FILENAMES if
# no GPU driver is installed). A Godot started outside the desktop session cannot make its window's swap
# chain (it logs `swap_chain_resize ... ERR_CANT_CREATE`). A shell of another system driving that
# system's Godot (the Windows Godot from WSL, say) is not supported: the lock, the process ids and the
# paths belong to one system.
# Env: RUN_SIM_DRIVER (the rendering driver Godot is asked for; default: metal on macOS, d3d12 on
#      Windows, vulkan on Linux), RUN_SIM_TIMEOUT (seconds per test, default 1800), RUN_SIM_OUT
#      (output folder, default <project>/.godot/sim-tests); the lock and binary variables of
#      run_windowed.sh apply (on Windows and Linux set RUN_WINDOWED_BIN, or have godot on the PATH).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out_dir="${RUN_SIM_OUT:-$ROOT/.godot/sim-tests}"
cd "$ROOT" || exit 1

if [ -z "${RUN_SIM_DRIVER:-}" ]; then
	case "$(uname -s)" in
		Darwin) RUN_SIM_DRIVER=metal ;;
		MINGW* | MSYS* | CYGWIN*) RUN_SIM_DRIVER=d3d12 ;;
		*) RUN_SIM_DRIVER=vulkan ;;
	esac
fi

shopt -s nullglob
tests=()
for t in tests/sim/*_test.gd; do
	if [ $# -eq 0 ]; then
		tests+=("$t")
		continue
	fi
	for want in "$@"; do
		[ "${want%_test}_test" = "$(basename "$t" .gd)" ] && tests+=("$t")
	done
done
for want in "$@"; do
	[ -f "tests/sim/${want%_test}_test.gd" ] || { echo "run_sim_tests: no test named $want" >&2; exit 2; }
done
if [ ${#tests[@]} -eq 0 ]; then
	echo "run_sim_tests: no windowed tests in tests/sim"
	exit 0
fi

mkdir -p "$out_dir"
failed=0
for t in "${tests[@]}"; do
	name="$(basename "$t" .gd)"
	echo "== $t"
	RUN_TIMEOUT="${RUN_SIM_TIMEOUT:-1800}" "$ROOT/tools/run_windowed.sh" "$out_dir/$name.txt" -- \
		--path "$ROOT" --rendering-driver "$RUN_SIM_DRIVER" --position 6000,6000 -s "$t"
	status=$?
	if [ "$status" -eq 0 ] && grep -Fq 'SCRIPT ERROR' "$out_dir/$name.txt" 2>/dev/null; then
		failed=$((failed + 1))
		echo "FAILED $t (a script error in its log)"
	elif [ "$status" -ne 0 ]; then
		failed=$((failed + 1))
		echo "FAILED $t (exit $status)"
	fi
done

if [ "$failed" -ne 0 ]; then
	echo "run_sim_tests: $failed of ${#tests[@]} failed"
	exit 1
fi
echo "run_sim_tests: all ${#tests[@]} passed"
