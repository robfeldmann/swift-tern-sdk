#!/usr/bin/env python3
"""Run the oracles and compare what they write with the committed vectors.

An oracle is a small program that calls Stencil's own SDK on fixed inputs and writes what
the SDK returns, one vector file in Tests/Vectors/. The SDK is the commit
scripts/config/tern-sdk.json pins, fetched once into an object store,
.tools/tern-sdk/<commit>.git, that has no work tree. Each run exports the commit's tree
into a temporary folder and runs the oracles there, in a scrubbed environment, so nothing
in a work tree, a git configuration or the caller's environment can reach an oracle.
Without arguments each oracle's output is compared with the committed file; with --write
the committed files are replaced.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PIN = ROOT / "scripts" / "config" / "tern-sdk.json"
VECTORS = ROOT / "Tests" / "Vectors"
RECORDINGS = ROOT / "Tests" / "TernWireTests" / "Fixtures"
EXCERPT = 160
# The exit status of an oracle whose session may have flushed an unfinished input step on
# a timer before reading the rest (the session oracles); its output is thrown away and it
# runs again, at most `TRIES` times in all.
RACED = 3
TRIES = 3


@dataclass(frozen=True)
class Oracle:
    """A program of Oracles/ and the vector file (in Tests/Vectors/) it writes to stdout.

    It runs with `runtime` (a tool mise.toml pins), and is given the folder of the exported
    SDK it calls, then the number of lines its vector has. When `reads` names a vector, an
    earlier oracle's, it is given last the path of that vector as this run wrote it, so the
    oracle works on what the SDK it reads from gave in this very run."""

    vector: str
    runtime: str
    program: str
    sdk_folder: str
    lines: int
    reads: str | None = None


ORACLES = [
    Oracle("elements-documents.jsonl", "bun", "typescript/elements-documents.ts", "typescript", 9),
    Oracle("input-items.jsonl", "rust", "rust/input-items", "rust", 311),
    Oracle("key-decodings-rust.jsonl", "rust", "rust/key-decodings", "rust", 5276),
    Oracle("key-decodings-typescript.jsonl", "bun", "typescript/key-decodings.ts", "typescript", 5276),
    Oracle(
        "plain-text-rust.jsonl",
        "rust",
        "rust/plain-text",
        "rust",
        237,
        reads="elements-documents.jsonl",
    ),
    Oracle(
        "plain-text-typescript.jsonl",
        "bun",
        "typescript/plain-text.ts",
        "typescript",
        237,
        reads="elements-documents.jsonl",
    ),
    Oracle("reconciler-cases-rust.jsonl", "rust", "rust/reconciler-cases", "rust", 529),
    Oracle("reconciler-cases-typescript.jsonl", "bun", "typescript/reconciler-cases.ts", "typescript", 529),
    Oracle("reconciler-pairs.jsonl", "bun", "typescript/reconciler-pairs.ts", "typescript", 144),
    Oracle(
        "reconciler-rust-pairs.jsonl",
        "rust",
        "rust/reconciler-pairs",
        "rust",
        144,
        reads="reconciler-pairs.jsonl",
    ),
    Oracle("session-transcripts-rust.jsonl", "rust", "rust/session-transcripts", "rust", 59),
    Oracle("session-transcripts-typescript.jsonl", "bun", "typescript/session-transcripts.ts", "typescript", 59),
    Oracle("wire-chunks.jsonl", "rust", "rust/wire-chunks", "rust", 2290),
]


class Failure(Exception):
    """A problem with the harness or its inputs, not a vector that differs."""


def shown(path: Path) -> Path:
    return path.relative_to(ROOT)


def git_env() -> dict[str, str]:
    """The caller's git configuration, hooks' variables and replacement refs stay out."""
    env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
    env.update(
        GIT_CONFIG_GLOBAL="/dev/null",
        GIT_CONFIG_NOSYSTEM="1",
        GIT_NO_REPLACE_OBJECTS="1",
        GIT_TERMINAL_PROMPT="0",
    )
    return env


def git(store: Path, *args: str, input: bytes | None = None) -> bytes:
    done = subprocess.run(
        ["git", f"--git-dir={store}", *args], capture_output=True, input=input, env=git_env()
    )
    if done.returncode != 0:
        message = done.stderr.decode("utf-8", errors="replace").strip()
        raise Failure(f"git {' '.join(args)} failed: {message}")
    return done.stdout


def read_pin() -> tuple[str, str]:
    try:
        pin = json.loads(PIN.read_text())
        repository, commit = pin["repository"], pin["commit"]
    except (OSError, ValueError, KeyError) as error:
        raise Failure(f"{shown(PIN)} must name a repository and a commit: {error}")
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise Failure(f"{shown(PIN)}: `{commit}` is not a full commit hash")
    return repository, commit


def verify(store: Path, commit: str) -> None:
    """The store holds the pinned commit."""
    found = git(store, "rev-parse", "--verify", f"{commit}^{{commit}}").decode().strip()
    if found != commit:
        raise Failure(f"{shown(store)} does not hold the pinned {commit}; remove it")


def fetch(repository: str, commit: str, store: Path, label: str = "oracles") -> None:
    """Fetch exactly `commit` into a store of its own, and rename it into place once it
    holds the commit, so a failed fetch leaves no store behind and two runs racing on the
    first fetch both end with the one store."""
    print(f"{label}: fetching {commit} of {repository}", file=sys.stderr)
    store.parent.mkdir(parents=True, exist_ok=True)
    partial = Path(tempfile.mkdtemp(prefix=f"{commit}.partial.", dir=store.parent))
    try:
        git(partial, "init", "--bare", "--quiet")
        git(partial, "remote", "add", "origin", repository)
        try:
            git(partial, "fetch", "--quiet", "--depth", "1", "origin", commit)
        except Failure as error:
            raise Failure(f"cannot fetch commit {commit} of {repository}: {error}")
        verify(partial, commit)
        try:
            partial.rename(store)
        except OSError:
            if not store.exists():
                raise
            # Another run finished first; its store is the one to use.
    finally:
        shutil.rmtree(partial, ignore_errors=True)


def pinned_store(label: str = "oracles") -> tuple[Path, str]:
    """The store of the pinned commit under .tools/, verified, or fetched first when the
    machine has none; returns the store and the commit. `label` is the name of the script
    that asks, which a fetch reports itself under."""
    repository, commit = read_pin()
    store = ROOT / ".tools" / "tern-sdk" / f"{commit}.git"
    if store.exists():
        verify(store, commit)
    else:
        fetch(repository, commit, store, label)
    return store, commit


def export(store: Path, commit: str, into: Path) -> None:
    """Write the commit's tree into `into`: every file as the blob holds it, read straight
    from the store, with no attribute, filter or ignore rule between them."""
    listing = git(store, "ls-tree", "-r", "-z", "--full-tree", commit)
    entries = []
    for record in listing.split(b"\0")[:-1]:
        meta, path = record.split(b"\t", 1)
        mode, kind, oid = meta.decode().split(" ")
        if kind != "blob":
            raise Failure(f"{commit} holds a {kind} at {path.decode()}, which cannot be exported")
        entries.append((mode, oid, path.decode()))
    batch = git(store, "cat-file", "--batch", input="".join(f"{oid}\n" for _, oid, _ in entries).encode())
    position = 0
    for mode, oid, path in entries:
        end = batch.index(b"\n", position)
        _, _, size = batch[position:end].decode().split(" ")
        start = end + 1
        content = batch[start : start + int(size)]
        position = start + int(size) + 1
        target = (into / path).resolve()
        if not target.is_relative_to(into.resolve()):
            raise Failure(f"{commit} holds {path}, which is outside its tree")
        target.parent.mkdir(parents=True, exist_ok=True)
        if mode == "120000":
            os.symlink(content.decode(), target)
        else:
            target.write_bytes(content)
            target.chmod(0o755 if mode == "100755" else 0o644)


def pinned(tool: str) -> str:
    with (ROOT / "mise.toml").open("rb") as file:
        entry = tomllib.load(file)["tools"][tool]
    return str(entry["version"] if isinstance(entry, dict) else entry)


def runtime_path(runtime: str) -> str:
    """The tool's executable, at the version mise.toml pins: the vectors move with it."""
    want = pinned(runtime)
    if runtime == "rust":
        return rust_sysroot(want)
    path = shutil.which(runtime)
    try:
        if path is None:
            raise OSError(f"no {runtime} on PATH")
        got = subprocess.run(
            [path, "--version"], capture_output=True, text=True, check=True
        ).stdout.strip()
    except (OSError, subprocess.CalledProcessError) as error:
        raise Failure(f"{runtime} {want} is needed: run this through `mise run oracles` ({error})")
    if got != want:
        raise Failure(f"{runtime} is {got}, not the {want} mise.toml pins: use `mise run oracles`")
    return path


def rust_sysroot(want: str) -> str:
    """The folder of the Rust toolchain mise.toml pins. `rustc` on PATH is rustup's proxy,
    which mise points at the pinned toolchain; the oracles use the toolchain's own `cargo`
    and `rustc` by path, so no proxy, override file or host toolchain chooses later."""
    try:
        sysroot = subprocess.run(
            ["rustc", "--print", "sysroot"], capture_output=True, text=True, check=True
        ).stdout.strip()
        got = subprocess.run(
            [str(Path(sysroot) / "bin" / "rustc"), "--version"],
            capture_output=True,
            text=True,
            check=True,
        ).stdout.strip()
    except (OSError, subprocess.CalledProcessError) as error:
        raise Failure(f"rust {want} is needed: run this through `mise run oracles` ({error})")
    if not got.startswith(f"rustc {want} "):
        raise Failure(f"rustc is {got}, not the {want} mise.toml pins: use `mise run oracles`")
    return sysroot


def rust_environment(sysroot: str, temporary: Path) -> dict[str, str]:
    """Cargo's environment: the oracles' own, with a Cargo home and a target folder of the
    run and the pinned rustc named, so no host configuration, flag or toolchain reaches it."""
    return {
        "PATH": os.environ.get("PATH", ""),
        "HOME": str(temporary / "home"),
        "LANG": "en_US.UTF-8",
        "TZ": "UTC",
        "CARGO_HOME": str(temporary / "cargo"),
        "CARGO_TARGET_DIR": str(temporary / "target"),
        "RUSTC": str(Path(sysroot) / "bin" / "rustc"),
    }


def verify_crates(lock: Path, cache: Path) -> None:
    """Every downloaded crate Cargo.lock names has the checksum it records: Cargo checks a
    crate when it downloads it, not when it unpacks one it already has."""
    with lock.open("rb") as file:
        packages = tomllib.load(file).get("package", [])
    for package in packages:
        if "checksum" not in package:
            continue
        for crate in cache.glob(f"*/{package['name']}-{package['version']}.crate"):
            if hashlib.sha256(crate.read_bytes()).hexdigest() != package["checksum"]:
                raise Failure(f"{shown(crate)} is not the crate Cargo.lock names; remove it")


def copy_oracles(temporary: Path) -> None:
    """Copy Oracles/ into the run's folder; of Oracles/rust/ only Cargo.toml, Cargo.lock
    and the programs, so no untracked file there (a .cargo/ folder, a build) comes along.
    The elements recordings' `.raw` files come along into `Oracles/recordings/`, where the
    one oracle that replays them reads them: the committed fixtures are the only copy."""
    shutil.copytree(ROOT / "Oracles", temporary / "Oracles", ignore=shutil.ignore_patterns("rust"))
    recordings = temporary / "Oracles" / "recordings"
    recordings.mkdir()
    for source in sorted(RECORDINGS.glob("tern-sdk-0.2.0-elements-*.raw")):
        shutil.copyfile(source, recordings / source.name)
    crate = temporary / "Oracles" / "rust"
    crate.mkdir()
    for source in sorted((ROOT / "Oracles" / "rust").iterdir()):
        if source.is_file() and (source.name in ("Cargo.toml", "Cargo.lock") or source.suffix == ".rs"):
            shutil.copyfile(source, crate / source.name)


def refuse_cargo_configuration(crate: Path) -> None:
    """Stop when Cargo would read a configuration file in the run's crate folder or any
    folder above it, where Cargo looks (`build.rustc-wrapper`, `rustflags`, `[env]` or
    `[source]` there would change the build), or when Oracles/rust/ holds one, which the
    run does not copy but whose author meant it to apply."""
    places = [ROOT / "Oracles" / "rust", *crate.parents, crate.resolve(), *crate.resolve().parents]
    for place in places:
        for name in ("config", "config.toml"):
            found = place / ".cargo" / name
            if found.exists():
                raise Failure(f"{found} would configure the oracles' build; remove it")


def build_rust(sysroot: str, temporary: Path) -> None:
    """Build the Rust oracles from the copy of Oracles/rust/ against the exported SDK, in a
    Cargo home and a target folder of the run. Only the crates Cargo.lock names are kept,
    downloaded once into .tools/rust/registry/ and shared into the run's Cargo home, so
    every later run is offline; each run unpacks and builds them anew."""
    crate = temporary / "Oracles" / "rust"
    refuse_cargo_configuration(crate)
    (temporary / "home").mkdir(exist_ok=True)
    registry = temporary / "cargo" / "registry"
    registry.mkdir(parents=True)
    for part in ("cache", "index"):
        kept = ROOT / ".tools" / "rust" / "registry" / part
        kept.mkdir(parents=True, exist_ok=True)
        (registry / part).symlink_to(kept)
    verify_crates(crate / "Cargo.lock", ROOT / ".tools" / "rust" / "registry" / "cache")
    cargo = str(Path(sysroot) / "bin" / "cargo")
    environment = rust_environment(sysroot, temporary)

    def cargo_run(*args: str, quiet: bool = False) -> bool:
        done = subprocess.run(
            [cargo, *args, "--locked", "--quiet"],
            cwd=crate,
            env=environment,
            stderr=subprocess.DEVNULL if quiet else None,
        )
        return done.returncode == 0

    if not cargo_run("fetch", "--offline", quiet=True) and not cargo_run("fetch"):
        raise Failure("cargo could not fetch the crates Oracles/rust/Cargo.lock names")
    if not cargo_run("build", "--offline", "--release", "--bins"):
        raise Failure("cargo could not build the Rust oracles")


def run(oracle: Oracle, runtime: str, temporary: Path) -> Path:
    """Run an oracle in the temporary folder: from a copy of Oracles/, on the exported
    SDK, with a working folder and a home of their own and an environment of four
    variables."""
    work = temporary / "work"
    home = temporary / "home"
    work.mkdir(exist_ok=True)
    home.mkdir(exist_ok=True)
    environment = {
        "PATH": os.environ.get("PATH", ""),
        "HOME": str(home),
        "LANG": "en_US.UTF-8",
        "TZ": "UTC",
    }
    out = temporary / "out" / oracle.vector
    out.parent.mkdir(exist_ok=True)
    command = [
        runtime,
        str(temporary / "Oracles" / oracle.program),
        str(temporary / "sdk" / oracle.sdk_folder),
        str(oracle.lines),
    ]
    if oracle.reads is not None:
        read = temporary / "out" / oracle.reads
        if not read.is_file():
            raise Failure(f"{oracle.vector} reads {oracle.reads}, which no earlier oracle wrote")
        command.append(str(read))
    if oracle.runtime == "rust":
        # The program build_rust built from this run's copy of Oracles/rust/.
        built = temporary / "target" / "release" / Path(oracle.program).name
        command[:2] = [str(built)]
    for attempt in range(1, TRIES + 1):
        with out.open("wb") as file:
            done = subprocess.run(command, cwd=work, env=environment, stdout=file, stderr=subprocess.PIPE)
        message = done.stderr.decode("utf-8", errors="replace").strip()
        if done.returncode != RACED:
            break
        if attempt == TRIES:
            raise Failure(f"{oracle.program} lost its race with the SDK's flush timer {TRIES} times: {message}")
        print(f"oracles: {oracle.program} runs again: {message}", file=sys.stderr)
    if message:
        print(message, file=sys.stderr)
    if done.returncode != 0:
        raise Failure(f"{oracle.program} exited {done.returncode}")
    return out


def install(written: Path, committed: Path) -> None:
    """Replace the committed file with the oracle's output, never half written."""
    partial = committed.with_name(f".{committed.name}.partial")
    shutil.copyfile(written, partial)
    os.replace(partial, committed)


def excerpt(line: str | None, column: int) -> str:
    """The part of a line around the column where it first differs."""
    if line is None:
        return "(no such line)"
    start = max(0, column - EXCERPT // 4)
    shown_part = line[start : start + EXCERPT]
    return ("…" if start else "") + shown_part + ("…" if start + EXCERPT < len(line) else "")


def first_difference(committed: bytes, written: bytes) -> str:
    """Where two files first differ: the line and column, and the two lines."""
    have = committed.decode("utf-8", errors="replace").split("\n")
    want = written.decode("utf-8", errors="replace").split("\n")
    for number in range(max(len(have), len(want))):
        a = have[number] if number < len(have) else None
        b = want[number] if number < len(want) else None
        if a != b:
            column = next(
                (i for i, (x, y) in enumerate(zip(a or "", b or "")) if x != y),
                min(len(a or ""), len(b or "")),
            )
            return (
                f"first at line {number + 1}, column {column + 1}\n"
                f"  committed: {excerpt(a, column)}\n"
                f"  oracle:    {excerpt(b, column)}"
            )
    raise AssertionError("the files are equal")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument(
        "--write", action="store_true", help="replace the committed vectors with the oracles' output"
    )
    arguments = parser.parse_args()
    try:
        store, commit = pinned_store()
        runtimes = {name: runtime_path(name) for name in sorted({o.runtime for o in ORACLES})}
        VECTORS.mkdir(parents=True, exist_ok=True)
        failed = False
        with tempfile.TemporaryDirectory(prefix="oracles.") as name:
            temporary = Path(name)
            export(store, commit, temporary / "sdk")
            copy_oracles(temporary)
            if "rust" in runtimes:
                build_rust(runtimes["rust"], temporary)
            for oracle in ORACLES:
                written = run(oracle, runtimes[oracle.runtime], temporary)
                committed = VECTORS / oracle.vector
                if arguments.write:
                    install(written, committed)
                    lines = committed.read_bytes().count(b"\n")
                    print(f"oracles: wrote {shown(committed)} ({lines} lines)")
                elif not committed.exists():
                    print(f"oracles: {shown(committed)} is missing", file=sys.stderr)
                    failed = True
                elif committed.read_bytes() != written.read_bytes():
                    difference = first_difference(committed.read_bytes(), written.read_bytes())
                    print(
                        f"oracles: {shown(committed)} differs from what its oracle wrote, "
                        f"{difference}",
                        file=sys.stderr,
                    )
                    failed = True
                else:
                    print(f"oracles: {shown(committed)} matches")
        written_names = {oracle.vector for oracle in ORACLES}
        for path in sorted(VECTORS.iterdir()):
            if path.name not in written_names:
                print(
                    f"oracles: {shown(path)} has no oracle; a vector is never written by hand",
                    file=sys.stderr,
                )
                failed = True
        return 1 if failed else 0
    except Failure as error:
        print(f"oracles: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
