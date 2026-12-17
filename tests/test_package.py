"""All files in these tests live in an isolated temporary directory."""
import hashlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from zipfile import ZipFile

from tools.package import NAME, TOC, build, validated


class PackageTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.addon = self.root / NAME
        self.addon.mkdir()
        self.version = "1.2.3"
        (self.addon / TOC).write_text("## Interface: 16001\n## Version: 1.2.3\nCore.lua\n")
        (self.addon / "Core.lua").write_text("local example = true\n")
        (self.root / "outside.log").write_text("synthetic data")
        self.record = self.root / "release.json"

    def test_reproducible_package_and_verified_bytes(self):
        first = build(self.root, self.version)
        self.assertEqual(first, build(self.root, self.version))
        with ZipFile(io.BytesIO(first)) as archive:
            self.assertEqual(archive.namelist(), [NAME + "/Core.lua", NAME + "/" + TOC])
        digest = hashlib.sha256(first).hexdigest()
        self.record.write_text(json.dumps(dict(region="CN", version=self.version,
                                              track="forever-live", interface=16001, build="1.60.1.12345", client_verified=True, sha256=digest)))
        self.assertEqual(validated(self.root, self.version), (first, digest))
        (self.addon / "Core.lua").write_text("local example = false\n")
        with self.assertRaisesRegex(ValueError, "differs"):
            validated(self.root, self.version)

    def test_client_check_is_required(self):
        with self.assertRaises(FileNotFoundError):
            validated(self.root, self.version)
        self.record.write_text(json.dumps(dict(region="CN", version=self.version, client_verified=False)))
        with self.assertRaisesRegex(ValueError, "validation"):
            validated(self.root, self.version)

    def test_reject_different_client_or_track(self):
        digest = hashlib.sha256(build(self.root, self.version)).hexdigest()
        record = dict(region="CN", track="forever-live", build="1.60.1.12345", interface=16001,
                      version=self.version, client_verified=True, sha256=digest)
        for changed in ({"track": "ptr"}, {"track": "classic"}, {"region": "US"},
                        {"build": "1.15.7.12345"}, {"interface": 16002},
                        {"build": "1.60.2.12345", "interface": 16002}):
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                self.record.write_text(json.dumps({**record, **changed}))
                validated(self.root, self.version)

    def test_reject_wrong_or_unsafe_version(self):
        for version in ("2.0.0", "v1.2.3", "../test", "1.2.3\n"):
            with self.subTest(version=version), self.assertRaises(ValueError):
                build(self.root, version)

    def test_reject_symlink(self):
        (self.addon / "Linked.lua").symlink_to(self.root / "outside.log")
        with self.assertRaisesRegex(ValueError, "regular"):
            build(self.root, self.version)

    def test_reject_unlisted_files(self):
        for name in (".env", "Combat.log", "Spare.lua"):
            with self.subTest(name=name):
                path = self.addon / name
                path.write_text("synthetic data")
                with self.assertRaises(ValueError):
                    build(self.root, self.version)
                path.unlink()

    def test_reject_unsafe_or_duplicate_module(self):
        for name in ("../outside.log", "Core.lua\nCore.lua", "Missing.lua", ""):
            (self.addon / TOC).write_text("## Version: 1.2.3\n" + name + "\n")
            with self.subTest(name=name), self.assertRaises(ValueError):
                build(self.root, self.version)
