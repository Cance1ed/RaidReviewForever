"""Exercise the actual workflow gate with no GitHub credentials or live writes."""
import os
from pathlib import Path
import subprocess
import unittest

import yaml


class ReleaseGateTest(unittest.TestCase):
    def test_dispatch_inputs(self):
        workflow = yaml.safe_load(Path(".github/workflows/release.yml").read_text())
        script = workflow["jobs"]["gate"]["steps"][0]["run"]
        env = dict(GITHUB_REPOSITORY="Cance1ed/RaidReviewForever", GITHUB_REF="refs/heads/main",
                   GITHUB_SHA="a" * 40, COMMIT="a" * 40, PUBLISH="false", VERSION="",
                   GITHUB_STEP_SUMMARY=os.devnull)
        cases = [
            ("development", {}, True),
            ("versioned", {"VERSION": "1.2.3", "PUBLISH": "true"}, True),
            ("fork", {"GITHUB_REPOSITORY": "example/fork"}, False),
            ("branch", {"GITHUB_REF": "refs/heads/other"}, False),
            ("wrong commit", {"COMMIT": "b" * 40}, False),
            ("short commit", {"GITHUB_SHA": "a", "COMMIT": "a"}, False),
            ("missing version", {"PUBLISH": "true"}, False),
            ("bad version", {"VERSION": "1.2.x"}, False),
        ]
        for name, changes, expected in cases:
            with self.subTest(name=name):
                result = subprocess.run(["/bin/bash", "-c", script], env={**env, **changes}, timeout=5)
                self.assertEqual(result.returncode == 0, expected)
