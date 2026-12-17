"""Exercise the repository's real client files in memory without publishing."""
import io
from pathlib import Path
import re
import unittest
from zipfile import ZipFile

from tools.package import build, NAME, TOC


class SourcePackageTest(unittest.TestCase):
    def test_source_archive(self):
        root = Path(__file__).resolve().parents[1]
        manifest = (root / NAME / TOC).read_text(encoding="utf-8-sig")
        version, = re.findall(r"^## Version: (\S+)$", manifest, re.MULTILINE)
        self.assertIn("## SavedVariablesPerCharacter: RaidReviewForeverDB", manifest.splitlines())
        self.assertNotIn("## SavedVariables:", manifest)
        first = build(root, version)
        self.assertEqual(build(root, version), first)
        with ZipFile(io.BytesIO(first)) as archive:
            self.assertEqual(set(archive.namelist()),
                             {NAME + "/" + item for item in [TOC, "Review.lua", "Playback.lua", "View.lua", "Main.lua"]})
            for path in archive.namelist():
                self.assertEqual(archive.read(path), (root / path).read_bytes())
