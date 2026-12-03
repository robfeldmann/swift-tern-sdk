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


SESSION_STEP_KEYS = ["step", "result", "terminal", "sent", "received"]


def is_effect(effect: object) -> bool:
    """One thing the session did to its terminal: {"write": bytes}, {"modes": [paste,
    kitty]}, {"restore": true} or {"raw": mode}."""
    if not (isinstance(effect, dict) and len(effect) == 1):
        return False
    [(name, value)] = effect.items()
    if name == "write":
        return is_bytes(value)
    if name == "modes":
        return isinstance(value, list) and len(value) == 2 and all(type(v) is bool for v in value)
    if name == "restore":
        return value is True
    return name == "raw" and type(value) is bool


def is_sent(message: object) -> bool:
    """A message the session sent, {"verb", "params", "body"} with the params [key, value]
    pairs of strings, or bytes outside a message, {"raw": bytes}."""
    if isinstance(message, dict) and list(message) == ["raw"]:
        return is_bytes(message["raw"])
    return (
        isinstance(message, dict)
        and list(message) == ["verb", "params", "body"]
        and isinstance(message["verb"], str)
        and isinstance(message["params"], list)
        and all(
            isinstance(p, list) and len(p) == 2 and all(isinstance(s, str) for s in p)
            for p in message["params"]
        )
    )


def is_received(item: object) -> bool:
    """What `next` handed the program: {"key": key}, {"event": event}, {"msg": message,
    "event": event} or {"clipboard": bytes}."""
    if not isinstance(item, dict):
        return False
    keys = list(item)
    if keys == ["key"] or keys == ["event"]:
        return isinstance(item[keys[0]], dict)
    if keys == ["msg", "event"]:
        return isinstance(item["msg"], str) and isinstance(item["event"], dict)
    return keys == ["clipboard"] and is_bytes(item["clipboard"])


def session_transcript(line: object) -> str | None:
    """{"script", "steps"}, with every step {"step", "result", "terminal", "sent",
    "received"}: the step a call (its name first), {"input": bytes} or {"wait": name}."""
    if not isinstance(line, dict) or list(line) != ["script", "steps"]:
        return 'not an object with the keys "script" and "steps", in that order'
    if not isinstance(line["script"], str):
        return '"script" is not a string'
    if not (isinstance(line["steps"], list) and line["steps"]):
        return '"steps" is not a non-empty array'
    for at, entry in enumerate(line["steps"]):
        if not isinstance(entry, dict) or list(entry) != SESSION_STEP_KEYS:
            return f"step {at} is not an object with the keys {', '.join(SESSION_STEP_KEYS)}, in that order"
        step = entry["step"]
        if not (
            isinstance(step, dict)
            and (
                (list(step)[:1] == ["call"] and isinstance(step["call"], str))
                or (list(step) == ["input"] and is_bytes(step["input"]))
                or (list(step) == ["wait"] and isinstance(step["wait"], str))
            )
        ):
            return f"step {at}: {json.dumps(step, ensure_ascii=False)[:80]} is not a call, an input or a wait"
        for name, valid in (("terminal", is_effect), ("sent", is_sent), ("received", is_received)):
            if not (isinstance(entry[name], list) and all(map(valid, entry[name]))):
                return f'step {at}: "{name}" is not an array of what it holds'
    return None


# Vector file name -> the check of one line's value.
SHAPES = {
    "input-items.jsonl": input_item,
    "reconciler-pairs.jsonl": reconciler_pair,
    "session-transcripts-rust.jsonl": session_transcript,
    "session-transcripts-typescript.jsonl": session_transcript,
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
