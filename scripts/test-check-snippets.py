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


if __name__ == "__main__":
    unittest.main()
