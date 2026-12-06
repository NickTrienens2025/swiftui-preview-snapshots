#!/bin/bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
    echo "Usage: bash scripts/capture-catalog.sh SIMULATOR_UDID [OUTPUT_DIRECTORY]" >&2
    echo "List installed devices with: xcrun simctl list devices available" >&2
    exit 1
fi

script_directory="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repository_directory="$(cd -- "$script_directory/.." && pwd)"
simulator_id="$1"
output_directory="${2:-$repository_directory/ComponentCatalog}"

xcodebuild test \
    -project "$repository_directory/Examples/PreviewSnapshotsTestApp.xcodeproj" \
    -scheme PreviewSnapshotsTestApp \
    -destination "platform=iOS Simulator,id=$simulator_id" \
    -parallel-testing-enabled NO \
    -derivedDataPath "$repository_directory/.build/CatalogDerivedData" \
    -only-testing:PreviewSnapshotsTestAppTests/PreviewSnapshotsTestAppTests/test_exportComponentCatalog \
    CODE_SIGNING_ALLOWED=NO

# Xcode may shut down a simulator it booted for testing; container lookup needs it booted.
xcrun simctl bootstatus "$simulator_id" -b
app_container="$(xcrun simctl get_app_container "$simulator_id" com.doordash.PreviewSnapshotsTestApp data)"
catalog_directory="$app_container/Documents/ComponentCatalog"
if [[ ! -f "$catalog_directory/catalog.json" ]]; then
    echo "The capture test completed without producing catalog.json." >&2
    exit 1
fi
mkdir -p -- "$output_directory"
ditto "$catalog_directory" "$output_directory"
swift run --package-path "$repository_directory" preview-catalog "$output_directory"
echo "Exported component images and manifest to: $output_directory"
