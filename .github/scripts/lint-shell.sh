#!/usr/bin/env bash
# Lint every tracked shell script with ShellCheck: files ending in .sh, and
# files whose first line is a sh or bash shebang.
#
# Usage:
#   lint-shell.sh              lint the repository
#   lint-shell.sh --self-test  prove the script selection and ShellCheck both work
set -euo pipefail

if ! command -v shellcheck >/dev/null 2>&1; then
  echo "shellcheck not found on PATH" >&2
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Print the shell scripts git tracks under the current folder, each ending in a NUL.
list_scripts() {
  local file first shebang='^#!.*[/ ](ba)?sh([[:space:]]|$)'
  git ls-files -z > "$tmp/files"
  while IFS= read -r -d '' file; do
    [ -f "$file" ] || continue
    first=$(LC_ALL=C head -n 1 -- "$file" | tr -d '\0')
    if [[ $file == *.sh || $first =~ $shebang ]]; then
      printf '%s\0' "$file"
    fi
  done < "$tmp/files"
}

if [ "${1:-}" = "--self-test" ]; then
  repo="$tmp/repo"
  mkdir "$repo"
  git -C "$repo" init -q
  # shellcheck disable=SC2016 # the fixtures are written out unexpanded
  printf '#!/usr/bin/env bash\necho "$1"\n' > "$repo/clean.sh"
  # shellcheck disable=SC2016
  printf '#!/usr/bin/env -S bash -e\necho $1\n' > "$repo/unquoted"
  printf '#!/bin/bash\r\necho ok\r\n' > "$repo/crlf-tool"
  printf '#!/usr/bin/env python3\nprint(1)\n' > "$repo/tool"
  printf '#!/bin/zsh\necho ok\n' > "$repo/zsh-tool"
  git -C "$repo" add .
  (cd "$repo" && list_scripts) > "$tmp/selected"
  if ! printf 'clean.sh\0crlf-tool\0unquoted\0' | cmp -s - "$tmp/selected"; then
    echo "self-test: selected $(tr '\0' ' ' < "$tmp/selected")instead of clean.sh crlf-tool unquoted" >&2
    exit 1
  fi
  if ! shellcheck "$repo/clean.sh"; then
    echo "self-test: shellcheck failed a clean script" >&2
    exit 1
  fi
  shellcheck "$repo/unquoted" >/dev/null 2>&1 && rc=0 || rc=$?
  if [ "$rc" -ne 1 ]; then
    echo "self-test: shellcheck exited $rc on an unquoted variable, where 1 means it found the problem" >&2
    exit 1
  fi
  echo "self-test: selection picks .sh files and sh or bash shebangs; shellcheck passes a clean script and fails an unquoted variable"
  exit 0
fi

top=$(git rev-parse --show-toplevel)
cd "$top"
list_scripts > "$tmp/scripts"
scripts=()
while IFS= read -r -d '' file; do
  scripts+=("$file")
done < "$tmp/scripts"

if [ "${#scripts[@]}" -eq 0 ]; then
  echo "no shell scripts found, though this script is one" >&2
  exit 1
fi
shellcheck -- "${scripts[@]}"
echo "shellcheck: no findings in ${#scripts[@]} script(s)"
