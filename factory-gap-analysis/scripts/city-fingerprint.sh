#!/usr/bin/env bash
# Print one checksum over the course city's own files. Run it before and after
# the gap analysis: the same checksum shows the run changed nothing.
#
# Usage: city-fingerprint.sh
#
# Leaves out what changes while a city runs (.gc/ apart from site.toml, the task
# store in .beads/ and its lock file, the scheduled backups in .dolt-backup/, and
# gc's record of the skills it linked), docs/, where this skill writes its file,
# and Claude Code's .claude/settings.local.json, where your permission answers
# are saved.
set -euo pipefail

if [ -z "${SFI_PATH:-}" ]; then
  echo "SFI_PATH isn't set." >&2
  exit 2
fi
city="$SFI_PATH/my-city"
cd "$city"

checksum() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi
}

{
  find . \( -path ./.gc -o -path ./.beads -o -path ./.dolt-backup -o -path ./docs -o -path ./.git \) -prune -o \( -type f -o -type l \) -print |
    grep -vxF -e ./.beads.gate.lock -e ./.claude/settings.local.json -e ./.claude/skills/.gc-skill-ownership.json |
    LC_ALL=C sort |
    while IFS= read -r path; do
      if [ -L "$path" ]; then
        printf 'link %s %s\n' "$path" "$(readlink "$path")"
      else
        printf 'file %s %s\n' "$path" "$(checksum < "$path" | cut -d ' ' -f 1)"
      fi
    done
  if [ -f .gc/site.toml ]; then
    printf 'file ./.gc/site.toml %s\n' "$(checksum < .gc/site.toml | cut -d ' ' -f 1)"
  fi
} | checksum | cut -d ' ' -f 1
