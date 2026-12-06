"""Extract the offline component gallery attached by the catalog XCTest."""
import argparse
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile


def export(result, output, test_id):
    if output.exists() or output.is_symlink():
        raise ValueError(f"Choose a new output directory: {output}")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as temporary:
        workspace = Path(temporary)
        attachments = workspace / "attachments"
        command = ["xcrun", "xcresulttool", "export", "attachments", "--path", str(result),
                   "--output-path", str(attachments), "--filter", "ComponentCatalog*.zip"]
        if test_id:
            command.extend(["--test-id", test_id])
        subprocess.run(command, check=True)
        archives = list(attachments.glob("*.zip"))
        if len(archives) != 1:
            raise ValueError(f"Expected one ComponentCatalog attachment, found {len(archives)}. "
                             "Check the test result or select a single export with --test-id.")
        unpacked = workspace / "unpacked"
        with zipfile.ZipFile(archives[0]) as archive:
            archive.extractall(unpacked)
        manifests = list(unpacked.rglob("catalog.json"))
        if len(manifests) != 1:
            raise ValueError("Expected a single catalog.json in the gallery attachment.")
        gallery = manifests[0].parent
        entries = json.loads(manifests[0].read_text())["entries"]
        if not entries or not (gallery / "index.html").is_file():
            raise ValueError("The attachment needs an HTML gallery and at least one catalog entry.")
        for entry in entries:
            image = (gallery / entry["image"]).resolve()
            if gallery.resolve() not in image.parents or not image.is_file():
                raise ValueError(f"Missing catalog image: {entry['image']}")
        gallery.rename(output)
    print(f"{len(entries)} captures: {output / 'index.html'}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("result", type=Path, help="Xcode result bundle from the capture test")
    parser.add_argument("output", type=Path, help="new directory for the extracted gallery")
    parser.add_argument("--test-id", help="test identifier if the result contains multiple exports")
    arguments = parser.parse_args()
    try:
        export(arguments.result, arguments.output, arguments.test_id)
    except (OSError, ValueError, KeyError, zipfile.BadZipFile, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
