#!/usr/bin/env bash
# Run factory-gap-analysis's scripts against a made-up city and course folder,
# with a stand-in gc that answers the way gc 1.5.2 does. Everything happens
# under a temporary folder, so no real city is read or touched.
#
# Usage: self-test.sh
# Needs jq. Exit 0 when every check passes.
set -euo pipefail

scripts=$(cd "$(dirname "$0")" && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

export SFI_PATH="$tmp/sfi" FAKE_GC_DIR="$tmp/gc-state"
city="$SFI_PATH/my-city"
mkdir -p "$city/agents/mayor" "$city/.gc/runtime" "$FAKE_GC_DIR" "$tmp/bin"
printf '[workspace]\nname = "my-city"\n' > "$city/city.toml"
echo "mayor prompt" > "$city/agents/mayor/prompt.template.md"

cat > "$tmp/bin/gc" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
state=$FAKE_GC_DIR
case "$1 $2" in
  "status --json")
    if [ -f "$state/down" ]; then
      echo '{"ok":true,"controller":{"running":false},"health":{"usable":false}}'
    else
      echo '{"ok":true,"controller":{"running":true},"health":{"usable":true}}'
    fi ;;
  "rig list")
    [ ! -f "$state/rig-list-fails" ] || exit 1
    cat "$state/rigs.json" ;;
  "import list")
    [ ! -f "$state/import-fails" ] || exit 1
    cat "$state/imports.txt" ;;
  "formula list")
    echo '{"ok":true,"formulas":[{"name":"build-base","source":"/c/gascity/formulas/build-base.formula.toml"},{"name":"review","source":"/c/gascity/formulas/review.formula.toml"},{"name":"mol-dog-backup","source":"/c/examples/bd/formulas/mol-dog-backup.toml"}]}' ;;
  "formula show")
    jq -cn --arg n "$3" '{ok: true, name: $n, description: ($n + " checks a change.\nLaunch inputs follow.")}' ;;
  "agent list")
    echo '{"ok":true,"agents":[{"name":"mayor","qualified_name":"mayor","scope":null,"pool":{"min":0,"max":-1},"suspended":false},{"name":"run-operator","qualified_name":"demo/gc.run-operator","scope":"rig","pool":{"min":0,"max":-1},"suspended":false}]}' ;;
  "order list")
    echo '{"ok":true,"orders":[{"name":"dolt-health","trigger":"cooldown","interval":"30s","exec":"gc dolt health","enabled":true}]}' ;;
  "skill list")
    echo '{"ok":true,"count":1,"entries":[{"name":"core.gc-work","source":"core"}]}' ;;
  *) echo "stand-in gc: unexpected call: $*" >&2; exit 64 ;;
esac
EOF
chmod +x "$tmp/bin/gc"
export PATH="$tmp/bin:$PATH"

printf 'bd\thttps://example.com/gascity/examples/bd\tsha:1\ncve\t%s/course/packs/cve-fixes\t\n' "$SFI_PATH" > "$FAKE_GC_DIR/imports.txt"
rigs() {
  jq -cn --argjson rigs "$1" '{ok: true, rigs: ([{name: "my-city", hq: true, beads: "initialized"}] + $rigs)}' > "$FAKE_GC_DIR/rigs.json"
}

passed=0
failures=0
# check WANT_RC DESCRIPTION COMMAND...: run COMMAND, require exit WANT_RC, keep its output in $out.
check() {
  local want=$1 what=$2 rc=0
  shift 2
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -eq "$want" ]; then
    passed=$((passed + 1))
  else
    echo "FAIL: $what: exit $rc, expected $want" >&2
    printf '%s\n' "$out" | sed 's/^/  /' >&2
    failures=$((failures + 1))
  fi
}
# contains DESCRIPTION TEXT: require TEXT in the last check's output.
contains() {
  if grep -qF -- "$2" <<< "$out"; then
    passed=$((passed + 1))
  else
    echo "FAIL: $1: output lacks: $2" >&2
    failures=$((failures + 1))
  fi
}
lacks() {
  if grep -qF -- "$2" <<< "$out"; then
    echo "FAIL: $1: output has: $2" >&2
    failures=$((failures + 1))
  else
    passed=$((passed + 1))
  fi
}

# check-city.sh
check 2 "check-city without SFI_PATH" env -u SFI_PATH bash "$scripts/check-city.sh"
check 7 "check-city with no city" env SFI_PATH="$tmp/nowhere" bash "$scripts/check-city.sh"
contains "check-city names the step that creates the city" "W3"
touch "$FAKE_GC_DIR/down"
rigs '[]'
check 3 "check-city on a stopped city" bash "$scripts/check-city.sh"
rm "$FAKE_GC_DIR/down"
check 4 "check-city with no rig" bash "$scripts/check-city.sh"
rigs "[{\"name\":\"demo\",\"path\":\"$SFI_PATH/demo\",\"hq\":false,\"beads\":\"initialized\"},{\"name\":\"raw\",\"path\":\"$SFI_PATH/raw\",\"hq\":false,\"beads\":\"not initialized\"}]"
check 0 "check-city picks the only ready rig" bash "$scripts/check-city.sh"
contains "check-city prints the rig" "RIG=demo"
contains "check-city prints its path" "RIG_PATH=$SFI_PATH/demo"
check 4 "check-city on a rig whose store isn't set up" bash "$scripts/check-city.sh" raw
check 4 "check-city on a missing rig" bash "$scripts/check-city.sh" nope
rigs "[{\"name\":\"demo\",\"path\":\"$SFI_PATH/demo\",\"hq\":false,\"beads\":\"initialized\"},{\"name\":\"api\",\"path\":\"$SFI_PATH/api\",\"hq\":false,\"beads\":\"initialized\"}]"
check 5 "check-city with two rigs and no name" bash "$scripts/check-city.sh"
contains "check-city lists the rigs" "api"
check 0 "check-city with two rigs and a name" bash "$scripts/check-city.sh" api
contains "check-city picks the named rig" "RIG=api"
touch "$FAKE_GC_DIR/rig-list-fails"
check 6 "check-city with a failed rig list" bash "$scripts/check-city.sh"
lacks "check-city doesn't read a failed rig list as no rig" "rig-setup"
rm "$FAKE_GC_DIR/rig-list-fails"
cp "$FAKE_GC_DIR/rigs.json" "$tmp/rigs.json"
echo "not json" > "$FAKE_GC_DIR/rigs.json"
check 6 "check-city with an unreadable rig list" bash "$scripts/check-city.sh"
mv "$tmp/rigs.json" "$FAKE_GC_DIR/rigs.json"

# read-factory.sh
check 0 "read-factory" bash "$scripts/read-factory.sh"
contains "read-factory notes the missing manifest" "missing: $city/docs/SOFTWARE_FACTORY_MANIFEST.md"
contains "read-factory lists formulas" "build-base mol-dog-backup review"
contains "read-factory lists rig agents" "demo/gc.run-operator"
contains "read-factory lists orders" "dolt-health"
contains "read-factory lists skills" "core.gc-work"
touch "$FAKE_GC_DIR/import-fails"
check 6 "read-factory with a failed read" bash "$scripts/read-factory.sh"
contains "read-factory names the failed read" "gc import list --city $city"
rm "$FAKE_GC_DIR/import-fails"

# list-candidates.sh
check 0 "list-candidates with no course folder" bash "$scripts/list-candidates.sh"
contains "list-candidates falls back to the gascity formulas" "SOURCE=gascity-formulas"
contains "list-candidates gives a formula's first description line" "review checks a change."
lacks "list-candidates leaves out base formulas" "build-base"
lacks "list-candidates leaves out other packs' formulas" "mol-dog-backup"
mkdir -p "$SFI_PATH/course/capabilities" "$SFI_PATH/course/packs/cve-fixes" "$SFI_PATH/course/packs/qa-review"
printf '# Capability 9 · QA Review\n' > "$SFI_PATH/course/capabilities/09-qa-review.md"
touch "$SFI_PATH/course/packs/cve-fixes/pack.toml" "$SFI_PATH/course/packs/qa-review/pack.toml"
printf '# qa-review Pack\n' > "$SFI_PATH/course/packs/qa-review/README.md"
check 0 "list-candidates with a course folder" bash "$scripts/list-candidates.sh"
contains "list-candidates finds the course folder" "COURSE=$SFI_PATH/course"
contains "list-candidates lists a capability page" "capabilities/09-qa-review.md	Capability 9 · QA Review"
contains "list-candidates marks an imported pack" "packs/cve-fixes	imported"
contains "list-candidates marks a pack not imported" "packs/qa-review	not imported	qa-review Pack"

# city-fingerprint.sh
check 0 "city-fingerprint" bash "$scripts/city-fingerprint.sh"
before=$out
mkdir -p "$city/docs" "$city/.dolt-backup"
echo "rows" > "$city/docs/gap-analysis-demo.md"
echo "state" > "$city/.gc/runtime/state"
echo "backup" > "$city/.dolt-backup/manifest"
check 0 "city-fingerprint after writes it ignores" bash "$scripts/city-fingerprint.sh"
if [ "$out" = "$before" ]; then passed=$((passed + 1)); else echo "FAIL: city-fingerprint changed for docs/, .gc/ or .dolt-backup/" >&2; failures=$((failures + 1)); fi
echo "new" > "$city/agents/new.md"
check 0 "city-fingerprint after a new agent file" bash "$scripts/city-fingerprint.sh"
if [ "$out" != "$before" ]; then passed=$((passed + 1)); else echo "FAIL: city-fingerprint missed a new agent file" >&2; failures=$((failures + 1)); fi

if [ "$failures" -gt 0 ]; then
  echo "self-test: $failures check(s) failed, $passed passed" >&2
  exit 1
fi
echo "self-test: all $passed checks passed"
