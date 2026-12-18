---
name: factory-gap-analysis
description: >-
  Compares a rig's codebase with what the Gas City software factory in
  $SFI_PATH/my-city can do today and writes a ranked list of capabilities to
  add, in the columns of the course's capability map. Use when the participant
  asks what their factory needs next to work well on this codebase.
license: MIT
allowed-tools:
  - Read
  - Glob
  - Grep
  - Bash(bash .agents/skills/factory-gap-analysis/scripts/check-city.sh:*)
  - Bash(bash .agents/skills/factory-gap-analysis/scripts/city-fingerprint.sh:*)
  - Bash(bash .agents/skills/factory-gap-analysis/scripts/read-factory.sh:*)
  - Bash(bash .agents/skills/factory-gap-analysis/scripts/list-candidates.sh:*)
  - Bash(gc status:*)
  - Bash(gc rig list:*)
  - Bash(gc import list:*)
  - Bash(gc formula list:*)
  - Bash(gc formula show:*)
  - Bash(gc agent list:*)
  - Bash(gc order list:*)
  - Bash(gc skill list:*)
metadata:
  version: "0.1.0"
compatibility: >-
  Claude Code or Codex CLI started in $SFI_PATH/my-city, a running Gas City
  city from the Software Factory Intensive course, with gc, bd, git and jq on
  PATH.
---

# factory-gap-analysis

Compare one rig's codebase with what the factory in `$SFI_PATH/my-city` does today, then write `$SFI_PATH/my-city/docs/gap-analysis-<rig>.md`: five to eight capabilities to add, ranked by their value to this codebase, in the columns of the course's capability map, each naming where it came from.

## Rules

- **Read only.** Never install, start, stop, reload or edit anything: no `gc import add` or `install`, no `gc start`, `stop`, `restart` or `reload`, no `gc sling`, no `bd create` or `update`, no change to a file in the city or the codebase. The one file this skill writes is the gap analysis, plus `my-city/docs/` when that folder is missing.
- **Never write `capability-map.md`.** The participant's map is theirs. The gap analysis says whether it can seed one.
- **Every `gc` command ends with `--city "$SFI_PATH/my-city"`**, so it always reads the course city, whatever folder it runs from.
- **Stay out of secrets.** Don't open `.env` files, key files or credential stores in the codebase. Environment variable names in example files such as `.env.example` are enough to spot an external service.
- **Questions:** in Claude Code, ask with a menu (`AskUserQuestion`). In Codex, ask one numbered list in plain text and wait for the answer. Ask only what the steps below ask for.

The scripts named below sit in this skill's `scripts/` folder. After the README's install that's `.agents/skills/factory-gap-analysis/scripts/` in my-city, for both agents. If this skill was loaded from somewhere else, use the `scripts/` folder beside this file. Run each one with `bash`, from `$SFI_PATH/my-city`.

## 1. Check the city and the rig

Run `bash .agents/skills/factory-gap-analysis/scripts/check-city.sh`, adding the rig's name when the participant gave one. It reads `gc status` and `gc rig list`, and prints `RIG=` and `RIG_PATH=` lines when the city is running and the rig's task store is set up.

| Exit | Meaning | What to do |
|---|---|---|
| 0 | Ready | Carry on with `RIG` and `RIG_PATH` |
| 2 | `SFI_PATH`, `gc` or `jq` is missing | Pass on the message and stop |
| 3 | The city isn't running | Tell the participant to start it (`gc start` in `$SFI_PATH/my-city`, the course's start step), and stop |
| 4 | No such rig, or its task store isn't set up | Point the participant at `rig-setup`, and stop |
| 5 | Several rigs, none named | Ask which one (the script lists them), then run it again with that name |
| 6 | `gc rig list` failed, so the rigs are unknown | Pass on the message and stop; this isn't a missing rig, so don't send the participant to `rig-setup` |
| 7 | No city at `$SFI_PATH/my-city` | Tell the participant the course's W3 step creates it, and stop |

Then run `bash .agents/skills/factory-gap-analysis/scripts/city-fingerprint.sh` and keep the checksum it prints for step 6.

## 2. Read the codebase

Work in the rig's folder and change nothing there. The commands below write it as `$RIG_PATH`; put in the path step 1 printed, since a variable set in one command doesn't reach the next. Note each fact with the file it came from, because the rows cite them.

1. **The participant's own summary first.** When rig-setup wrote `docs/PROJECT_OVERVIEW.md` and `docs/PROJECT_MANIFEST.md` in the rig, read them before the code.
2. **Stack:** the languages (`git -C "$RIG_PATH" ls-files`), the package manifests and lockfiles (`package.json`, `pyproject.toml`, `requirements*.txt`, `go.mod`, `Cargo.toml`, `Gemfile`, `pom.xml`, `build.gradle`, `*.csproj`, `composer.json`), and the frameworks they pull in.
3. **Structure:** the top folders, the number of tracked files, and the apps or packages inside a monorepo.
4. **Tests:** where they live, the framework, the command that runs them (manifest scripts, `Makefile`), and whether anything measures coverage.
5. **CI:** `.github/workflows/`, `.gitlab-ci.yml`, `.circleci/`, `Jenkinsfile`, `azure-pipelines.yml`, `bitbucket-pipelines.yml`. What runs on each change, and what doesn't.
6. **External services:** SDK packages, HTTP clients and their base addresses, databases, queues, and environment variable names in example files.
7. **Decisions and docs:** the README, `docs/`, any architecture decision records.
8. **Activity:** `git -C "$RIG_PATH" log --since=90.days --oneline | wc -l`, and the folders that change most: `git -C "$RIG_PATH" log --since=90.days --name-only --format= | cut -d/ -f1 | sort | uniq -c | sort -rn | head`.

On a large codebase, sample: read the manifests, the CI files, a few tests and the busiest folders, not every file.

## 3. Read the factory

Run `bash .agents/skills/factory-gap-analysis/scripts/read-factory.sh`. It prints the factory manifest's date, then the city's imports, formulas, agents, orders and skills from `gc import list`, `gc formula list`, `gc agent list`, `gc order list` and `gc skill list`. Exit 6 means a read failed: carry on with the rest, and name the missing read in the file.

Then read `$SFI_PATH/my-city/docs/SOFTWARE_FACTORY_MANIFEST.md` when it exists. rig-setup writes it, so it's a snapshot from that day: where it disagrees with the live lists, the live lists win, and the file says so.

Sum up in a few lines what the factory does today: how work arrives (formulas, and orders that start them), who does it (agents), what runs with nobody present (orders, with their triggers), and what checks its work (review or QA steps, guards). A formula the city holds isn't something the factory does on its own; it only counts when an order, an agent or the participant's routine starts it.

## 4. Read what could be added

Run `bash .agents/skills/factory-gap-analysis/scripts/list-candidates.sh`. Its first line names the source.

- **`SOURCE=course-folder`:** the next line, `COURSE=`, names the course folder (usually the course download's folder inside `$SFI_PATH`). The list holds its capability pages (`capabilities/`) and optional packs (`packs/`), each pack marked imported or not. An imported pack is part of what the factory does today. Read the page and the pack README of each candidate that fits what step 2 found. When the course folder holds `progression/L2-capability-map.md` and `templates/capability-map.template.md`, read them too and follow their guidance on layers, ranking and the test column.
- **`SOURCE=gascity-formulas`:** no course folder was found, so the candidates are the formulas of the public gascity pack that the city already holds, each with the first line of its description. Read a shortlisted formula in full with `gc formula show <name> --json --city "$SFI_PATH/my-city"`. The pack's README, at [the commit the course pins](https://github.com/gastownhall/gascity-packs/blob/c72edbc063d699d1be81c5e257ca3d116228b8ec/gascity/README.md), explains when each one fits. A row built on one of these proposes what puts it to work, such as an order that runs `review` on each merged change.

The codebase is a source too. When step 2 shows a need that neither list covers, such as a mock for an external API the factory's runs can't reach, it can be a row whose source is the codebase file that shows it.

## 5. Rank the rows and write the file

Keep five to eight rows. Each one needs evidence from step 2 that this codebase has the problem, a fact from step 3 showing the factory doesn't handle it yet, and a cost.

- **Rank** by value to this codebase: how often the gap would bite on this code, and how much more the participant could trust the factory's work once it's closed, weighed against the cost. When two rows tie, the one that makes the factory more trustworthy goes first. Row 1 should be something the participant can build in about an hour.
- **What I want the factory to do:** one plain sentence naming the outcome on this codebase, not a pack name.
- **Layer:** `Pack` (import a capability), `Agent` (a prompt or `agent.toml`), `Formula` (the steps of a job) or `Order` (something that runs with nobody present).
- **Why it does not do this today:** the factory fact from step 3, plus the codebase fact from step 2 that makes it matter.
- **How I will know it worked:** a check anyone can run or see, such as an order that fires on a schedule and closes its task, or a review file that appears for each change.
- **Cost:** the build effort (S under an hour, M a few hours, L a day or more), plus what it adds to each run or day when it runs on its own.
- **Source:** where the row came from: `course: capabilities/<page>.md`, `course: packs/<name>`, `gascity formula: <name>`, or `codebase: <file>`.

Write the file from `templates/gap-analysis.template.md` in this skill's folder, to `$SFI_PATH/my-city/docs/gap-analysis-<rig>.md`, creating `docs/` when it's missing. When that file already exists from an earlier run, tell the participant this run replaces it, then write it. The file's last section depends on `$SFI_PATH/my-city/docs/capability-map.md`: when the map exists, it says the map was left unchanged and rows can be copied into it by hand; when it doesn't, it says this file can seed one.

## 6. Check and finish

1. Run `city-fingerprint.sh` again. The checksum must match step 1's. If it doesn't, say so plainly: something changed the city during the run. List what changed with `find "$SFI_PATH/my-city" \( -path '*/.gc' -o -path '*/.beads' -o -path '*/.dolt-backup' -o -path '*/docs' \) -prune -o -type f -mmin -<minutes since step 1> -print`, and don't call the run clean.
2. Read the file back: five to eight rows, ranked 1 to N in order, every row with a layer, a test and a source.
3. Tell the participant: the file's path, the top three rows in one line each, that the city was left unchanged (or what changed), and the next step: pick a row, follow its source to build it, and copy the rows worth keeping into `capability-map.md`.

## Claude Code and Codex

| | Claude Code | Codex |
|---|---|---|
| Start | `cd "$SFI_PATH/my-city" && claude --add-dir "$SFI_PATH"`, then `/factory-gap-analysis` | `codex --cd "$SFI_PATH/my-city" --add-dir "$SFI_PATH" -c sandbox_workspace_write.network_access=true`, then `$factory-gap-analysis` |
| Questions | a menu (`AskUserQuestion`) | one numbered list in plain text |
| Permissions | `allowed-tools` pre-approves the scripts and gc reads above; it asks before writing the file | the start command lets it read the course folder and write `my-city/docs/` |

A codebase outside `$SFI_PATH` needs its folder added as well: `/add-dir <path>` in Claude Code, or another `--add-dir` for Codex.
