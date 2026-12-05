#!/usr/bin/env python3
"""Check that every test the ports hold is a Swift test of this package or a line saying why not.

Stencil's SDKs hold tests of their own: the Rust SDK's `#[test]` functions and doctests, and the
Python, Go and TypeScript SDKs' test files. Tests/ledger.tsv has one line for each, with the
slice of the SDK's plan that ports it and a status: `pending`, `ported` (the note is the Swift
test's name, as written between backticks) or `not applicable` (the note is the reason).
The tests are read from an export of the commit scripts/config/tern-sdk.json pins, made as
scripts/oracles.py makes it. The check fails, naming each offender, when a port's test has no
line, a line names a test the port does not have, a `ported` line names a Swift test no file of
Tests/ declares and runs, two `ported` lines of one port name one Swift test, a `not applicable`
line has no reason, or a Rust test's slice differs from the table here. `--through N` also
fails while a line of a slice up to N is `pending`. `--sync` adds a `pending` line for each
test that has none. Each run prints the counts, and each `not applicable` line with its reason.
"""

from __future__ import annotations

import argparse
import ast
import re
import sys
import tempfile
from collections import Counter
from dataclasses import dataclass
from pathlib import Path

import oracles

ROOT = oracles.ROOT
LEDGER = ROOT / "Tests" / "ledger.tsv"
TESTS = ROOT / "Tests"

HEADER = ["port", "file", "test", "slice", "status", "note"]
STATUSES = ["pending", "ported", "not applicable"]
UNSET = "?"
MINIMUM_WORDS_OF_REASON = 3

# The steps of the SDK's plan that port tests, by number.
SLICES = {
    4: "the wire frames both directions: encoding, chunks, the split of a pty's input, a blob's id",
    5: "the reconciler",
    6: "a program's session as a value: handshake, surfaces, credits, blobs, and events routed "
    "to a surface and a node",
    8: "the core of a view: props, actions, slots, handlers, and the routing of an event to a handler",
    9: "builders for every kind",
    10: "keys, the tty and recording",
    11: "plain, print and ask",
    13: "the five examples",
}
SLICE_TEXTS = {str(number) for number in SLICES}

# The slice that ports the tests of a Rust file (and its doctests): a file, or a folder when
# the path ends in a slash.
RUST_SLICES = {
    "rust/examples/": 13,
    "rust/src/helpers.rs": 11,
    "rust/src/input.rs": 4,
    "rust/src/keys.rs": 10,
    "rust/src/lib.rs": 13,
    "rust/src/plain.rs": 11,
    "rust/src/reconcile.rs": 5,
    "rust/src/record.rs": 10,
    "rust/src/session.rs": 6,
    "rust/src/term.rs": 10,
    "rust/src/ui/": 9,
    "rust/src/wire.rs": 4,
    "rust/tests/session.rs": 6,
}

# The Rust tests whose slice is not their file's: a test that holds two layers waits for the
# later one, which the Swift test of it needs. A name the port no longer has is a problem.
RUST_TEST_SLICES = {
    ("rust/src/reconcile.rs", "a_failed_render_keeps_the_last"): 8,
    ("rust/src/reconcile.rs", "a_render_builds_and_diffs_only_what_changed"): 8,
    ("rust/src/reconcile.rs", "pointer_actions_match_both_name_and_value"): 8,
    ("rust/src/reconcile.rs", "reordered_and_inserted_children_diff_as_when_built_afresh"): 8,
    ("rust/src/reconcile.rs", "slotted_nodes_become_keyed_children_sent_by_id"): 8,
    ("rust/src/reconcile.rs", "text_after_a_slotted_head_drops_the_child"): 8,
    ("rust/src/session.rs", "doctest (module)"): 10,  # the example connects over a tty and loops on `next`
    ("rust/src/session.rs", "probe_follows_the_environment_and_the_tmux_option"): 10,  # reads `TERN_TSP`, `TMUX` and tmux's option
    ("rust/src/session.rs", "tmux_refusing_titles_off_means_no_tsp"): 10,  # tmux's titles are the tty layer's
    ("rust/src/session.rs", "tmux_sends_hello_alone_and_restores_titles_on_close"): 10,  # the titles are the tty's; the value's half is a hello alone
    ("rust/src/session.rs", "tmux_without_a_reply_restores_titles"): 10,  # restores the titles; the value's half is the hello wait timing out
    ("rust/tests/session.rs", "a_lone_escape_becomes_a_key_after_quiet"): 10,  # asserts a key; the value hands out the undecided bytes
    ("rust/tests/session.rs", "a_wake_ends_an_unbounded_wait"): 10,  # a waker breaks a blocking read, which the value never does
    ("rust/tests/session.rs", "close_attempts_x_and_restores_even_when_final_frame_and_resets_fail"): 10,  # asserts the tty's restoring and the error `close` returns
    ("rust/tests/session.rs", "close_flushes_closes_surfaces_undoes_modes_and_restores"): 10,  # asserts the tty's modes undone and restored
    ("rust/tests/session.rs", "da1_first_means_no_tsp_and_restores_the_tty"): 10,  # asserts the tty restored
    ("rust/tests/session.rs", "events_route_to_handlers_and_the_rest_reach_the_loop"): 9,  # `on_change` is a checkbox's handler, and the kind is slice 9's
    ("rust/tests/session.rs", "failed_mode_setup_resets_attempted_modes_and_restores"): 10,  # the modes are the tty's
    ("rust/tests/session.rs", "handshake_keeps_trailing_input_and_obeys_same_read_order"): 10,  # asserts the keys `next` hands out and the tty restored
    ("rust/tests/session.rs", "handshake_reads_the_reply_and_enables_modes"): 10,  # asserts the modes written to the tty
    ("rust/tests/session.rs", "recording_logs_both_directions"): 10,  # asserts the recording file
    ("rust/tests/session.rs", "short_polls_do_not_flush_input_and_zero_polls_dispatch_ready_acks"): 10,  # asserts polls with deadlines and a key
    ("rust/tests/session.rs", "silence_times_out_and_restores_the_tty"): 10,  # asserts a timer and the tty restored
    ("rust/tests/session.rs", "table_row_actions_route_with_the_row_as_item"): 9,  # the row is a table's, and the kind is slice 9's
}

RUST_ROOTS = ["rust/src", "rust/tests", "rust/examples"]
PYTHON_ROOT = "python/tests"
GO_ROOT = "go"
TS_ROOT = "typescript/test"


@dataclass(frozen=True)
class PortTest:
    port: str
    file: str
    name: str

    @property
    def key(self) -> tuple[str, str, str]:
        return (self.port, self.file, self.name)


@dataclass(frozen=True)
class Entry:
    number: int
    port: str
    file: str
    test: str
    slice: str
    status: str
    note: str

    @property
    def key(self) -> tuple[str, str, str]:
        return (self.port, self.file, self.test)

    def line(self) -> str:
        """The line as the file holds it: no trailing tab when the note is empty."""
        fields = [self.port, self.file, self.test, self.slice, self.status]
        return "\t".join([*fields, self.note] if self.note else fields)


def rust_slice(file: str, test: str) -> int | None:
    if (file, test) in RUST_TEST_SLICES:
        return RUST_TEST_SLICES[(file, test)]
    for path, slice_ in RUST_SLICES.items():
        if file == path or (path.endswith("/") and file.startswith(path)):
            return slice_
    return None


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as error:
        raise oracles.Failure(f"cannot read {path.name} of the SDK export: {error}")


def blank(text: str) -> str:
    """`text` with each character but a newline replaced by a space, so offsets and lines of
    a masked source stay those of the source."""
    return re.sub(r"[^\n]", " ", text)


def end_of_group(text: str, start: int, pair: str = "()") -> int:
    """The index after the group of `pair` that begins at `start`, in masked text."""
    opener, closer = pair
    depth, i = 0, start
    while i < len(text):
        depth += (text[i] == opener) - (text[i] == closer)
        i += 1
        if depth == 0:
            return i
    return len(text)


# Rust ------------------------------------------------------------------------------------

RUST_CHAR = re.compile(r"'(?:\\(?:x[0-9A-Fa-f]{2}|u\{[0-9A-Fa-f_]+\}|.)|[^\\'\n])'", re.DOTALL)
RUST_RAW_STRING = re.compile(r'b?r(#*)"')
RUST_TEST_ATTRIBUTE = re.compile(r"#\s*\[\s*(?:\w+\s*::\s*)*(?:test|rstest|test_case)\b")
RUST_ATTRIBUTE = re.compile(r"#\s*\[")
RUST_FUNCTION = re.compile(
    r"\s*(?:pub(?:\s*\([^)]*\))?\s+)?(?:(?:const|async|unsafe|default)\s+)*(?:extern\s+)?"
    r"fn\s+(\w+)"
)
RUST_ITEM = re.compile(
    r"(?:pub(?:\s*\([^)]*\))?\s+)?(?:(?:const|async|unsafe|default)\s+)*(?:extern\s+)?"
    r"(fn|struct|enum|union|trait|type|const|static|mod|macro_rules!)\s*(\w+)"
)
RUST_ENCLOSING = re.compile(
    r"^([ \t]*)(?:pub\s+)?(?:unsafe\s+)?(impl|trait)\b([^{;]*)\{", re.MULTILINE
)
RUST_FENCE = re.compile(r"^(`{3,}|~{3,})(.*)$")
RUST_FENCE_WORDS = re.compile(
    r"rust|no_run|should_panic|compile_fail|test_harness|standalone_crate|edition\d+|ignore(?:-[\w-]*)?"
)


@dataclass(frozen=True)
class Doc:
    offset: int
    line: int
    inner: bool
    text: str


def lex_rust(source: str) -> tuple[str, list[Doc]]:
    """The source with each comment, string and character literal blanked (so `#[test]` in
    one is not a test and a `"` in a character is not a string), and its doc comments."""
    out: list[str] = []
    docs: list[Doc] = []
    i, n = 0, len(source)
    while i < n:
        if source.startswith("//", i):
            j = source.find("\n", i)
            j = n if j < 0 else j
            if source.startswith("//!", i) or (
                source.startswith("///", i) and not source.startswith("////", i)
            ):
                docs.append(Doc(i, source.count("\n", 0, i), source[i + 2] == "!", source[i + 3 : j]))
            out.append(" " * (j - i))
            i = j
        elif source.startswith("/*", i):
            if (source.startswith("/**", i) and not source.startswith(("/***", "/**/"), i)) or (
                source.startswith("/*!", i)
            ):
                raise oracles.Failure(
                    f"line {source.count(chr(10), 0, i) + 1}: a block doc comment, which "
                    "scripts/ledger.py does not read for doctests"
                )
            depth, j = 1, i + 2
            while j < n and depth:
                if source.startswith("/*", j):
                    depth, j = depth + 1, j + 2
                elif source.startswith("*/", j):
                    depth, j = depth - 1, j + 2
                else:
                    j += 1
            out.append(blank(source[i:j]))
            i = j
        elif source[i] in "rb" and (
            (i == 0 or not (source[i - 1].isalnum() or source[i - 1] == "_"))
            and (raw := RUST_RAW_STRING.match(source, i))
        ):
            close = source.find('"' + raw.group(1), raw.end())
            j = n if close < 0 else close + 1 + len(raw.group(1))
            out.append(blank(source[i:j]))
            i = j
        elif source[i] == '"':
            j = i + 1
            while j < n and source[j] != '"':
                j += 2 if source[j] == "\\" else 1
            j = min(j + 1, n)
            out.append(blank(source[i:j]))
            i = j
        elif source[i] == "'" and (char := RUST_CHAR.match(source, i)):
            out.append(blank(char.group()))
            i = char.end()
        else:
            out.append(source[i])
            i += 1
    return "".join(out), docs


def rust_functions(masked: str, name: str) -> list[str]:
    """The names of the functions a test attribute (`test`, `rstest` or `test_case`, with any
    path before it) marks, other attributes and modifiers in between. Fails when the file
    holds a test attribute that no function was read for."""
    found = []
    for attribute in RUST_ATTRIBUTE.finditer(masked):
        if not RUST_TEST_ATTRIBUTE.match(masked, attribute.start()):
            continue
        i = end_of_group(masked, masked.index("[", attribute.start()), "[]")
        while True:
            while i < len(masked) and masked[i].isspace():
                i += 1
            following = RUST_ATTRIBUTE.match(masked, i)
            if following is None:
                break
            i = end_of_group(masked, masked.index("[", i), "[]")
        function = RUST_FUNCTION.match(masked, i)
        if function is not None:
            found.append(function.group(1))
    attributes = len(RUST_TEST_ATTRIBUTE.findall(masked))
    if attributes != len(found):
        raise oracles.Failure(
            f"{name} holds {attributes} test attributes, but scripts/ledger.py reads a function "
            f"after {len(found)}: a shape it does not know, so a test would go unseen"
        )
    return found


def doc_item(masked: str, docs: list[Doc], first: int, last: int, source: str) -> str:
    """The name of what the doc comments `docs[first:last + 1]` document: `(module)` for
    `//!`, else the item after them, a method written `Type::name`."""
    if docs[first].inner:
        return "(module)"
    i = source.find("\n", docs[last].offset)
    i = len(source) if i < 0 else i
    while True:
        while i < len(masked) and masked[i].isspace():
            i += 1
        if RUST_ATTRIBUTE.match(masked, i) is None:
            break
        i = end_of_group(masked, masked.index("[", i), "[]")
    item = RUST_ITEM.match(masked, i)
    if item is None:
        raise oracles.Failure(
            f"line {docs[last].line + 1}: a doc comment on an item scripts/ledger.py cannot name"
        )
    name = item.group(2)
    start = masked.rfind("\n", 0, i) + 1
    indent = len(masked[start:i])
    if indent:
        for enclosing in RUST_ENCLOSING.finditer(masked, 0, i):
            if len(enclosing.group(1)) < indent:
                header = enclosing.group(3).strip()
                if enclosing.group(2) == "impl":
                    if header.startswith("<"):
                        header = header[end_of_group(header, 0, "<>") :]
                    header = header.rsplit(" for ", 1)[-1]
                owner = re.match(r"[&\s]*([A-Za-z_][\w:]*)", header)
                if owner is not None:
                    name = f"{owner.group(1)}::{name}"
    return name


def rust_doctests(source: str, masked: str, docs: list[Doc], name: str) -> list[str]:
    """The doctests of the file, named `doctest <item>`, and `doctest <item> <n>` from the
    second of an item on; a fenced block with no language word but Rust's own is one, run or
    not (`no_run`, `ignore`)."""
    groups: list[list[int]] = []
    for index, doc in enumerate(docs):
        if groups and docs[groups[-1][-1]].line + 1 == doc.line and docs[groups[-1][-1]].inner == doc.inner:
            groups[-1].append(index)
        else:
            groups.append([index])
    seen: Counter[str] = Counter()
    found = []
    for group in groups:
        fence: str | None = None
        counted = False
        for index in group:
            text = docs[index].text.strip()
            opening = RUST_FENCE.match(text)
            if fence is None and opening:
                fence = opening.group(1)
                words = [word for word in re.split(r"[,\s]+", opening.group(2).strip()) if word]
                counted = all(RUST_FENCE_WORDS.fullmatch(word) for word in words)
            elif fence is not None and opening and opening.group(1)[0] == fence[0] and (
                len(opening.group(1)) >= len(fence) and not opening.group(2).strip()
            ):
                if counted:
                    item = doc_item(masked, docs, group[0], group[-1], source)
                    seen[item] += 1
                    found.append(f"doctest {item}" + (f" {seen[item]}" if seen[item] > 1 else ""))
                fence = None
        if fence is not None:
            raise oracles.Failure(f"{name}: a fenced block of line {docs[group[0]].line + 1} never ends")
    return found


def rust_tests(sdk: Path) -> list[PortTest]:
    found = []
    for root in RUST_ROOTS:
        for path in sorted((sdk / root).rglob("*.rs")):
            relative = path.relative_to(sdk).as_posix()
            source = read_text(path)
            masked, docs = lex_rust(source)
            names = [*rust_functions(masked, relative), *rust_doctests(source, masked, docs, relative)]
            found += [PortTest("rust", relative, name) for name in names]
    return found


# Python ----------------------------------------------------------------------------------


def python_tests(sdk: Path) -> list[PortTest]:
    found = []
    for path in sorted((sdk / PYTHON_ROOT).rglob("test_*.py")):
        relative = path.relative_to(sdk).as_posix()
        try:
            tree = ast.parse(read_text(path))
        except SyntaxError as error:
            raise oracles.Failure(f"{relative} of the SDK export does not parse: {error}")
        for node in tree.body:
            if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)) and node.name.startswith("test"):
                found.append(PortTest("python", relative, node.name))
            elif isinstance(node, ast.ClassDef) and node.name.startswith("Test"):
                for member in node.body:
                    if isinstance(member, (ast.FunctionDef, ast.AsyncFunctionDef)):
                        if member.name.startswith("test"):
                            found.append(PortTest("python", relative, f"{node.name}.{member.name}"))
    return found


# Go --------------------------------------------------------------------------------------

GO_TEST = re.compile(
    r"^func ((?:Test|Example)\w*)\(\s*(?:\w+ \*testing\.T)?\s*\)\s*\{", re.MULTILINE
)
GO_ANY = re.compile(r"^func\s+(?:Test(?!Main\b)|Example|Fuzz|Benchmark)\w*\s*[(\[]", re.MULTILINE)


def go_tests(sdk: Path) -> list[PortTest]:
    found = []
    for path in sorted((sdk / GO_ROOT).rglob("*_test.go")):
        relative = path.relative_to(sdk).as_posix()
        source = read_text(path)
        tests = [match.group(1) for match in GO_TEST.finditer(source)]
        if len(tests) != len(GO_ANY.findall(source)):
            raise oracles.Failure(
                f"{relative} holds a Test, Example, Fuzz or Benchmark function in a shape "
                "scripts/ledger.py does not read, so a test would go unseen"
            )
        found += [PortTest("go", relative, name) for name in tests]
    return found


# TypeScript ------------------------------------------------------------------------------

TS_CALL = re.compile(r"(?<![\w.$])(describe|test|it)((?:\s*\.\s*\w+)*)\s*\(")
TS_QUOTES = "'\"`"


def end_of_ts_string(text: str, start: int) -> int:
    """The index after the string or template literal that begins at `start`; a quoted
    string that is not closed on its line ends there (a regular expression or JSX text may
    hold a quote)."""
    quote = text[start]
    i = start + 1
    while i < len(text):
        if text[i] == "\\":
            i += 2
        elif text[i] == quote:
            return i + 1
        elif quote == "`" and text.startswith("${", i):
            depth, i = 1, i + 2
            while i < len(text) and depth:
                if text[i] in TS_QUOTES:
                    i = end_of_ts_string(text, i)
                    continue
                depth += (text[i] == "{") - (text[i] == "}")
                i += 1
        elif text[i] == "\n" and quote != "`":
            return i
        else:
            i += 1
    return len(text)


def lex_ts(source: str) -> tuple[str, dict[int, int]]:
    """The source with each comment and the inside of each string blanked (its quotes kept),
    and where each string, by its first quote, ends."""
    out: list[str] = []
    ends: dict[int, int] = {}
    i, n = 0, len(source)
    while i < n:
        if source.startswith("//", i):
            j = source.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i))
            i = j
        elif source.startswith("/*", i):
            j = source.find("*/", i + 2)
            j = n if j < 0 else j + 2
            out.append(blank(source[i:j]))
            i = j
        elif source[i] in TS_QUOTES:
            j = end_of_ts_string(source, i)
            ends[i] = j
            closed = j - 1 > i and source[j - 1] == source[i]
            out.append(source[i] + blank(source[i + 1 : j - 1 if closed else j]) + (source[i] if closed else ""))
            i = j
        else:
            out.append(source[i])
            i += 1
    return "".join(out), ends


def ts_names(source: str, name: str) -> tuple[list[str], int]:
    """The tests of a file, named `describe > … > test`, and how many of those names are
    built at run time (a template with `${}` or another expression: listed by their text)."""
    masked, ends = lex_ts(source)
    describes: list[tuple[int, int, str]] = []
    tests: list[tuple[int, str]] = []
    runtime = 0
    for call in TS_CALL.finditer(masked):
        if call.group(2).strip():
            raise oracles.Failure(
                f"{name} calls {call.group(1)}{call.group(2).replace(' ', '')}, a form "
                "scripts/ledger.py does not read, so a test would go unseen"
            )
        opener = call.end() - 1
        first = opener + 1
        while masked[first].isspace():
            first += 1
        if masked[first] in TS_QUOTES:
            literal = source[first + 1 : ends[first] - 1]
            title = re.sub(r"\\(.)", r"\1", literal)
            if masked[first] == "`" and "${" in literal:
                title, runtime = f"`{literal}`", runtime + 1
        else:
            stop, depth = first, 0
            while stop < len(masked) and not (depth == 0 and masked[stop] in ",)"):
                depth += (masked[stop] in "([{") - (masked[stop] in ")]}")
                stop += 1
            title, runtime = source[first:stop].strip(), runtime + 1
        if call.group(1) == "describe":
            describes.append((opener, end_of_group(masked, opener), title))
        else:
            tests.append((opener, title))
    names = []
    for position, title in tests:
        path = [d[2] for d in describes if d[0] < position < d[1]]
        names.append(" > ".join([*path, title]))
    return names, runtime


def ts_tests(sdk: Path) -> list[PortTest]:
    found = []
    root = sdk / TS_ROOT
    for path in sorted([*root.rglob("*.test.ts"), *root.rglob("*.test.tsx")]):
        relative = path.relative_to(sdk).as_posix()
        names, _ = ts_names(read_text(path), relative)
        found += [PortTest("typescript", relative, name) for name in names]
    return found


def run_time_names(sdk: Path) -> int:
    """How many test or describe names of the TypeScript files are built at run time."""
    root = sdk / TS_ROOT
    files = [*root.rglob("*.test.ts"), *root.rglob("*.test.tsx")]
    return sum(ts_names(read_text(path), path.name)[1] for path in files)


def port_tests(sdk: Path) -> list[PortTest]:
    """Every test the ports hold, by port, file and name; a name two tests of a file share
    cannot be told apart in the ledger, so it is a failure of the harness."""
    found = sorted(
        [*go_tests(sdk), *python_tests(sdk), *rust_tests(sdk), *ts_tests(sdk)],
        key=lambda test: test.key,
    )
    names = Counter(test.key for test in found)
    for key, count in names.items():
        if count > 1:
            raise oracles.Failure(f"{key[0]} {key[1]} holds {count} tests named {key[2]}")
    return found


# Swift -----------------------------------------------------------------------------------


def end_of_string(text: str, start: int) -> int:
    """The index after the string literal that begins at `start`."""
    multiline = text.startswith('"""', start)
    quote = '"""' if multiline else '"'
    i = start + len(quote)
    while i < len(text):
        if text[i] == "\\":
            i += 2
        elif text.startswith(quote, i):
            return i + len(quote)
        elif text[i] == "\n" and not multiline:
            return i
        else:
            i += 1
    return len(text)


def mask_comments(source: str) -> str:
    """The source with each comment and each string literal blanked, so `@Test` in either is
    not one and a `//` in a string does not start a comment."""
    out = []
    i, n = 0, len(source)
    while i < n:
        if source.startswith("//", i):
            j = source.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i))
            i = j
        elif source.startswith("/*", i):
            depth, j = 1, i + 2
            while j < n and depth:
                if source.startswith("/*", j):
                    depth, j = depth + 1, j + 2
                elif source.startswith("*/", j):
                    depth, j = depth - 1, j + 2
                else:
                    j += 1
            out.append(blank(source[i:j]))
            i = j
        elif source[i] == '"':
            j = end_of_string(source, i)
            out.append(blank(source[i:j]))
            i = j
        else:
            out.append(source[i])
            i += 1
    return "".join(out)


def blank_dead_code(text: str) -> str:
    """Masked source with the lines of an `#if false` branch (and of the `#else` of an
    `#if true`) blanked: the compiler never sees them, so no test there runs."""
    frames: list[list[bool]] = []  # for each open `#if`: is this branch dead, is its `#else`
    out = []
    for line in text.split("\n"):
        directive = line.strip()
        if directive.startswith("#if"):
            condition = directive[3:].strip()
            frames.append([condition == "false", condition == "true"])
        elif directive.startswith("#elseif") and frames:
            frames[-1][0] = False
        elif directive.startswith("#else") and frames:
            frames[-1][0] = frames[-1][1]
        dead = any(frame[0] for frame in frames)
        if directive.startswith("#endif") and frames:
            frames.pop()
        out.append(blank(line) if dead else line)
    return "\n".join(out)


SWIFT_WORD = re.compile(r"@?[A-Za-z_]\w*")
SWIFT_TEST_NAME = re.compile(r"\s*`([^`\n]+)`\s*[(<]")
SWIFT_DISABLED = re.compile(r"\.disabled\b")


def disabled_suites(text: str) -> list[tuple[int, int]]:
    """The spans of the bodies of the types whose `@Suite` arguments hold `.disabled`; a type
    nested inside one is inside the span."""
    spans = []
    for found in re.finditer(r"@Suite\b", text):
        i = found.end()
        disabled = False
        while i < len(text):
            while i < len(text) and text[i].isspace():
                i += 1
            if text.startswith("(", i):
                end = end_of_group(text, i)
                disabled = disabled or SWIFT_DISABLED.search(text, i, end) is not None
                i = end
                continue
            word = SWIFT_WORD.match(text, i)
            if word is None:
                break
            i = word.end()
            if word.group() in ("actor", "class", "enum", "extension", "struct"):
                body = text.find("{", i)
                if body >= 0 and disabled:
                    spans.append((body, end_of_group(text, body, "{}")))
                break
    return spans


def declared_tests(source: str) -> set[str]:
    """The names of the functions declared as ``func `name()` `` after `@Test` that run: not
    one with `.disabled` among its arguments, none in an `#if false` branch, and none in a
    type whose `@Suite` arguments hold `.disabled` (at any depth). Other attributes and
    modifiers may come between."""
    text = blank_dead_code(mask_comments(source))
    suites = disabled_suites(text)
    names = set()
    for found in re.finditer(r"@Test\b", text):
        if any(start < found.start() < end for start, end in suites):
            continue
        i = found.end()
        disabled = False
        while True:
            while i < len(text) and text[i].isspace():
                i += 1
            if i < len(text) and text[i] == "(":
                end = end_of_group(text, i)
                disabled = disabled or SWIFT_DISABLED.search(text, i, end) is not None
                i = end
                continue
            word = SWIFT_WORD.match(text, i)
            if word is None:
                break
            i = word.end()
            if word.group() == "func":
                name = SWIFT_TEST_NAME.match(text, i)
                if name is not None and not disabled:
                    names.add(name.group(1))
                break
    return names


def swift_tests(tests: Path) -> set[str]:
    names: set[str] = set()
    for path in sorted(tests.rglob("*.swift")):
        names |= declared_tests(path.read_text(encoding="utf-8"))
    return names


# The ledger ------------------------------------------------------------------------------


def parse_ledger(text: str, name: str) -> tuple[list[Entry], list[str]]:
    """The ledger's lines, and what is wrong with their shape; a file with no header or no
    final newline has no lines worth reading and gives none. A line holds five columns, or
    six when its note is not empty."""
    lines = text.split("\n")
    if lines[-1] == "":
        lines.pop()
    else:
        return [], [f"{name}: does not end in a newline"]
    if not lines or lines[0].split("\t") != HEADER:
        return [], [f"{name}:1: the first line must be the header {'<TAB>'.join(HEADER)}"]
    entries, problems = [], []
    for number, line in enumerate(lines[1:], 2):
        fields = line.split("\t")
        if len(fields) == len(HEADER) - 1:
            fields.append("")
        if len(fields) != len(HEADER):
            problems.append(
                f"{name}:{number}: has {len(fields)} columns, not {len(HEADER) - 1} or {len(HEADER)}"
            )
            continue
        entries.append(Entry(number, *fields))
    return entries, problems


def check(
    entries: list[Entry], found: list[PortTest], swift: set[str], name: str = "Tests/ledger.tsv"
) -> list[str]:
    """What is wrong with the ledger, one line for each offender."""
    problems = []
    listed: dict[tuple[str, str, str], Entry] = {}
    closed: dict[tuple[str, str], Entry] = {}
    held = {test.key for test in found}
    for entry in entries:
        where = f"{name}:{entry.number}: {entry.port} {entry.file} {entry.test}"
        if entry.key in listed:
            problems.append(f"{where}: listed twice (also on line {listed[entry.key].number})")
        listed[entry.key] = entry
        if entry.key not in held:
            problems.append(f"{where}: the port has no such test")
        if entry.status not in STATUSES:
            problems.append(f"{where}: status `{entry.status}` is none of {', '.join(STATUSES)}")
        elif entry.status == "pending" and entry.note:
            problems.append(f"{where}: is `pending` but has a note, which only a `ported` or `not applicable` line holds")
        elif entry.status == "ported":
            if entry.note not in swift:
                problems.append(
                    f"{where}: no file of Tests/ declares a test named `{entry.note}` that runs "
                    "(the name as written between the backticks; not `.disabled`, not in "
                    "`#if false`)"
                )
            elif (entry.port, entry.note) in closed:
                other = closed[(entry.port, entry.note)]
                problems.append(
                    f"{where}: the Swift test `{entry.note}` also closes line {other.number}, "
                    f"of the same port; one Swift test closes one line of a port"
                )
            else:
                closed[(entry.port, entry.note)] = entry
        elif entry.status == "not applicable" and (
            len(entry.note.split()) < MINIMUM_WORDS_OF_REASON
        ):
            problems.append(
                f"{where}: `not applicable` needs a reason of at least "
                f"{MINIMUM_WORDS_OF_REASON} words"
            )
        if entry.port == "rust":
            expected = rust_slice(entry.file, entry.test)
            if expected is None:
                problems.append(f"{where}: the slice table holds no slice for {entry.file}")
            elif expected not in SLICES:
                problems.append(f"{where}: slice `{expected}` is none of {sorted(SLICES)}")
            elif entry.slice != str(expected):
                problems.append(f"{where}: slice {entry.slice}, but the table says {expected}")
        elif entry.slice == UNSET:
            problems.append(f"{where}: slice not set; read the test's body for the layer it exercises")
        elif entry.slice not in SLICE_TEXTS:
            problems.append(f"{where}: slice `{entry.slice}` is none of {sorted(SLICES)}")
    order = [entry.key for entry in entries]
    for before, entry in zip(order, entries[1:]):
        if entry.key < before:
            problems.append(
                f"{name}:{entry.number}: {entry.port} {entry.file} {entry.test}: "
                "out of order (lines are sorted by port, file, then name)"
            )
    for test in found:
        if test.key not in listed:
            problems.append(f"{name}: {test.port} {test.file} {test.name}: no ledger line")
    rust = {(test.file, test.name) for test in found if test.port == "rust"}
    for file, test in sorted(RUST_TEST_SLICES.keys() - rust):
        problems.append(f"{name}: the test slice table names rust {file} {test}, which the port has not")
    return problems


def through(entries: list[Entry], limit: int, name: str = "Tests/ledger.tsv") -> list[str]:
    """The lines of slices up to `limit` still `pending`."""
    return [
        f"{name}:{entry.number}: {entry.port} {entry.file} {entry.test}: "
        f"pending in slice {entry.slice}, which is through {limit}"
        for entry in entries
        if entry.status == "pending" and entry.slice in SLICE_TEXTS and int(entry.slice) <= limit
    ]


def table(rows: list[list[str]], left: int) -> str:
    """Rows of cells in columns, the first `left` columns left-aligned, the rest right."""
    widths = [max(len(row[i]) for row in rows) for i in range(len(rows[0]))]
    return "\n".join(
        "  ".join(
            (cell.ljust(width) if i < left else cell.rjust(width)).rstrip()
            for i, (cell, width) in enumerate(zip(row, widths))
        )
        for row in rows
    )


def counts(entries: list[Entry]) -> str:
    """A table of how many lines each port and slice holds in each status."""
    rows: dict[tuple[str, str], Counter[str]] = {}
    for entry in entries:
        rows.setdefault((entry.port, entry.slice), Counter())[entry.status] += 1

    def order(key: tuple[str, str]) -> tuple[str, int, str]:
        return (key[0], int(key[1]) if key[1] in SLICE_TEXTS else 1 << 30, key[1])

    rows_out = [["port", "slice", *STATUSES, "total"]]
    total: Counter[str] = Counter()
    for key in sorted(rows, key=order):
        row = rows[key]
        total += row
        rows_out.append([key[0], key[1], *(str(row[s]) for s in STATUSES), str(sum(row.values()))])
    rows_out.append(["all", "", *(str(total[s]) for s in STATUSES), str(sum(total.values()))])
    return table(rows_out, 2)


def slice_legend() -> str:
    """The slices by number and name."""
    return "\n".join(f"slice {number:>2}  {text}" for number, text in sorted(SLICES.items()))


def files_table(found: list[PortTest]) -> str:
    """How many tests each file of each port holds."""
    held = Counter((test.port, test.file) for test in found)
    rows = [["port", "file", "tests"]] + [[port, file, str(count)] for (port, file), count in sorted(held.items())]
    ports = Counter(test.port for test in found)
    rows += [[port, "", str(count)] for port, count in sorted(ports.items())]
    return table(rows, 2)


def closing(entries: list[Entry]) -> str:
    """How many Swift tests close how many `ported` lines, and how many of them close lines
    of more than one port."""
    by_test: dict[str, list[Entry]] = {}
    for entry in entries:
        if entry.status == "ported":
            by_test.setdefault(entry.note, []).append(entry)
    lines = sum(len(group) for group in by_test.values())
    several = sum(1 for group in by_test.values() if len({entry.port for entry in group}) > 1)
    return (
        f"ported lines: {lines}, closed by {len(by_test)} Swift tests; "
        f"{several} of those tests close lines of more than one port"
    )


def not_applicable(entries: list[Entry]) -> str:
    """Each `not applicable` line with its reason, for a milestone review to read."""
    lines = [entry for entry in entries if entry.status == "not applicable"]
    return "\n".join(
        [f"not applicable: {len(lines)} lines"]
        + [f"  {entry.port} {entry.file} {entry.test}: {entry.note}" for entry in lines]
    )


def synced(entries: list[Entry], found: list[PortTest]) -> tuple[str, list[PortTest]]:
    """The ledger's text with a `pending` line added for each test that has none, sorted, and
    the tests added. A Rust test gets its file's slice; another port's test gets `?`, to be
    set by reading its body."""
    listed = {entry.key for entry in entries}
    added = [test for test in found if test.key not in listed]
    rows = [entry.line() for entry in entries]
    for test in added:
        slice_ = rust_slice(test.file, test.name) if test.port == "rust" else None
        rows.append("\t".join([test.port, test.file, test.name, str(slice_ or UNSET), "pending"]))
    rows.sort(key=lambda row: tuple(row.split("\t")[:3]))
    return "\n".join(["\t".join(HEADER), *rows]) + "\n", added


def sdk_export(into: Path) -> str:
    """Export the pinned commit into `into` from the store oracles.py keeps (the first run on
    a machine fetches it; none after needs the network). Returns the commit."""
    store, commit = oracles.pinned_store("ledger")
    oracles.export(store, commit, into)
    return commit


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument(
        "--through",
        type=int,
        metavar="N",
        help="also fail while a line of a slice up to N is pending",
    )
    parser.add_argument(
        "--sync", action="store_true", help="add a pending line for each test that has none"
    )
    arguments = parser.parse_args()
    try:
        with tempfile.TemporaryDirectory(prefix="ledger.") as name:
            sdk = Path(name) / "sdk"
            commit = sdk_export(sdk)
            found = port_tests(sdk)
            runtime = run_time_names(sdk)
        swift = swift_tests(TESTS)
        try:
            text = LEDGER.read_text(encoding="utf-8")
        except FileNotFoundError:
            if not arguments.sync:
                raise oracles.Failure(f"{oracles.shown(LEDGER)} is missing; `--sync` writes it")
            text = "\t".join(HEADER) + "\n"
        shown = str(oracles.shown(LEDGER))
        entries, problems = parse_ledger(text, shown)
        if problems and not entries:
            for problem in problems:
                print(f"ledger: {problem}", file=sys.stderr)
            return 1
        if arguments.sync:
            if problems:
                raise oracles.Failure("\n".join(problems) + "\nfix these before `--sync`")
            text, added = synced(entries, found)
            LEDGER.write_text(text, encoding="utf-8")
            entries, problems = parse_ledger(text, shown)
            print(f"ledger: added {len(added)} pending lines to {shown}")
        problems += check(entries, found, swift, shown)
        if arguments.through is not None:
            problems += through(entries, arguments.through, shown)
        print(f"ledger: the tests of the SDKs at {commit[:12]}, {len(found)} in all")
        print(files_table(found))
        if runtime:
            print(f"typescript: {runtime} names built at run time, listed by their source text")
        print(slice_legend())
        print(counts(entries))
        print(closing(entries))
        print(not_applicable(entries))
        for problem in problems:
            print(f"ledger: {problem}", file=sys.stderr)
        return 1 if problems else 0
    except oracles.Failure as error:
        print(f"ledger: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
