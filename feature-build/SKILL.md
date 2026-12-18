---
name: feature-build
description: >-
  Starts a build in the Gas City software factory in $SFI_PATH/my-city from an
  idea, an approved requirements document or an implementation plan, using the
  gascity build formula that fits, and reports progress and blockers until the
  run is done or needs the participant. Use when the participant asks the
  factory to build something in one of their rigs.
license: MIT
disable-model-invocation: true
allowed-tools:
  - Read
  - Bash(gc status:*)
  - Bash(gc rig list:*)
  - Bash(gc formula show:*)
  - Bash(gc mail inbox:*)
metadata:
  version: "0.1.0"
compatibility: >-
  Claude Code or Codex CLI started in $SFI_PATH/my-city, a running Gas City
  city from the Software Factory Intensive course, with gc, bd, jq and git on
  PATH.
---

# feature-build

Start one factory run on one of the participant's rigs, then stay with it until it finishes or needs them. A run is paid model work in the participant's factory, so start it only once the participant has agreed to the command in step 4.

Every `gc` command here ends with `--city "$SFI_PATH/my-city"`, so it acts on the course city whatever folder the agent started in. `bd` reads the task store of the folder it runs in, so it runs inside the rig's folder.

To ask the participant something, use a menu (`AskUserQuestion`) in Claude Code. In Codex, ask one numbered list in plain text and end the turn.

## 1. Check the city and the rig

```bash
gc status --json --city "$SFI_PATH/my-city" 2>/dev/null | jq -e '.controller.running == true and .health.usable == true'
```

Anything but `true` means the city isn't running. A stopped city still exits 0, so read the fields, not the exit code. Tell the participant to start the city the way the course does, and stop.

```bash
gc rig list --json --city "$SFI_PATH/my-city" | jq -r '.rigs[] | select(.hq != true) | "\(.name)\t\(.path)\t\(.beads)"'
```

A rig can take a run when it's listed and its `beads` column isn't `not initialized`. With no such rig, tell the participant to run rig-setup first, and stop.

## 2. Ask what the participant brings

Ask which of these they have, and which rig when more than one can take a run:

1. An idea, in a few sentences.
2. An approved requirements document (a Markdown file).
3. An implementation plan (a Markdown file), with the requirements document it implements when there is one.

Make a short slug from the idea's title or the document's file name: lowercase letters, digits and hyphens, at most 40 characters. The run writes its files to `plans/<slug>/build` in the rig, so pick another slug when that folder already exists.

The factory reads every path relative to the rig's folder. Copy a document that sits outside the rig into `plans/<slug>/` in the rig first, and pass paths with no leading `/` and no `..`.

## 3. Pick the formula and confirm it exists

| Source | Formula | Variables besides `artifact_root` and `interaction_mode` |
|---|---|---|
| An idea | `build-basic`, on a new task holding the idea | none |
| An approved requirements document | `build-from-plan` | `requirements_path` |
| An implementation plan | `build-from-plan`, which reviews the plan before it splits the work into tasks | `requirements_path` and `plan_path`; with no separate requirements document, the plan file goes in both |

Never use `build-from-decompose` for a plan: it needs a plan-review file the participant won't have.

```bash
gc formula show <formula> --json --city "$SFI_PATH/my-city" | jq -r '[.vars[]?.name] | join(" ")'
```

The formula must exist, and its variables must include every one the table names plus `artifact_root` and `interaction_mode`. When something is missing, tell the participant which formula or variable it is, and stop. Never swap in another formula or leave a variable out.

## 4. Start the run

Show the participant the commands you're about to run, and run them once they agree.

An idea becomes a task in the rig's store, and the run starts on that task. `bd create --json` prints the task's `id`:

```bash
(cd "<rig path>" && bd create --title "<short title>" --description "<the idea, in the participant's words>" --json)
gc sling "<rig>/gc.run-operator" "<task id>" --on build-basic --var artifact_root=plans/<slug>/build --var interaction_mode=autonomous --json --city "$SFI_PATH/my-city"
```

A requirements document, or a plan with `--var plan_path=<plan file>` added:

```bash
gc sling "<rig>/gc.run-operator" build-from-plan --formula --var artifact_root=plans/<slug>/build --var requirements_path=<requirements file> --var interaction_mode=autonomous --json --city "$SFI_PATH/my-city"
```

`interaction_mode=autonomous` keeps the run going: each stage records its open questions in the run's files rather than waiting for an answer inside a worker's session.

## 5. Report the start

The sling prints JSON. When its `success` is false, or the command fails, show the participant the error and stop. Otherwise tell them:

- the run id, which is `workflow_id`;
- where the run's files appear, `<rig path>/plans/<slug>/build/`;
- the dashboard address, `dashboard_url`, when the output has one.

## 6. Watch the run

`watch-run.sh` ships in this skill's `scripts/` folder. The installer puts the skill in `$SFI_PATH/my-city/.agents/skills/feature-build/` for both agents (Claude Code's `.claude/skills/feature-build` links there), so the command is the one below. Calling it through `bash` keeps it working when a copy loses the file's executable bit.

```bash
bash "$SFI_PATH/my-city/.agents/skills/feature-build/scripts/watch-run.sh" --run <run id> --rig <rig> --limit <seconds> [--after <cursor>]
```

Its first line gives the run's state. Each later line is a step started or finished, a failed step, a stalled, crashed, stranded or quarantined worker session, or mail sent to the participant. The last line says why it stopped:

| Exit | Meaning | Next |
|---|---|---|
| 0 | The run is done | Step 8 |
| 2 | The run is blocked and needs the participant | Step 7 |
| 3 | The time limit passed with the run still going | Run it again with the `--after` cursor from its last line |
| 1 | A usage error, or gc or bd gave no answer | Show the line, and check the city as in step 1 |

- **Claude Code:** run it with the Monitor tool, `--limit 1500` and a 27-minute timeout (`timeout_ms` 1620000), so each line reaches the participant as it happens while they keep working. The Monitor stops a script at its timeout, and the extra two minutes let the watcher print its last line, with the `--after` cursor, first. Pass each line on in a short sentence. On exit 3, start it again with `--after`.
- **Codex:** run it in the foreground with `--limit 240`, so it returns within five minutes. Report its lines in a sentence or two, then run it again with `--after` from its last line, until it exits 0 or 2. When the participant asks something in between, answer, then go back to watching.

A `mail for you` line is a message for the participant: `gc mail inbox --city "$SFI_PATH/my-city"` lists it, and `gc mail read <id> --city "$SFI_PATH/my-city"` shows it.

## 7. When the run blocks

Tell the participant:

- the reason, from the `blocked:` line;
- the step, from the `failed:` or `stalled:` line before it;
- the file to read: the newest files in `<rig path>/plans/<slug>/build/`, where each stage records its output and its open questions;
- what they can do:
  - answer the factory's mail with `gc mail reply <id> -m "<answer>" --city "$SFI_PATH/my-city"`;
  - fix the idea, requirements or plan, and start a new run with this skill;
  - open the worker's session with `gc session attach <session> --city "$SFI_PATH/my-city"`, or look at it without typing with `gc session peek <session> --lines 30 --city "$SFI_PATH/my-city"`.

Once the participant says they've acted, watch again with the `--after` cursor from the blocked line. An immediate second exit 2 means the run is still blocked.

## 8. When the run finishes

When the `done:` line says `with outcome fail`, say first that the run finished with a failure. Then read `<rig path>/plans/<slug>/build/factory-run.md`, the run's final report, and summarize it: what was built, how it was tested, what's still open and anything the run left undone. When that file is missing, say so and list the files the run wrote.

Then list the commits made on the rig's default branch since the run started. `created_at` on the run's root task is the start:

```bash
(cd "<rig path>" && bd show <run id> --json | jq -r 'if type == "array" then .[0] else . end | .created_at')
git -C "<rig path>" log --oneline --since="<created_at>" <default branch>
```

Commits the participant made in that time show up too, so name the ones that came from the run.
