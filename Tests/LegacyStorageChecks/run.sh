#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
d=$(mktemp -d /tmp/atoz-legacy-storage-checks.XXXXXX)
trap 'rm -rf "$d"' EXIT
xcrun clang -Wall -Wextra -Werror -fobjc-arc -fblocks -framework Foundation \
    -I 'Alphabetical List Utility' Tests/LegacyStorageChecks/main.m -o "$d/check-storage"
"$d/check-storage"
