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

import base64
import binascii
import json
import sys
from pathlib import Path

from oracles import ORACLES

VECTORS = Path(__file__).resolve().parent.parent / "Tests" / "Vectors"

REGIONS = ["main", "dock", "layer"]
# Each frame operation is a list of this many items, the verb first.
OPERATION_LENGTHS = {"add": 5, "del": 2, "move": 4, "set": 3, "text": 4}


def regions_problem(name: str, regions: object, refusable: bool) -> str | None:
    """`regions` is an object with the keys main, dock and layer, each a wire node (an object
    with an `id` and a kind `k`) or null; or, when a view may be refused, {"refused": message}."""
    if refusable and isinstance(regions, dict) and list(regions) == ["refused"]:
        if not isinstance(regions["refused"], str):
            return f'"{name}"."refused" is not a string'
        return None
    if not isinstance(regions, dict) or list(regions) != REGIONS:
        return f'"{name}" is not an object with the keys {", ".join(REGIONS)}'
    for region, node in regions.items():
        if node is not None and not (isinstance(node, dict) and "id" in node and "k" in node):
            return f'"{name}"."{region}" is neither null nor a wire node'
    return None


def ops_problem(ops: object) -> str | None:
    """`ops` is a list of frame operations."""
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


def reconciler_pair(pair: object) -> str | None:
    """{"first": regions, "ops": [op…], "second": regions}, with every region a wire node
    (an object with an `id` and a kind `k`) or null."""
    if not isinstance(pair, dict) or list(pair) != ["first", "ops", "second"]:
        return 'not an object with the keys "first", "ops" and "second", in that order'
    return (
        regions_problem("first", pair["first"], False)
        or regions_problem("second", pair["second"], False)
        or ops_problem(pair["ops"])
    )


def reconciler_case(line: object) -> str | None:
    """{"case", "input": {"first", "second"}, "first", "ops", "second"}: the case's name and
    its two views as the port parsed them; each view as regions, or {"refused": message};
    and the operations, null exactly when a view was refused."""
    if not isinstance(line, dict) or list(line) != ["case", "input", "first", "ops", "second"]:
        return 'not an object with the keys "case", "input", "first", "ops" and "second", in that order'
    if not isinstance(line["case"], str) or not line["case"]:
        return '"case" is not a name'
    given = line["input"]
    if not isinstance(given, dict) or list(given) != ["first", "second"]:
        return '"input" is not an object with the keys first and second'
    problem = regions_problem("first", line["first"], True) or regions_problem(
        "second", line["second"], True
    )
    if problem:
        return problem
    refused = "refused" in line["first"] or "refused" in line["second"]
    if refused:
        return None if line["ops"] is None else '"ops" is not null though a view was refused'
    return ops_problem(line["ops"])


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


def is_whole_bytes(value: object) -> bool:
    """Bytes written whole: a string (the bytes as UTF-8 text) or {"base64": …} with valid,
    padded standard base64."""
    if isinstance(value, str):
        return True
    if not (isinstance(value, dict) and list(value) == ["base64"] and isinstance(value["base64"], str)):
        return False
    try:
        base64.b64decode(value["base64"], validate=True)
    except binascii.Error:
        return False
    return True


def is_bytes(value: object) -> bool:
    """Bytes as every Rust vector writes them: whole, or an array of [bytes, repeat] parts
    with each part's bytes whole and its repeat a positive integer."""
    if isinstance(value, list):
        return bool(value) and all(
            isinstance(part, list)
            and len(part) == 2
            and is_whole_bytes(part[0])
            and type(part[1]) is int
            and part[1] > 0
            for part in value
        )
    return is_whole_bytes(value)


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
    """{"case", "input", "splits", "flushes", "items"}, with the input as bytes and every
    item an object whose keys its type decides, its bytes as bytes and its variant a string."""
    if not isinstance(line, dict) or list(line) != ["case", "input", "splits", "flushes", "items"]:
        return 'not an object with the keys "case", "input", "splits", "flushes" and "items"'
    if not isinstance(line["case"], str):
        return '"case" is not a string'
    if not is_bytes(line["input"]):
        return '"input" is not bytes'
    if not (is_offsets(line["splits"]) and is_offsets(line["flushes"])):
        return '"splits" or "flushes" is not an array of offsets'
    if not isinstance(line["items"], list):
        return '"items" is not an array'
    for item in line["items"]:
        keys = INPUT_ITEM_KEYS.get(item.get("type")) if isinstance(item, dict) else None
        if (
            keys is None
            or list(item) != keys
            or item["by"] not in ("feed", "flush")
            or type(item["at"]) is not int
            or ("bytes" in item and not is_bytes(item["bytes"]))
            or ("variant" in item and not isinstance(item["variant"], str))
        ):
            return f"{json.dumps(item, ensure_ascii=False)[:80]} is not an input item"
    return None


# Vector file name -> the check of one line's value.
SHAPES = {
    "input-items.jsonl": input_item,
    "reconciler-cases-rust.jsonl": reconciler_case,
    "reconciler-cases-typescript.jsonl": reconciler_case,
    "reconciler-pairs.jsonl": reconciler_pair,
    "reconciler-rust-pairs.jsonl": reconciler_pair,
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
