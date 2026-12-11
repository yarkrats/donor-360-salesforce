#!/usr/bin/env bash
# Import the Donor 360 demo records in data/demo into an org.
#   ./scripts/data-import.sh donor360            # import
#   ./scripts/data-import.sh donor360 --reset    # delete existing demo records first (avoids duplicates)
set -euo pipefail
cd "$(dirname "$0")/.."
ORG="${1:-donor360}"
RESET="${2:-}"

PLAN=$(ls data/demo/*plan.json 2>/dev/null | head -1 || true)
[ -n "$PLAN" ] || { echo "No plan file in data/demo. Run ./scripts/data-export.sh first."; exit 1; }

if [ "$RESET" = "--reset" ]; then
  echo "> sf apex run --file scripts/apex/delete-demo-data.apex"
  sf apex run --file scripts/apex/delete-demo-data.apex --target-org "$ORG"
fi

echo "> sf data import tree --plan $PLAN"
sf data import tree --plan "$PLAN" --target-org "$ORG"
echo; echo "Done."
