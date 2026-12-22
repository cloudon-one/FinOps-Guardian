#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python scripts/build-inventory.py
init_flags=()
if [[ -n "${TOFU_PROVIDER_MIRROR:-}" ]]; then
  init_flags+=("-plugin-dir=$TOFU_PROVIDER_MIRROR")
fi
for project in aws-finops gcp-finops; do
  (
    cd "$project"
    python -m pytest
    tofu fmt -check
    tofu fmt -check tests
    tofu init -input=false -backend=false -lockfile=readonly "${init_flags[@]}"
    tofu validate
    tofu test
  )
done
