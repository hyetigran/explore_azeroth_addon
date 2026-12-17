#!/usr/bin/env sh
# Offline check for the dev loop: parse every Lua file, then run the probe
# against a stubbed WoW API. Catches syntax errors and nil-indexing before a
# change costs a game launch. Run from the repo root.
#
# Needs Lua on PATH (`brew install lua`). WoW runs 5.1 and this is 5.5, so the
# parse is a smoke test, not a guarantee -- 5.1-only constructs would still slip
# through. It has caught everything so far.
set -e

for f in ExploreAzeroth/Core.lua ExploreAzeroth/Data/*.lua; do
	printf '%-44s' "$f"
	luac -p "$f" && echo "parse ok"
done

echo
echo "--- probe dry run (stubbed API; 'explored' is faked, so sweep mismatches are expected) ---"
lua tools/probe-harness.lua
