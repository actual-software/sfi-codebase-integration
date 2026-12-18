#!/usr/bin/env bash
# Get a codebase ready to become a rig, then list the factory's files in its
# local exclude file, before `gc rig add` runs, so bd and gc never commit
# under the participant's name.
#
# Usage:
#   prepare-repo.sh folder PATH BRANCH         a working copy already on this computer
#   prepare-repo.sh clone ADDRESS BRANCH DEST  clone ADDRESS into DEST, beside the city
#
# A folder must be the top of a git repository, on BRANCH, with nothing
# uncommitted. A clone must land in a folder that doesn't exist yet, outside
# the city. Prints the repository's path on the last line.
# Exit 0 when ready, 1 when a check fails, 2 on a usage problem.
set -euo pipefail

usage() {
  sed -n '6,8p' "$0" | sed 's/^# \{0,3\}//' >&2
  exit 2
}

fail() {
  echo "$*" >&2
  exit 1
}

# The paths gc and bd create in a rig, each anchored at the top of the
# repository. gc's skill links are named one by one, so a project's own
# .claude/ or .agents/ files still show in git status.
EXCLUDES=(
  /.beads/
  /.beads.gate.lock
  /.gc/
  /worktrees/
  /.claude/skills/.gc-skill-ownership.json
  "/.claude/skills/core.gc-*"
  /.claude/skills/gascity.mayor
  /.claude/skills/gc.mayor
  /.agents/skills/.gc-skill-ownership.json
  "/.agents/skills/core.gc-*"
  /.agents/skills/gascity.mayor
  /.agents/skills/gc.mayor
  /.codex/hooks.json
  /docs/PROJECT_OVERVIEW.md
  /docs/PROJECT_MANIFEST.md
  /docs/.agents/
  /docs/.claude/
  /docs/skills-lock.json
)

# Append each exclude line the repository doesn't list yet, plus /.gitignore
# when the project tracks none (bd creates one).
write_excludes() {
  local repo=$1 file line added=0 lines=("${EXCLUDES[@]}")
  file=$(git -C "$repo" rev-parse --path-format=absolute --git-path info/exclude)
  mkdir -p "$(dirname "$file")"
  touch "$file"
  if ! git -C "$repo" ls-files --error-unmatch .gitignore >/dev/null 2>&1; then
    lines+=(/.gitignore)
  fi
  for line in "${lines[@]}"; do
    if ! grep -qxF -- "$line" "$file"; then
      if [ "$added" -eq 0 ]; then
        # Start on a line of its own even when the file lacks a final newline.
        if [ -s "$file" ] && [ -n "$(tail -c 1 "$file")" ]; then echo >> "$file"; fi
        echo "# Gas City factory files, kept out of git on this computer" >> "$file"
      fi
      printf '%s\n' "$line" >> "$file"
      added=$((added + 1))
    fi
  done
  echo "exclude file: $added line(s) added to $file"
}

# Fail when PATH sits inside the city folder.
outside_city() {
  local path=$1 city
  [ -n "${SFI_PATH:-}" ] || return 0
  [ -d "$SFI_PATH/my-city" ] || return 0
  city=$(cd "$SFI_PATH/my-city" && pwd -P)
  case "$path/" in
    "$city"/*) fail "$path is inside the city folder $city. A rig lives beside the city, never inside it." ;;
  esac
}

mode=${1:-}
case "$mode" in
  folder)
    [ $# -eq 3 ] || usage
    path=$2 branch=$3
    [ -d "$path" ] || fail "no folder at $path"
    path=$(cd "$path" && pwd -P)
    top=$(git -C "$path" rev-parse --show-toplevel 2>/dev/null) || fail "$path is not a git repository"
    top=$(cd "$top" && pwd -P)
    [ "$top" = "$path" ] || fail "$path is inside the git repository $top. Use the repository's top folder."
    outside_city "$path"
    current=$(git -C "$path" branch --show-current)
    [ "$current" = "$branch" ] || fail "$path is on branch '${current:-a detached HEAD}', not $branch. Switch to $branch first (git switch $branch)."
    if [ -n "$(git -C "$path" status --short)" ]; then
      git -C "$path" status --short >&2
      fail "$path has uncommitted changes (listed above). Commit or stash them first."
    fi
    ;;
  clone)
    [ $# -eq 4 ] || usage
    address=$2 branch=$3 dest=$4
    [ ! -e "$dest" ] || fail "$dest already exists. Pick another rig name, or use that folder as a local folder."
    parent=$(dirname "$dest")
    [ -d "$parent" ] || fail "no folder at $parent"
    dest="$(cd "$parent" && pwd -P)/$(basename "$dest")"
    outside_city "$dest"
    git clone --branch "$branch" -- "$address" "$dest" || fail "git clone failed for $address"
    git -C "$dest" remote set-head origin "$branch"
    path=$dest
    ;;
  *)
    usage
    ;;
esac

write_excludes "$path"
echo "ready: $path"
