#!/usr/bin/env bash
# Add a prepared repository to the course city as a rig, put back a tracked
# .gitignore that bd edits, and check the result: no new commit, nothing in
# git status, and the rig listed with its task store initialized.
#
# Usage: add-rig.sh PATH NAME BRANCH
# Run prepare-repo.sh on PATH first. The city is $SFI_PATH/my-city.
# Exit 0 when the rig passes every check, 1 when one fails, 2 on a usage problem.
set -euo pipefail

if [ $# -ne 3 ]; then
  sed -n '6,7p' "$0" | sed 's/^# //' >&2
  exit 2
fi
if [ -z "${SFI_PATH:-}" ]; then
  echo "SFI_PATH is unset. Set it to your course folder and run again." >&2
  exit 2
fi
city="$SFI_PATH/my-city"
path=$(cd "$1" && pwd -P)
name=$2
branch=$3

# Print the rig list's entry for NAME as one line of JSON, or nothing.
rig_entry() {
  gc rig list --json --city "$city" | jq -c --arg n "$1" '.rigs[]? | select(.name == $n)'
}

failed=0
check() {
  if [ "$1" = ok ]; then
    echo "ok:   $2"
  else
    echo "FAIL: $2" >&2
    failed=1
  fi
}

existing=$(rig_entry "$name") || { echo "gc rig list failed for $city" >&2; exit 1; }
before=$(git -C "$path" rev-parse HEAD)
if [ -n "$existing" ]; then
  listed=$(printf '%s' "$existing" | jq -r '.path')
  if [ "$(cd "$listed" 2>/dev/null && pwd -P)" != "$path" ]; then
    echo "the city already has a rig named $name, at $listed. Pick another name." >&2
    exit 1
  fi
  echo "$name is already a rig at $path, so only the checks run"
else
  if ! (cd "$city" && gc rig add "$path" --name "$name" --default-branch "$branch" --city "$city"); then
    echo "gc rig add failed" >&2
    exit 1
  fi
fi

if git -C "$path" ls-files --error-unmatch .gitignore >/dev/null 2>&1; then
  git -C "$path" checkout HEAD -- .gitignore
fi

after=$(git -C "$path" rev-parse HEAD)
subject=$(git -C "$path" log -1 --format=%s)
if [ "$after" = "$before" ] && [ "$subject" != "bd init: initialize beads issue tracking" ]; then
  check ok "no new commit on $branch (top: $subject)"
else
  check fail "a commit appeared on $branch: '$subject'. The exclude file was missed; remove that commit before going on."
fi

dirty=$(git -C "$path" status --short)
if [ -z "$dirty" ]; then
  check ok "git status --short prints nothing"
else
  printf '%s\n' "$dirty" >&2
  check fail "git status --short lists the files above"
fi

# gc rig list reads a cache, so a rig added a moment ago can take a few
# seconds to appear.
entry="" store=""
for _ in $(seq 30); do
  entry=$(rig_entry "$name") || entry=""
  store=$(printf '%s' "$entry" | jq -r '.beads // empty' 2>/dev/null) || store=""
  [ "$store" = initialized ] && break
  sleep 2
done
if [ -z "$entry" ]; then
  check fail "gc rig list still doesn't show $name after a minute"
elif [ "$store" = initialized ]; then
  check ok "gc rig list shows $name with its task store initialized"
else
  check fail "gc rig list shows $name, but its task store reads '${store:-nothing}'"
fi

exit "$failed"
