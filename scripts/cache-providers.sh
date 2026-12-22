#!/usr/bin/env bash
# Optional verified OpenTofu release mirror for restricted Linux x86_64 builders.
set -euo pipefail
root=${1:?Supply an absolute mirror directory}
[[ "$root" = /* ]]
while read -r provider version sha; do
  dir="$root/registry.opentofu.org/hashicorp/$provider"
  mkdir -p "$dir"
  archive="terraform-provider-${provider}_${version}_linux_amd64.zip"
  if [[ ! -f "$dir/$archive" ]]; then
    tmp=$(mktemp "$dir/.download.XXXXXX")
    curl -fsSL --retry 3 "https://github.com/opentofu/terraform-provider-$provider/releases/download/v$version/$archive" -o "$tmp"
    echo "$sha  $tmp" | sha256sum -c -
    mv "$tmp" "$dir/$archive"
  fi
  echo "$sha  $dir/$archive" | sha256sum -c -
done <<'RELEASES'
aws 6.75.0 165a8e11567121976a305d34aad552e5ee0a1f971b74f005e0afd0492b0062be
google 5.45.2 9453db86d14611cab26dba30daf56d1cfef929918207e9e3e78b58299fc8c4fe
archive 2.8.1 167dcb2f3dfef941d300e4899c6b1852592e98cd5e20782289369bf0c81512f0
RELEASES
