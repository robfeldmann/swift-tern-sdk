#!/usr/bin/env python3
"""Make the pictures of what Tern draws of the package's examples.

The README and the documentation of `TernSDK` show what Tern itself draws of the landing
page's program and of the examples. For each picture this builds the program (the
examples with `swift build`, the landing page's program as a package of its own in a
temporary folder, made from the first `swift` block of README.md), plays it in light and
dark through swift-tsp's `mise run tern:shot`, with the clock and the seed the examples'
checks pin, and crops the picture to the surface the program drew: sideways the box the
layout file gives for it, widened to every visible element inside it (Tern draws some,
such as a table's rules, past the box); vertically, for a block in the scrollback, that
block's own top and bottom, or its dock's bottom if it has one (or the program's named card), since the shell's typed command, with
its path, is right above and below it, and for a surface that covers the pane everything
it drew; all clamped to the pane. A crop holds that surface and
nothing of Tern's own window: no tab bar, toolbar, shell prompt or path. The crops are
written to `Sources/TernSDK/TernSDK.docc/Resources/` as `<name>@2x.png` and
`<name>~dark@2x.png`, the names DocC picks the image variants by. The script fails, naming
the picture, when a layout holds no single surface box, when the picture was not drawn at
scale 2 (the `@2x` in its name), or when the crop is empty or any of its four edges is not
the pane body's plain background (its `backgroundColor` in the layout file); it never
writes an uncropped picture, and writes nothing until every picture was made.
`--self-check` runs the cropping's checks on made-up layouts, with no Tern.

Every picture is shot in a viewport 860 CSS pixels wide, as wide as the README's column on
GitHub (about 830 CSS pixels), which shows an image at its pixel size and ignores `@2x`:
a crop that is about 1,660 pixels wide is shown at about the size Tern drew it, and DocC,
which does use `@2x`, shows it at that size too.

Takes the path of a swift-tsp checkout, as an argument or as `SWIFT_TSP_PATH`. Not part of
the gate and not part of CI: it starts Tern, which only a Mac with a desktop session and
swift-tsp's tools can. Run it as `mise run focus:watch -- mise run docs-pictures --
<swift-tsp checkout>`: `focus:watch` lets the run end, then exits 70 when another app was
the frontmost one meanwhile, by which time the pictures are written, so a run that exits
70 is run again before its pictures are committed. The script itself fails on any non-zero
status of `tern:shot`. The uncropped shots show Tern's window; they are kept only where
`--raw` names, and are never committed.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import re
import shlex
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RESOURCES = ROOT / "Sources" / "TernSDK" / "TernSDK.docc" / "Resources"
README = ROOT / "README.md"

# What the examples' checks pin (scripts/examples-check.py), so a picture shows the same
# clock and the same random numbers on every run.
PINS = {"TERN_EXAMPLE_NOW": "2026-08-29T12:00:00Z", "TERN_EXAMPLE_SEED": "1"}

# The pane's plain background kept around the surface, in CSS pixels, so that its rounded
# corners are whole; the pane's own border and corners are further out.
MARGIN = 4.0

SCALE = 2
TIMEOUT = 90

# The terminal's pane body in the layout file, and the boxes that hold a program's surface
# in it: the block of a surface in the scrollback (a flow, inline or default surface), the
# cover of a screen surface, and the dock a surface keeps at the pane's foot. The body has
# a faint line of its own along its edge, which a crop must not hold: it stays INSET inside.
PANE = re.compile(r">section\.tn-pane[^>]*>div\.tn-body$")
INSET = 2.0
BODY = r">div\.tn-body>div\.tv(?:\.covered)?>"
COVER = re.compile(BODY + r"div\.tv-cover$")
# The grid the shell's own lines and a scrollback surface share, and the shell's cursor in it.
GRID = re.compile(BODY + r"div\.tv-grid$")
CURSOR = re.compile(BODY + r"div\.tv-grid>div\.tv-cursor(?:\.[\w-]+)*$")
BLOCK = re.compile(BODY + r"(?:div\.tv-grid>div\.tv-blocks>div\.tv-block|div\.tv-cover)$")
DOCK = re.compile(BODY + r"div\.tv-dock$")

# The folder the `table` example lists: two folders and three files of fixed names and
# sizes, a smaller folder than the one scripts/examples-check.py makes (no `.git`, no link),
# and without a date, since the table shows none. It is made in the scratch folder, so
# that no real path or name is drawn.
FIXTURE_FILES = (("README.md", 312), ("notes.txt", 2150), ("archive.tar", 14_680_064))
FIXTURE_FOLDERS = ("docs", "src")

# The viewport's width of every picture, in CSS pixels; see the header for why.
WIDTH = 860


@dataclass(frozen=True)
class Picture:
    """One picture: the program, how Tern plays it, and what is cropped."""

    name: str
    program: str
    size: tuple[int, int]
    # Run in the folder the `table` example lists.
    in_fixture: bool = False
    # A program that ends by itself is waited for; one that stays on screen is played
    # with the steps (Tern's scenario commands) between its start and the shot.
    stays: bool = False
    steps: tuple[str, ...] = ()
    # The steps that end a program that stays.
    ends: tuple[str, ...] = ()
    # A class of the program's own card, to narrow the crop to inside the surface.
    card: str | None = None


PICTURES = (
    Picture("landing", "landing", (WIDTH, 360)),
    Picture("table", "table", (WIDTH, 420), in_fixture=True),
    Picture("progress", "progress", (WIDTH, 460)),
    Picture(
        "ask",
        "ask",
        (WIDTH, 360),
        stays=True,
        steps=("wait 1500",),
        ends=("key Escape",),
        card="ask",
    ),
    Picture(
        "chat",
        "chat",
        (WIDTH, 348),
        stays=True,
        steps=("wait 1500", 'type "deploy went fine"', "key Enter", "wait 800"),
        ends=("key Escape",),
    ),
    Picture(
        "dashboard",
        "dashboard",
        (WIDTH, 476),
        stays=True,
        steps=("wait 2000",),
        ends=("key q",),
    ),
    Picture(
        "tty-example",
        "tty-example",
        (WIDTH, 240),
        stays=True,
        steps=("wait 1500", "key +", "wait 500"),
        ends=("key q",),
    ),
)

EXAMPLES = ("ask", "chat", "dashboard", "progress", "table", "tty-example")


class Failure(Exception):
    """What went wrong, said for the person who ran the script."""


# --- PNG ---------------------------------------------------------------------------------

PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
CHANNELS = {2: 3, 6: 4}
ABSOLUTE = [min(value, 256 - value) for value in range(256)]


def chunk(kind: bytes, data: bytes) -> bytes:
    body = kind + data
    return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))


@dataclass
class Image:
    width: int
    height: int
    channels: int
    # One bytes object per row, `channels` bytes per pixel.
    rows: list[bytes]
    srgb: bool


def read_png(data: bytes, rows_needed: int) -> Image:
    """The first `rows_needed` rows of an 8-bit RGB or RGBA PNG that is not interlaced."""
    if not data.startswith(PNG_SIGNATURE):
        raise Failure("not a PNG")
    position = len(PNG_SIGNATURE)
    header = None
    srgb = False
    compressed = bytearray()
    while position < len(data):
        length, kind = struct.unpack(">I4s", data[position : position + 8])
        body = data[position + 8 : position + 8 + length]
        position += 12 + length
        if kind == b"IHDR":
            header = struct.unpack(">IIBBBBB", body)
        elif kind == b"sRGB":
            srgb = True
        elif kind == b"IDAT":
            compressed += body
    if header is None:
        raise Failure("a PNG with no header")
    width, height, depth, color, _, _, interlace = header
    if depth != 8 or color not in CHANNELS or interlace != 0:
        raise Failure(
            f"a PNG of bit depth {depth}, color type {color}, interlace {interlace}"
            " (8-bit RGB or RGBA is read)"
        )
    channels = CHANNELS[color]
    stride = width * channels
    raw = zlib.decompress(bytes(compressed))
    rows: list[bytes] = []
    previous = bytes(stride)
    for y in range(min(rows_needed, height)):
        start = y * (stride + 1)
        kind = raw[start]
        row = bytearray(raw[start + 1 : start + 1 + stride])
        unfilter(kind, row, previous, channels)
        rows.append(bytes(row))
        previous = rows[-1]
    return Image(width, height, channels, rows, srgb)


def unfilter(kind: int, row: bytearray, previous: bytes, bpp: int) -> None:
    n = len(row)
    if kind == 0:
        return
    if kind == 1:
        for i in range(bpp, n):
            row[i] = (row[i] + row[i - bpp]) & 255
    elif kind == 2:
        for i in range(n):
            row[i] = (row[i] + previous[i]) & 255
    elif kind == 3:
        for i in range(n):
            left = row[i - bpp] if i >= bpp else 0
            row[i] = (row[i] + ((left + previous[i]) >> 1)) & 255
    elif kind == 4:
        for i in range(n):
            left = row[i - bpp] if i >= bpp else 0
            up = previous[i]
            corner = previous[i - bpp] if i >= bpp else 0
            row[i] = (row[i] + paeth(left, up, corner)) & 255
    else:
        raise Failure(f"a PNG row with filter {kind}")


def paeth(a: int, b: int, c: int) -> int:
    estimate = a + b - c
    da, db, dc = abs(estimate - a), abs(estimate - b), abs(estimate - c)
    if da <= db and da <= dc:
        return a
    return b if db <= dc else c


def filtered(row: bytes, previous: bytes, bpp: int) -> bytes:
    """The row as the filter that leaves the smallest sum of magnitudes writes it."""
    shifted = bytes(bpp) + row
    candidates = [
        b"\x00" + row,
        b"\x01" + bytes([(a - b) & 255 for a, b in zip(row, shifted)]),
        b"\x02" + bytes([(a - b) & 255 for a, b in zip(row, previous)]),
    ]
    paeth_row = bytearray(len(row))
    for i, value in enumerate(row):
        left = row[i - bpp] if i >= bpp else 0
        corner = previous[i - bpp] if i >= bpp else 0
        paeth_row[i] = (value - paeth(left, previous[i], corner)) & 255
    candidates.append(b"\x04" + bytes(paeth_row))
    return min(candidates, key=lambda c: sum(map(ABSOLUTE.__getitem__, c[1:])))


def write_png(image: Image, left: int, top: int, right: int, bottom: int) -> bytes:
    """The part of `image` inside the box, with no metadata but sRGB, and no alpha channel
    when every pixel is opaque."""
    rows = [row[left * image.channels : right * image.channels] for row in image.rows[top:bottom]]
    channels = image.channels
    if channels == 4 and all(row[3::4] == b"\xff" * (right - left) for row in rows):
        rows = [bytes(b for i, b in enumerate(row) if i % 4 != 3) for row in rows]
        channels = 3
    out = bytearray()
    previous = bytes(len(rows[0]))
    for row in rows:
        out += filtered(row, previous, channels)
        previous = row
    header = struct.pack(">IIBBBBB", right - left, bottom - top, 8, 2 if channels == 3 else 6, 0, 0, 0)
    parts = [PNG_SIGNATURE, chunk(b"IHDR", header)]
    if image.srgb:
        parts.append(chunk(b"sRGB", b"\x00"))
    parts.append(chunk(b"IDAT", zlib.compress(bytes(out), 9)))
    parts.append(chunk(b"IEND", b""))
    return b"".join(parts)


# --- The layout --------------------------------------------------------------------------

Rect = tuple[float, float, float, float]


def union(rects: list[Rect]) -> Rect:
    left = min(r[0] for r in rects)
    top = min(r[1] for r in rects)
    right = max(r[0] + r[2] for r in rects)
    bottom = max(r[1] + r[3] for r in rects)
    return (left, top, right - left, bottom - top)


def drawn_extent(elements: list[dict], roots: list[str]) -> Rect:
    """The box of every visible element at or inside one of the root paths."""
    return union(
        [
            tuple(e["rect"])
            for e in elements
            if any(e["path"] == root or e["path"].startswith(root + ">") for root in roots)
        ]
    )


def card_element(path: str, card: str) -> bool:
    """Whether the path's last step is an element with the class `card` (an element with an
    id, whose classes name its ancestors', is not)."""
    step = path.rsplit(">", 1)[-1]
    return "#" not in step and card in step.split(".")[1:]


def surface_box(layout: dict, card: str | None) -> Rect:
    """The box, in CSS pixels, to crop to.

    Sideways, the box is the surface's full width: the box the layout gives for the
    surface (its one block or cover, with the dock at its foot when it has one), widened to
    every visible element inside it, since Tern draws some past the box (a table's rules),
    with MARGIN of background on each side, clamped to the pane body.

    Vertically it depends on what lies above and below the surface in the pane:

    - A surface that is a block in the scrollback (a flow or inline surface, with or
      without a dock at its foot, as `chat` has) shares the grid with the shell's own
      lines, which the layout holds no elements for, but for the cursor: the typed command,
      with its path, is in the rows above the block, and the prompt in those below it. So
      its top comes from the block's own box alone (or the named `card`'s own box, which
      must lie inside the block), and its bottom from the dock's own box when it has one,
      else the block's; a descendant that draws above or below those is never taken in.
      MARGIN is added to the top only where the block is at the grid's top (so no row of
      the shell is above it), and to the card's top and bottom inside the block, and to
      the dock's bottom.
    - A cover fills the pane, and the shell is not in it, so it takes in everything the
      surface drew, with MARGIN, clamped to the pane body.

    Fails when the box holds the shell's cursor (whatever state class Tern gives it), or
    when the block sticks out of the grid, where the shot would cut it."""
    elements = [e for e in layout["elements"] if e.get("visible") and e["rect"][2] > 0 and e["rect"][3] > 0]
    panes = [e for e in elements if PANE.search(e["path"])]
    blocks = [e for e in elements if BLOCK.search(e["path"])]
    docks = [e for e in elements if DOCK.search(e["path"])]
    if len(panes) != 1:
        raise Failure(f"the layout holds {len(panes)} pane bodies, not one")
    if len(blocks) != 1:
        raise Failure(f"the layout holds {len(blocks)} surface boxes, not one")
    roots = [e["path"] for e in blocks + docks]
    covered = any(COVER.search(e["path"]) for e in elements)
    x, y, width, height = drawn_extent(elements, roots)
    px, py, pw, ph = panes[0]["rect"]
    px, py, pw, ph = px + INSET, py + INSET, pw - 2 * INSET, ph - 2 * INSET
    if covered:
        if card is not None or docks:
            raise Failure("a surface that covers the pane has neither a card nor a dock to name")
        top, bottom = y - MARGIN, y + height + MARGIN
    else:
        grids = [e for e in elements if GRID.search(e["path"])]
        if len(grids) != 1:
            raise Failure(f"the layout holds {len(grids)} grids, not one")
        by, bh = blocks[0]["rect"][1], blocks[0]["rect"][3]
        gy, gh = grids[0]["rect"][1], grids[0]["rect"][3]
        if by < gy or by + bh > gy + gh:
            raise Failure("the surface is scrolled partly out of the grid, so the shot cuts it")
        top = by - MARGIN if by <= gy else by
        bottom = max(d["rect"][1] + d["rect"][3] for d in docks) + MARGIN if docks else by + bh
        if card is not None:
            cards = [e for e in elements if card_element(e["path"], card)]
            if len(cards) != 1:
                raise Failure(f"the layout holds {len(cards)} elements of class {card}, not one")
            if not cards[0]["path"].startswith(blocks[0]["path"] + ">"):
                raise Failure(f"the element of class {card} is not inside the surface")
            _, cy, _, ch = cards[0]["rect"]
            top, bottom = max(cy - MARGIN, by), min(cy + ch + MARGIN, by + bh)
    left, right = max(x - MARGIN, px), min(x + width + MARGIN, px + pw)
    top, bottom = max(top, py), min(bottom, py + ph)
    if right <= left or bottom <= top:
        raise Failure("the surface's box is empty")
    for cursor in (e for e in elements if CURSOR.search(e["path"])):
        cx, cy, cw, ch = cursor["rect"]
        if cx < right and cx + cw > left and cy < bottom and cy + ch > top:
            raise Failure("the box holds the shell's cursor, so the shell's own line")
    return (left, top, right - left, bottom - top)


def background(layout: dict) -> bytes:
    """The pane body's own background colour, as the layout file gives it (`backgroundColor`
    of the one `div.tn-body`): an opaque `rgb(r, g, b)`."""
    bodies = [e for e in layout["elements"] if PANE.search(e["path"])]
    if len(bodies) != 1:
        raise Failure(f"the layout holds {len(bodies)} pane bodies, not one")
    match = re.fullmatch(r"rgb\((\d+), (\d+), (\d+)\)", bodies[0].get("backgroundColor", ""))
    if match is None:
        raise Failure(f"the pane body's background is not an opaque colour: {bodies[0].get('backgroundColor')!r}")
    return bytes(int(group) for group in match.groups())


def check_edges(image: Image, box: tuple[int, int, int, int], plain: bytes) -> None:
    """Fails unless all four edges of the crop (its first and last rows and columns) are
    the pane's plain background, so that nothing drawn, and nothing of the shell, is cut or
    let in at an edge. No edge is exempt: every surface keeps MARGIN of background (or, for
    a block in the scrollback, the block's own padding) on all four sides."""
    left, top, right, bottom = box
    channels = image.channels
    edges = {
        "top": image.rows[top][left * channels : right * channels],
        "bottom": image.rows[bottom - 1][left * channels : right * channels],
        "left": b"".join(row[left * channels : (left + 1) * channels] for row in image.rows[top:bottom]),
        "right": b"".join(row[(right - 1) * channels : right * channels] for row in image.rows[top:bottom]),
    }
    for side, pixels in edges.items():
        for i in range(0, len(pixels), channels):
            if pixels[i : i + 3] != plain:
                raise Failure(f"the crop's {side} edge is not the pane's plain background: it cuts through, or lets in, something drawn")


def pixel_box(box: Rect, layout: dict, image: Image) -> tuple[int, int, int, int]:
    viewport = layout["viewport"]
    scale = viewport["deviceScaleFactor"]
    if scale != SCALE:
        raise Failure(f"the layout's scale is {scale}, not {SCALE}, the `@2x` of the file's name")
    if image.width != round(viewport["width"] * scale) or image.height != round(viewport["height"] * scale):
        raise Failure(
            f"the picture is {image.width}x{image.height}, not the layout's viewport"
            f" {viewport['width']}x{viewport['height']} at {scale}"
        )
    x, y, w, h = box
    return (
        max(0, math.floor(x * scale)),
        max(0, math.floor(y * scale)),
        min(image.width, math.ceil((x + w) * scale)),
        min(image.height, math.ceil((y + h) * scale)),
    )


def crop(label: str, picture: Path, layout_path: Path, card: str | None) -> bytes:
    """The crop of the shot `picture` to its surface, as PNG bytes. A failure names `label`,
    the picture and its appearance."""
    try:
        layout = json.loads(layout_path.read_text(encoding="utf-8"))
        box = surface_box(layout, card)
        data = picture.read_bytes()
        # The rows below the box are never read.
        top_rows = math.ceil((box[1] + box[3]) * layout["viewport"]["deviceScaleFactor"])
        image = read_png(data, top_rows)
        left, top, right, bottom = pixel_box(box, layout, image)
        check_edges(image, (left, top, right, bottom), background(layout))
        return write_png(image, left, top, right, bottom)
    except Failure as failure:
        raise Failure(f"{label}: {failure}") from failure


def self_check() -> None:
    """Checks of the whole cropping, `crop` itself, on small made-up shots and layouts, which
    need no Tern: a shell row above a block in the scrollback stays out of the crop even when
    a descendant of the block or of its dock sticks out over it; a cover takes in what its
    descendants drew; the shell's cursor, ink on an edge, and a pane background that is
    missing, translucent or not the shot's colour each fail the crop, naming the picture.
    They raise `Failure`, not `assert`, so that they run under `python3 -O` too. Run by
    `--self-check`."""
    body = "main#panel>div.tn-stage>section.tn-pane.lone>div.tn-body"
    grid = body + ">div.tv>div.tv-grid"
    block = grid + ">div.tv-blocks>div.tv-block"
    dock = body + ">div.tv>div.tv-dock"
    cover = body + ">div.tv.covered>div.tv-cover"
    light, dark = (248, 248, 248), (21, 24, 32)
    width, height = 100, 60  # CSS pixels; the shots are 200x120 at scale 2

    def expect(ok: bool, what: str) -> None:
        if not ok:
            raise Failure(f"self-check: {what}")

    def element(path: str, rect: Rect, **extra: str) -> dict:
        return {"path": path, "rect": list(rect), "visible": True, **extra}

    def layout(*more: dict, colour: str | None = "rgb(248, 248, 248)") -> dict:
        pane = element(body, (2, 2, 96, 56))
        if colour is not None:
            pane["backgroundColor"] = colour
        return {
            "viewport": {"width": width, "height": height, "deviceScaleFactor": 2.0},
            "elements": [pane, *more],
        }

    def scrollback(*more: dict, **keywords: str | None) -> dict:
        """A block at 20..40 below a shell row (the grid's top is 10), as `ask` has one."""
        return layout(element(grid, (10, 10, 80, 46)), element(block, (10, 20, 80, 20)), *more, **keywords)

    # What a shot holds: a shell row at CSS 12..18, which the layout has no element for.
    shell_row = (20, 24, 120, 36)

    def shot(*inks: tuple[int, int, int, int], colour: tuple[int, int, int] = light) -> bytes:
        rows = [bytearray(bytes(colour) * (width * 2)) for _ in range(height * 2)]
        for left, top, right, bottom in inks:
            for row in rows[top:bottom]:
                row[left * 3 : right * 3] = b"\x00\x00\x00" * (right - left)
        return write_png(Image(width * 2, height * 2, 3, [bytes(r) for r in rows], False), 0, 0, width * 2, height * 2)

    scratch = Path(tempfile.mkdtemp(prefix="docs-pictures-self-check."))

    def cropped(label: str, made: dict, picture: bytes, card: str | None = None) -> bytes:
        (scratch / "shot.png").write_bytes(picture)
        (scratch / "shot.layout.json").write_text(json.dumps(made), encoding="utf-8")
        return crop(label, scratch / "shot.png", scratch / "shot.layout.json", card)

    def holds(label: str, data: bytes, size: tuple[int, int], colour: tuple[int, int, int] = light) -> None:
        """The crop is `size` device pixels, all plain background (no shell row, no ink)."""
        expect(struct.unpack(">II", data[16:24]) == size, f"{label}: the crop is {struct.unpack('>II', data[16:24])}, not {size}")
        image = read_png(data, size[1])
        expect(all(row == bytes(colour) * size[0] for row in image.rows), f"{label}: the crop holds something but plain background")

    def fails(label: str, made: dict, picture: bytes, *words: str, card: str | None = None) -> None:
        """The crop fails, with `label: ` first and then every one of `words` in the reason
        proper: a word the label holds does not count."""
        try:
            cropped(label, made, picture, card)
        except Failure as failure:
            prefix = f"{label}: "
            reason = str(failure)[len(prefix) :]
            expect(str(failure).startswith(prefix), f"{label}: the failure does not name the picture: {failure}")
            expect(all(w in reason for w in words), f"{label}: failed as {reason!r}, not with {words}")
        else:
            raise Failure(f"self-check: {label}: the crop did not fail")

    try:
        # A block in the scrollback: its own box, whatever sticks out above or below.
        holds("block", cropped("block", scrollback(), shot(shell_row)), (176, 40))
        sticking = [
            element(block + ">div.above", (10, 12, 30, 6)),
            element(block + ">div.below", (10, 50, 30, 4)),
            element(block + ">div.wide", (8, 30, 86, 2)),
        ]
        holds("block, children out of it", cropped("block, children out of it", scrollback(*sticking), shot(shell_row)), (184, 40))
        # A block with a dock: the top from the block, the bottom from the dock.
        with_dock = [element(dock, (10, 44, 80, 8)), element(block + ">div.above", (10, 12, 30, 6))]
        holds("dock", cropped("dock", scrollback(*with_dock), shot(shell_row)), (176, 72))
        # A descendant of the dock below it does not move the box's bottom, only the sides.
        low = [element(dock, (10, 40, 80, 6)), element(dock + ">div.low", (10, 46, 90, 6))]
        holds("dock with a child below it", cropped("dock with a child below it", scrollback(*low), shot(shell_row)), (180, 60))
        # A cursor that is not visible (Tern's `.gone`) is not the shell's cursor in the box.
        gone = element(grid + ">div.tv-cursor.gone", (10, 30, 5, 6))
        gone["visible"] = False
        holds("a cursor that is gone", cropped("a cursor that is gone", scrollback(gone), shot(shell_row)), (176, 40))
        # A card in the block: its own box and MARGIN, kept inside the block.
        panel = element(block + ">div.panel", (14, 24, 40, 10))
        holds("card", cropped("card", scrollback(panel, *sticking), shot(shell_row), "panel"), (184, 36))
        near = element(block + ">div.panel", (14, 21, 40, 18))
        holds("card near the block's edge", cropped("card near the block's edge", scrollback(near), shot(shell_row), "panel"), (176, 40))
        # A cover: everything it drew, with MARGIN, clamped to the pane body.
        covering = layout(element(cover, (10, 10, 80, 40)), element(cover + ">div.above", (10, 5, 10, 4)))
        holds("cover", cropped("cover", covering, shot()), (176, 100))
        # A block at the grid's top has no shell row above it: MARGIN above the block.
        top = layout(element(grid, (10, 20, 80, 36)), element(block, (10, 20, 80, 20)))
        holds("block at the grid's top", cropped("block at the grid's top", top, shot()), (176, 48))

        # What must fail, naming the picture.
        fails("ink on the top edge", scrollback(), shot((40, 40, 60, 42)), "top edge")
        fails("ink on the bottom edge", scrollback(), shot((40, 78, 60, 80)), "bottom edge")
        fails("ink on the left edge", scrollback(), shot((12, 50, 14, 60)), "left edge")
        fails("ink on the right edge", scrollback(), shot((186, 50, 188, 60)), "right edge")
        fails("the shell's cursor", scrollback(element(grid + ">div.tv-cursor", (10, 30, 5, 6))), shot(), "shell's cursor")
        fails("the shell's prompt cursor", scrollback(element(grid + ">div.tv-cursor.thin", (10, 30, 2, 6))), shot(), "shell's cursor")
        fails("no background", scrollback(colour=None), shot(), "not an opaque colour", "None")
        fails("a translucent background", scrollback(colour="rgba(248, 248, 248, 0.5)"), shot(), "not an opaque colour", "rgba(")
        fails("a wrong background", scrollback(colour="rgb(0, 0, 0)"), shot(), "top edge", "plain background")
        fails("a light shot, the dark layout", scrollback(colour="rgb(21, 24, 32)"), shot(), "top edge", "plain background")
        fails("a dark shot, the light layout", scrollback(), shot(colour=dark), "top edge", "plain background")
        fails("a card outside the surface", scrollback(element(grid + ">div.panel", (14, 24, 40, 10))), shot(), "is not inside the surface", card="panel")
        fails("a cover with a dock", layout(element(cover, (10, 10, 80, 40)), element(dock, (10, 44, 80, 8))), shot(), "neither a card nor a dock")
        wrong_scale = scrollback()
        wrong_scale["viewport"]["deviceScaleFactor"] = 1.0
        fails("a different scale", wrong_scale, shot(), "layout's scale is 1.0")
        fails("a block scrolled past the grid's top", layout(element(grid, (10, 30, 80, 26)), element(block, (10, 20, 80, 20))), shot(), "scrolled partly out of the grid")
        fails("a block scrolled past the grid's bottom", layout(element(grid, (10, 10, 80, 20)), element(block, (10, 20, 80, 20))), shot(), "scrolled partly out of the grid")
    finally:
        shutil.rmtree(scratch, ignore_errors=True)
    print("self-check: ok")


# --- Building and playing ----------------------------------------------------------------


def run(command: list[str], cwd: Path, what: str) -> str:
    result = subprocess.run(command, cwd=cwd, capture_output=True, text=True, check=False)
    if result.returncode != 0:
        sys.stderr.write(result.stdout + result.stderr)
        raise Failure(f"{what} exited {result.returncode}")
    return result.stdout.strip()


def build_examples(programs: set[str]) -> dict[str, Path]:
    found: dict[str, Path] = {}
    wanted = [p for p in EXAMPLES if p in programs]
    for example in wanted:
        run(["swift", "build", "--product", example], ROOT, f"swift build of {example}")
    if wanted:
        bin_path = Path(run(["swift", "build", "--show-bin-path"], ROOT, "swift build --show-bin-path"))
        found.update({example: bin_path / example for example in wanted})
    return found


def landing_program() -> str:
    """The first `swift` block of README.md, the program the landing page shows."""
    match = re.search(r"^```swift\n(import TernSDK\n.*?)^```", README.read_text(encoding="utf-8"), re.S | re.M)
    if match is None:
        raise Failure("README.md has no `swift` block that starts with `import TernSDK`")
    return match.group(1)


def build_landing(scratch: Path) -> Path:
    """The landing page's program as a package of its own, which depends on this one by
    path, as a client's does; it is never committed."""
    package = scratch / "landing"
    (package / "Sources" / "landing").mkdir(parents=True)
    # A path dependency's identity is its folder's name, lower-cased.
    identity = ROOT.name.lower()
    (package / "Package.swift").write_text(
        f"""// swift-tools-version: 6.3
import PackageDescription

let package = Package(
  name: "landing",
  platforms: [.macOS(.v26)],
  dependencies: [.package(path: "{ROOT}")],
  targets: [
    .executableTarget(
      name: "landing",
      dependencies: [.product(name: "TernSDK", package: "{identity}")],
      swiftSettings: [.swiftLanguageMode(.v6)])
  ])
""",
        encoding="utf-8",
    )
    (package / "Sources" / "landing" / "main.swift").write_text(landing_program(), encoding="utf-8")
    run(["swift", "build", "--package-path", str(package)], ROOT, "swift build of the landing page's program")
    bin_path = run(["swift", "build", "--package-path", str(package), "--show-bin-path"], ROOT, "swift build --show-bin-path")
    return Path(bin_path) / "landing"


def make_fixture(folder: Path) -> None:
    folder.mkdir()
    for name in FIXTURE_FOLDERS:
        (folder / name).mkdir()
    for name, size in FIXTURE_FILES:
        with open(folder / name, "wb") as file:
            file.truncate(size)


def scenario_text(picture: Picture, program: Path, fixture: Path) -> str:
    environment = " ".join(f"{key}={value}" for key, value in PINS.items())
    command = f"{environment} {shlex.quote(str(program))}"
    if picture.in_fixture:
        command = f"cd {shlex.quote(str(fixture))} && {command}"
    quoted = command.replace("\\", "\\\\").replace('"', '\\"')
    lines = ["ready", f'run "{quoted}"' + ("" if picture.stays else " done")]
    lines += picture.steps
    lines.append(f"shot {picture.name}")
    lines += picture.ends
    return "\n".join(lines) + "\n"


def play(tsp: Path, picture: Picture, scenario: Path, out: Path) -> None:
    width, height = picture.size
    out.mkdir(parents=True)
    command = [
        "mise", "run", "tern:shot", "--",
        "--scenario", str(scenario), "--out", str(out),
        "--size", f"{width}x{height}@{SCALE}", "--theme", "both", "--timeout", str(TIMEOUT),
    ]
    result = subprocess.run(command, cwd=tsp, capture_output=True, text=True, check=False)
    written = all((out / f"{picture.name}{suffix}").is_file() for suffix in (".png", "-dark.png", ".layout.json", "-dark.layout.json"))
    if result.returncode != 0 or not written:
        sys.stderr.write(result.stdout + result.stderr)
        raise Failure(f"{picture.name}: Tern did not draw it (exit {result.returncode})")


def make(tsp: Path, pictures: list[Picture], raw: Path | None, out: Path) -> None:
    programs = {p.program for p in pictures}
    scratch = Path(tempfile.mkdtemp(prefix="docs-pictures."))
    try:
        built = build_examples(programs)
        if "landing" in programs:
            built["landing"] = build_landing(scratch)
        fixture = scratch / "fixture"
        make_fixture(fixture)
        results: dict[str, bytes] = {}
        for picture in pictures:
            print(f"{picture.name}: {picture.program} at {picture.size[0]}x{picture.size[1]}")
            scenario = scratch / f"{picture.name}.txt"
            scenario.write_text(scenario_text(picture, built[picture.program], fixture), encoding="utf-8")
            shots = scratch / "shots" / picture.name
            play(tsp, picture, scenario, shots)
            for appearance, stem, file in (("light", picture.name, f"{picture.name}@2x.png"), ("dark", f"{picture.name}-dark", f"{picture.name}~dark@2x.png")):
                results[file] = crop(f"{picture.name} ({appearance})", shots / f"{stem}.png", shots / f"{stem}.layout.json", picture.card)
        out.mkdir(parents=True, exist_ok=True)
        for file, data in results.items():
            (out / file).write_bytes(data)
            width, height = struct.unpack(">II", data[16:24])
            print(f"wrote {out.relative_to(ROOT) if out.is_relative_to(ROOT) else out}/{file}: {width}x{height}, {len(data)} bytes")
    finally:
        if raw is not None and (scratch / "shots").is_dir():
            shutil.copytree(scratch / "shots", raw, dirs_exist_ok=True)
        shutil.rmtree(scratch, ignore_errors=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("swift_tsp", nargs="?", help="the path of a swift-tsp checkout (or set SWIFT_TSP_PATH)")
    parser.add_argument("--only", action="append", metavar="NAME", help="make only this picture (repeatable); one of " + ", ".join(p.name for p in PICTURES))
    parser.add_argument("--raw", metavar="DIR", help="also keep Tern's uncropped shots in DIR (they show Tern's window: never commit them)")
    parser.add_argument("--out", metavar="DIR", default=str(RESOURCES), help="where the crops go (default: the documentation catalog's Resources folder)")
    parser.add_argument("--self-check", action="store_true", help="check the cropping on made-up layouts and images, which needs no Tern, and exit")
    args = parser.parse_args()
    if args.self_check:
        try:
            self_check()
        except Failure as failure:
            print(f"docs-pictures: {failure}", file=sys.stderr)
            return 1
        return 0

    given = args.swift_tsp or os.environ.get("SWIFT_TSP_PATH")
    if not given:
        print("docs-pictures: give the path of a swift-tsp checkout, as an argument or as SWIFT_TSP_PATH: the pictures are drawn by its `mise run tern:shot`", file=sys.stderr)
        return 2
    tsp = Path(given).expanduser()
    if not (tsp / "mise-tasks" / "tern" / "shot").is_file():
        print(f"docs-pictures: {tsp} is not a swift-tsp checkout: it has no mise-tasks/tern/shot", file=sys.stderr)
        return 2
    chosen = [p for p in PICTURES if args.only is None or p.name in args.only]
    unknown = set(args.only or ()) - {p.name for p in PICTURES}
    if unknown:
        print(f"docs-pictures: no picture named {', '.join(sorted(unknown))}", file=sys.stderr)
        return 2
    try:
        make(tsp.resolve(), chosen, Path(args.raw).resolve() if args.raw else None, Path(args.out).resolve())
    except Failure as failure:
        print(f"docs-pictures: {failure}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
