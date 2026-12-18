# Gap analysis: tidewatch

What the factory in `my-city` should add next to work well on `tidewatch`, ranked by value to this codebase. Written by the factory-gap-analysis skill on 2026-12-18.

## Read

- **Codebase:** `~/software-factory-intensive/tidewatch` at `98bf33e` on `main`. rig-setup hadn't run, so there's no `docs/PROJECT_OVERVIEW.md` or `docs/PROJECT_MANIFEST.md`.
- **Factory:** `docs/SOFTWARE_FACTORY_MANIFEST.md` is missing, so this reads only the live lists from `gc import list`, `gc formula list`, `gc agent list`, `gc order list` and `gc skill list`. All five reads worked.
- **Candidates:** the course folder's nine capability pages and nine packs (none imported), the gascity formulas the city holds, and what the codebase itself showed.

## The factory today

- A fresh city from `gc init --template gascity`: the gascity pack and its roles at `3b3b89f2`, plus `bd` and `core`. It hasn't been switched to the course's `do-work-merge` pack.
- Work arrives only when someone slings a formula. `do-work` implements a task in a worktree and finalizes it, with no step that merges the result into `main`.
- The rig has 14 agents, 12 of them gascity roles: the run operator, requirements planner, implementation worker and reviewer, gap analyst and seven more. The city has the mayor, the bd dog, the control dispatcher and a plain `claude` agent.
- All 22 orders keep the city itself healthy (Dolt health, backups, sweeps). None builds, reviews or scans the code.

## The codebase

- A Python Flask service. `tidewatch/app.py` serves `/today`, and `tidewatch/tides.py` calls an outside tide API with a bearer key (`TIDES_API_URL` and `TIDES_API_KEY` in `.env.example`).
- Three pinned dependencies in `requirements.txt` (Flask 3.1.0, requests 2.32.3, pytest 8.3.4), with no audit step anywhere.
- One test, `tests/test_summary.py`, for the summary format. Nothing tests `fetch_predictions` or `/today`, and nothing stands in for the tide API.
- CI (`.github/workflows/test.yml`) runs `make test` on each push and pull request.
- No decision records, no docs beyond the README, and one commit so far.

## Capabilities to add

| Rank | What I want the factory to do | Layer | Why it does not do this today | How I will know it worked | Cost | Source |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Merge each finished task's commit into `main` on this machine | Pack | `do-work` stops after implementing in a worktree, and `do-work-merge`, which adds the merge step, isn't imported | A slung task ends with its commit on `main` and the task closed | S: one import; nothing extra per run | course: packs/do-work-merge |
| 2 | Run `make test` and check each change against its task before it merges | Pack | No QA step sits between build and merge, and the one test covers only `summary.py` | A change that breaks `summarize` stops before the merge, with a QA report naming the failed test | S: one import; one QA pass per task | course: capabilities/09-qa-review.md |
| 3 | Test the tide API code against a local stand-in, never the live API | Agent | `tides.py` needs a live address and key, so a worker can't test `fetch_predictions` or `/today`, and nothing tells it to use a stand-in | A change to `tides.py` comes with a test that runs against the stand-in, and no run reads `TIDES_API_KEY` | M: the stand-in plus one prompt fragment; nothing per run | codebase: tidewatch/tides.py, .env.example |
| 4 | Bump a pinned dependency when an advisory names its version | Pack | No order scans dependencies, so the three pins in `requirements.txt` age unchecked | The daily scan opens a task for a vulnerable pin, and its fix merges with the tests passing | S: one import; one scan a day | course: capabilities/07-cve-fixes.md |
| 5 | Review each merged change against its requirements and list what's missing | Order | The `review` formula is in the city, but nothing starts it | A review report appears for each merged task | M: an order on each merge; one review run per task | gascity formula: review |
| 6 | Pick up new releases of the city's packs, and put back one that breaks the city | Pack | Every import is pinned to one commit, and nothing watches for releases | A new pack release shows up in a report, and a release that breaks the city is rolled back | M: one import plus version ranges; one check a day | course: capabilities/01-auto-upgrade.md |

## Left out

- `capabilities/02-internal-wiki.md` and `capabilities/04-self-improvement.md`: they learn from many runs, and this codebase has had none yet.
- `capabilities/08-plan-by-committee.md`: a three-reviewer plan gate costs more than a five-file service needs.
- `capabilities/05-bloat-control.md`: the prompts are still the template's; worth a look once a few packs are imported.
- `capabilities/03-pii-guard.md`: the service handles tide heights and a harbour id, not personal data.
- `capabilities/06-adr-guardrails.md`: the codebase has no decision records to hold the factory to; write one or two first.

## Capability map

This file can seed your capability map: copy it to `capability-map.md` in this folder and edit it there. The Source column can stay.
