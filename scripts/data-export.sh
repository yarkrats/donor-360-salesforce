#!/usr/bin/env bash
# Export the Donor 360 demo records from an org into data/demo as JSON (sObject tree format + a plan).
# The queries live in data/queries, one file per object, parents before children.
#   ./scripts/data-export.sh donor360
set -euo pipefail
cd "$(dirname "$0")/.."
ORG="${1:-donor360}"

args=()
for q in $(ls data/queries/*.soql | sort); do args+=(--query "$q"); done

rm -rf data/demo
echo "> sf data export tree --plan --output-dir data/demo (${#args[@]} args)"
sf data export tree "${args[@]}" --plan --output-dir data/demo --target-org "$ORG"

echo; echo "Exported files:"; ls -l data/demo
