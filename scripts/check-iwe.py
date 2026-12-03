#!/usr/bin/env python3
"""Validate the IWE workspace without rewriting it during checks."""

from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.parse import unquote, urlsplit

LINK_RE = re.compile(r"!?(?:\[[^\]]*\])\(([^)]+)\)")
HEADING_RE = re.compile(r"^#{1,6}\s+(.+?)\s*#*\s*$")
FENCE_RE = re.compile(r"^[ \t]*(`{3,}|~{3,})")
BACKTICKS_RE = re.compile(r"`+")
BLANK_LINE_RE = re.compile(r"\n[ \t]*\n")


def blank(text: str) -> str:
    return re.sub(r"[^\n]", " ", text)


def mask_code(text: str) -> str:
    """Blank fenced blocks and code spans, keeping every line and column in place.

    Markdown inside code is literal, so it must not count as a link or a heading.
    """
    lines = text.splitlines(keepends=True)
    fence: str | None = None
    for index, line in enumerate(lines):
        match = FENCE_RE.match(line)
        if fence is None:
            if match:
                fence = match.group(1)
                lines[index] = blank(line)
            continue
        lines[index] = blank(line)
        if (
            match
            and match.group(1)[0] == fence[0]
            and len(match.group(1)) >= len(fence)
            and not line[match.end() :].strip()
        ):
            fence = None
    text = "".join(lines)

    # A code span opens with a run of N backticks and closes at the next run of
    # exactly N within the same paragraph; an unmatched run is literal text.
    result: list[str] = []
    position = 0
    while opener := BACKTICKS_RE.search(text, position):
        paragraph_end = BLANK_LINE_RE.search(text, opener.end())
        limit = paragraph_end.start() if paragraph_end else len(text)
        closer = next(
            (
                run
                for run in BACKTICKS_RE.finditer(text, opener.end(), limit)
                if len(run.group()) == len(opener.group())
            ),
            None,
        )
        if closer is None:
            result.append(text[position : opener.end()])
            position = opener.end()
            continue
        result.append(text[position : opener.start()])
        result.append(blank(text[opener.start() : closer.end()]))
        position = closer.end()
    result.append(text[position:])
    return "".join(result)


def run_iwe(*args: str, cwd: Path) -> None:
    result = subprocess.run(["iwe", *args], cwd=cwd, check=False)
    if result.returncode:
        raise RuntimeError(f"iwe {' '.join(args)} failed with exit {result.returncode}")


def normalized_copy(docs: Path) -> list[str]:
    with tempfile.TemporaryDirectory(prefix="iwe-normalize-") as temporary:
        copy = Path(temporary) / "docs"
        shutil.copytree(docs, copy, symlinks=True)
        run_iwe("normalize", cwd=copy)
        differences: list[str] = []
        for candidate in sorted(copy.rglob("*")):
            relative = candidate.relative_to(copy)
            original = docs / relative
            if candidate.is_dir():
                continue
            if not original.exists() or candidate.read_bytes() != original.read_bytes():
                differences.append(relative.as_posix())
        for original in sorted(docs.rglob("*")):
            relative = original.relative_to(docs)
            if original.is_dir():
                continue
            if not (copy / relative).exists():
                differences.append(relative.as_posix())
        return sorted(set(differences))


def heading_slug(value: str) -> str:
    value = re.sub(r"<[^>]+>", "", value)
    value = re.sub(r"[`*_~]", "", value)
    value = re.sub(r"[^\w\s-]", "", value, flags=re.UNICODE)
    return re.sub(r"[-\s]+", "-", value.strip().lower())


def anchors(path: Path) -> set[str]:
    result: set[str] = set()
    counts: dict[str, int] = {}
    text = path.read_text(encoding="utf-8")
    # Masking finds the real heading lines; the slug keeps a heading's code spans.
    for line, masked in zip(text.split("\n"), mask_code(text).split("\n")):
        if not HEADING_RE.match(masked):
            continue
        match = HEADING_RE.match(line)
        assert match
        slug = heading_slug(match.group(1))
        suffix = counts.get(slug, 0)
        counts[slug] = suffix + 1
        result.add(slug if suffix == 0 else f"{slug}-{suffix}")
    return result


def validate_links(docs: Path) -> list[str]:
    errors: list[str] = []
    for source in sorted(docs.rglob("*.md")):
        text = mask_code(source.read_text(encoding="utf-8"))
        for match in LINK_RE.finditer(text):
            destination = match.group(1).strip()
            if destination.startswith("<") and ">" in destination:
                destination = destination[1 : destination.index(">")]
            else:
                destination = destination.split(maxsplit=1)[0]
            parsed = urlsplit(destination)
            if parsed.scheme or parsed.netloc or destination.startswith("#"):
                continue
            relative = Path(unquote(parsed.path))
            target = (source.parent / relative).resolve()
            try:
                target.relative_to(docs.resolve())
            except ValueError:
                errors.append(
                    f"{source.relative_to(docs)}: link escapes docs: {destination}"
                )
                continue
            if not target.is_file():
                errors.append(
                    f"{source.relative_to(docs)}: missing link target: {destination}"
                )
                continue
            if (
                parsed.fragment
                and target.suffix.lower() == ".md"
                and parsed.fragment not in anchors(target)
            ):
                errors.append(
                    f"{source.relative_to(docs)}: missing link anchor: {destination}"
                )
    return errors


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--fix", action="store_true", help="normalize the real workspace"
    )
    arguments = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    docs = root / "docs"
    if not docs.is_dir():
        print(f"IWE workspace is missing: {docs}", file=sys.stderr)
        return 1

    try:
        run_iwe("schema", "validate", cwd=docs)
        if arguments.fix:
            run_iwe("normalize", cwd=docs)
        differences = normalized_copy(docs)
    except (OSError, RuntimeError) as error:
        print(error, file=sys.stderr)
        return 1

    if differences:
        print("IWE normalization would change:", file=sys.stderr)
        for difference in differences:
            print(f"  {difference}", file=sys.stderr)
        return 1

    errors = validate_links(docs)
    if errors:
        print("IWE local-link validation failed:", file=sys.stderr)
        for error in errors:
            print(f"  {error}", file=sys.stderr)
        return 1
    print("IWE schema, normalization, and local-link validation passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
