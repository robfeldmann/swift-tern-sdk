#!/usr/bin/env python3
"""Check scripts/check-snippets.py on made-up pages and made-up compiled files.

Each rule the check holds is shown failing by one change to a repository that passes, in a
temporary folder; nothing here reads the package's own pages. `mise run test-scripts` runs it.
"""

from __future__ import annotations

import importlib.util
import tempfile
import unittest
from pathlib import Path

SPEC = importlib.util.spec_from_file_location(
    "check_snippets", Path(__file__).resolve().parent / "check-snippets.py"
)
assert SPEC is not None and SPEC.loader is not None
snippets = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(snippets)

SOURCE = """\
import Lib

// snippet.greet
// snippet.hide
let name = "world"
// snippet.show
  func greet() {
    print("hello")
  }
// snippet.end

greet()
"""

PAGE = """\
# Page

<!-- snippet: Sources/Lib/Greet.swift#greet -->
```swift
func greet() {
  print("hello")
}
```

```text
not Swift, so not checked
```
"""

DOC_COMMENT = """\
/// Greets.
///
/// <!-- snippet: Sources/Lib/Greet.swift#greet -->
/// ```swift
/// func greet() {
///   print("hello")
/// }
/// ```
public func documented() {}
"""


class CheckSnippetsTests(unittest.TestCase):
    def setUp(self) -> None:
        self.folder = tempfile.TemporaryDirectory()
        self.root = Path(self.folder.name)
        self.write("Sources/Lib/Greet.swift", SOURCE)
        self.write("README.md", PAGE)

    def tearDown(self) -> None:
        self.folder.cleanup()

    def write(self, path: str, text: str) -> None:
        (self.root / path).parent.mkdir(parents=True, exist_ok=True)
        (self.root / path).write_text(text, encoding="utf-8")

    def problems(self, *files: str) -> list[str]:
        listed = sorted({"Sources/Lib/Greet.swift", "README.md", *files})
        return snippets.check(self.root, listed).problems

    def test_a_block_that_shows_its_slice_passes(self) -> None:
        self.assertEqual(self.problems(), [])

    def test_a_block_in_a_documentation_comment_is_checked(self) -> None:
        self.write("Sources/Lib/Documented.swift", DOC_COMMENT)
        self.assertEqual(self.problems("Sources/Lib/Documented.swift"), [])
        self.write("Sources/Lib/Documented.swift", DOC_COMMENT.replace('"hello"', '"hi"'))
        [problem] = self.problems("Sources/Lib/Documented.swift")
        self.assertIn("Sources/Lib/Documented.swift:4: differs", problem)

    def test_a_block_with_no_marker_fails(self) -> None:
        self.write("README.md", PAGE.replace("<!-- snippet: Sources/Lib/Greet.swift#greet -->\n", ""))
        problems = self.problems()
        self.assertIn("README.md:3: a `swift` block needs", problems[0])
        self.assertIn("is shown by no block", problems[1])

    def test_a_marker_counts_only_as_the_last_line_before_the_fence(self) -> None:
        self.write("README.md", PAGE.replace("-->\n```swift", "-->\nSome prose.\n\n```swift"))
        self.assertIn("a `swift` block needs", self.problems()[0])

    def test_an_opt_out_needs_a_reason(self) -> None:
        self.write("README.md", "<!-- not compiled: a sketch -->\n```swift\nanything\n```\n")
        self.write("Sources/Lib/Greet.swift", "func greet() {}\n")
        self.assertEqual(self.problems(), [])
        self.write("README.md", "<!-- not compiled: -->\n```swift\nanything\n```\n")
        [problem] = self.problems()
        self.assertIn("must say why", problem)

    def test_a_changed_block_fails_with_a_diff(self) -> None:
        self.write("README.md", PAGE.replace('print("hello")\n}\n```', 'print("hullo")\n}\n```'))
        [problem] = self.problems()
        self.assertIn("README.md:4: differs from Sources/Lib/Greet.swift#greet", problem)
        self.assertIn('-  print("hello")\n+  print("hullo")', problem)

    def test_a_changed_slice_fails_with_a_diff(self) -> None:
        self.write("Sources/Lib/Greet.swift", SOURCE.replace('print("hello")', 'print("hullo")'))
        [problem] = self.problems()
        self.assertIn('-  print("hullo")\n+  print("hello")', problem)

    def test_a_slice_that_no_block_shows_fails(self) -> None:
        self.write("Sources/Lib/Other.swift", "// snippet.unshown\nlet x = 1\n")
        [problem] = self.problems("Sources/Lib/Other.swift")
        self.assertIn("Sources/Lib/Other.swift: the slice `unshown` is shown by no block", problem)

    def test_a_marker_must_name_a_compiled_file_and_an_existing_slice(self) -> None:
        self.write("README.md", PAGE.replace("Sources/Lib/Greet.swift#greet", "docs/Greet.swift#greet"))
        self.assertIn("which the gate compiles", self.problems()[0])
        self.write("README.md", PAGE.replace("#greet", "#wave"))
        self.assertIn("has no slice `wave`", self.problems()[0])

    def test_markers_out_of_order_fail(self) -> None:
        for text, message in [
            ("// snippet.end\n", "`// snippet.end` outside a slice"),
            ("// snippet.hide\n", "`// snippet.hide` outside a slice"),
            ("// snippet.a\n// snippet.hide\nlet x = 1\n", "the slice `a` ends hidden"),
            ("// snippet.a\n// snippet.end\n// snippet.a\n", "a second slice `a`"),
        ]:
            self.write("Sources/Lib/Bad.swift", text)
            problems = self.problems("Sources/Lib/Bad.swift")
            self.assertTrue(any(message in problem for problem in problems), (text, problems))

    def test_fix_writes_the_slice_over_the_block(self) -> None:
        self.write("README.md", PAGE.replace('print("hello")\n}\n```', 'print("hullo")\n}\n```'))
        self.write("Sources/Lib/Documented.swift", DOC_COMMENT.replace('"hello"', '"hi"'))
        files = ["README.md", "Sources/Lib/Documented.swift", "Sources/Lib/Greet.swift"]
        written = snippets.fix(self.root, snippets.check(self.root, files).drifted)
        self.assertEqual(written, ["README.md", "Sources/Lib/Documented.swift"])
        self.assertEqual((self.root / "README.md").read_text(encoding="utf-8"), PAGE)
        self.assertEqual(
            (self.root / "Sources/Lib/Documented.swift").read_text(encoding="utf-8"), DOC_COMMENT
        )

    def test_an_unclosed_block_fails_and_fix_leaves_the_page(self) -> None:
        # A closing fence with an info string closes nothing: the block would run to the
        # end of the page, and a fix would write the slice over all of it.
        page = PAGE.replace('}\n```\n\n```text', '}\n```swift\n\n```text').replace('"hello"', '"hullo"')
        self.write("README.md", page + "\n## More prose\n")
        report = snippets.check(self.root, ["README.md", "Sources/Lib/Greet.swift"])
        self.assertTrue(any("README.md:4: the `swift` block is not closed" in p for p in report.problems))
        snippets.fix(self.root, report.drifted)
        self.assertEqual((self.root / "README.md").read_text(encoding="utf-8"), page + "\n## More prose\n")

    def test_fence_forms_are_seen_or_rejected(self) -> None:
        # `Swift` in any case and a fence indented in a nested list item are checked.
        nested = "- Item\n  - Nested\n\n      <!-- snippet: Sources/Lib/Greet.swift#greet -->\n" \
            '      ```Swift\n      func greet() {\n        print("hullo")\n      }\n      ```\n'
        self.write("README.md", nested)
        [problem] = self.problems()
        self.assertIn("README.md:5: differs", problem)
        self.write("README.md", nested.replace("hullo", "hello"))
        self.assertEqual(self.problems(), [])
        # A blockquote's fence and a `/** */` comment's fence are rejected.
        self.write("Quote.md", "> ```swift\n> let x = 1\n> ```\n")
        self.write("Sources/Lib/Starred.swift", "/**\n ```swift\n let x = 1\n ```\n */\nlet y = 2\n")
        problems = self.problems("Quote.md", "Sources/Lib/Starred.swift")
        self.assertTrue(any("Quote.md:1: a `swift` fence in a blockquote" in p for p in problems))
        self.assertTrue(any("Starred.swift:2: a `swift` fence outside a `///`" in p for p in problems))

    def test_fix_keeps_the_fence_indent_in_a_documentation_comment(self) -> None:
        indented = DOC_COMMENT.replace("/// ", "///   ").replace("///   Greets.", "/// Greets.")
        self.write("Sources/Lib/Documented.swift", indented.replace('"hello"', '"hi"'))
        files = ["README.md", "Sources/Lib/Documented.swift", "Sources/Lib/Greet.swift"]
        snippets.fix(self.root, snippets.check(self.root, files).drifted)
        self.assertEqual((self.root / "Sources/Lib/Documented.swift").read_text(encoding="utf-8"), indented)

    def test_no_build_failure_page_holds_a_slice_and_only_a_control_mirrors_one(self) -> None:
        for name in ["page.swift", "control-page.swift"]:
            self.write(f"Tests/BuildFailures/{name}", SOURCE)
            self.write("README.md", PAGE.replace("Sources/Lib/Greet.swift", f"Tests/BuildFailures/{name}"))
            self.write("Sources/Lib/Greet.swift", "func greet() {}\n")
            self.assertIn("no CI job builds", self.problems(f"Tests/BuildFailures/{name}")[0])
        self.write("Sources/Lib/Greet.swift", SOURCE)
        self.write("README.md", PAGE)
        mirror = '// mirror: Sources/Lib/Greet.swift#greet\nfunc greet() {\n  print("hello")\n}\n// mirror.end\n'
        self.write("Tests/BuildFailures/page.swift", mirror)
        self.assertIn("only a control", self.problems("Tests/BuildFailures/page.swift")[0])
        self.write("Tests/BuildFailures/control-page.swift", mirror)
        self.assertEqual(self.problems("Tests/BuildFailures/control-page.swift"), [])

    def test_a_mirror_outside_the_compiled_folders_fails(self) -> None:
        mirror = '// mirror: Sources/Lib/Greet.swift#greet\nfunc greet() {\n  print("hello")\n}\n// mirror.end\n'
        self.write("scripts/tool/main.swift", mirror)
        [problem] = self.problems("scripts/tool/main.swift")
        self.assertIn("scripts/tool/main.swift:1: holds a mirror, but", problem)

    def test_a_mirror_marker_inside_a_slice_fails(self) -> None:
        self.write("Sources/Lib/Greet.swift", SOURCE.replace("  func greet", "// mirror: Snippets/x.swift#y\n// mirror.end\n  func greet"))
        problems = self.problems()
        self.assertTrue(any("a mirror marker inside the slice `greet`" in p for p in problems), problems)

    def test_a_mirror_holds_its_slice_but_the_imports(self) -> None:
        source = "import Lib\n\n// snippet.prog\nimport Other\n\nlet x = 1\n// snippet.end\n"
        self.write("Snippets/prog.swift", source)
        self.write("README.md", PAGE + "\n<!-- snippet: Snippets/prog.swift#prog -->\n```swift\nimport Other\n\nlet x = 1\n```\n")
        mirror = "func f() {\n    // mirror: Snippets/prog.swift#prog\n    let x = 2\n    // mirror.end\n}\n"
        self.write("Tests/LibTests/Mirror.swift", mirror)
        files = ["Snippets/prog.swift", "Tests/LibTests/Mirror.swift"]
        report = snippets.check(self.root, sorted({"README.md", "Sources/Lib/Greet.swift", *files}))
        [problem] = report.problems
        self.assertIn("Tests/LibTests/Mirror.swift:2: differs from Snippets/prog.swift#prog", problem)
        snippets.fix(self.root, report.drifted)
        self.assertEqual(self.problems(*files), [])
        self.assertIn("    let x = 1\n", (self.root / "Tests/LibTests/Mirror.swift").read_text(encoding="utf-8"))
        self.write("Tests/LibTests/Mirror.swift", mirror.replace("    // mirror.end\n", ""))
        self.assertIn("has no `// mirror.end`", self.problems(*files)[0])


if __name__ == "__main__":
    unittest.main()
