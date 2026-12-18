#!/usr/bin/env bash
# Check that the course city is running and that a rig is ready for the gap analysis.
#
# Usage: check-city.sh [RIG]
#
# Prints RIG=<name> and RIG_PATH=<path> on success. With no RIG, it picks the
# only rig there is. Reads only: it runs gc status and gc rig list.
#
# Exits 0 when ready, 2 when SFI_PATH, gc or jq is missing, 3 when the city
# isn't running, 4 when the rig isn't there or its task store isn't set up,
# 5 when there are several rigs and none was named, 6 when gc rig list fails
# or prints no rig list, and 7 when there is no city at $SFI_PATH/my-city.
set -euo pipefail

if [ -z "${SFI_PATH:-}" ]; then
  echo "SFI_PATH isn't set. Run the cohort page's course-folder step that saves it, then start the agent again from a new terminal." >&2
  exit 2
fi
for tool in gc jq; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "$tool isn't on PATH. The course's install steps put it there; run the course preflight to check." >&2
    exit 2
  fi
done

city="$SFI_PATH/my-city"
if [ ! -f "$city/city.toml" ]; then
  echo "No city at $city. The course's W3 step creates it." >&2
  exit 7
fi

# A stopped city still exits 0 with ok=true, so the two fields decide.
status=$(gc status --json --city "$city" 2>/dev/null) || status='{}'
if ! printf '%s' "$status" | jq -e '.controller.running == true and .health.usable == true' >/dev/null 2>&1; then
  echo "The city at $city isn't running. Start it with the course's start step (gc start, run in $city), then run this skill again." >&2
  exit 3
fi

if ! rigs=$(gc rig list --json --city "$city" 2>/dev/null) ||
  ! printf '%s' "$rigs" | jq -e '.rigs | type == "array"' >/dev/null 2>&1; then
  echo "gc rig list --json --city $city failed, so the city's rigs are unknown. Run it to see the error, then run this skill again." >&2
  exit 6
fi
# Rigs with a task store, one "name<TAB>path" line each.
ready=$(printf '%s' "$rigs" | jq -r '.rigs[]? | select(.hq != true and .beads != "not initialized") | "\(.name)\t\(.path)"')

wanted="${1:-}"
if [ -n "$wanted" ]; then
  line=$(printf '%s\n' "$ready" | awk -F '\t' -v name="$wanted" '$1 == name' | head -n 1)
  if [ -z "$line" ]; then
    echo "No rig named $wanted with its task store set up. Rigs ready now:" >&2
    printf '%s\n' "${ready:-  (none)}" | cut -f 1 | sed 's/^/  /' >&2
    echo "Run rig-setup to add a codebase." >&2
    exit 4
  fi
else
  count=$(printf '%s' "$ready" | grep -c . || true)
  if [ "$count" -eq 0 ]; then
    echo "The city has no rig with its task store set up. Run rig-setup to add your codebase first." >&2
    exit 4
  fi
  if [ "$count" -gt 1 ]; then
    echo "Several rigs are ready; name one:" >&2
    printf '%s\n' "$ready" | cut -f 1 | sed 's/^/  /' >&2
    exit 5
  fi
  line=$ready
fi

printf 'RIG=%s\nRIG_PATH=%s\n' "$(printf '%s' "$line" | cut -f 1)" "$(printf '%s' "$line" | cut -f 2)"
