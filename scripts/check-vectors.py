#!/usr/bin/env python3
"""Check that each committed vector file is well formed.

For each file an oracle writes (the table in oracles.py), it checks that the file ends in
a newline, has the number of lines the oracle is given, that every line is JSON with the
shape its oracle writes, and that each line is written the way the oracle writes JSON
(compact, no escape of non-ASCII), so a file cut short, reformatted or malformed fails.
It does not run an oracle and cannot tell a vector edited by hand to another well formed
value: only `mise run oracles` shows that a vector is what its oracle writes. A file in
Tests/Vectors/ that no oracle writes fails too.

It also checks Oracles/reconciler-cases.json, which both reconciler-cases oracles read:
every case has a name and an input no other case has, and a group of GROUPS; and the
two reconciler-cases vectors give the same cases in the same order, each the same group
as the file.
"""

from __future__ import annotations

import base64
import binascii
import json
import sys
from pathlib import Path

from oracles import ORACLES

ROOT = Path(__file__).resolve().parent.parent
VECTORS = ROOT / "Tests" / "Vectors"
CASES = ROOT / "Oracles" / "reconciler-cases.json"

REGIONS = ["main", "dock", "layer"]
# The groups of the reconciler cases, which docs/guides/oracles.md says what each holds.
GROUPS = [
    "duplicate-key-message",
    "duplicate-keys",
    "empty-views",
    "explicit-ids",
    "key-duplicate-one-number",
    "key-number-form-float",
    "key-number-form-integer",
    "keyed-children",
    "keys",
    "loader-malformed-nodes",
    "loader-refusal-order",
    "loader-region-shapes",
    "props",
    "props-js-names",
    "props-number-form",
    "region-changes",
    "text-edits",
    "text-kind-doc",
    "text-kinds",
    "tree-edits",
]


def is_string(value: object) -> bool:
    return isinstance(value, str)


def is_string_or_null(value: object) -> bool:
    return value is None or isinstance(value, str)


def is_object(value: object) -> bool:
    return isinstance(value, dict)


def is_count(value: object) -> bool:
    return type(value) is int and value >= 0


# Each frame operation: its verb, then the check of each of its other items. A `set` carries
# the props object as the SDK wrote it (a prop removed is null), and a `text` its mode.
OPERATIONS = {
    "add": [is_string, is_string, is_string_or_null, lambda node: node_problem(node) is None],
    "del": [is_string],
    "move": [is_string, is_string, is_string_or_null],
    "set": [is_string, is_object],
    "text": [is_string, lambda mode: mode in ("append", "replace"), is_string],
}

# A session's frames carry, beside the reconciler's operations, the ones its calls send.
SESSION_OPERATIONS = OPERATIONS | {
    "focus": [is_string_or_null],
    "resume": [],
    "reveal": [is_string, lambda at: at in ("start", "end", "nearest")],
    "scroll": [is_string, lambda by: by in ("line-up", "line-down", "page-up", "page-down", "start", "end")],
    "settle": [is_string],
    "splice": [is_string, is_count, is_count, is_string],
    "suspend": [],
}


def node_problem(node: object) -> str | None:
    """A wire node: an object whose keys are `id` and `k`, then `p` (an object) and `c` (an
    array of wire nodes) when it has them, with `id` and `k` strings. This is the form both
    SDKs write for a node of a view they took, so it is checked on every node of `first`
    and `second`, and of an `add`; the loose form of a node in an oracle's input (any key,
    a `k` that is not a string) is only ever in `input`, which is not checked."""
    if not isinstance(node, dict):
        return "is not an object"
    keys = list(node)
    if keys[:2] != ["id", "k"] or keys[2:] not in ([], ["p"], ["c"], ["p", "c"]):
        return f"has the keys {keys}, not id, k, then p and c when it has them"
    if not (is_string(node["id"]) and is_string(node["k"])):
        return "has an `id` or a `k` that is not a string"
    if "p" in node and not isinstance(node["p"], dict):
        return "has a `p` that is not an object"
    if "c" in node:
        if not isinstance(node["c"], list):
            return "has a `c` that is not an array"
        for child in node["c"]:
            if (problem := node_problem(child)) is not None:
                return f"has a child that {problem}"
    return None


def regions_problem(name: str, regions: object, refusable: bool) -> str | None:
    """`regions` is an object with the keys main, dock and layer, each a wire node or null;
    or, when a view may be refused, {"refused": message, "refusedBy": the name of the
    error}."""
    if refusable and isinstance(regions, dict) and list(regions) == ["refused", "refusedBy"]:
        if not (is_string(regions["refused"]) and is_string(regions["refusedBy"])):
            return f'"{name}"."refused" or "refusedBy" is not a string'
        return None
    if not isinstance(regions, dict) or list(regions) != REGIONS:
        return f'"{name}" is not an object with the keys {", ".join(REGIONS)}'
    for region, node in regions.items():
        if node is not None and (problem := node_problem(node)) is not None:
            return f'"{name}"."{region}" {problem}'
    return None


def ops_problem(ops: object, operations: dict = OPERATIONS) -> str | None:
    """`ops` is a list of frame operations, each with the items its verb takes in
    `operations`."""
    if not isinstance(ops, list):
        return '"ops" is not an array'
    for op in ops:
        checks = operations.get(op[0]) if isinstance(op, list) and op and isinstance(op[0], str) else None
        if checks is None or len(op) != len(checks) + 1 or not all(
            check(item) for check, item in zip(checks, op[1:])
        ):
            return f"{json.dumps(op, ensure_ascii=False)[:80]} is not a frame operation"
    return None


def reconciler_pair(pair: object) -> str | None:
    """{"first": regions, "ops": [op…], "second": regions}, with every region a wire node
    or null."""
    if not isinstance(pair, dict) or list(pair) != ["first", "ops", "second"]:
        return 'not an object with the keys "first", "ops" and "second", in that order'
    return (
        regions_problem("first", pair["first"], False)
        or regions_problem("second", pair["second"], False)
        or ops_problem(pair["ops"])
    )


CASE_KEYS = ["case", "group", "input", "first", "ops", "second"]


def reconciler_case(line: object) -> str | None:
    """{"case", "group", "input": {"first", "second"}, "first", "ops", "second"}: the case's
    name and group, and its two views as the port parsed them; each view as regions, or
    {"refused": message, "refusedBy": name}; and the operations, null exactly when a view
    was refused."""
    if not isinstance(line, dict) or list(line) != CASE_KEYS:
        return f"not an object with the keys {', '.join(CASE_KEYS)}, in that order"
    if not isinstance(line["case"], str) or not line["case"]:
        return '"case" is not a name'
    if line["group"] not in GROUPS:
        return f'"group" is not one of the groups: {line["group"]!r}'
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


class Number(str):
    """A JSON number as written."""


def parse_keeping_numbers(text: str) -> object:
    def refuse(constant: str) -> object:
        raise ValueError(f"{constant} is not JSON")

    return json.loads(text, parse_int=Number, parse_float=Number, parse_constant=refuse)


def compact(value: object) -> str:
    """The value as an oracle writes JSON: compact, non-ASCII as it is, each number in the
    text it came with (an oracle's number is its SDK's, so `1e-7` is not `1e-07`)."""
    if isinstance(value, Number):
        return str(value)
    if isinstance(value, dict):
        return "{" + ",".join(f"{compact(key)}:{compact(item)}" for key, item in value.items()) + "}"
    if isinstance(value, list):
        return "[" + ",".join(compact(item) for item in value) + "]"
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"))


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
    pairs of strings and a frame's body {"sf", "s", "ops"} with every operation in its wire
    form, or bytes outside a message, {"raw": bytes}."""
    if isinstance(message, dict) and list(message) == ["raw"]:
        return is_bytes(message["raw"])
    if not (
        isinstance(message, dict)
        and list(message) == ["verb", "params", "body"]
        and isinstance(message["verb"], str)
        and isinstance(message["params"], list)
        and all(
            isinstance(p, list) and len(p) == 2 and all(isinstance(s, str) for s in p)
            for p in message["params"]
        )
    ):
        return False
    body = message["body"]
    return message["verb"] != "f" or (
        isinstance(body, dict)
        and list(body) == ["sf", "s", "ops"]
        and is_string(body["sf"])
        and is_count(body["s"])
        and ops_problem(body["ops"], SESSION_OPERATIONS) is None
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
    "reconciler-cases-rust.jsonl": reconciler_case,
    "reconciler-cases-typescript.jsonl": reconciler_case,
    "reconciler-pairs.jsonl": reconciler_pair,
    "reconciler-rust-pairs.jsonl": reconciler_pair,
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
            kept = parse_keeping_numbers(line)
        except ValueError as error:
            problems.append(f"{path.name}:{number}: not JSON: {error}")
            continue
        if line != compact(kept):
            problems.append(f"{path.name}:{number}: not the compact JSON an oracle writes")
        elif (problem := shape(value)) is not None:
            problems.append(f"{path.name}:{number}: {problem}")
    return problems


CASE_VECTORS = ["reconciler-cases-rust.jsonl", "reconciler-cases-typescript.jsonl"]


def cases_problems() -> list[str]:
    """The problems of the cases file, and of the vectors' cases against it."""
    name = CASES.relative_to(ROOT)
    try:
        cases = parse_keeping_numbers(CASES.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        return [f"{name}: cannot be read: {error}"]
    if not isinstance(cases, list):
        return [f"{name}: is not an array"]
    problems = []
    names: dict[str, int] = {}
    inputs: dict[str, int] = {}
    for number, case in enumerate(cases, 1):
        if not isinstance(case, dict) or list(case) != ["case", "group", "first", "second"]:
            problems.append(f"{name}: case {number} is not an object with the keys case, group, first and second")
            continue
        if case["group"] not in GROUPS:
            problems.append(f"{name}: case {number} ({case['case']}) has a group that is not one of the groups")
        if case["case"] in names:
            problems.append(f"{name}: case {number} has the name of case {names[case['case']]} ({case['case']})")
        names.setdefault(case["case"], number)
        both = compact([case["first"], case["second"]])
        if both in inputs:
            problems.append(f"{name}: case {number} ({case['case']}) has the input of case {inputs[both]}")
        inputs.setdefault(both, number)
    expected = [(case["case"], case["group"]) for case in cases if isinstance(case, dict) and "group" in case]
    for vector in CASE_VECTORS:
        path = VECTORS / vector
        try:
            lines = [json.loads(line) for line in path.read_text(encoding="utf-8").split("\n")[:-1]]
            given = [(line["case"], line["group"]) for line in lines]
        except (OSError, ValueError, KeyError, TypeError):
            continue  # the per-file check names what is wrong with the file
        if given != expected:
            problems.append(f"Tests/Vectors/{vector}: its cases and groups are not those of {name}, in order")
    return problems


def main() -> int:
    files = sorted(VECTORS.glob("*")) if VECTORS.is_dir() else []
    problems = [f"Tests/Vectors/{problem}" for path in files for problem in check(path)]
    missing = [name for name in COUNTS if not (VECTORS / name).is_file()]
    problems += [f"Tests/Vectors/{name}: missing" for name in missing]
    problems += cases_problems()
    for problem in problems:
        print(f"check-vectors: {problem}", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
