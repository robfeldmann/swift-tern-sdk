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
as the file. And it checks Oracles/session-scripts.json, which both session-transcripts
oracles play: every script has a name no other script has, a `follow` of FOLLOWS and
steps; and the two session-transcripts vectors give its scripts in its order. And it checks
Oracles/key-inputs.json, which both key-decodings oracles feed their decoder: every case has a
name, a group of KEY_GROUPS, a `follow` of FOLLOWS and chunks no other case has; and the two
key-decodings vectors give its cases in its order, each followed by its cuts at every byte
boundary, with the case's group, follow and chunks (the cut's chunks join to the case's bytes).
"""

from __future__ import annotations

import base64
import binascii
import functools
import json
import re
import sys
from collections.abc import Callable
from pathlib import Path

from oracles import ORACLES

ROOT = Path(__file__).resolve().parent.parent
VECTORS = ROOT / "Tests" / "Vectors"
CASES = ROOT / "Oracles" / "reconciler-cases.json"
SCRIPTS = ROOT / "Oracles" / "session-scripts.json"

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

PLAIN_CASES = ROOT / "Oracles" / "plain-cases.json"
FIXTURES = ROOT / "Tests" / "TernWireTests" / "Fixtures"
# The elements pages, in the order of elements-documents.jsonl.
PAGES = ["chrome", "data", "el", "input", "layout", "lists", "motion", "text", "work"]
# The widths each page is rendered at, and of a case that names none.
PLAIN_WIDTHS = [40, 80, 120]
# The groups of the plain cases, which docs/guides/oracles.md says what each holds.
PLAIN_GROUPS = ["controls", "data", "el", "inline", "layout", "lists", "spec", "text", "widths", "work"]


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
SESSION_VECTORS = {"rust": "session-transcripts-rust.jsonl", "typescript": "session-transcripts-typescript.jsonl"}
FOLLOWS = ["rust", "typescript", "neither"]


@functools.cache
def session_scripts() -> tuple[dict, dict]:
    """The scripts file's `hello` and its scripts by name, both empty when the file cannot
    be read (scripts_problems() says why)."""
    try:
        data = json.loads(SCRIPTS.read_text(encoding="utf-8"))
        return data["hello"], {script["script"]: script for script in data["scripts"]}
    except (OSError, ValueError, KeyError, TypeError):
        return {}, {}


def bytes_of(value: object) -> bytes:
    """The bytes a field holds, for a field is_bytes() holds of."""
    if isinstance(value, str):
        return value.encode()
    if isinstance(value, dict):
        return base64.b64decode(value["base64"])
    return b"".join(bytes_of(part) * repeat for part, repeat in value)


# A message the terminal sends, by the framing an input part names: its start and its end.
FRAMINGS = {
    "apc": (b"\x1b_tsp;", b"\x1b\\"),
    "osc-bel": (b"\x1b]877;tsp;", b"\x07"),
    "osc-st": (b"\x1b]877;tsp;", b"\x1b\\"),
}


def script_input(parts: object, hello: dict) -> bytes | None:
    """The bytes of a script's input step: text as it is, {"base64": …} decoded, and
    {"hello": fields}, {"reply": body} or {"event": body}, with an optional "frame", the
    message framed (a `hello` is the scripts file's with the fields replaced or added);
    None for a part that is none of these."""
    if not isinstance(parts, list):
        return None
    out = b""
    for part in parts:
        if isinstance(part, str):
            out += part.encode()
            continue
        if isinstance(part, dict) and list(part) == ["base64"] and is_whole_bytes(part):
            out += bytes_of(part)
            continue
        kinds = [key for key in ("hello", "reply", "event") if isinstance(part, dict) and key in part]
        if len(kinds) != 1 or set(part) - {kinds[0], "frame"} or part.get("frame", "apc") not in FRAMINGS:
            return None
        [kind] = kinds
        if kind == "hello" and not isinstance(part["hello"], dict):
            return None
        body = {**hello, **part["hello"]} if kind == "hello" else part[kind]
        start, end = FRAMINGS[part.get("frame", "apc")]
        text = json.dumps(body, ensure_ascii=False, separators=(",", ":"))
        out += start + (b"e;" if kind == "event" else b"r;") + text.encode() + end
    return out


def is_bool(value: object) -> bool:
    return type(value) is bool


def is_strings(value: object) -> bool:
    return isinstance(value, list) and all(map(is_string, value))


def is_number(value: object) -> bool:
    return type(value) in (int, float)


# Each call of a script: the arguments it must have and those it may have.
CALL_ARGUMENTS = {
    "blob": ({"data"}, {"mime"}),
    "blobs": ({"ids"}, set()),
    "caps": (set(), set()),
    "close": (set(), set()),
    "closeSurface": ({"surface", "keep"}, set()),
    "focus": ({"surface"}, {"id"}),
    "open": ({"surface"}, set()),
    "raw": ({"bytes"}, set()),
    "render": ({"surface", "view"}, set()),
    "resume": ({"surface"}, set()),
    "reveal": ({"surface", "id", "at"}, set()),
    "scroll": ({"surface", "id", "by"}, set()),
    "send": ({"surface", "ops"}, set()),
    "settle": ({"surface", "id"}, set()),
    "start": ({"app"}, {"version", "features", "bracketedPaste", "kittyKeyboard"}),
    "stylesheet": ({"surface", "name"}, {"css"}),
    "suspend": ({"surface"}, set()),
}

CAPS = {
    "term": is_string,
    "version": is_string,
    "kinds": is_strings,
    "features": is_strings,
    "apc": is_count,
    "credits": is_count,
    "cols": is_count,
    "cell": lambda cell: cell is None
    or (isinstance(cell, dict) and list(cell) == ["w", "h"] and all(map(is_number, cell.values()))),
    "dark": is_bool,
    "reduceMotion": is_bool,
    "hour12": is_bool,
}

# What a call returns on its own step when it does not fail; a call not named returns nothing.
CALL_RESULTS = {
    "blob": lambda id: is_string(id) and re.fullmatch("[0-9a-f]{64}", id) is not None,
    "caps": lambda caps: isinstance(caps, dict)
    and list(caps) == list(CAPS)
    and all(valid(caps[key]) for key, valid in CAPS.items()),
    "open": is_string,
}

# The calls that wait for the terminal, and what they return on the step where they end.
WAITING_CALLS = {
    "blobs": is_strings,
    "start": is_bool,
}

# The calls the TypeScript `Session` does not have.
TYPESCRIPT_MISSING = {"raw"}


def is_refusal(result: object) -> bool:
    return isinstance(result, dict) and list(result) == ["error"] and is_string(result["error"]) and result["error"] != ""


# The terminal effects of each port's session.
EFFECTS = {
    "rust": {
        "failed": is_bytes,
        "modes": lambda modes: isinstance(modes, list) and len(modes) == 2 and all(map(is_bool, modes)),
        "restore": lambda value: value is True,
        "write": is_bytes,
    },
    "typescript": {"failed": is_bytes, "raw": is_bool, "write": is_bytes},
}

# The refusal a call or `next` returns when the terminal refused one of its writes.
WRITE_REFUSALS = {"rust": {"error": "Io"}, "typescript": {"error": "Error: scripted write failure"}}

OPEN_OPTIONS = {
    "adopt": is_bool,
    "chat": is_bool,
    "closable": is_bool,
    "font": lambda font: font in ("mono", "sans"),
    "listen": is_bool,
    "role": is_string,
    "title": is_string,
}


def query_body(body: dict) -> bool:
    keys = list(body)
    if body.get("q") == "blobs":
        return keys == ["q", "ids"] and is_strings(body["ids"])
    return (
        body.get("q") == "hello"
        and keys[:3] == ["q", "v", "app"]
        and keys[3:] in ([], ["ver"], ["features"], ["ver", "features"])
        and isinstance(body["v"], list)
        and all(is_count(v) for v in body["v"])
        and is_string(body["app"])
        and is_string(body.get("ver", ""))
        and is_strings(body.get("features", []))
    )


# The body of each verb a session sends, the parameters it may carry beside `c` and `m`.
MESSAGES = {
    "b": (["mime"], lambda text: is_whole_bytes({"base64": text})),
    "f": (
        [],
        lambda body: isinstance(body, dict)
        and list(body) == ["sf", "s", "ops"]
        and is_string(body["sf"])
        and is_count(body["s"])
        and ops_problem(body["ops"], SESSION_OPERATIONS) is None,
    ),
    "o": (
        [],
        lambda body: isinstance(body, dict)
        and list(body)[:2] == ["id", "mode"]
        and is_string(body["id"])
        and body["mode"] in ("inline", "screen", "flow")
        and all(key in OPEN_OPTIONS and OPEN_OPTIONS[key](body[key]) for key in list(body)[2:]),
    ),
    "q": ([], lambda body: isinstance(body, dict) and query_body(body)),
    "s": (
        [],
        lambda body: isinstance(body, dict)
        and list(body) in (["sf", "name"], ["sf", "name", "css"])
        and all(map(is_string, body.values())),
    ),
    "x": (
        [],
        lambda body: isinstance(body, dict)
        and list(body) == ["id", "keep"]
        and is_string(body["id"])
        and is_bool(body["keep"]),
    ),
}


def is_sent(message: object) -> bool:
    """A message the session sent, {"verb", "params", "body"}: a verb of MESSAGES with
    its parameters as [key, value] pairs of strings and its body; or bytes outside a
    message, {"raw": bytes}, never empty."""
    if isinstance(message, dict) and list(message) == ["raw"]:
        return is_bytes(message["raw"]) and bytes_of(message["raw"]) != b""
    if not (isinstance(message, dict) and list(message) == ["verb", "params", "body"]):
        return False
    params, body = MESSAGES.get(message["verb"], (None, None))
    return (
        body is not None
        and isinstance(message["params"], list)
        and all(
            isinstance(p, list) and len(p) == 2 and p[0] in params and is_string(p[1])
            for p in message["params"]
        )
        and body(message["body"])
    )


PARAMETER = re.compile(rb"([A-Za-z0-9_-]+)=([\x21-\x3a\x3c-\x7e]*);")


def decode_sent(written: bytes) -> list | str:
    """What a session's writes send, read as TSP the way a Swift test reads them: each APC
    string `ESC _ tsp;<verb>;<key>=<value>;…;<body> ESC \\` a message; the pieces of a
    chunked message (`c=<chunk>`, all but the last `m=1`) one message with the first piece's
    parameters but `c` and `m`; the bytes between messages one {"raw": bytes} each. A
    problem instead when a later piece's chunk id, verb or other parameters differ from the
    first's, when bytes or another message fall inside a chunk sequence, or when a body
    does not read."""
    out: list = []
    other = b""
    joining: tuple[str, str, list, bytes] | None = None
    at = 0
    while at < len(written):
        if not written.startswith(b"\x1b_tsp;", at):
            if joining is not None:
                return "bytes fall inside a chunk sequence"
            other += written[at : at + 1]
            at += 1
            continue
        if other:
            out.append({"raw": other})
            other = b""
        end = written.find(b"\x1b\\", at + 6)
        if end < 0:
            return "an APC string is not ended"
        verb_bytes, separator, rest = written[at + 6 : end].partition(b";")
        at = end + 2
        if not separator:
            return "a message has no verb"
        verb = verb_bytes.decode("utf-8", "replace")
        params = []
        while match := PARAMETER.match(rest):
            params.append([match[1].decode(), match[2].decode()])
            rest = rest[match.end() :]
        chunk = next((value for key, value in params if key == "c"), None)
        more = ["m", "1"] in params
        params = [p for p in params if p[0] not in ("c", "m")]
        if chunk is None:
            if joining is not None:
                return "another message falls inside a chunk sequence"
            data = rest
        else:
            if joining is None:
                joining = (chunk, verb, params, b"")
            if (chunk, verb) != joining[:2]:
                return "a chunk sequence's pieces differ in chunk id or verb"
            if params and params != joining[2]:
                return "a later piece's parameters differ from the first piece's"
            joining = (chunk, verb, joining[2], joining[3] + rest)
            if more:
                continue
            _, verb, params, data = joining
            joining = None
        try:
            text = data.decode("utf-8")
            body = text if verb == "b" else json.loads(text)
        except ValueError:
            return f"a {verb} body does not read"
        out.append({"verb": verb, "params": params, "body": body})
    if joining is not None:
        return "a chunked message is not ended"
    if other:
        out.append({"raw": other})
    return out


def same_sent(sent: list, decoded: list) -> bool:
    """Whether `sent` is `decoded`, raw entries compared as bytes."""
    return len(sent) == len(decoded) and all(
        bytes_of(entry["raw"]) == expected["raw"] if "raw" in entry else entry == expected
        for entry, expected in zip(sent, decoded)
    )


KEY_FLAGS = ["ctrl", "alt", "shift", "meta"]


def is_key(key: object, port: str) -> bool:
    """A key: its `name` first, then its `text` and its modifiers, which the TypeScript
    file writes all four of and the Rust file only when true."""
    if not (isinstance(key, dict) and list(key)[:1] == ["name"] and is_string(key["name"]) and key["name"]):
        return False
    if set(key) - {"name", "text", *KEY_FLAGS} or not is_string(key.get("text", "")):
        return False
    flags = [flag for flag in key if flag in KEY_FLAGS]
    if port == "typescript":
        return sorted(flags) == sorted(KEY_FLAGS) and all(is_bool(key[flag]) for flag in flags)
    return all(key[flag] is True for flag in flags)


def is_event(event: object) -> bool:
    return isinstance(event, dict) and list(event)[:1] == ["ev"] and is_string(event["ev"])


def is_received(item: object, port: str) -> bool:
    """What `next` handed the program: {"key": key}, {"event": event}, {"msg": message,
    "event": event} or, from the Rust session only, {"clipboard": bytes}."""
    if not isinstance(item, dict):
        return False
    keys = list(item)
    if keys == ["key"]:
        return is_key(item["key"], port)
    if keys == ["event"]:
        return is_event(item["event"])
    if keys == ["msg", "event"]:
        return is_string(item["msg"]) and is_event(item["event"])
    return port == "rust" and keys == ["clipboard"] and is_bytes(item["clipboard"])


def same_step(step: object, given: object, hello: dict) -> bool:
    """Whether a line's step is the scripts file's: the same object, but an input's parts
    are the bytes they make."""
    if isinstance(given, dict) and list(given) == ["input"]:
        expected = script_input(given["input"], hello)
        return (
            expected is not None
            and isinstance(step, dict)
            and list(step) == ["input"]
            and is_bytes(step["input"])
            and bytes_of(step["input"]) == expected
        )
    return json.dumps(step) == json.dumps(given)


def step_kind(step: object) -> str | None:
    """`call`, `input`, `wait` or `fail`: what a script's step is, None for none of these."""
    if not isinstance(step, dict) or not step:
        return None
    kind = next(iter(step))
    if kind == "call" and is_string(step["call"]) and step["call"] in CALL_ARGUMENTS:
        required, optional = CALL_ARGUMENTS[step["call"]]
        return kind if required <= set(step) - {"call"} <= required | optional else None
    if kind == "wait":
        return kind if list(step) == ["wait"] and step["wait"] in ("hello", "keys") else None
    return kind if list(step) == [kind] and kind in ("input", "fail") else None


def session_transcript(port: str) -> Callable[[object], str | None]:
    """The check of a line of `port`'s session transcripts: {"script", "follow", "steps"},
    the script and its `follow` as the scripts file has them, and every step {"step",
    "result", "terminal", "sent", "received"}, the step the script's. A call's result is
    what that call returns, a refusal {"error": name} or, in the TypeScript file, {"missing":
    true} for a call that port does not have; a call that waits for the terminal has null on
    its own step and its result on a later input or wait step, which have null otherwise.
    `terminal` holds the port's effects, each refused write starting with the prefix of the
    earliest `fail` step not yet used, and every `fail` step used; a write refusal (Rust's
    `Io`) only on a step with a refused write; `sent` is the step's writes read as TSP,
    never an empty or doubled raw entry; `received` the port's keys, events and messages;
    and `close` is a script's last step."""
    effects = EFFECTS[port]

    def check_line(line: object) -> str | None:
        if not isinstance(line, dict) or list(line) != ["script", "follow", "steps"]:
            return 'not an object with the keys "script", "follow" and "steps", in that order'
        hello, scripts = session_scripts()
        script = scripts.get(line["script"]) if is_string(line["script"]) else None
        if script is None:
            return f'"script" is not a script of {SCRIPTS.name}'
        if line["follow"] != script.get("follow"):
            return f'"follow" is not the script\'s'
        steps = line["steps"]
        if not isinstance(steps, list) or len(steps) != len(script.get("steps", [])):
            return '"steps" are not as many as the script\'s'
        waiting = None
        # The prefixes of the `fail` steps whose write the terminal has not refused yet.
        armed: list[bytes] = []
        for at, (entry, given) in enumerate(zip(steps, script["steps"])):
            if not isinstance(entry, dict) or list(entry) != SESSION_STEP_KEYS:
                return f"step {at} is not an object with the keys {', '.join(SESSION_STEP_KEYS)}, in that order"
            step, result = entry["step"], entry["result"]
            kind = step_kind(step)
            if kind is None:
                return f"step {at}: {json.dumps(step, ensure_ascii=False)[:80]} is not a call, an input, a wait or a fail"
            if not same_step(step, given, hello):
                return f"step {at}: not the script's step"
            if kind == "call":
                name = step["call"]
                if waiting is not None:
                    return f"step {at}: {name} is called while {waiting} waits"
                if name == "close" and at != len(steps) - 1:
                    return f"step {at}: close is not the script's last step"
                if name in WAITING_CALLS and result is None:
                    waiting = name
                elif port == "typescript" and name in TYPESCRIPT_MISSING:
                    if result != {"missing": True}:
                        return f'step {at}: {name}\'s result is not {{"missing": true}}'
                elif not (is_refusal(result) or CALL_RESULTS.get(name, lambda r: r is None)(result)):
                    return f"step {at}: {json.dumps(result, ensure_ascii=False)[:80]} is not what {name} returns"
            elif result is not None:
                # A refusal with no call waiting is the program's `next` failing.
                if not (is_refusal(result) or (waiting is not None and WAITING_CALLS[waiting](result))):
                    return f"step {at}: {json.dumps(result, ensure_ascii=False)[:80]} is a result no call returns here"
                waiting = None
            terminal = entry["terminal"]
            if not (
                isinstance(terminal, list)
                and all(
                    isinstance(effect, dict)
                    and len(effect) == 1
                    and next(iter(effect)) in effects
                    and effects[next(iter(effect))](next(iter(effect.values())))
                    for effect in terminal
                )
            ):
                return f'step {at}: "terminal" is not an array of the {port} session\'s effects'
            for effect in terminal:
                if "failed" in effect:
                    if not (armed and bytes_of(effect["failed"]).startswith(armed[0])):
                        return f"step {at}: a refused write that no fail step before it armed"
                    armed.pop(0)
            if result == WRITE_REFUSALS[port] and not any("failed" in effect for effect in terminal):
                return f"step {at}: a write refusal with no refused write on its step"
            if kind == "fail":
                armed.append(bytes_of(step["fail"]))
            sent = entry["sent"]
            if not (isinstance(sent, list) and all(map(is_sent, sent))):
                return f'step {at}: "sent" is not an array of messages and bytes'
            if any("raw" in a and "raw" in b for a, b in zip(sent, sent[1:])):
                return f'step {at}: "sent" has two raw entries in a row'
            decoded = decode_sent(b"".join(bytes_of(e["write"]) for e in terminal if "write" in e))
            if isinstance(decoded, str):
                return f"step {at}: its writes do not read as TSP: {decoded}"
            if not same_sent(sent, decoded):
                return f'step {at}: "sent" is not its writes read as TSP'
            received = entry["received"]
            if not (isinstance(received, list) and all(is_received(item, port) for item in received)):
                return f'step {at}: "received" is not an array of what the {port} session hands the program'
        if waiting is not None:
            return f"{waiting} never returns"
        if armed:
            return "a fail step whose write the terminal never refused"
        return None

    return check_line


def elements_document(line: object) -> str | None:
    """{"page", "recording", "surface", "mode", "frames", "document"}: one of the nine
    elements pages, the recording of it that Tests/TernWireTests/Fixtures/ holds, and the
    surface's document as regions of wire nodes whose `main` is not null."""
    keys = ["page", "recording", "surface", "mode", "frames", "document"]
    if not isinstance(line, dict) or list(line) != keys:
        return f"not an object with the keys {', '.join(keys)}, in that order"
    if line["page"] not in PAGES:
        return f'"page" is not one of {", ".join(PAGES)}'
    recording = f"tern-sdk-0.2.0-elements-{line['page']}"
    if line["recording"] != recording:
        return f'"recording" is not {recording}'
    if not (FIXTURES / f"{recording}.raw").is_file():
        return f"Tests/TernWireTests/Fixtures/{recording}.raw is missing"
    if not (is_string(line["surface"]) and line["surface"]):
        return '"surface" is not a name'
    if line["mode"] not in ("screen", "inline", "flow"):
        return '"mode" is not screen, inline or flow'
    if not (is_count(line["frames"]) and line["frames"] > 0):
        return '"frames" is not a positive count'
    if (problem := regions_problem("document", line["document"], False)) is not None:
        return problem
    if line["document"]["main"] is None:
        return '"document"."main" is null'
    return document_problem(line["document"])


def document_problem(document: dict) -> str | None:
    """What a terminal holds that a wire node of a page cannot: the root of a region has
    the region's name for its id, ids are unique in the document, no node holds an empty
    `p`, and no prop is null (a null prop is absent in the document)."""
    seen: set[str] = set()

    def walk(node: dict) -> str | None:
        if not (is_string(node.get("id")) and node["id"]):
            return f"a {node.get('k')} node has no id"
        if node["id"] in seen:
            return f'the id "{node["id"]}" is used twice'
        seen.add(node["id"])
        props = node.get("p")
        if props is not None and not props:
            return f'"{node["id"]}" holds an empty `p`'
        for key, value in (props or {}).items():
            if value is None:
                return f'"{node["id"]}" holds a null prop `{key}`'
        for child in node.get("c", []):
            if (problem := walk(child)) is not None:
                return problem
        return None

    for region, root in document.items():
        if root is None:
            continue
        if root.get("id") != region:
            return f'the root of "{region}" has the id "{root.get("id")}", not "{region}"'
        if (problem := walk(root)) is not None:
            return f'"document"."{region}": {problem}'
    return None


# Rust's `char::is_whitespace`, the Unicode White_Space property.
RUST_WHITESPACE = frozenset(
    [*range(0x09, 0x0E), 0x20, 0x85, 0xA0, 0x1680, *range(0x2000, 0x200B), 0x2028, 0x2029, 0x202F, 0x205F, 0x3000]
)


def plain_text(port: str) -> Callable[[object], str | None]:
    """The check of a line of `port`'s plain text: {"name", "group", "follow", "cols",
    "text"}, with the text as a string. Each port's rule for its lines, stated once:
    Rust ends every line it writes with a newline, so its text is empty or ends with
    one, and no line ends in a character of the Unicode White_Space property; TypeScript
    joins its lines with newlines, so its text ends with one only when its last line is
    empty, and no line ends in a space or a tab."""

    def check_line(line: object) -> str | None:
        keys = ["name", "group", "follow", "cols", "text"]
        if not isinstance(line, dict) or list(line) != keys:
            return f"not an object with the keys {', '.join(keys)}, in that order"
        if not (is_string(line["name"]) and line["name"]):
            return '"name" is not a name'
        if line["group"] not in ["pages", *PLAIN_GROUPS]:
            return '"group" is not one of the groups'
        if line["follow"] not in FOLLOWS:
            return f'"follow" is none of {", ".join(FOLLOWS)}'
        if not is_count(line["cols"]):
            return '"cols" is not a count'
        if not is_string(line["text"]):
            return '"text" is not a string'
        text = line["text"]
        if port == "rust":
            if text and not text.endswith("\n"):
                return '"text" does not end with the newline the Rust port ends its lines with'
            written = text[:-1].split("\n") if text else []
            if any(row and ord(row[-1]) in RUST_WHITESPACE for row in written):
                return '"text" has a line that ends in white space, which the Rust port drops'
        elif any(row.endswith((" ", "\t")) for row in text.split("\n")):
            return '"text" has a line that ends in a space or a tab, which the TypeScript port drops'
        return None

    return check_line


KEY_INPUTS = ROOT / "Oracles" / "key-inputs.json"
KEY_VECTORS = {"rust": "key-decodings-rust.jsonl", "typescript": "key-decodings-typescript.jsonl"}
# The groups of the key cases, which docs/guides/oracles.md says what each holds.
KEY_GROUPS = [
    "chunks",
    "control",
    "csi-intermediates",
    "csi-legacy",
    "csi-legacy-unmapped",
    "csi-params",
    "csi-params-plus",
    "csi-private",
    "escape",
    "flush",
    "kitty-alternates",
    "kitty-code",
    "kitty-code-invalid",
    "kitty-event",
    "kitty-functional",
    "kitty-malformed",
    "kitty-mods",
    "kitty-named",
    "kitty-text",
    "modifiers",
    "modifiers-event",
    "modify-other-keys",
    "multi",
    "paste",
    "paste-alt",
    "paste-unterminated",
    "printable",
    "ss3",
    "ss3-unknown",
    "string-sequences",
    "utf8",
    "utf8-invalid",
]
# A split case is fed cut at every byte boundary when its one chunk is 2 to this many bytes
# and not all printable ASCII.
KEY_LONGEST_SPLIT = 32
KEY_FIELDS = ["name", "text", "ctrl", "alt", "shift", "meta"]
KEY_RUST_FIELDS = KEY_FIELDS + ["is", "typed", "display"]
KEY_LINE = ["case", "group", "follow", "chunks", "keys", "flush", "pending"]


def whole(data: bytes) -> object:
    """Bytes as an oracle writes them when short: a string if UTF-8, else {"base64": …}."""
    try:
        return data.decode("utf-8")
    except UnicodeDecodeError:
        return {"base64": base64.b64encode(data).decode()}


def is_flush(value: object) -> bool:
    return value == {"flush": True}


@functools.cache
def key_inputs() -> tuple[list[str], list[dict]]:
    """The chords and the cases of the key inputs file, both empty when it cannot be read
    (key_problems() says why)."""
    try:
        data = json.loads(KEY_INPUTS.read_text(encoding="utf-8"))
        return data["chords"], [case for case in data["cases"] if isinstance(case, dict)]
    except (OSError, ValueError, KeyError, TypeError):
        return [], []


def key_lines() -> list[tuple[str, str, str, list]]:
    """The (case, group, follow, chunks) of every line of a key vector, in order: each case
    of the inputs file, then, when it is one chunk of 2 to KEY_LONGEST_SPLIT bytes that are
    not all printable ASCII, the case cut at each byte boundary."""
    lines = []
    for case in key_inputs()[1]:
        name, group, follow, chunks = case["case"], case["group"], case["follow"], case["chunks"]
        lines.append((name, group, follow, chunks))
        if len(chunks) == 1 and not is_flush(chunks[0]):
            data = bytes_of(chunks[0])
            if 2 <= len(data) <= KEY_LONGEST_SPLIT and not all(0x20 <= byte <= 0x7E for byte in data):
                for cut in range(1, len(data)):
                    pieces = [whole(data[:cut]), whole(data[cut:])]
                    lines.append((f"{name}@{cut}", group, follow, pieces))
    return lines


def chord_is(key: dict, chord: str) -> bool:
    """Whether the key is the chord, as the Rust SDK's `Key::is` answers: modifiers, then a
    name, joined by `+`, every modifier matching exactly."""
    held = {"ctrl": False, "alt": False, "shift": False, "meta": False}
    name = chord
    while "+" in name:
        modifier, rest = name.split("+", 1)
        if modifier in held:
            held[modifier] = True
        elif modifier in ("cmd", "super"):
            held["meta"] = True
        else:
            break
        name = rest
    return key["name"] == name and all(key[modifier] == value for modifier, value in held.items())


def key_value(key: object, port: str) -> str | None:
    if not isinstance(key, dict) or list(key) != (KEY_RUST_FIELDS if port == "rust" else KEY_FIELDS):
        return f"{json.dumps(key, ensure_ascii=False)[:80]} is not a key"
    if not (is_string(key["name"]) and is_string_or_null(key["text"]) and all(map(is_bool, list(key.values())[2:6]))):
        return f"{json.dumps(key, ensure_ascii=False)[:80]} is not a key"
    if port == "rust":
        chords = key_inputs()[0]
        typed = None if key["ctrl"] or key["alt"] or key["meta"] or key["name"] == "paste" else key["text"]
        display = "".join(
            prefix for held, prefix in zip(list(key.values())[2:6], ["ctrl+", "alt+", "shift+", "meta+"]) if held
        )
        if key["is"] != [chord for chord in chords if chord_is(key, chord)]:
            return f"{key['name']!r}: \"is\" is not the chords the key is"
        if key["typed"] != typed:
            return f"{key['name']!r}: \"typed\" is not its text without Control, Alt or Meta"
        if key["display"] != display + key["name"]:
            return f"{key['name']!r}: \"display\" is not its modifiers and name"
    return None


def key_decoding(port: str) -> Callable[[object], str | None]:
    """The check of a line of `port`'s key decodings: {"case", "group", "follow", "chunks",
    "keys", "flush", "pending"}, a key for each call (a chunk's or the flush's) per chunk and
    whether the decoder holds bytes after each call, the flush's last."""

    def check_line(line: object) -> str | None:
        if not isinstance(line, dict) or list(line) != KEY_LINE:
            return f"is not an object with the keys {', '.join(KEY_LINE)}"
        if not is_string(line["case"]) or line["group"] not in KEY_GROUPS or line["follow"] not in FOLLOWS:
            return "has a case that is not a string, a group that is none of the groups or a follow that is none of the follows"
        chunks, keys = line["chunks"], line["keys"]
        if not (isinstance(chunks, list) and chunks and all(is_flush(c) or is_whole_bytes(c) for c in chunks)):
            return '"chunks" is not an array of bytes and flushes'
        if not (isinstance(keys, list) and len(keys) == len(chunks)):
            return '"keys" is not an array with an entry for each chunk'
        pending = line["pending"]
        if not (isinstance(pending, list) and len(pending) == len(chunks) + 1 and all(map(is_bool, pending))):
            return '"pending" is not an array of booleans with an entry for each chunk and one for the flush'
        for given in [*keys, line["flush"]]:
            if not isinstance(given, list):
                return "a call's keys are not an array"
            for key in given:
                if (problem := key_value(key, port)) is not None:
                    return problem
        return None

    return check_line


# Vector file name -> the check of one line's value.
SHAPES = {
    "elements-documents.jsonl": elements_document,
    "input-items.jsonl": input_item,
    "plain-text-rust.jsonl": plain_text("rust"),
    "plain-text-typescript.jsonl": plain_text("typescript"),
    "key-decodings-rust.jsonl": key_decoding("rust"),
    "key-decodings-typescript.jsonl": key_decoding("typescript"),
    "reconciler-cases-rust.jsonl": reconciler_case,
    "reconciler-cases-typescript.jsonl": reconciler_case,
    "reconciler-pairs.jsonl": reconciler_pair,
    "reconciler-rust-pairs.jsonl": reconciler_pair,
    "session-transcripts-rust.jsonl": session_transcript("rust"),
    "session-transcripts-typescript.jsonl": session_transcript("typescript"),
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


def scripts_problems() -> list[str]:
    """The problems of the scripts file, and of the vectors' scripts against it."""
    name = SCRIPTS.relative_to(ROOT)
    try:
        data = json.loads(SCRIPTS.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        return [f"{name}: cannot be read: {error}"]
    if not (isinstance(data, dict) and list(data) == ["hello", "scripts"] and isinstance(data["scripts"], list)):
        return [f"{name}: is not an object with the keys hello and scripts"]
    if not isinstance(data["hello"], dict):
        return [f"{name}: its hello is not an object"]
    problems = []
    names: dict[str, int] = {}
    for number, script in enumerate(data["scripts"], 1):
        if not (
            isinstance(script, dict)
            and list(script) == ["script", "follow", "steps"]
            and is_string(script["script"])
            and isinstance(script["steps"], list)
            and script["steps"]
        ):
            problems.append(f"{name}: script {number} is not an object with the keys script, follow and steps")
            continue
        if script["follow"] not in FOLLOWS:
            problems.append(f"{name}: script {number} ({script['script']}) follows none of {', '.join(FOLLOWS)}")
        if script["script"] in names:
            problems.append(f"{name}: script {number} has the name of script {names[script['script']]} ({script['script']})")
        names.setdefault(script["script"], number)
    expected = [script.get("script") for script in data["scripts"] if isinstance(script, dict)]
    for vector in SESSION_VECTORS.values():
        path = VECTORS / vector
        try:
            given = [json.loads(line)["script"] for line in path.read_text(encoding="utf-8").split("\n")[:-1]]
        except (OSError, ValueError, KeyError, TypeError):
            continue  # the per-file check names what is wrong with the file
        if given != expected:
            problems.append(f"Tests/Vectors/{vector}: its scripts are not those of {name}, in order")
    return problems


PLAIN_VECTORS = ["plain-text-rust.jsonl", "plain-text-typescript.jsonl"]


def plain_problems() -> list[str]:
    """The problems of the plain cases file, and of the vectors' lines against it and the
    documents: every page at each of PLAIN_WIDTHS, then each case at its widths, in order,
    each with the name, group, follow and columns the inputs give, in both vectors."""
    name = PLAIN_CASES.relative_to(ROOT)
    try:
        cases = json.loads(PLAIN_CASES.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        return [f"{name}: cannot be read: {error}"]
    if not isinstance(cases, list):
        return [f"{name}: is not an array"]
    problems = []
    names: dict[str, int] = {}
    expected = [(f"page-{page}", "pages", "rust", cols) for page in PAGES for cols in PLAIN_WIDTHS]
    for number, case in enumerate(cases, 1):
        if not (
            isinstance(case, dict)
            and list(case) in (["case", "group", "follow", "view"], ["case", "group", "follow", "cols", "view"])
            and is_string(case["case"])
            and case["case"]
        ):
            problems.append(f"{name}: case {number} is not an object with the keys case, group, follow, cols (optional) and view")
            continue
        label = f"case {number} ({case['case']})"
        if case["group"] not in PLAIN_GROUPS:
            problems.append(f"{name}: {label} has a group that is not one of the groups")
        if case["follow"] not in FOLLOWS:
            problems.append(f"{name}: {label} follows none of {', '.join(FOLLOWS)}")
        if case["case"] in names or case["case"].startswith("page-"):
            problems.append(f"{name}: {label} has the name of case {names.get(case['case'], 'a page')}")
        names.setdefault(case["case"], number)
        widths = case.get("cols", PLAIN_WIDTHS)
        if not (isinstance(widths, list) and widths and all(is_count(cols) for cols in widths) and len(set(widths)) == len(widths)):
            problems.append(f"{name}: {label} has columns that are not a list of distinct counts")
            continue
        if not (isinstance(case["view"], dict) and set(case["view"]) <= set(REGIONS)):
            problems.append(f"{name}: {label} has a view that is not an object with some of the keys {', '.join(REGIONS)}")
        expected += [(case["case"], case["group"], case["follow"], cols) for cols in widths]
    for vector in PLAIN_VECTORS:
        path = VECTORS / vector
        try:
            given = [
                (line["name"], line["group"], line["follow"], line["cols"])
                for line in (json.loads(text) for text in path.read_text(encoding="utf-8").split("\n")[:-1])
            ]
        except (OSError, ValueError, KeyError, TypeError):
            continue  # the per-file check names what is wrong with the file
        if given != expected:
            problems.append(f"Tests/Vectors/{vector}: its names, groups, follows and columns are not those of the pages and {name}, in order")
    path = VECTORS / "elements-documents.jsonl"
    try:
        pages = [json.loads(text)["page"] for text in path.read_text(encoding="utf-8").split("\n")[:-1]]
    except (OSError, ValueError, KeyError, TypeError):
        pages = PAGES  # the per-file check names what is wrong with the file
    if pages != PAGES:
        problems.append("Tests/Vectors/elements-documents.jsonl: its pages are not the nine elements pages, in order")
    return problems


def key_problems() -> list[str]:
    """The problems of the key inputs file, and of the vectors' lines against it."""
    name = KEY_INPUTS.relative_to(ROOT)
    try:
        data = json.loads(KEY_INPUTS.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        return [f"{name}: cannot be read: {error}"]
    if not (isinstance(data, dict) and list(data) == ["chords", "cases"] and isinstance(data["cases"], list)):
        return [f"{name}: is not an object with the keys chords and cases"]
    if not (is_strings(data["chords"]) and len(set(data["chords"])) == len(data["chords"])):
        return [f"{name}: its chords are not an array of different strings"]
    problems = []
    names: dict[str, int] = {}
    inputs: dict[str, int] = {}
    for number, case in enumerate(data["cases"], 1):
        if not (
            isinstance(case, dict)
            and list(case) == ["case", "group", "follow", "chunks"]
            and is_string(case["case"])
            and isinstance(case["chunks"], list)
            and case["chunks"]
        ):
            problems.append(f"{name}: case {number} is not an object with the keys case, group, follow and chunks")
            continue
        label = f"case {number} ({case['case']})"
        if "@" in case["case"]:
            problems.append(f"{name}: {label} has an @ in its name, which the cut cases' names use")
        if case["group"] not in KEY_GROUPS:
            problems.append(f"{name}: {label} has a group that is not one of the groups")
        if case["follow"] not in FOLLOWS:
            problems.append(f"{name}: {label} follows none of {', '.join(FOLLOWS)}")
        if not all(is_flush(chunk) or is_whole_bytes(chunk) for chunk in case["chunks"]):
            problems.append(f"{name}: {label} has a chunk that is not a string, {{\"base64\": …}} or a flush")
        if case["case"] in names:
            problems.append(f"{name}: {label} has the name of case {names[case['case']]}")
        names.setdefault(case["case"], number)
        chunks = compact(case["chunks"])
        if chunks in inputs:
            problems.append(f"{name}: {label} has the chunks of case {inputs[chunks]}")
        inputs.setdefault(chunks, number)
    if problems:
        return problems
    expected = key_lines()
    for vector in KEY_VECTORS.values():
        path = VECTORS / vector
        try:
            given = [json.loads(line) for line in path.read_text(encoding="utf-8").split("\n")[:-1]]
            given = [(line["case"], line["group"], line["follow"], line["chunks"]) for line in given]
        except (OSError, ValueError, KeyError, TypeError):
            continue  # the per-file check names what is wrong with the file
        if given != expected:
            at = next((i for i, (a, b) in enumerate(zip(given, expected)) if a != b), min(len(given), len(expected)))
            problems.append(
                f"Tests/Vectors/{vector}: its cases, groups, follows and chunks are not those of {name} "
                f"and the cuts of its cases, in order (the first line that differs is {at + 1})"
            )
    return problems


def main() -> int:
    files = sorted(VECTORS.glob("*")) if VECTORS.is_dir() else []
    problems = [f"Tests/Vectors/{problem}" for path in files for problem in check(path)]
    missing = [name for name in COUNTS if not (VECTORS / name).is_file()]
    problems += [f"Tests/Vectors/{name}: missing" for name in missing]
    problems += cases_problems()
    problems += scripts_problems()
    problems += plain_problems()
    problems += key_problems()
    for problem in problems:
        print(f"check-vectors: {problem}", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
