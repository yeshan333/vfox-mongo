import unittest

from assets.get_all_mongosh_versions import extract_checksums, extract_stable_versions


class MongoshReleasesTest(unittest.TestCase):
    def test_only_exact_stable_release_assets_contribute_checksums(self):
        name = "mongosh-2.8.3-linux-x64.tgz"
        sha256 = "AB" * 32
        digest = "sha256:" + sha256

        def asset(filename, value, state="uploaded"):
            return {"name": filename, "digest": value, "state": state}

        releases = [
            {
                "tag_name": "v2.8.3",
                "assets": [
                    asset(name, digest),
                    asset("mongosh-2.8.2-linux-x64.tgz", digest),
                    asset("mongosh-2.8.3-linux-x64-openssl3.tgz", digest),
                    asset("mongosh-2.8.3-darwin-x64.zip", digest[:-1]),
                    asset("mongosh-2.8.3-win32-x64.zip", sha256),
                    asset("mongosh-2.8.3-linux-arm64.tgz", digest, "starter"),
                ],
            },
            {
                "tag_name": "v2.8.2",
                "assets": [asset("mongosh-2.8.2-linux-x64.tgz", None)],
            },
            {"tag_name": "v2.10.0", "prerelease": True},
            {"tag_name": "v2.11.0", "draft": True},
        ]
        self.assertEqual(extract_stable_versions(releases), ["2.8.3", "2.8.2"])
        old = "mongosh-2.8.2-linux-x64.tgz"
        self.assertEqual(
            extract_checksums(releases, "cd" * 32 + "  " + old + "\n"),
            {old: "cd" * 32, name: sha256.lower()},
        )
        with self.assertRaisesRegex(ValueError, "Conflicting SHA256"):
            extract_checksums(releases, "ee" * 32 + "  " + name + "\n")
