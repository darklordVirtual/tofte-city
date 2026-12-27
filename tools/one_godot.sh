#!/bin/sh
# Run one windowed Godot at a time on this machine (8 GB, shared GPU): several
# game windows at once make all of them slow. Usage: tools/one_godot.sh <godot args>
# Waits for the lock, runs `godot "$@"`, releases the lock. A lock whose owner
# process is gone is taken over.
LOCK="$(cd "$(dirname "$0")/.." && pwd)/.godot-window.lock"
while ! mkdir "$LOCK" 2>/dev/null; do
	owner=$(cat "$LOCK/pid" 2>/dev/null)
	if [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null; then
		rm -rf "$LOCK"
		continue
	fi
	sleep 3
done
echo $$ > "$LOCK/pid"
trap 'rm -rf "$LOCK"' EXIT INT TERM
nice -n 10 godot "$@"
