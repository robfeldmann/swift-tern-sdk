#!/usr/bin/env python3
"""Check that each committed vector file is well formed.

For each file an oracle writes (the table in oracles.py), it checks that the file ends in
a newline, has the number of lines the oracle is given, that every line is JSON with the
shape its oracle writes, and that each line is written the way the oracle writes JSON
(compact, no escape of non-ASCII), so a file cut short, reformatted or malformed fails.
It does not run an oracle and cannot tell a vector edited by hand to another well formed
value: only `mise run oracles` shows that a vector is what its oracle writes. A file in
Tests/Vectors/ that no oracle writes fails too.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from oracles import ORACLES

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


WIRE_CHUNK_KEYS = [
    "case", "via", "verb", "params", "body", "limit", "chunk", "earlier", "pieces", "encoded"
]
# Each input item's type -> its keys, in order.
INPUT_ITEM_KEYS = {
    "da1": ["type", "at", "by"],
    "event": ["type", "variant", "raw", "at", "by"],
    "keys": ["type", "bytes", "at", "by"],
    "osc5522": ["type", "bytes", "at", "by"],
    "reply": ["type", "variant", "raw", "at", "by"],
}


def is_bytes(value: object) -> bool:
    """Bytes as the Rust oracles write them: a string when they are UTF-8, else
    {"base64": …}."""
    return isinstance(value, str) or (
        isinstance(value, dict) and list(value) == ["base64"] and isinstance(value["base64"], str)
    )


def is_offsets(value: object) -> bool:
    return isinstance(value, list) and all(isinstance(at, int) for at in value)


def wire_chunk(line: object) -> str | None:
    """{"case", "via", "verb", "params", "body", "limit", "chunk", "earlier", "pieces",
    "encoded"}, with the body, each piece and the encoded message as bytes."""
    if not isinstance(line, dict) or list(line) != WIRE_CHUNK_KEYS:
        return f"not an object with the keys {', '.join(WIRE_CHUNK_KEYS)}, in that order"
    if line["via"] not in ("encode", "encoder"):
        return '"via" is neither "encode" nor "encoder"'
    if not (
        isinstance(line["params"], list)
        and all(isinstance(p, list) and len(p) == 2 for p in line["params"])
    ):
        return '"params" is not an array of [key, value] pairs'
    if not isinstance(line["limit"], int):
        return '"limit" is not an integer'
    if not all(is_bytes(line[name]) for name in ("body", "encoded")):
        return '"body" or "encoded" is not bytes'
    if not (isinstance(line["pieces"], list) and all(map(is_bytes, line["pieces"]))):
        return '"pieces" is not an array of bytes'
    return None


def input_item(line: object) -> str | None:
    """{"case", "input": [[base64, repeat]…], "splits", "flushes", "items"}, with every
    item an object whose keys its type decides."""
    if not isinstance(line, dict) or list(line) != ["case", "input", "splits", "flushes", "items"]:
        return 'not an object with the keys "case", "input", "splits", "flushes" and "items"'
    if not (
        isinstance(line["input"], list)
        and all(isinstance(p, list) and len(p) == 2 for p in line["input"])
    ):
        return '"input" is not an array of [base64, repeat] pairs'
    if not (is_offsets(line["splits"]) and is_offsets(line["flushes"])):
        return '"splits" or "flushes" is not an array of offsets'
    if not isinstance(line["items"], list):
        return '"items" is not an array'
    for item in line["items"]:
        keys = INPUT_ITEM_KEYS.get(item.get("type")) if isinstance(item, dict) else None
        if keys is None or list(item) != keys or item["by"] not in ("feed", "flush"):
            return f"{json.dumps(item, ensure_ascii=False)[:80]} is not an input item"
    return None


# Vector file name -> the check of one line's value.
SHAPES = {
    "input-items.jsonl": input_item,
    "reconciler-pairs.jsonl": reconciler_pair,
    "wire-chunks.jsonl": wire_chunk,
}
COUNTS = {oracle.vector: oracle.lines for oracle in ORACLES}


def check(path: Path) -> list[str]:
    if path.name not in COUNTS:
        return [f"{path.name}: no oracle writes it (scripts/oracles.py)"]
    if path.name not in SHAPES:
        return [f"{path.name}: no check of its lines is registered (scripts/check-vectors.py)"]
    count, shape = COUNTS[path.name], SHAPES[path.name]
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
    missing = [name for name in COUNTS if not (VECTORS / name).is_file()]
    problems += [f"{name}: missing" for name in missing]
    for problem in problems:
        print(f"check-vectors: Tests/Vectors/{problem}", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
