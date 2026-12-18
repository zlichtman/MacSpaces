#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
check_dir=$(mktemp -d)
trap 'rm -rf "$check_dir"' EXIT
swiftc -parse-as-library Sources/Core/Features/*.swift Sources/Core/Media/PlaybackCapability.swift Tests/CoreChecks.swift -o "$check_dir/check-core"
"$check_dir/check-core"
