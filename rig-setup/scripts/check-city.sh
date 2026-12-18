#!/usr/bin/env bash
# Check that the course city is up. `gc status` exits 0 for a stopped city
# too, so this reads its JSON: the controller must be running and the city
# usable.
#
# Usage: check-city.sh [CITY]    (default: $SFI_PATH/my-city)
# Exit 0 when the city is up, 1 when it isn't, 2 when SFI_PATH, gc or jq is missing.
set -euo pipefail

city="${1:-}"
if [ -z "$city" ]; then
  if [ -z "${SFI_PATH:-}" ]; then
    echo "SFI_PATH is unset. Set it to your course folder (~/software-factory-intensive by default) and run again." >&2
    exit 2
  fi
  city="$SFI_PATH/my-city"
fi
for tool in gc jq; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "$tool is not on PATH." >&2
    exit 2
  fi
done

if [ ! -f "$city/city.toml" ]; then
  echo "no city at $city: there is no city.toml in it" >&2
  exit 1
fi
if ! status=$(gc status --json --city "$city" 2>/dev/null); then
  echo "gc status failed for $city" >&2
  exit 1
fi
running=$(printf '%s' "$status" | jq -r '.controller.running == true' 2>/dev/null) || running=unreadable
usable=$(printf '%s' "$status" | jq -r '.health.usable == true' 2>/dev/null) || usable=unreadable

if [ "$running" = true ] && [ "$usable" = true ]; then
  echo "city up: $city"
  exit 0
fi
echo "city not up: $city (controller running: $running, usable: $usable)" >&2
exit 1
