import json
import re
from collections import OrderedDict
from pathlib import Path


# fetch version: -> https://downloads.mongodb.org/full.json
# prefer use local version file
def update_all_version_from_api(root):
    import requests

    url = "https://downloads.mongodb.org/full.json"
    response = requests.get(url)
    data = response.json()
    if response.status_code != 200:
        print("Failed to fetch data from api")
        return

    with (root / "assets/mongo_versions.json").open("w", encoding="utf-8") as file:
        json.dump(data, file, indent=4)


def write_version_files(root):
    linux_version_set = OrderedDict()
    macos_version_set = OrderedDict()
    windows_version_set = OrderedDict()
    production = OrderedDict()
    with (root / "assets/mongo_versions.json").open(encoding="utf-8") as file:
        data = json.load(file)
        for item in data.get("versions", []):
            basic_version = item.get("version")

            if not isinstance(basic_version, str):
                continue

            # Development builds such as 8.1.3 can look like production releases.
            if item.get("production_release") is True and re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", basic_version):
                production[basic_version] = None

            for download in item.get("downloads", []):
                arch = download.get('arch')
                edition = download.get('edition')
                target = download.get('target')

                if arch is None or edition is None or target is None:
                    continue

                if target == "windows":
                    version = f"{target}-{arch}-{edition}-{basic_version}"
                    if edition == "base" or edition == "targeted":
                        version = f"{target}-{arch}-{basic_version}"
                    windows_version_set[version] = None
                elif target == "macos" or target == "osx-ssl" or target == "osx":
                    version = f"{target}-{arch}-{edition}-{basic_version}"
                    if edition == "base" or edition == "targeted":
                        version = f"{target}-{arch}-{basic_version}"
                    macos_version_set[version] = None
                else:
                    version = f"{arch}-{edition}-{target}-{basic_version}"
                    if edition == "base" or edition == "targeted":
                        version = f"{arch}-{target}-{basic_version}"
                    linux_version_set[version] = None

    if not production:
        raise ValueError("No MongoDB production releases found")
    for filename, versions in {
        "assets/linux_versions.txt": linux_version_set,
        "assets/darwin_versions.txt": macos_version_set,
        "assets/windows_versions.txt": windows_version_set,
        "lib/mongo_production_versions.txt": production,
    }.items():
        with (root / filename).open("w", encoding="utf-8") as file:
            file.writelines(version + "\n" for version in versions)


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    update_all_version_from_api(root)
    write_version_files(root)
