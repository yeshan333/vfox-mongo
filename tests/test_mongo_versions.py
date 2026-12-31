import json
import tempfile
import unittest
from pathlib import Path

from assets.get_all_mongo_versions import write_version_files


class MongoReleasesTest(unittest.TestCase):
    def test_only_confirmed_production_versions_can_be_latest(self):
        versions = [
            {"version": "8.1.3", "production_release": False},
            {"version": "8.1.2"},
            {"version": "8.1.1", "production_release": "false"},
            {"version": "8.0.13-rc1", "production_release": True},
            {"version": "8.0.12", "production_release": True},
        ]
        for item in versions:
            item["downloads"] = [{"arch": "arm64", "target": "macos", "edition": "base"}]

        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "assets").mkdir()
            (root / "lib").mkdir()
            (root / "assets/mongo_versions.json").write_text(json.dumps({"versions": versions}))
            write_version_files(root)

            production = (root / "lib/mongo_production_versions.txt").read_text().splitlines()
            self.assertEqual(production, ["8.0.12"])
            builds = (root / "assets/darwin_versions.txt").read_text().splitlines()
            self.assertIn("macos-arm64-8.1.3", builds)
            self.assertIn("macos-arm64-8.0.13-rc1", builds)
