#!/usr/bin/env bash
# Verified Linux x86_64 build used by CI and cloud onboarding.
set -euo pipefail
version=$(cat .opentofu-version)
target=${1:?Pass the destination bin directory}
mkdir -p "$target"
file=$(mktemp)
trap 'rm -f "$file"' EXIT
curl -fsSL --retry 3 "https://github.com/opentofu/opentofu/releases/download/v$version/tofu_${version}_linux_amd64.zip" -o "$file"
echo "8b3aaaedb04ee0744419d9af85b19f86f7c2e9573c1624bb6cadd3d7ed4634db  $file" | sha256sum -c -
unzip -qo "$file" tofu -d "$target"
"$target/tofu" version
