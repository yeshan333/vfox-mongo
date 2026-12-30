import os
import re
from pathlib import Path

ARCHIVES = (
    "darwin-arm64.zip",
    "darwin-x64.zip",
    "linux-arm64.tgz",
    "linux-ppc64le.tgz",
    "linux-s390x.tgz",
    "linux-x64.tgz",
    "win32-x64.zip",
)


def fetch_all_releases():
    """Paginate GitHub releases API for mongodb-js/mongosh."""
    import requests

    headers = {"Accept": "application/vnd.github+json"}
    token = os.environ.get("GITHUB_TOKEN")
    if token:
        headers["Authorization"] = f"Bearer {token}"

    releases = []
    for page in range(1, 21):
        url = f"https://api.github.com/repos/mongodb-js/mongosh/releases?per_page=100&page={page}"
        resp = requests.get(url, headers=headers, timeout=60)
        resp.raise_for_status()
        data = resp.json()
        if not isinstance(data, list):
            raise TypeError(f"Expected a GitHub release list on page {page}")
        if not data:
            return releases
        releases.extend(data)
    raise ValueError("Exceeded the GitHub release page limit")


def stable_version(release):
    if release.get("prerelease") or release.get("draft"):
        return None
    match = re.fullmatch(r"v?([0-9]+\.[0-9]+\.[0-9]+)", release.get("tag_name", ""))
    return match[1] if match else None


def extract_stable_versions(releases):
    """Filter to stable releases and return sorted semver list (newest first)."""
    versions = {v for release in releases if (v := stable_version(release))}
    return sorted(versions, key=lambda v: tuple(map(int, v.split("."))), reverse=True)


def extract_checksums(releases, pinned):
    """Add exact release assets without replacing or dropping a previous pin."""
    checksums = {name: digest for digest, name in map(str.split, pinned.splitlines())}
    for release in releases:
        version = stable_version(release)
        if not version or release["tag_name"] != f"v{version}":
            continue
        names = {f"mongosh-{version}-{suffix}" for suffix in ARCHIVES}
        for asset in release.get("assets", []):
            name = asset.get("name")
            if name not in names or asset.get("state") != "uploaded":
                continue
            digest = re.fullmatch(
                r"sha256:([0-9a-fA-F]{64})", asset.get("digest") or ""
            )
            if not digest:
                continue
            sha256 = digest[1].lower()
            if checksums.setdefault(name, sha256) != sha256:
                raise ValueError(f"Conflicting SHA256 values for {name}")
    return checksums


if __name__ == "__main__":
    releases = fetch_all_releases()
    versions = extract_stable_versions(releases)
    root = Path(__file__).resolve().parents[1]
    pins = root / "lib/mongosh_checksums.txt"
    checksums = extract_checksums(releases, pins.read_text())
    if not versions or not checksums:
        raise ValueError("No stable mongosh versions or SHA256 digests found")
    print(f"Found {len(versions)} stable mongosh versions")

    with (root / "assets/mongosh_versions.txt").open("w") as f:
        f.writelines(v + "\n" for v in versions)

    with pins.open("w") as f:
        f.writelines(
            f"{digest}  {name}\n" for name, digest in sorted(checksums.items())
        )

    print(
        f"Latest: {versions[0]}, oldest: {versions[-1]}, SHA256 digests: {len(checksums)}"
    )
