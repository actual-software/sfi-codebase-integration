# sfi-codebase-integration

Three agent skills that connect your own codebase to the Gas City software factory you built in the Software Factory Intensive course. You'll run them from Claude Code or Codex, started in your course city at `$SFI_PATH/my-city`.

| Skill | Purpose |
|---|---|
| `rig-setup` | Adds your codebase to the city as a rig, writes its project overview and manifests, and offers a test-harness task |
| `feature-build` | Starts the build formula that fits what you bring (an idea, a requirements document or a plan) and reports until the run is done or needs you |
| `factory-gap-analysis` | Compares your codebase with what your factory can do today and writes a ranked list of capabilities to add |

The skills are still being written. Until each one lands, its `SKILL.md` is a placeholder that says it isn't ready.

## Requirements

- Your course city at `$SFI_PATH/my-city`, where `$SFI_PATH` is your course folder (`~/software-factory-intensive` if you kept the course's default). The skills need the city running; the install doesn't.
- Node.js, which provides `npx`. The installer runs through `npx`, and the course's own checks don't look for Node.
- Claude Code or Codex CLI, signed in.
- git.

## Installation

In your city folder, install manifest-generator, whose steps rig-setup follows to write your manifests, and then these skills:

```bash
cd "$SFI_PATH/my-city"
npx --yes skills add actual-software/manifest-generator --project --agent claude-code codex --yes
npx --yes skills add actual-software/sfi-codebase-integration --project --agent claude-code codex --yes
```

Each skill is copied to `my-city/.agents/skills/<name>/`, where Codex finds it, and linked from `my-city/.claude/skills/<name>` for Claude Code. `my-city/skills-lock.json` records where each one came from. gc's own `core.gc-*` skill links in those two folders aren't touched. The installer copies from the main branch, so running the second line again updates the skills.

## Usage

| | Claude Code | Codex |
|---|---|---|
| Start in your city | `cd "$SFI_PATH/my-city" && claude --add-dir "$SFI_PATH"` | `codex --cd "$SFI_PATH/my-city" --add-dir "$SFI_PATH" -c sandbox_workspace_write.network_access=true` |
| Run a skill | `/rig-setup` | `$rig-setup`, or choose it from `/skills` |

Run `rig-setup` once for each codebase, `feature-build` for each piece of work, and `factory-gap-analysis` when you want to know what to add to your factory next. A codebase outside `$SFI_PATH` needs its folder added as well: `/add-dir <path>` in Claude Code, or another `--add-dir` for Codex.

## Smoke tests

These checks are for participants and contributors alike. Each skill's list fills in as the skill lands.

### Install

After the two install lines, in `$SFI_PATH/my-city`:

- `ls .agents/skills` lists `rig-setup`, `feature-build`, `factory-gap-analysis` and `manifest-generator`.
- `ls -l .claude/skills` shows each of those four as a link into `../../.agents/skills/`.
- `skills-lock.json` names all four, each with its source repository.
- The `core.gc-*` links in both folders are still there, pointing into `~/.gc/cache`.

### rig-setup

Run it twice: once on a folder already on your computer and once on a git address to clone. After each run, with `$RIG_PATH` the folder it reports:

- `$RIG_PATH/.git/info/exclude` lists `/.beads/`, `/.gc/` and the other factory files, plus `/.gitignore` when your project tracks none.
- `gc rig list --city "$SFI_PATH/my-city"` shows the rig, and `gc rig list --json --city "$SFI_PATH/my-city"` gives it `"beads": "initialized"`.
- `git -C "$RIG_PATH" status --short` prints nothing, and `git -C "$RIG_PATH" log --oneline -1` shows your own latest commit, never `bd init: initialize beads issue tracking`.
- `$RIG_PATH/docs/` holds `PROJECT_OVERVIEW.md` and `PROJECT_MANIFEST.md`, and `$SFI_PATH/my-city/docs/` holds `SOFTWARE_FACTORY_MANIFEST.md`.
- With the harness answered yes, `cd "$RIG_PATH" && bd show <task id>` shows the harness task, and `$SFI_PATH/my-city/docs/harness-task-<rig>.md` holds its text.
- A clone sits at `$SFI_PATH/<rig>`, beside the city, and `git -C "$RIG_PATH" symbolic-ref --short refs/remotes/origin/HEAD` names its default branch.

Contributors can run `rig-setup/scripts/self-test.sh`, which puts the scripts through both cases with a stand-in `gc` under a temporary home.

#### Claude Code

- `/rig-setup` asks its four questions in one menu.
- In a city whose agents run Claude Code, `codex-trust.sh` reports that nothing was needed.

#### Codex

- `$rig-setup` asks its four questions as one numbered list.
- In a city whose agents run Codex, `${CODEX_HOME:-~/.codex}/config.toml` gains one `[projects."<rig folder>"]` entry with `trust_level = "trusted"`, and a second run adds none.

### feature-build

With a rig that rig-setup added, in `$SFI_PATH/my-city`:

- The watcher's self-test needs no rig: `bash .agents/skills/feature-build/scripts/self-test.sh` replays a finished, a blocked and a timed-out run through it with a stand-in gc and bd.
- The watcher answers without a run: `bash .agents/skills/feature-build/scripts/watch-run.sh --help` prints its options and exit codes, and `--run x --rig nope` exits 1 naming the missing rig.
- An idea starts a run: a task appears in the rig's store (`bd list` in the rig), the sling prints a `workflow_id`, and `plans/<slug>/build/` appears in the rig.
- The watcher's first line gives the run's state, later lines name each step as it starts and finishes, and a finished run ends on a `done:` line naming `factory-run.md`, with exit 0. The skill then summarizes that report and lists the run's commits.
- A run made to block ends on a `blocked:` line with its reason, and exit 2. To make one, start `build-basic` by hand with `--var interaction_mode=never`, which its first step refuses.
- A requirements document and a plan each reach the start command, with `requirements_path` (and `plan_path` for a plan) on the sling the skill shows before it runs anything.

#### Claude Code

- A plain request to build something doesn't start the skill. Only `/feature-build` does, since it sets `disable-model-invocation`.
- The watcher runs under the Monitor tool, and each of its lines shows up while you keep working. After 25 minutes it's started again with `--after`.

#### Codex

- A plain request doesn't start the skill. Only `$feature-build` or the `/skills` picker does, since `agents/openai.yaml` turns implicit invocation off.
- Each watcher call returns within five minutes (`--limit 240`), and the next call passes `--after` from the last line.

### factory-gap-analysis

#### Claude Code

With a rig that rig-setup added, in `$SFI_PATH/my-city`:

- Run `bash .agents/skills/factory-gap-analysis/scripts/city-fingerprint.sh` and note the checksum.
- Run `/factory-gap-analysis`. It writes `docs/gap-analysis-<rig>.md` with five to eight rows ranked 1 to N, each with a layer, a test and a source. [examples/gap-analysis-tidewatch.md](examples/gap-analysis-tidewatch.md) shows the shape.
- Run the fingerprint again: the checksum is the same, and `docs/capability-map.md`, if you have one, is unchanged.
- With the city stopped (`gc stop` in my-city), the skill says the city isn't running and writes nothing.

#### Codex

- The same checks with `$factory-gap-analysis`. Its one question, which rig to read when there are several, comes as a numbered list.

## Contributing

- Each skill is one self-contained folder. The installer copies only the folder that holds `SKILL.md`, so a skill's scripts and templates go inside it.
- `SKILL.md` frontmatter carries `name` (the folder's name), `description`, `license`, `allowed-tools`, `metadata` with a quoted `version`, and `compatibility`. A skill that starts paid runs also sets `disable-model-invocation: true` for Claude Code, and `allow_implicit_invocation: false` under `policy` in its `agents/openai.yaml` for Codex.
- Every `gc` command a skill runs ends with `--city "$SFI_PATH/my-city"`, so it matches a read-only `allowed-tools` entry and always acts on your course city, whatever folder the agent started in.
- manifest-generator is installed beside these skills and followed, never copied in. Course material stays out of this repository too.
- Before opening a pull request, run what CI runs: `python3 .github/scripts/check-skills.py` (needs PyYAML) and `.github/scripts/lint-shell.sh` (needs ShellCheck). Each also takes `--self-test`. CI also runs each skill's `scripts/self-test.sh`, when the skill has one.
- Changes reach `main` through pull requests, and CI checks each one.

## License

[MIT](LICENSE)
