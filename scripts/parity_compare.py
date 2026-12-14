#!/usr/bin/env python3
"""Differential parity between the unitsml runtimes.

Compares the per-case parity records that unitsml-ruby and unitsml-ts
emit over this repository's render corpus (scripts/parity_replay.rb and
scripts/parity-replay.ts in the runtimes). Both records come from the
same corpus, so every case must carry the same status and the same
renders after each runtime applied its copy of the shared normalizer
(a declared predefined xml prefix is dropped; entities decoded,
whitespace collapsed, quoting unified):

    python -I scripts/parity_compare.py ruby.json typescript.json

A status that differs, a render present on one side only, or a render
that differs is a parity failure. The text of an error is not compared
(the two runtimes word their errors differently); only that both threw.
"""
from __future__ import annotations

import json
import sys
from typing import Any

RENDERS = ("norm_text", "asciimath", "xml", "mathml", "latex", "html", "unicode")
STATUS = "status"
INPUT = "input"
KIND = "kind"
SHOW = 10


def load(path: str) -> dict[str, Any]:
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def first_divergence(left: str, right: str) -> str:
    for index, (a, b) in enumerate(zip(left, right)):
        if a != b:
            window = 40
            return (
                f"at {index}: {left[max(0, index - window):index + window]!r}"
                f" != {right[max(0, index - window):index + window]!r}"
            )
    return f"lengths {len(left)} != {len(right)}"


def compare(left: dict[str, Any], right: dict[str, Any]) -> list[str]:
    problems: list[str] = []
    left_cases = left["cases"]
    right_cases = right["cases"]
    if len(left_cases) != len(right_cases):
        return [f"case counts differ: {len(left_cases)} != {len(right_cases)}"]
    for index, (a, b) in enumerate(zip(left_cases, right_cases)):
        label = f"#{index} {a.get(INPUT)!r}"
        if (a.get(INPUT), a.get(KIND)) != (b.get(INPUT), b.get(KIND)):
            problems.append(f"{label}: case identity differs: {b.get(INPUT)!r}")
            continue
        if a.get(STATUS) != b.get(STATUS):
            problems.append(
                f"{label}: status {a.get(STATUS)} != {b.get(STATUS)}"
                f" ({a.get('error', '')[:120]} | {b.get('error', '')[:120]})"
            )
            continue
        if a.get(STATUS) != "ok":
            continue
        for field in RENDERS:
            if (field in a) != (field in b):
                problems.append(
                    f"{label}: {field} only on the "
                    f"{'left' if field in a else 'right'} side"
                )
            elif field in a and a[field] != b[field]:
                problems.append(f"{label}: {field} {first_divergence(a[field], b[field])}")
    return problems


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    left, right = load(argv[1]), load(argv[2])
    problems = compare(left, right)
    total = len(left["cases"])
    print(f"parity: {left.get('runtime')} vs {right.get('runtime')}, {total} cases")
    if problems:
        print(f"{len(problems)} parity problems:")
        for problem in problems[:SHOW]:
            print(f"  {problem}")
        if len(problems) > SHOW:
            print(f"  ... {len(problems) - SHOW} more")
        return 1
    print(f"identical: {total} cases, every render equal")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
