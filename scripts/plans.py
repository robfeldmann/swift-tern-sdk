#!/usr/bin/env python3
"""Render docs/plans.md from the plans' frontmatter and report where the plans stand.

Each plan's frontmatter is the record: `stage` (active, planned, proposed, done,
cancelled), `order` (its place among the plans), `description` (its line on the page),
`created`, and `completed` for a done plan. The page groups the plans as Active, Planned
and Proposed (each in order), Done (by completion date) and Cancelled. Editing the page by
hand is pointless: the checks compare it with this rendering.

Usage: plans.py            rewrite docs/plans.md
       plans.py --check    exit 1 when docs/plans.md is stale or a plan's frontmatter is invalid
       plans.py --status   print the plans as a table

Python 3.9 or later, standard library only.
"""

from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLANS = ROOT / "docs" / "plans"
PAGE = ROOT / "docs" / "plans.md"
STAGES = ("active", "planned", "proposed", "done", "cancelled")
FRONTMATTER_RE = re.compile(r"\A---\n(.*?)\n---\n", re.DOTALL)
TITLE_RE = re.compile(r"^# (.+?)\s*$", re.MULTILINE)
DATE_RE = re.compile(r"\d{4}-\d{2}-\d{2}")

HEADER = """---
type: hub
stage: living
---

# Plans

One plan per piece of work. This page is rendered from each plan's frontmatter by `scripts/plans.py`: change `stage`, `order`, `description` or `completed` in the plan, then run `mise run quality:format`, which rewrites the page (`mise run quality:lint` fails while it is stale). Read a plan's Progress list and `Next:` line before resuming it, and its Approach and Acceptance before starting it.
"""


@dataclass(frozen=True)
class Plan:
    path: Path
    title: str
    stage: str
    order: int
    description: str
    created: str
    completed: str

    @property
    def link(self) -> str:
        return f"[{self.title}](plans/{self.path.name})"


def parse_frontmatter(text: str) -> dict[str, str]:
    match = FRONTMATTER_RE.match(text)
    if not match:
        return {}
    fields: dict[str, str] = {}
    key = ""
    for line in match.group(1).splitlines():
        if line.startswith((" ", "\t", "-")) and key:
            # A plain scalar folded over several indented lines, or a list's item.
            fields[key] = f"{fields[key]} {line.strip()}".strip()
            continue
        key, separator, value = line.partition(":")
        key = key.strip()
        if separator:
            fields[key] = value.strip()
    return {key: value.strip("'\"") for key, value in fields.items()}


def load_plans() -> tuple[list[Plan], list[str]]:
    plans: list[Plan] = []
    errors: list[str] = []
    for path in sorted(PLANS.glob("*.md")):
        text = path.read_text(encoding="utf-8")
        fields = parse_frontmatter(text)
        title = TITLE_RE.search(text)
        name = path.relative_to(ROOT)
        if fields.get("type") != "plan" or not title:
            errors.append(f"{name}: needs `type: plan` frontmatter and a level-one title")
            continue
        stage = fields.get("stage", "")
        if stage not in STAGES:
            errors.append(f"{name}: stage must be one of {', '.join(STAGES)}")
        order = fields.get("order", "")
        if not order.isdigit():
            errors.append(f"{name}: order must be a positive integer")
        description = fields.get("description", "")
        if not description:
            errors.append(f"{name}: description (its line on the page) is required")
        completed = fields.get("completed", "")
        if stage == "done" and not DATE_RE.fullmatch(completed):
            errors.append(f"{name}: a done plan needs an ISO `completed` date")
        if stage != "done" and completed:
            errors.append(f"{name}: only a done plan carries `completed`")
        plans.append(
            Plan(
                path,
                title.group(1),
                stage,
                int(order) if order.isdigit() else 0,
                description,
                fields.get("created", ""),
                completed,
            )
        )
    seen: dict[int, Plan] = {}
    for plan in plans:
        if plan.order in seen:
            errors.append(
                f"{plan.path.name} and {seen[plan.order].path.name} share order {plan.order}"
            )
        seen[plan.order] = plan
    return sorted(plans, key=lambda plan: plan.order), errors


def render(plans: list[Plan]) -> str:
    sections: list[str] = [HEADER]

    def section(heading: str, rows: list[str]) -> None:
        if rows:
            sections.append(f"\n## {heading}\n\n" + "\n".join(rows) + "\n")

    def staged(stage: str) -> list[Plan]:
        return [plan for plan in plans if plan.stage == stage]

    done = sorted(staged("done"), key=lambda plan: (plan.completed, plan.order))
    section("Active", [f"- {plan.link}: {plan.description}" for plan in staged("active")])
    section(
        "Planned",
        [
            f"{index}. {plan.link}: {plan.description}"
            for index, plan in enumerate(staged("planned"), 1)
        ],
    )
    section("Proposed", [f"- {plan.link}: {plan.description}" for plan in staged("proposed")])
    section("Done", [f"- {plan.completed} {plan.link}: {plan.description}" for plan in done])
    section(
        "Cancelled", [f"- {plan.link}: {plan.description}" for plan in staged("cancelled")]
    )
    return "".join(sections)


def status(plans: list[Plan]) -> str:
    width = max((len(plan.title) for plan in plans), default=4)
    lines = [f"{'#':>3}  {'plan':<{width}}  {'stage':<9}  when"]
    for plan in plans:
        when = plan.completed or plan.created
        lines.append(f"{plan.order:>3}  {plan.title:<{width}}  {plan.stage:<9}  {when}")
    counts = {stage: sum(plan.stage == stage for plan in plans) for stage in STAGES}
    summary = ", ".join(f"{count} {stage}" for stage, count in counts.items() if count)
    return "\n".join(lines) + f"\n{summary}"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0])
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="fail when the page is stale")
    mode.add_argument("--status", action="store_true", help="print the plans as a table")
    args = parser.parse_args(argv)

    plans, errors = load_plans()
    if errors:
        print("plans: invalid frontmatter:", file=sys.stderr)
        for error in errors:
            print(f"  {error}", file=sys.stderr)
        return 1

    if args.status:
        print(status(plans))
        return 0
    rendered = render(plans)
    current = PAGE.read_text(encoding="utf-8") if PAGE.is_file() else ""
    if args.check:
        if current != rendered:
            print(
                "plans: docs/plans.md is stale; run `mise run quality:format` to rewrite it",
                file=sys.stderr,
            )
            return 1
        return 0
    if current != rendered:
        PAGE.write_text(rendered, encoding="utf-8")
        print("plans: rewrote docs/plans.md")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
