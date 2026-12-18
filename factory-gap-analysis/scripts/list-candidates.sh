#!/usr/bin/env bash
# List what could be added to the factory. From the course folder when it's
# there: the capability pages and the optional packs, each pack marked imported
# or not. Otherwise: the gascity formulas the city already holds, with the first
# line of each one's description.
#
# Usage: list-candidates.sh
#
# The course folder is the first of $SFI_PATH and the folders directly inside it
# that holds both capabilities/ and packs/. Reads only. The first line printed is
# SOURCE=course-folder, followed by COURSE=<folder>, or SOURCE=gascity-formulas.
# Exits 0 on success, 2 when SFI_PATH, gc or jq is missing, and 6 when the
# city's lists can't be read.
set -euo pipefail

if [ -z "${SFI_PATH:-}" ]; then
  echo "SFI_PATH isn't set." >&2
  exit 2
fi
for tool in gc jq; do
  command -v "$tool" >/dev/null 2>&1 || { echo "$tool isn't on PATH." >&2; exit 2; }
done

city="$SFI_PATH/my-city"

# The first "# " heading of a Markdown file, or nothing.
title_of() {
  [ -f "$1" ] || return 0
  sed -n 's/^# //p' "$1" | head -n 1
}

course=""
for dir in "$SFI_PATH" "$SFI_PATH"/*/; do
  dir=${dir%/}
  if [ -d "$dir/capabilities" ] && [ -d "$dir/packs" ]; then
    course=$dir
    break
  fi
done

if [ -n "$course" ]; then
  echo "SOURCE=course-folder"
  echo "COURSE=$course"
  if ! imports=$(gc import list --city "$city" 2>/dev/null); then
    echo "gc import list failed, so imported packs can't be told apart" >&2
    exit 6
  fi
  echo
  echo "## Capability pages in $course/capabilities"
  for page in "$course"/capabilities/*.md; do
    [ -f "$page" ] || continue
    printf '%s\t%s\n' "capabilities/$(basename "$page")" "$(title_of "$page")"
  done
  echo
  echo "## Packs in $course/packs: folder, imported or not, title"
  for dir in "$course"/packs/*/; do
    [ -f "$dir/pack.toml" ] || continue
    name=$(basename "$dir")
    state="not imported"
    # An import line names the pack as its binding or ends its source in packs/<name>.
    if grep -Eq "^${name}[[:space:]]|/packs/${name}([/[:space:]]|\$)" <<< "$imports"; then
      state="imported"
    fi
    printf '%s\t%s\t%s\n' "packs/$name" "$state" "$(title_of "$dir/README.md")"
  done
  exit 0
fi

echo "SOURCE=gascity-formulas"
if ! formulas=$(gc formula list --json --city "$city" 2>/dev/null); then
  echo "gc formula list failed" >&2
  exit 6
fi
echo
echo "## gascity formulas in the city: name, first line of its description"
# Base formulas only hold shared steps for the others, so they're left out.
names=$(printf '%s' "$formulas" | jq -r '.formulas[]? | select((.source // "") | test("/gascity/formulas/")) | .name | select(endswith("-base") | not)' | sort)
for name in $names; do
  description=$(gc formula show "$name" --json --city "$city" 2>/dev/null | jq -r '.description // "" | split("\n")[0]' 2>/dev/null || true)
  printf '%s\t%s\n' "$name" "${description:-(no description)}"
done
