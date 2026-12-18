#!/usr/bin/env python3
"""Check the frontmatter of every skill in this repository.

A skill is a top-level folder holding a SKILL.md. Its frontmatter carries the
six keys skill validators accept (name, description, license, allowed-tools,
metadata, compatibility), with the version under metadata. The one other key
allowed is Claude Code's disable-model-invocation, for a skill that must only
start when the participant asks for it.

Usage:
  check-skills.py [ROOT]      check every ROOT/*/SKILL.md (default: this repository)
  check-skills.py --self-test prove the checks pass good files and fail bad ones
"""

import argparse
import contextlib
import io
import re
import sys
import tempfile
from pathlib import Path

import yaml

REQUIRED = ("name", "description", "license", "allowed-tools", "metadata", "compatibility")
EXTRA_ALLOWED = ("disable-model-invocation",)
NAME_RE = re.compile(r"[a-z0-9]+(-[a-z0-9]+)*")
VERSION_RE = re.compile(r"[0-9]+\.[0-9]+\.[0-9]+")


class UniqueKeyLoader(yaml.SafeLoader):
    """A safe loader that refuses a repeated key, as the installer's YAML parser does."""

    def construct_mapping(self, node, deep=False):
        seen = set()
        for key_node, _ in node.value:
            key = self.construct_object(key_node, deep=deep)
            try:
                repeated = key in seen
            except TypeError:
                break  # an unhashable key, which the base class reports
            if repeated:
                raise yaml.constructor.ConstructorError(None, None, f"repeated key {key}", key_node.start_mark)
            seen.add(key)
        return super().construct_mapping(node, deep=deep)


def read_frontmatter(text):
    lines = text.splitlines()
    if not lines or lines[0].rstrip() != "---":
        raise ValueError("no frontmatter: the first line must be ---")
    for end, line in enumerate(lines[1:], start=1):
        if line.rstrip() == "---":
            break
    else:
        raise ValueError("frontmatter has no closing --- line")
    try:
        data = yaml.load("\n".join(lines[1:end]), Loader=UniqueKeyLoader)
    except yaml.YAMLError as exc:
        raise ValueError(f"frontmatter is not valid YAML: {' '.join(str(exc).split())}") from exc
    if not isinstance(data, dict):
        raise ValueError("frontmatter is not a YAML mapping")
    return data


def is_text(value):
    return isinstance(value, str) and value.strip() != ""


def check_skill(folder):
    """Return the problems with folder/SKILL.md; an empty list means it passes."""
    try:
        data = read_frontmatter((folder / "SKILL.md").read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, ValueError) as exc:
        return [str(exc)]

    problems = [f"missing key {key}" for key in REQUIRED if key not in data]
    for key in sorted(set(data) - set(REQUIRED) - set(EXTRA_ALLOWED), key=str):
        hint = " (the version goes under metadata)" if key == "version" else ""
        problems.append(f"unexpected key {key}{hint}")

    name = data.get("name")
    if "name" in data:
        if not is_text(name) or not NAME_RE.fullmatch(name) or len(name) > 64:
            problems.append("name must be lowercase letters, digits and single hyphens, at most 64 characters")
        elif name != folder.name:
            problems.append(f"name {name} differs from its folder {folder.name}")

    for key, limit in (("description", 1024), ("compatibility", 500)):
        if key in data and (not is_text(data[key]) or len(data[key]) > limit):
            problems.append(f"{key} must be text of at most {limit} characters")

    if "license" in data and not is_text(data["license"]):
        problems.append("license must be text")

    tools = data.get("allowed-tools")
    if "allowed-tools" in data and not (
        is_text(tools) or (isinstance(tools, list) and tools and all(is_text(tool) for tool in tools))
    ):
        problems.append("allowed-tools must be text or a list of text")

    metadata = data.get("metadata")
    if "metadata" in data:
        if not isinstance(metadata, dict):
            problems.append("metadata must be a mapping")
        elif not isinstance(metadata.get("version"), str) or not VERSION_RE.fullmatch(metadata["version"]):
            problems.append('metadata.version must be a quoted version such as "0.1.0"')

    if "disable-model-invocation" in data and not isinstance(data["disable-model-invocation"], bool):
        problems.append("disable-model-invocation must be true or false")

    return problems


def check_root(root):
    # The installer also takes skill.md in any case, but agents load only SKILL.md.
    folders = sorted({path.parent for path in root.glob("*/*") if path.name.lower() == "skill.md"})
    if not folders:
        print(f"no skills found: no folder in {root} holds a SKILL.md", file=sys.stderr)
        return 1
    failed = 0
    for folder in folders:
        if (folder / "SKILL.md").is_file():
            problems = check_skill(folder)
        else:
            problems = ["the file must be named SKILL.md, the exact name agents load"]
        failed += bool(problems)
        for problem in problems or ["ok"]:
            print(f"{folder.name}/SKILL.md: {problem}")
    print(f"{len(folders) - failed} of {len(folders)} skills pass")
    return 1 if failed else 0


GOOD = """\
---
name: sample-skill
description: >-
  Checks a made-up skill. Use when testing this checker.
license: MIT
allowed-tools:
  - Read
  - Bash(gc status:*)
metadata:
  version: "0.1.0"
compatibility: Claude Code or Codex CLI.
---

# sample-skill
"""

# (case, folder name, SKILL.md text, the problem expected, or None for a pass)
CASES = [
    ("valid", "sample-skill", GOOD, None),
    ("claude code invocation guard", "sample-skill",
     GOOD.replace("license: MIT\n", "license: MIT\ndisable-model-invocation: true\n"), None),
    ("allowed-tools as text", "sample-skill",
     GOOD.replace("allowed-tools:\n  - Read\n  - Bash(gc status:*)\n", "allowed-tools: Read\n"), None),
    ("top-level version", "sample-skill",
     GOOD.replace("license: MIT\n", "license: MIT\nversion: 0.1.0\n"), "unexpected key version"),
    ("unknown key", "sample-skill",
     GOOD.replace("license: MIT\n", "license: MIT\nargument-hint: x\n"), "unexpected key argument-hint"),
    ("missing compatibility", "sample-skill",
     GOOD.replace("compatibility: Claude Code or Codex CLI.\n", ""), "missing key compatibility"),
    ("name differs from folder", "other-skill", GOOD, "differs from its folder"),
    ("metadata without a version", "sample-skill",
     GOOD.replace('  version: "0.1.0"\n', "  owner: nobody\n"), "metadata.version"),
    ("unquoted decimal version", "sample-skill",
     GOOD.replace('version: "0.1.0"', "version: 1.0"), "metadata.version"),
    ("guard that isn't a boolean", "sample-skill",
     GOOD.replace("license: MIT\n", "license: MIT\ndisable-model-invocation: maybe\n"),
     "disable-model-invocation must be"),
    ("no frontmatter", "sample-skill", "# sample-skill\n", "no frontmatter"),
    ("unclosed frontmatter", "sample-skill", GOOD.replace("---\n\n#", "\n#"), "no closing"),
    ("broken YAML", "sample-skill", GOOD.replace("license: MIT", "license: [MIT"), "not valid YAML"),
    ("repeated key", "sample-skill", GOOD.replace("license: MIT\n", "license: MIT\nlicense: MIT\n"), "repeated key license"),
    ("version with a trailing newline", "sample-skill",
     GOOD.replace('version: "0.1.0"', "version: |\n    0.1.0"), "metadata.version"),
    ("unexpected keys of mixed types", "sample-skill",
     GOOD.replace("license: MIT\n", "license: MIT\n1: x\nfoo: y\n"), "unexpected key 1"),
]


def self_test():
    failures = []
    with tempfile.TemporaryDirectory() as tmp:
        for number, (case, folder_name, text, expected) in enumerate(CASES):
            folder = Path(tmp, str(number), folder_name)
            folder.mkdir(parents=True)
            (folder / "SKILL.md").write_text(text, encoding="utf-8")
            problems = check_skill(folder)
            if expected is None and problems:
                failures.append(f"{case}: expected a pass, got {problems}")
            elif expected is not None and not any(expected in problem for problem in problems):
                failures.append(f"{case}: expected a problem containing {expected!r}, got {problems}")
        empty = Path(tmp, "empty")
        empty.mkdir()
        with contextlib.redirect_stderr(io.StringIO()):
            empty_result = check_root(empty)
        if empty_result == 0:
            failures.append("a folder with no skills passed")
        misnamed = Path(tmp, "misnamed", "sample-skill")
        misnamed.mkdir(parents=True)
        (misnamed / "skill.md").write_text(GOOD, encoding="utf-8")
        with contextlib.redirect_stdout(io.StringIO()):
            misnamed_result = check_root(misnamed.parent)
        if misnamed_result == 0:
            failures.append("a skill.md not named SKILL.md passed")
    for failure in failures:
        print(f"self-test: {failure}", file=sys.stderr)
    if failures:
        return 1
    print(f"self-test: {len(CASES)} cases plus the no-skills and misnamed-file cases behave as expected")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("root", nargs="?", type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument("--self-test", action="store_true", help="check the checks against known-good and known-bad files")
    args = parser.parse_args()
    return self_test() if args.self_test else check_root(args.root)


if __name__ == "__main__":
    sys.exit(main())
