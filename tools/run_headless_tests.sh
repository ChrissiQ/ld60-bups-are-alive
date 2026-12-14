#!/bin/bash
# Runs the headless tests (tests/*_test.gd; a test with a scene of the same name, tests/*_test.tscn, runs as that
# scene), each as its own Godot process with a timeout, one after another.
# A test passes when its log has its OK line (a line, not indented, with the word OK in it) and no line with
# SCRIPT ERROR; its exit status is not read. A failed test's FAIL line gives the reason: the timeout, else the first
# SCRIPT ERROR line, else the first line that says what failed. Prints one line per test and a summary; exits 1 if any failed.
# Usage: tools/run_headless_tests.sh [test ...]
#   A test is named with or without "_test"; with none named, every test runs.
# Env: GODOT (the binary, default "godot"), HEADLESS_TEST_TIMEOUT (seconds a test may take, default 300),
#      HEADLESS_TEST_OUT (the log folder, default <project>/.godot/headless-tests).
# Works with the bash 3.2 and the tools macOS ships.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"
TIMEOUT="${HEADLESS_TEST_TIMEOUT:-300}"
# Exported: bash does not export a SHELL it set itself, and on Windows a test that starts a shell needs SHELL to find it.
export SHELL="${SHELL:-$BASH}"

out_dir="${HEADLESS_TEST_OUT:-$ROOT/.godot/headless-tests}"
mkdir -p "$out_dir" || exit 2
cd "$ROOT" || exit 2

# Every test, found by its file name; a script that has a scene of the same name is run as the scene.
names=""
for file in tests/*_test.gd; do
	names="$names $(basename "$file" .gd)"
done
if [ $# -gt 0 ]; then
	for want in "$@"; do
		case " $names " in
			*" ${want%_test}_test "*) ;;
			*) echo "run_headless_tests: no test named $want" >&2; exit 2 ;;
		esac
	done
fi

passed=0
failed=0
failed_names=""
for name in $names; do
	if [ $# -gt 0 ]; then
		picked=0
		for want in "$@"; do
			[ "${want%_test}_test" = "$name" ] && picked=1
		done
		[ "$picked" -eq 1 ] || continue
	fi
	log="$out_dir/$name.log"
	if [ -f "tests/$name.tscn" ]; then
		target="res://tests/$name.tscn"
		run=("$GODOT" --headless --path "$ROOT" "$target")
	else
		run=("$GODOT" --headless --path "$ROOT" -s "tests/$name.gd")
	fi

	started=$(date +%s)
	"${run[@]}" >"$log" 2>&1 &
	pid=$!
	# The watchdog stops only the process started above, once the timeout is over.
	(
		sleep "$TIMEOUT" &
		nap=$!
		trap 'kill "$nap" 2>/dev/null; exit 0' TERM
		wait "$nap" && kill -9 "$pid" 2>/dev/null
	) >/dev/null 2>&1 &
	dog=$!
	{ wait "$pid"; } 2>/dev/null
	status=$?
	kill "$dog" 2>/dev/null
	wait "$dog" 2>/dev/null
	seconds=$(( $(date +%s) - started ))

	script_error="$(grep -m1 'SCRIPT ERROR' "$log" || true)"
	if [ -z "$script_error" ] && grep -E '^[^[:space:]]' "$log" | grep -Eq '(^|[[:space:]])OK([[:space:]]|$)'; then
		printf 'ok    %s (%ss)\n' "$name" "$seconds"
		passed=$((passed + 1))
	else
		if [ "$status" -eq 137 ]; then
			why="killed after the ${TIMEOUT}s timeout"
		elif [ -n "$script_error" ]; then
			why="$script_error"
		else
			why="$(grep -m1 -E '^  - |FAIL|ERROR' "$log" || true)"
			[ -n "$why" ] || why="no OK line (exit $status)"
		fi
		printf 'FAIL  %s (%ss): %s\n' "$name" "$seconds" "$why"
		failed=$((failed + 1))
		failed_names="$failed_names $name"
	fi
done

echo "headless tests: $passed passed, $failed failed (logs in $out_dir)"
if [ "$failed" -ne 0 ]; then
	echo "failed:$failed_names"
	exit 1
fi
