---
name: rig-setup
description: >-
  Connects a codebase to the Gas City software factory in $SFI_PATH/my-city:
  adds it as a rig, writes its project overview, project manifest and factory
  manifest, and offers a test-harness task. Use when the participant wants
  their own codebase added to their factory.
license: MIT
allowed-tools:
  - Read
  - Glob
  - Grep
  - AskUserQuestion
  - Bash(gc status:*)
  - Bash(gc rig list:*)
  - Bash(gc cities list:*)
  - Bash(gc agent list:*)
  - Bash(gc formula list:*)
  - Bash(gc formula show:*)
  - Bash(gc order list:*)
  - Bash(gc order show:*)
  - Bash(gc import list:*)
metadata:
  version: "0.1.0"
compatibility: >-
  Claude Code or Codex CLI started in $SFI_PATH/my-city, a running Gas City
  city from the Software Factory Intensive course, with gc, bd, git and jq on
  PATH and manifest-generator installed beside this skill.
---

# rig-setup

Connect one codebase to the participant's factory. At the end the codebase is a rig of the city at `$SFI_PATH/my-city`, its `docs/` folder holds a project overview and a project manifest, the city's `docs/` folder holds the factory manifest, and, if the participant wants one, the rig's task list holds a task to build a test harness.

The rig is the participant's own working copy. Its commits, branches and tracked files stay theirs: this skill never commits, pushes, rewrites history or discards changes, and it never starts a factory run.

## Ground rules

- **The city** is `$SFI_PATH/my-city`. Every `gc` command ends with `--city "$SFI_PATH/my-city"`, whatever folder you're in.
- **This skill's scripts** are in its `scripts/` folder. Installed in the city at project scope, that's `$SFI_PATH/my-city/.agents/skills/rig-setup/scripts/` for both agents (Claude Code's `.claude/skills/rig-setup` links to the same folder). Run them by that full path, since each command starts in a fresh shell. Each script checks before it writes, so running one again is safe.
- **Questions:** in Claude Code, ask with the AskUserQuestion menu. In Codex, ask one numbered list in plain text and wait for the answers. Ask everything a step needs at once, never one question per turn.
- **A failed check** stops the step. Show the participant the script's message, help them fix the cause, and run the script again. Never work around a check.
- **Secrets:** don't open `.env` files or other credential files, and never copy a secret's value into any file. Name a variable, never its value.
- `$RIG_PATH` and `<rig>` below stand for the rig's folder and name, once step 2 settles them.

## 1. Check the city

```bash
"$SFI_PATH/my-city/.agents/skills/rig-setup/scripts/check-city.sh"
```

- Exit 0: the controller is running and the city is usable. Go on.
- Exit 1: the city isn't up (`gc status` exits 0 even for a stopped city, so the script reads its JSON). Tell the participant to start their city the way the course showed, then run rig-setup again. Stop here.
- Exit 2: `SFI_PATH` is unset, or `gc` or `jq` is missing. Tell the participant which, and stop.

## 2. Ask about the codebase

Ask these four together:

1. **Where is the code?** (a) A folder on this computer, the default, since a large codebase can take hours to download: give its path. (b) A git address to clone: give the address.
2. **Rig name:** lowercase letters, digits and hyphens. Default: the folder's or repository's name.
3. **Default branch:** the branch the factory builds from and merges into. Default: for a folder, `git -C <path> symbolic-ref --short refs/remotes/origin/HEAD` without its `origin/`, or else the branch checked out; for an address, the branch `git ls-remote --symref <address> HEAD` names.
4. **Test harness:** should rig-setup write a task for the factory to build a local test harness, with fakes for the services the code calls? Default: yes.

Work out any default the participant leaves to you, and say which values you used.

## 3. Get the code ready

For a folder:

```bash
"$SFI_PATH/my-city/.agents/skills/rig-setup/scripts/prepare-repo.sh" folder "<path>" "<branch>"
```

The folder must be the top of a git repository, on the default branch, with `git status --short` empty. When it isn't, the script says what to fix: switch branch, or commit or stash the changes it lists. Leave the fixing to the participant, or do it only once they've said how.

For an address:

```bash
"$SFI_PATH/my-city/.agents/skills/rig-setup/scripts/prepare-repo.sh" clone "<address>" "<branch>" "$SFI_PATH/<rig>"
```

It clones beside the city, never inside it, and runs `git remote set-head origin <branch>` so gc reads the default branch from `origin`. It refuses a folder that already exists.

The script's last line names the repository's folder: that's `$RIG_PATH`. When it's outside `$SFI_PATH`, the agent can't write its `docs/` yet: ask the participant to run `/add-dir <path>` in Claude Code, or to restart Codex with another `--add-dir <path>`.

## 4. The exclude file

`prepare-repo.sh` ends by listing the factory's files in the repository's `.git/info/exclude`, before gc or bd touch it: the task store (`.beads/`), gc's folders and skill links, the run worktrees, and the two project docs this skill writes. It adds `/.gitignore` too when the project tracks none, because bd creates one. Without these lines, bd's first commit would land on the participant's branch under their name. The file is local to this computer, so nothing about it is committed.

## 5. Add the rig

```bash
"$SFI_PATH/my-city/.agents/skills/rig-setup/scripts/add-rig.sh" "$RIG_PATH" "<rig>" "<branch>"
```

It runs `gc rig add "$RIG_PATH" --name <rig> --default-branch <branch> --city "$SFI_PATH/my-city"` from the city folder, then restores a tracked `.gitignore` with `git checkout HEAD -- .gitignore` (bd adds its lines to it and stages them). Then it checks three things, one `ok` or `FAIL` line each:

- no new commit on the branch, and the top commit isn't bd's `bd init: initialize beads issue tracking`;
- `git status --short` prints nothing;
- `gc rig list --json` shows the rig with its task store initialized.

A rig already added with this name and folder gets only the checks, and a name the city already uses for another folder is refused. On any `FAIL`, stop and show the participant. If a bd commit appeared, don't remove it yourself: explain that the exclude file was missed and let the participant decide.

## 6. Codex trust

```bash
"$SFI_PATH/my-city/.agents/skills/rig-setup/scripts/codex-trust.sh" "$RIG_PATH"
```

In a city whose agents run Codex (`provider = "codex"` under `[workspace]` in `city.toml`), the factory's first Codex session in a new folder stops at Codex's trust screen, and gc doesn't answer it. The script adds a `trust_level = "trusted"` entry for the rig to `${CODEX_HOME:-~/.codex}/config.toml`, unless one is already there. In any other city it reports that nothing was needed.

## 7. Write the project overview

If `$RIG_PATH/docs/PROJECT_OVERVIEW.md` already exists, show the participant its headings and ask whether to keep it or bring it up to date.

Otherwise, read the codebase first:

- the README and any docs folder;
- the dependency manifests (`package.json`, `pyproject.toml`, `go.mod`, `Gemfile`, `pom.xml` and the like) and the folder layout;
- how tests run, and the CI configuration;
- calls to outside services: HTTP clients, SDK imports, base URLs, queue or database connections, and environment variable names that point at hosts or keys.

Then ask up to five questions, together, only about what the code can't tell you: what the project is for, who uses it, the rules a newcomer must follow, and what the factory may or may not change. Copy `templates/PROJECT_OVERVIEW.md` from this skill's folder to `$RIG_PATH/docs/PROJECT_OVERVIEW.md` (create `docs/` if needed), fill in every `<...>` part, and remove the comment block. The exclude file keeps the overview out of git.

## 8. Write the two manifests

manifest-generator writes them. It's installed beside this skill and followed from where it's installed, never copied. Check it's there:

```bash
test -f "$SFI_PATH/my-city/.agents/skills/manifest-generator/SKILL.md" && echo installed
```

If it isn't, give the participant this line, run in the city folder, and stop here; once it's installed, running rig-setup again goes through the finished steps quickly:

```bash
npx --yes skills add actual-software/manifest-generator --project --agent claude-code codex --yes
```

Read `$SFI_PATH/my-city/.agents/skills/manifest-generator/SKILL.md` and follow its phases, with three substitutions:

- The project description it accepts is `$RIG_PATH/docs/PROJECT_OVERVIEW.md`.
- Wherever it says the current directory, use `$RIG_PATH/docs`. Both manifests are written there.
- The factory it reads is the city at `$SFI_PATH/my-city`. Each `gc` command it runs ends with `--city "$SFI_PATH/my-city"`, the shape its instructions already use.

Ask its questions the same way as this skill's own. Once `PROJECT_MANIFEST.md` and `SOFTWARE_FACTORY_MANIFEST.md` are both in `$RIG_PATH/docs`, move the factory manifest to the city, since it describes the factory and not the project. If `$SFI_PATH/my-city/docs/SOFTWARE_FACTORY_MANIFEST.md` already exists, ask before replacing it; when the participant wants to keep the old one, save the new one as `SOFTWARE_FACTORY_MANIFEST.new.md` instead.

```bash
mkdir -p "$SFI_PATH/my-city/docs"
mv "$RIG_PATH/docs/SOFTWARE_FACTORY_MANIFEST.md" "$SFI_PATH/my-city/docs/SOFTWARE_FACTORY_MANIFEST.md"
git -C "$RIG_PATH" status --short
```

`git status --short` must print nothing: the project manifest stays in the rig's `docs/`, out of git like the overview.

## 9. The test harness task

Skip this step when the participant answered no in step 2.

The factory builds each change in a worktree cut from the default branch, so a harness only helps once it's committed there. That's why rig-setup writes a task for the factory to build it, and doesn't build it itself.

1. From step 7's reading, list each outside service the code calls: its name, what the code calls (endpoints, SDK methods, queries or topics) and the files that call it. Note the test command.
2. Fill `templates/HARNESS_TASK.md` from this skill's folder with those findings and the default branch, and save it as `$SFI_PATH/my-city/docs/harness-task-<rig>.md`. Show it to the participant, and change it until they're happy with it.
3. Create the task in the rig's task list, with a title that names the services:

   ```bash
   cd "$RIG_PATH" && bd create --title "Add a local test harness for <services>" --type task --priority 2 --body-file "$SFI_PATH/my-city/docs/harness-task-<rig>.md" --silent
   ```

   It prints the new task's id.
4. Offer to start it. A factory run is paid work, so only the participant starts one: tell them to run feature-build with the task's id, `/feature-build <task id>` in Claude Code or `$feature-build <task id>` in Codex. Don't start it yourself.

## 10. Finish

Tell the participant:

- the rig's name and folder, and its default branch;
- every file written: the lines added to `$RIG_PATH/.git/info/exclude`, `$RIG_PATH/docs/PROJECT_OVERVIEW.md`, `$RIG_PATH/docs/PROJECT_MANIFEST.md`, `$SFI_PATH/my-city/docs/SOFTWARE_FACTORY_MANIFEST.md`, the harness task's id and its file, and the Codex trust entry when step 6 added one;
- the next skill to run: feature-build, starting with the harness task when there is one, and factory-gap-analysis to see what to add to the factory for this codebase.
