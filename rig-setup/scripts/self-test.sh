#!/usr/bin/env bash
# Run rig-setup's scripts against made-up repositories, a local folder and a
# clone, with a stand-in gc that answers the way gc does and acts like bd's
# init (it commits when .beads/ isn't excluded). Everything happens under a
# temporary HOME, so no real city, Codex config or git config is touched.
#
# Usage: self-test.sh
# Needs git and jq. Exit 0 when every check passes.
set -euo pipefail

scripts=$(cd "$(dirname "$0")" && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

export HOME="$tmp/home" CODEX_HOME="$tmp/home/.codex" SFI_PATH="$tmp/sfi" FAKE_GC_DIR="$tmp/gc-state"
export GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=Tester GIT_AUTHOR_EMAIL=tester@example.com
export GIT_COMMITTER_NAME=Tester GIT_COMMITTER_EMAIL=tester@example.com
mkdir -p "$HOME" "$SFI_PATH/my-city" "$FAKE_GC_DIR" "$tmp/bin"
city="$SFI_PATH/my-city"
printf '[workspace]\nname = "my-city"\nprovider = "claude"\n' > "$city/city.toml"

cat > "$tmp/bin/gc" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$FAKE_GC_DIR/calls"
case "$1 $2" in
  "status --json")
    if [ -f "$FAKE_GC_DIR/down" ]; then
      echo '{"controller":{"running":false},"health":{"usable":false}}'
    else
      echo '{"controller":{"running":true},"health":{"usable":true}}'
    fi ;;
  "rig list")
    # Like gc's cache, a rig added a moment ago shows from the next call on.
    touch "$FAKE_GC_DIR/rigs" "$FAKE_GC_DIR/added"
    jq -cs '{ok: true, rigs: .}' "$FAKE_GC_DIR/rigs"
    cat "$FAKE_GC_DIR/added" >> "$FAKE_GC_DIR/rigs"
    : > "$FAKE_GC_DIR/added" ;;
  "rig add")
    if [ -f "$FAKE_GC_DIR/add-fails" ]; then
      echo "stand-in gc: rig add failed" >&2
      exit 2
    fi
    path=$3 name=$5
    mkdir -p "$path/.beads" "$path/.gc"
    echo "prefix: x" > "$path/.beads/config.yaml"
    printf '.dolt/\n' >> "$path/.gitignore"
    git -C "$path" add .gitignore 2>/dev/null || true
    if ! git -C "$path" check-ignore -q .beads/config.yaml; then
      git -C "$path" add -A
      git -C "$path" commit -qm "bd init: initialize beads issue tracking"
    fi
    jq -cn --arg n "$name" --arg p "$path" '{name: $n, path: $p, beads: "initialized"}' >> "$FAKE_GC_DIR/added"
    echo "Rig added." ;;
  *) echo "stand-in gc: unexpected call: $*" >&2; exit 64 ;;
esac
EOF
chmod +x "$tmp/bin/gc"
export PATH="$tmp/bin:$PATH"

passed=0
# expect RC DESCRIPTION COMMAND...: run COMMAND and require exit code RC.
expect() {
  local want=$1 what=$2 rc=0
  shift 2
  "$@" > "$tmp/out" 2>&1 || rc=$?
  if [ "$rc" -ne "$want" ]; then
    echo "FAIL: $what: exit $rc, expected $want" >&2
    sed 's/^/    /' "$tmp/out" >&2
    exit 1
  fi
  passed=$((passed + 1))
}
# require DESCRIPTION COMMAND...: the command must succeed.
require() {
  local what=$1
  shift
  if ! "$@" > /dev/null 2>&1; then
    echo "FAIL: $what" >&2
    exit 1
  fi
  passed=$((passed + 1))
}

new_repo() {
  git init -q -b main "$1"
  echo "# demo" > "$1/README.md"
  git -C "$1" add README.md
  git -C "$1" commit -qm "First commit"
}

# The city check
expect 0 "a running city passes" "$scripts/check-city.sh"
touch "$FAKE_GC_DIR/down"
expect 1 "a stopped city fails though gc status exits 0" "$scripts/check-city.sh"
rm "$FAKE_GC_DIR/down"
expect 1 "a folder with no city.toml fails" "$scripts/check-city.sh" "$tmp"

# A local folder with a tracked .gitignore
folder="$tmp/code/shop-api"
new_repo "$folder"
echo "node_modules/" > "$folder/.gitignore"
git -C "$folder" add .gitignore
git -C "$folder" commit -qm "Ignore dependencies"
expect 1 "a subfolder of a repository is refused" "$scripts/prepare-repo.sh" folder "$tmp/code" main
expect 1 "the wrong branch is refused" "$scripts/prepare-repo.sh" folder "$folder" trunk
echo "draft" > "$folder/notes.txt"
expect 1 "uncommitted changes are refused" "$scripts/prepare-repo.sh" folder "$folder" main
rm "$folder/notes.txt"
expect 0 "a clean folder on its default branch is ready" "$scripts/prepare-repo.sh" folder "$folder" main
exclude="$folder/.git/info/exclude"
require "the exclude file lists the task store" grep -qxF /.beads/ "$exclude"
require "a tracked .gitignore isn't excluded" bash -c '! grep -qxF /.gitignore "$1"' _ "$exclude"
lines=$(wc -l < "$exclude")
expect 0 "a second run is accepted" "$scripts/prepare-repo.sh" folder "$folder" main
require "a second run adds no lines" test "$(wc -l < "$exclude")" -eq "$lines"
head_before=$(git -C "$folder" rev-parse HEAD)
expect 0 "the folder becomes a rig" "$scripts/add-rig.sh" "$folder" shop-api main
require "no commit was made" test "$(git -C "$folder" rev-parse HEAD)" = "$head_before"
require "the tracked .gitignore is back as committed" git -C "$folder" diff --quiet HEAD -- .gitignore
expect 0 "running the add again only checks" "$scripts/add-rig.sh" "$folder" shop-api main
other="$tmp/code/other"
new_repo "$other"
expect 1 "a rig name already used for another folder is refused" "$scripts/add-rig.sh" "$other" shop-api main

touch "$FAKE_GC_DIR/add-fails"
expect 1 "a failed gc rig add is a check failure, even when gc exits 2" "$scripts/add-rig.sh" "$other" other main
require "the failed add is explained" grep -qF "gc rig add failed" "$tmp/out"
rm "$FAKE_GC_DIR/add-fails"

# The same add without the exclude file is caught
expect 1 "a rig added without the exclude file fails its checks" "$scripts/add-rig.sh" "$other" other main

# A clone of a repository that tracks no .gitignore
new_repo "$tmp/src"
git clone -q --bare "$tmp/src" "$tmp/remote.git"
expect 1 "a clone inside the city is refused" "$scripts/prepare-repo.sh" clone "$tmp/remote.git" main "$city/inside"
expect 0 "the address is cloned beside the city" "$scripts/prepare-repo.sh" clone "$tmp/remote.git" main "$SFI_PATH/billing"
clone="$SFI_PATH/billing"
require "origin's HEAD names the default branch" test "$(git -C "$clone" symbolic-ref --short refs/remotes/origin/HEAD)" = origin/main
require "an untracked .gitignore is excluded" grep -qxF /.gitignore "$clone/.git/info/exclude"
expect 1 "a clone into an existing folder is refused" "$scripts/prepare-repo.sh" clone "$tmp/remote.git" main "$clone"
expect 0 "the clone becomes a rig" "$scripts/add-rig.sh" "$clone" billing main

# Every gc call names the city last
require "gc was called" test -s "$FAKE_GC_DIR/calls"
require "every gc call ends with --city and the city" bash -c '! grep -v -- " --city $1\$" "$2"' _ "$city" "$FAKE_GC_DIR/calls"

# Codex trust, against the temporary CODEX_HOME only
expect 0 "a city on another provider needs no trust entry" "$scripts/codex-trust.sh" "$clone"
require "nothing was written for it" test ! -e "$CODEX_HOME/config.toml"
sed -i.bak 's/^provider = "claude"$/provider = "codex"/' "$city/city.toml"
expect 0 "a Codex city gets a trust entry" "$scripts/codex-trust.sh" "$clone"
expect 0 "a second run is accepted" "$scripts/codex-trust.sh" "$clone"
require "the entry appears once" test "$(grep -cxF "[projects.\"$clone\"]" "$CODEX_HOME/config.toml")" -eq 1
require "the entry trusts the folder" grep -qxF 'trust_level = "trusted"' "$CODEX_HOME/config.toml"
sed -i.bak 's/^provider = "codex"$/  provider = "codex"  # provider note  /' "$city/city.toml"
expect 0 "a Codex provider line with a trailing comment is accepted" "$scripts/codex-trust.sh" "$folder"
require "the commented provider line still trusts a new folder" grep -qxF "[projects.\"$folder\"]" "$CODEX_HOME/config.toml"
printf "[workspace]\n  provider = 'codex'  # provider note  \n" > "$city/city.toml"
single_quoted="$tmp/code/single-quoted"
mkdir -p "$single_quoted"
expect 0 "a single-quoted Codex provider is accepted" "$scripts/codex-trust.sh" "$single_quoted"
require "the single-quoted provider trusts a new folder" grep -qxF "[projects.\"$single_quoted\"]" "$CODEX_HOME/config.toml"
expect 0 "a second single-quoted run is accepted" "$scripts/codex-trust.sh" "$single_quoted"
require "the single-quoted entry appears once" test "$(grep -cxF "[projects.\"$single_quoted\"]" "$CODEX_HOME/config.toml")" -eq 1

echo "self-test: $passed checks passed"
