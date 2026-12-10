---
type: plan
stage: proposed
created: 2026-12-10
order: 4
description: A contributor with only the repository can find how sample code is written, how to contribute, and what each release changed; the files Tessera has for this and the SDK lacks are each taken or declined.
---

# Make the repository ready for contributors

Goal: a person or an agent who has only this repository finds, without being told where to look, how a code sample is added, how a change is proposed and checked, and what changed between two releases. It is done when the sample-code guide, a contributing guide and a changelog with its process are in the repository, and each other file Tessera keeps for contributors is either here or declined with a reason.

## Progress

- [ ] 1 The sample-code guide, and a check that teaches
- [ ] 2 The contributing guide
- [ ] 3 The changelog and its process
- [ ] 4 What else Tessera has

**Next:** not started; the owner asked for the plan on 2026-12-10 as work to come back to, not urgent. Shaping starts with the decisions each slice names.

## Approach

**Today.** How sample code is held to compiled code is said in two places: a rule in `AGENTS.md`, and the section "Sample code" of `docs/guides/toolchains-and-ci.md`, a guide a contributor looking for how to add a sample would not open. `scripts/check-snippets.py` names its `--fix` command when a block differs from its slice, names no guide in any failure, and its `--help` lists two options and none of the marker syntax. The repository has no `CONTRIBUTING.md`, and the README says nothing of contributing or of the markers a reader sees above its blocks. Releases are signed tags (`0.5.1` the newest); what changed between two is in `MIGRATING.md` for a change a client must act on, and nowhere else.

**Tessera, for comparison.** At its root: `CHANGELOG.md` (Keep a Changelog, an `Unreleased` section, fixed headings), `CODE_OF_CONDUCT.md`, `CONTRIBUTING.md` (talk first, vouched contributors, prerequisites, toolchains, setup, the development loop and gate, pull requests, changelog and commit tools, documentation, coding standards, testing per system, governance, a source-release checklist, review, license), `SECURITY.md` and `.spi.yml`. Under `.github/`: `CODEOWNERS`, `PULL_REQUEST_TEMPLATE.md`, issue and discussion templates, `dependabot.yml`, `release.yml` (GitHub's release-note categories by label), `VOUCHED.td` with a workflow that checks a pull request's author, and a release workflow that drafts a release from the tag with the changelog's dated section as its body (`scripts/release_notes.py`). The SDK has none of these; it has `LICENSE`, `MIGRATING.md`, `THIRD_PARTY_NOTICES.md`, and the workflows `ci.yml` and `pages.yml`.

**The change.** Tessera is the example, not the template: each of its files answers a need Tessera has, and the SDK takes one only where it has the same need.

## Slices

### 1 The sample-code guide, and a check that teaches

"Sample code" moves from the CI guide to a guide of its own, `docs/guides/sample-code.md`, which `docs/index.md`, `AGENTS.md` and the CI guide link. Every failure of `scripts/check-snippets.py` ends with the two marker forms and the guide's path, and `--help` holds the syntax, so the rule can be learned from the failure alone. The README says in a line what the comments above its blocks are. Done when a bare `swift` block added to a page fails with a message that names both markers and the guide, tested in `scripts/test-check-snippets.py`.

### 2 The contributing guide

`CONTRIBUTING.md` at the root, for a person: what the package is and is not, the tools (`mise install`), the gate and the narrower checks, the systems CI tests and which a contributor needs, how a change is proposed, the commit form, and where the rules of the code are, by links to `AGENTS.md` and the guides in place of copies of them. Owner's to decide before it is written: whether outside pull requests are welcome now, and on what terms (talk first, Tessera's vouching, or none); whether changes made with an agent are accepted and how they are disclosed.

### 3 The changelog and its process

`CHANGELOG.md` and the rule that keeps it: which changes get an entry, under which headings, who writes it and when (with the change, in `Unreleased`), what a release does with it, and how `MIGRATING.md` and the README's "newest release" lines relate to it. Whether the releases to date get entries written from the tags' history. A check where one is cheap: a tag whose version has no dated section fails. Owner's to decide: the format (Tessera's Keep a Changelog by hand, or one generated from Conventional Commits), and whether a tag also makes a GitHub Release with that section as its body.

### 4 What else Tessera has

Each remaining file is taken or declined, with the reason in Decisions: `CODE_OF_CONDUCT.md`, `SECURITY.md`, `.spi.yml` (the Swift Package Index's build of the documentation), `CODEOWNERS`, the pull request template, issue and discussion templates, `dependabot.yml`, the release workflow, and the vouching. The same pass asks what neither repository has and a public package wants, such as a statement of the versions and systems supported in one place.

## Acceptance

- A bare `swift` block fails the check with a message that names both markers and the sample-code guide.
- `CONTRIBUTING.md` takes a newcomer from a clone to a passing gate with no step missing, tried from a fresh clone.
- `CHANGELOG.md` has a section for the newest release, and the release steps in `AGENTS.md` include it.
- Decisions names each of Tessera's contributor files as taken or declined.

## Decisions

## Discoveries

- 2026-12-10 The owner could not find where the snippet markers' syntax is documented, the day the check merged (`e7315ea`): it is in `docs/guides/toolchains-and-ci.md`, "Sample code", and one rule of `AGENTS.md`.
