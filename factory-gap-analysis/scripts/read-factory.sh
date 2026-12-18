#!/usr/bin/env bash
# Print a compact summary of what the course city's factory holds today: its
# imports, formulas, agents, orders and skills, and the factory manifest's date.
#
# Usage: read-factory.sh
#
# Reads only. Every gc call ends with --city, so it acts on the course city
# whatever folder it runs from. Exits 0 when every read worked, 2 when SFI_PATH,
# gc or jq is missing, and 6 when a read failed (the summary names it).
set -euo pipefail

if [ -z "${SFI_PATH:-}" ]; then
  echo "SFI_PATH isn't set." >&2
  exit 2
fi
for tool in gc jq; do
  command -v "$tool" >/dev/null 2>&1 || { echo "$tool isn't on PATH." >&2; exit 2; }
done

city="$SFI_PATH/my-city"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=()

# Save one gc read's output to $tmp/<name>; an empty file and a note mean it failed.
read_gc() {
  local name=$1
  shift
  if ! gc "$@" --city "$city" > "$tmp/$name" 2>/dev/null; then
    : > "$tmp/$name"
    failed+=("gc $* --city $city")
  fi
}

read_gc imports import list
read_gc formulas formula list --json
read_gc agents agent list --json
read_gc orders order list --json
read_gc skills skill list --json

manifest="$city/docs/SOFTWARE_FACTORY_MANIFEST.md"
echo "## Factory manifest"
if [ -f "$manifest" ]; then
  echo "$manifest, last changed $(date -r "$manifest" '+%Y-%m-%d %H:%M')"
else
  echo "missing: $manifest (rig-setup writes it)"
fi

echo
echo "## Imports (gc import list): binding, source, version"
cat "$tmp/imports"

echo
echo "## Formulas (gc formula list)"
jq -r '.formulas[]?.name' "$tmp/formulas" 2>/dev/null | sort | paste -sd ' ' - || true

echo
echo "## Agents (gc agent list): name, scope, pool max"
jq -r '.agents[]? | [(.qualified_name // .name), (.scope // "-"), (.pool.max // "-" | tostring)] + (if .suspended then ["suspended"] else [] end) | join("\t")' "$tmp/agents" 2>/dev/null | sort || true

echo
echo "## Orders (gc order list): name, trigger, when, formula or command"
jq -r '.orders[]? | [(.scoped_name // .name), (.trigger // "-"), (.interval // .schedule // .on // "-" | tostring), (.formula // .exec // "-")] + (if .enabled == false then ["disabled"] else [] end) | join("\t")' "$tmp/orders" 2>/dev/null | sort || true

echo
echo "## Skills (gc skill list): name, source"
jq -r '.entries[]? | [.name, (.source // "-")] | join("\t")' "$tmp/skills" 2>/dev/null | sort || true

if [ "${#failed[@]}" -gt 0 ]; then
  echo
  echo "## Reads that failed"
  printf '%s\n' "${failed[@]}"
  exit 6
fi
