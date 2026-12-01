#!/usr/bin/env python3
"""Fail on public MoonBit declarations that lack `///` doc comments.

`moon doc` / `moon ide doc` render `///` comments into hover and autocomplete,
so an undocumented public declaration is a developer-experience defect. The
pure ``problems_in_text`` helper is unit-testable; ``main`` scans a curated set
of files so the gate can be widened as coverage improves.

Usage:
    python3 scripts/check_doc_coverage.py [file.mbt ... | dir ...]
    python3 scripts/check_doc_coverage.py --all
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

DECL = re.compile(r"^pub(?:\(all\))? (fn|struct|enum|suberror|type|trait)\b")
PUB_ALL_STRUCT = re.compile(r"^pub\(all\) struct \w+")
FIELD = re.compile(r"^\s+[a-z_][a-z0-9_]*\s*:")
SKIP_PARTS = ("_build", "target", ".mooncakes", ".git", "node_modules")
DEFAULT_PATHS: tuple[str, ...] = ()


def _has_doc(lines: list[str], index: int) -> bool:
    """True when the declaration at ``index`` (0-based) has a preceding `///`."""
    j = index - 1
    while j >= 0 and (
        lines[j].strip() == ""
        or lines[j].strip() == "///|"
        or lines[j].lstrip().startswith("#")  # MoonBit attribute, e.g. #derive(Eq)
    ):
        j -= 1
    if j < 0:
        return False
    stripped = lines[j].strip()
    return stripped.startswith("///") and stripped != "///|"


def problems_in_text(text: str, *, check_fields: bool = True) -> list[str]:
    """Return human-readable problems for one MoonBit source string."""
    lines = text.splitlines()
    problems: list[str] = []
    in_pub_all_struct = False
    for index, line in enumerate(lines):
        line_no = index + 1
        if PUB_ALL_STRUCT.match(line):
            in_pub_all_struct = True
            if not _has_doc(lines, index):
                problems.append(f"line {line_no}: undocumented public type")
            continue
        if in_pub_all_struct:
            if line.strip() == "}":
                in_pub_all_struct = False
                continue
            if check_fields and FIELD.match(line) and not line.lstrip().startswith("///"):
                if not _has_doc(lines, index):
                    problems.append(f"line {line_no}: undocumented pub(all) field")
            continue
        if DECL.match(line) and not _has_doc(lines, index):
            problems.append(f"line {line_no}: undocumented public declaration")
    return problems


def collect(paths: list[Path]) -> list[Path]:
    files: list[Path] = []
    for path in paths:
        if path.is_file():
            files.append(path)
        elif path.is_dir():
            files += sorted(
                p
                for p in path.rglob("*.mbt")
                if not any(part in SKIP_PARTS for part in p.parts)
                and not p.name.endswith(("_test.mbt", "_wbtest.mbt"))
            )
    return files


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("paths", nargs="*", help="Files or directories to scan")
    parser.add_argument("--all", action="store_true", help="Scan the whole repository")
    args = parser.parse_args(argv)

    if args.all:
        paths = [Path(".")]
    elif args.paths:
        paths = [Path(p) for p in args.paths]
    else:
        print(
            "error: pass explicit .mbt paths (or --all); an unscoped gate is vacuous",
            file=sys.stderr,
        )
        return 2

    files = collect(paths)
    if not files:
        print("error: no .mbt files matched the given paths", file=sys.stderr)
        return 2
    findings: list[str] = []
    for file in files:
        text = file.read_text(encoding="utf-8", errors="replace")
        findings += [f"{file}:{p}" for p in problems_in_text(text)]

    if findings:
        for finding in findings:
            print(f"error: {finding}", file=sys.stderr)
        print(f"doc coverage: {len(findings)} problem(s)", file=sys.stderr)
        return 1
    print(f"doc coverage: OK ({len(files)} file(s))")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
