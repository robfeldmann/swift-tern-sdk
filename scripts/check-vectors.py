#!/usr/bin/env python3
"""Check that each committed vector file is well formed and is what its oracle wrote.

`mise run oracles` compares a vector with a fresh run of its oracle; this check needs
neither the SDK nor Bun, so it runs in every gate: a file's lines are parsed, counted and
compared with the compact JSON an oracle writes, so a vector edited by hand, reformatted
or cut short fails here. A file in Tests/Vectors/ that is not registered below fails too.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

VECTORS = Path(__file__).resolve().parent.parent / "Tests" / "Vectors"

REGIONS = ["main", "dock", "layer"]
# Each frame operation is a list of this many items, the verb first.
OPERATION_LENGTHS = {"add": 5, "del": 2, "move": 4, "set": 3, "text": 4}


def reconciler_pair(pair: object) -> str | None:
    """{"first": regions, "ops": [op…], "second": regions}, with every region a wire node
    (an object with an `id` and a kind `k`) or null."""
    if not isinstance(pair, dict) or list(pair) != ["first", "ops", "second"]:
        return 'not an object with the keys "first", "ops" and "second", in that order'
    for name in ("first", "second"):
        regions = pair[name]
        if not isinstance(regions, dict) or list(regions) != REGIONS:
            return f'"{name}" is not an object with the keys {", ".join(REGIONS)}'
        for region, node in regions.items():
            if node is not None and not (
                isinstance(node, dict) and "id" in node and "k" in node
            ):
                return f'"{name}"."{region}" is neither null nor a wire node'
    ops = pair["ops"]
    if not isinstance(ops, list):
        return '"ops" is not an array'
    for op in ops:
        if not (
            isinstance(op, list)
            and op
            and isinstance(op[0], str)
            and OPERATION_LENGTHS.get(op[0]) == len(op)
        ):
            return f"{json.dumps(op, ensure_ascii=False)[:80]} is not a frame operation"
    return None


# File name -> (the number of lines the oracle writes, the check of one line's value).
FILES = {
    "reconciler-pairs.jsonl": (144, reconciler_pair),
}


def check(path: Path) -> list[str]:
    if path.name not in FILES:
        return [f"{path.name}: no oracle is registered for it (scripts/oracles.py)"]
    count, shape = FILES[path.name]
    data = path.read_bytes()
    if not data.endswith(b"\n"):
        return [f"{path.name}: does not end with a newline"]
    try:
        lines = data.decode("utf-8").split("\n")[:-1]
    except UnicodeDecodeError as error:
        return [f"{path.name}: not UTF-8: {error}"]
    problems = []
    if len(lines) != count:
        problems.append(f"{path.name}: has {len(lines)} lines, not {count}")
    for number, line in enumerate(lines, 1):
        try:
            value = json.loads(line)
        except ValueError as error:
            problems.append(f"{path.name}:{number}: not JSON: {error}")
            continue
        if line != json.dumps(value, ensure_ascii=False, separators=(",", ":")):
            problems.append(f"{path.name}:{number}: not the compact JSON an oracle writes")
        elif (problem := shape(value)) is not None:
            problems.append(f"{path.name}:{number}: {problem}")
    return problems


def main() -> int:
    files = sorted(VECTORS.glob("*")) if VECTORS.is_dir() else []
    problems = [problem for path in files for problem in check(path)]
    missing = [name for name in FILES if not (VECTORS / name).is_file()]
    problems += [f"{name}: missing" for name in missing]
    for problem in problems:
        print(f"check-vectors: Tests/Vectors/{problem}", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
