#!/usr/bin/env bash
# Replay made-up factory runs through watch-run.sh with a stand-in gc and bd:
# a run that finishes, one that blocks, one that outlasts the time limit, and
# the usage errors. The stand-ins move each run one phase forward per
# gc events --watch call, so no city or task store is needed.
#
# Usage: self-test.sh
# Needs jq. Exit 0 when every check passes.
set -euo pipefail

scripts=$(cd "$(dirname "$0")" && pwd -P)
watch="$scripts/watch-run.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

export SFI_PATH="$tmp/sfi"
city="$SFI_PATH/my-city"
rig="$tmp/rigs/demo"
mkdir -p "$city" "$rig" "$tmp/bin"

cat > "$tmp/bin/gc" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$FAKE_DIR/calls"
case "$1 $2" in
  "rig list")
    [ ! -f "$FAKE_DIR/down" ] || exit 1
    jq -cn --arg city "$FAKE_CITY" --arg rig "$FAKE_RIG" \
      '{ok: true, rigs: [{name: "hq", path: $city, hq: true}, {name: "demo", path: $rig, hq: false, beads: "initialized"}]}' ;;
  "events --seq") cat "$FAKE_DIR/seq" ;;
  "events --watch")
    next=$(( $(cat "$FAKE_DIR/phase") + 1 ))
    if [ -f "$FAKE_DIR/events-$next.jsonl" ]; then
      echo "$next" > "$FAKE_DIR/phase"
      cat "$FAKE_DIR/events-$next.jsonl"
    else
      sleep 1
    fi ;;
  *) echo "stand-in gc: unexpected call: $*" >&2; exit 64 ;;
esac
EOF
cat > "$tmp/bin/bd" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
phase=$(cat "$FAKE_DIR/phase")
# The newest file of this kind at or below the current phase.
newest() {
  local n=$phase
  while [ "$n" -ge 0 ]; do
    if [ -f "$FAKE_DIR/$1-$n.json" ]; then
      cat "$FAKE_DIR/$1-$n.json"
      return 0
    fi
    n=$((n - 1))
  done
  return 1
}
case "$1" in
  show) [ "$PWD" = "$FAKE_RIG" ] && [ "$2" = "$(cat "$FAKE_DIR/run")" ] || exit 1; newest root ;;
  list) newest steps ;;
  *) echo "stand-in bd: unexpected call: $*" >&2; exit 64 ;;
esac
EOF
chmod +x "$tmp/bin/gc" "$tmp/bin/bd"
export PATH="$tmp/bin:$PATH" FAKE_CITY="$city" FAKE_RIG="$rig"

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
# has DESCRIPTION TEXT: the last command's output holds TEXT.
has() {
  if ! grep -qF -- "$2" "$tmp/out"; then
    echo "FAIL: $1: no line holds: $2" >&2
    sed 's/^/    /' "$tmp/out" >&2
    exit 1
  fi
  passed=$((passed + 1))
}
# lacks DESCRIPTION TEXT: the last command's output doesn't hold TEXT.
lacks() {
  if grep -qF -- "$2" "$tmp/out"; then
    echo "FAIL: $1: a line holds: $2" >&2
    sed 's/^/    /' "$tmp/out" >&2
    exit 1
  fi
  passed=$((passed + 1))
}

# scenario NAME RUN CURSOR: a made-up run, at its first phase.
scenario() {
  export FAKE_DIR="$tmp/$1"
  mkdir -p "$FAKE_DIR"
  echo "$2" > "$FAKE_DIR/run"
  echo "$3" > "$FAKE_DIR/seq"
  echo 0 > "$FAKE_DIR/phase"
  run=$2
}
# root PHASE STATUS METADATA: the run's root task, as bd show prints it.
root() {
  jq -cn --arg id "$run" --arg status "$2" --argjson extra "$3" \
    '[{id: $id, status: $status, metadata: ({"gc.kind": "workflow", "gc.var.artifact_root": "plans/demo/build"} + $extra)}]' \
    > "$FAKE_DIR/root-$1.json"
}
# step ID STEP_ID STATUS [WORKER] [METADATA]: one of the run's tasks.
step() {
  local extra=${5:-}
  [ -n "$extra" ] || extra='{}'
  jq -cn --arg id "$1" --arg step "$2" --arg status "$3" --arg who "${4:-}" --arg run "$run" --argjson extra "$extra" \
    '{id: $id, title: $step, status: $status, assignee: $who, metadata: ({"gc.root_bead_id": $run, "gc.step_id": $step} + $extra)}'
}
# steps PHASE STEP...: the run's tasks, as bd list prints them.
steps() {
  local phase=$1
  shift
  printf '%s\n' "$@" | jq -cs . > "$FAKE_DIR/steps-$phase.json"
}
# events PHASE EVENT...: what gc events --watch prints in that phase.
events() {
  local phase=$1
  shift
  printf '%s\n' "$@" > "$FAKE_DIR/events-$phase.jsonl"
}

# A build-basic run that finishes
scenario finished run-a1 100
root 0 open '{"gc.formula_name": "build-basic"}'
steps 0 "$(step s1 build-basic.prepare closed)" "$(step s2 build-basic.requirements in_progress worker-1)" \
  "$(step s3 build-basic.implement open)" "$(step s4 build-basic.review open)" \
  "$(step s5 build-basic.workflow-finalize open '' '{"gc.kind": "workflow-finalize"}')"
events 1 '{"seq":101,"type":"bead.updated","subject":"s2"}' \
  '{"seq":102,"type":"execution.step_completed","run_id":"run-a1","step_id":"build-basic.requirements","subject":"s2"}'
steps 1 "$(step s1 build-basic.prepare closed)" "$(step s2 build-basic.requirements closed)" \
  "$(step s3 build-basic.implement in_progress worker-2)" "$(step s4 build-basic.review open)" \
  "$(step s5 build-basic.workflow-finalize open '' '{"gc.kind": "workflow-finalize"}')"
events 2 '{"seq":103,"type":"mail.sent","actor":"worker-2","subject":"m1","message":"human","payload":{"message":{"to":"human","subject":"Two open questions recorded in plan.md"}}}' \
  '{"seq":104,"type":"mail.sent","actor":"mayor","subject":"m2","message":"worker-2","payload":{"message":{"to":"worker-2","subject":"between agents"}}}' \
  '{"seq":105,"type":"session.crashed","subject":"other-worker-9"}'
events 3 '{"seq":106,"type":"bead.closed","subject":"run-a1"}'
steps 3 "$(step s1 build-basic.prepare closed)" "$(step s2 build-basic.requirements closed)" \
  "$(step s3 build-basic.implement closed)" "$(step s4 build-basic.review closed)" \
  "$(step s5 build-basic.workflow-finalize closed '' '{"gc.kind": "workflow-finalize", "gc.outcome": "pass"}')"
root 3 closed '{"gc.formula_name": "build-basic", "gc.outcome": "pass"}'
expect 0 "a finished run exits 0" bash "$watch" --run run-a1 --rig demo --limit 60
has "the first line gives the run's state" "watching run run-a1 (build-basic) in rig demo: 1 of 4 steps finished; now: requirements (worker worker-1)"
has "a finished step is named" "finished: requirements"
has "a started step names its worker" "started: implement (worker worker-2)"
has "mail to the participant is reported" "mail for you from worker-2: Two open questions recorded in plan.md"
lacks "mail between agents stays quiet" "between agents"
lacks "a crash outside the run stays quiet" "other-worker-9"
has "a step that finished between reads is named" "finished: review"
lacks "the finalize task isn't a step" "workflow-finalize"
has "the last line names the report" "done: the run finished with outcome pass; its report is $rig/plans/demo/build/factory-run.md"

# A build-from-plan run that blocks
scenario blocked run-b2 200
root 0 open '{"gc.formula_name": "build-from-plan"}'
steps 0 "$(step t1 build-from-plan.prepare in_progress worker-3)"
events 1 '{"seq":201,"type":"execution.step_stalled","run_id":"run-b2","step_id":"build-from-plan.prepare","session_id":"worker-3","subject":"t1"}' \
  '{"seq":202,"type":"session.quarantined","subject":"worker-3"}'
steps 1 "$(step t1 build-from-plan.prepare closed '' '{"gc.outcome": "fail", "gc.failure_class": "methodology_incompatible"}')"
root 1 open '{"gc.formula_name": "build-from-plan", "gc.build.status": "blocked", "gc.blocked_reason": "unsupported-interaction-mode:never"}'
expect 2 "a blocked run exits 2" bash "$watch" --run run-b2 --rig demo --limit 60
has "a stalled step is reported" "stalled: prepare is claimed by session worker-3 but isn't running"
has "the run's quarantined worker is reported" "quarantined: worker session worker-3"
has "the failed step names its class" "failed: prepare (methodology_incompatible)"
has "the last line gives the reason, the files and the cursor" "blocked: unsupported-interaction-mode:never; 0 of 1 steps finished, 1 failed; files: $rig/plans/demo/build; once it's sorted, watch again with --after 202"

# A run that outlasts the time limit
scenario limit run-c3 300
root 0 open '{"gc.formula_name": "build-basic"}'
steps 0 "$(step u1 build-basic.implement in_progress worker-4)"
expect 3 "the time limit exits 3" bash "$watch" --run run-c3 --rig demo --limit 2
has "the last line gives the cursor" "time limit: the run is still going (0 of 1 steps finished; now: implement (worker worker-4)); watch again with --after 300"
expect 3 "a call resumes from a cursor" bash "$watch" --run run-c3 --rig demo --limit 1 --after 300
seq_reads=$(grep -c -- '^events --seq' "$FAKE_DIR/calls")
expect 0 "only the first call read the head cursor" test "$seq_reads" -eq 1

# Usage errors and a stopped city
expect 0 "--help prints the usage" bash "$watch" --help
has "the usage names the exit codes" "exit 2  the run is blocked and needs you"
expect 1 "--run is required" bash "$watch" --rig demo
expect 1 "--limit takes seconds" bash "$watch" --run run-c3 --rig demo --limit soon
expect 1 "an option needs its value" bash "$watch" --rig demo --run
expect 1 "the city is required without SFI_PATH" env -u SFI_PATH bash "$watch" --run run-c3 --rig demo
expect 1 "an unknown rig is refused" bash "$watch" --run run-c3 --rig nope
has "the refusal names the rig" "no rig named nope"
expect 1 "an unknown run is refused" bash "$watch" --run run-zz --rig demo
has "the refusal names the run" "no run run-zz"
touch "$FAKE_DIR/down"
expect 1 "a stopped city is reported" bash "$watch" --run run-c3 --rig demo
has "the report asks whether the city runs" "is the city running?"

# Every gc call names the city last
cat "$tmp"/*/calls > "$tmp/all-calls"
expect 0 "gc was called" test -s "$tmp/all-calls"
expect 0 "every gc call ends with --city and the city" bash -c '! grep -v -- " --city $1\$" "$2"' _ "$city" "$tmp/all-calls"

echo "self-test: $passed checks passed"
