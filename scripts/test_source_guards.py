"""RG-174: source guards for callbacks the system runs on any thread.

CoreGraphics calls a CGDataProvider release callback from whichever thread
frees the image (RenderBox frees display lists in the background). Written
inside a @MainActor method, Swift 6 isolates that closure to the main thread
and traps at run time (crash report v1.0.353). Every such provider goes
through Sidenotes/Rendering/RetainedImageProvider.swift, whose callback is
formed in a nonisolated function.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "Sidenotes"
HELPER = APP / "Rendering" / "RetainedImageProvider.swift"


def code(path):
    """Swift source without comment-only lines."""
    return "\n".join(line for line in path.read_text(encoding="utf-8").splitlines()
                     if not line.lstrip().startswith("//"))


class SystemCallbackGuardTests(unittest.TestCase):
    def test_release_callbacks_only_in_the_nonisolated_helper(self):
        offenders = [str(path.relative_to(ROOT)) for path in sorted(APP.rglob("*.swift"))
                     if path != HELPER and re.search(r"releaseData\s*:|CGDataProvider\s*\(\s*dataInfo\s*:",
                                                     code(path))]
        self.assertEqual(offenders, [],
                         "Passer par RetainedImageProvider.make : un rappel de libération "
                         "formé dans du code @MainActor plante hors du fil principal (RG-174).")

    def test_helper_forms_its_callback_outside_any_actor(self):
        source = code(HELPER)
        self.assertRegex(source, r"nonisolated static func make\(owner: AnyObject")
        self.assertEqual(source.count("releaseData:"), 1)
        self.assertNotRegex(source, r"@MainActor|@globalActor|\bactor\b")


if __name__ == "__main__":
    unittest.main()
