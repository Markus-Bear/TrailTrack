#!/usr/bin/env bash
# Install a release build on one connected iPhone for outdoor testing.
set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <HTTPS API base URL> <iPhone device ID>" >&2
    exit 1
fi
base="${1%/}"
device="$2"
label='[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?'
if [[ ! "$base" =~ ^https://$label(\.$label)+$ ]]; then
    echo "Use an HTTPS hostname without a path, e.g. https://example.herokuapp.com" >&2
    exit 1
fi

export BYPASS_PERMISSION_LOCATION_ALWAYS=1
cd "$(dirname "$0")/../mobile"
if ! flutter devices --machine | jq -e --arg id "$device" '
    any(.[]; .id == $id and .targetPlatform == "ios"
        and .isSupported == true and .emulator == false)
' >/dev/null; then
    echo "Connect and unlock the phone. Use its full ID from flutter devices." >&2
    exit 1
fi

exec flutter run --release --no-resident -d "$device" --dart-define=API_BASE_URL="$base"
