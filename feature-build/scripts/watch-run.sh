#!/usr/bin/env bash
# shellcheck disable=SC2016 # the jq programs below use $names of their own
#
# Report a factory run one line per change, until it's done, blocked or out of
# time. Run it with --help for the options and the exit codes.

set -uo pipefail

usage() {
  cat <<'EOF'
Usage: watch-run.sh --run <run id> --rig <rig name> [--limit <seconds>] [--after <cursor>] [--city <dir>]

  --run     the run id, workflow_id in the output of gc sling --json
  --rig     the rig the run works in, as gc rig list names it
  --limit   seconds to watch before stopping (default 1500)
  --after   the cursor a previous call ended with, so no event in between is missed
  --city    the city folder (default "$SFI_PATH/my-city")

The first line gives the run's state. Each later line is a step started or
finished, a failed step, a stalled, crashed, stranded or quarantined worker
session, or mail sent to you. The last line says why the watch stopped:

  exit 0  the run is done
  exit 2  the run is blocked and needs you
  exit 3  the time limit passed with the run still going
  exit 1  a usage error, or gc or bd gave no answer (is the city running?)
EOF
}

say() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*"; }
fail() { say "watch stopped: $*"; exit 1; }

run="" rig="" limit=1500 after="" city=""
[ -n "${SFI_PATH:-}" ] && city="$SFI_PATH/my-city"
while [ "$#" -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --run|--rig|--limit|--after|--city)
      [ "$#" -ge 2 ] || fail "$1 needs a value"
      case "$1" in
        --run) run=$2 ;;
        --rig) rig=$2 ;;
        --limit) limit=$2 ;;
        --after) after=$2 ;;
        --city) city=$2 ;;
      esac
      shift 2 ;;
    *) usage >&2; fail "unknown argument $1" ;;
  esac
done
[ -n "$run" ] || fail "--run is required"
[ -n "$rig" ] || fail "--rig is required"
[ -n "$city" ] || fail "--city is required when SFI_PATH isn't set"
case "$limit" in ''|*[!0-9]*) fail "--limit takes a whole number of seconds" ;; esac
[ "$limit" -ge 1 ] || fail "--limit must be at least 1"
case "$after" in *[!0-9]*) fail "--after takes the cursor a previous call printed" ;; esac
for tool in gc bd jq; do
  command -v "$tool" >/dev/null 2>&1 || fail "$tool isn't on PATH"
done

tmp=$(mktemp -d) || fail "couldn't make a temporary folder"
trap 'rm -rf "$tmp"' EXIT

rigs=$(gc rig list --json --city "$city" 2>/dev/null) \
  || fail "gc rig list gave no answer for $city; is the city running? (gc status --city \"$city\")"
rig_path=$(printf '%s' "$rigs" | jq -r --arg name "$rig" 'first(.rigs[]? | select(.name == $name) | .path) // empty' 2>/dev/null)
{ [ -n "$rig_path" ] && [ -d "$rig_path" ]; } || fail "no rig named $rig in $city (gc rig list --city \"$city\")"

# A run started on a rig's agent keeps its tasks in that rig's store; the
# city's own store is the fallback for one started on a city-level agent.
store=""
for dir in "$rig_path" "$city"; do
  if (cd "$dir" && bd show "$run" --json) >/dev/null 2>&1; then
    store=$dir
    break
  fi
done
[ -n "$store" ] || fail "no run $run in the task store of rig $rig or of the city"

step_defs='def step_name: (.metadata // {}) as $m
  | if ($m["gc.step_id"] // $m["gc.step_ref"]) != null
    then $m["gc.step_id"] // $m["gc.step_ref"] | tostring | sub("^[^.]+[.]"; "")
    else .title // .id | tostring end;
def worker: if (.assignee // "") != "" then " (worker \(.assignee))" else "" end;'

root_vars='($root[0] | if type == "array" then .[0] else . end) as $r
| ($r.metadata // {}) as $m
| @sh "root_status=\($r.status // "" | tostring) build_status=\($m["gc.build.status"] // "" | tostring) blocked_reason=\($m["gc.blocked_reason"] // "" | tostring) outcome=\($m["gc.outcome"] // "" | tostring) formula=\($m["gc.formula_name"] // "" | tostring) artifact_root=\($m["gc.var.artifact_root"] // "" | tostring)"'

summary_prog="$step_defs"'
[.[]? | select(((.metadata // {})["gc.kind"] // "") == "")] as $work
| [$work[] | select(.status == "in_progress")] as $now
| [$work[] | select(.status == "closed")] as $closed
| [$closed[] | select(((.metadata // {})["gc.outcome"] // "") == "fail")] as $failed
| "\(($closed | length) - ($failed | length)) of \($work | length) steps finished"
  + if ($failed | length) > 0 then ", \($failed | length) failed" else "" end
  + if ($now | length) > 0 then "; now: " + ([$now[] | step_name + worker] | join(", ")) else "" end'

# Compare this read with the last one and name each step that moved.
changes_prog="$step_defs"'
($prev[0] // {}) as $p
| .[]?
| (.metadata // {}) as $m
| select(($p[.id].status // "") != (.status // ""))
| if .status == "closed" and ($m["gc.outcome"] // "") == "fail" then
    "failed: \(step_name)" + if ($m["gc.failure_class"] // "") != "" then " (\($m["gc.failure_class"]))" else "" end
  elif ($m["gc.kind"] // "") != "" then empty
  elif .status == "in_progress" then "started: \(step_name)\(worker)"
  elif .status == "closed" then "finished: \(step_name)"
  else empty end'

snapshot_prog='[.[]? | {key: .id, value: {status: (.status // "")}}] | from_entries'

# The run's worker sessions, so a crash elsewhere in the city stays quiet.
sessions_prog='[.[]? | (.assignee, (.metadata // {})["gc.session_name"], (.metadata // {})["gc.session_id"]) | select(. != null and . != "") | tostring] | unique'

events_prog='fromjson? | select(type == "object") | . as $e | ($e.type // "") as $t
| if $t == "execution.step_stalled" and ($e.run_id // "") == $run then
    "stalled: \(($e.step_id // $e.subject // "a step") | sub("^[^.]+[.]"; "")) is claimed by session \($e.session_id // "?") but isn'"'"'t running"
  elif ($t == "session.crashed" or $t == "session.stranded" or $t == "session.quarantined")
       and (($e.subject // "") as $s | $s != "" and any($sessions[0][]; . == $s)) then
    "\($t | sub("^session[.]"; "")): worker session \($e.subject)"
  elif $t == "mail.sent" and (($e.message // "") == "human" or ($e.payload.message.to // "") == "human") then
    "mail for you from \($e.actor // "the factory"): \($e.payload.message.subject // "(no subject)")"
  else empty end'

root_status="" build_status="" blocked_reason="" outcome="" formula="" artifact_root="" files=""

read_run() {
  local vars
  (cd "$store" && bd show "$run" --json) > "$tmp/root.json" 2>/dev/null || return 1
  (cd "$store" && bd list --all --metadata-field "gc.root_bead_id=$run" --limit 0 --json) > "$tmp/steps.json" 2>/dev/null || return 1
  vars=$(jq -rn --slurpfile root "$tmp/root.json" "$root_vars" 2>/dev/null) || return 1
  eval "$vars"
  jq -c "$sessions_prog" "$tmp/steps.json" > "$tmp/sessions.json" 2>/dev/null || return 1
  files=$rig_path${artifact_root:+/$artifact_root}
}

summary() { jq -r "$summary_prog" "$tmp/steps.json" 2>/dev/null; }

check_end() {
  if [ "$root_status" = closed ]; then
    say "done: the run finished${outcome:+ with outcome $outcome}; its report is $files/factory-run.md"
    exit 0
  fi
  if [ "$build_status" = blocked ] || [ -n "$blocked_reason" ] || [ "$root_status" = blocked ]; then
    say "blocked: ${blocked_reason:-no reason recorded}; $(summary); files: $files; once it's sorted, watch again with --after $cursor"
    exit 2
  fi
}

if [ -z "$after" ]; then
  after=$(gc events --seq --city "$city" 2>/dev/null) \
    || fail "gc events gave no answer for $city; is the city running? (gc status --city \"$city\")"
  case "$after" in ''|*[!0-9]*) fail "gc events --seq printed '$after', not a cursor" ;; esac
fi
cursor=$after

read_run || fail "bd couldn't read run $run in $store"
jq -c "$snapshot_prog" "$tmp/steps.json" > "$tmp/prev.json" || fail "couldn't read the run's steps"
say "watching run $run${formula:+ ($formula)} in rig $rig: $(summary)"
check_end

deadline=$(( $(date +%s) + limit ))
misses=0
while :; do
  started=$(date +%s)
  left=$(( deadline - started ))
  if [ "$left" -le 0 ]; then
    say "time limit: the run is still going ($(summary)); watch again with --after $cursor"
    exit 3
  fi
  span=$left
  [ "$span" -gt 60 ] && span=60
  if ! batch=$(gc events --watch --after "$cursor" --timeout "${span}s" --city "$city" 2>/dev/null); then
    misses=$((misses + 1))
    [ "$misses" -lt 3 ] || fail "gc events stopped answering; is the city running? (gc status --city \"$city\")"
    sleep 5
    continue
  fi
  if [ -n "$batch" ]; then
    next=$(printf '%s\n' "$batch" | jq -Rn '[inputs | fromjson? | .seq? | numbers] | max // empty' 2>/dev/null)
    if [ -n "$next" ] && [ "$next" -gt "$cursor" ]; then
      cursor=$next
    fi
    printf '%s\n' "$batch" \
      | jq -rR --arg run "$run" --slurpfile sessions "$tmp/sessions.json" "$events_prog" 2>/dev/null \
      | while IFS= read -r line; do say "$line"; done
  fi
  if ! read_run; then
    misses=$((misses + 1))
    [ "$misses" -lt 3 ] || fail "bd stopped answering for run $run in $store"
    sleep 5
    continue
  fi
  misses=0
  jq -r --slurpfile prev "$tmp/prev.json" "$changes_prog" "$tmp/steps.json" 2>/dev/null \
    | while IFS= read -r line; do say "$line"; done
  jq -c "$snapshot_prog" "$tmp/steps.json" > "$tmp/prev.json.new" && mv "$tmp/prev.json.new" "$tmp/prev.json"
  check_end
  # A busy city has events every second; leave a few seconds between reads.
  elapsed=$(( $(date +%s) - started ))
  [ "$elapsed" -ge 5 ] || sleep $(( 5 - elapsed ))
done
