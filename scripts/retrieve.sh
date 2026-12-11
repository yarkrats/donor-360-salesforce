#!/usr/bin/env bash
# Pull the Donor 360 metadata down from an org (for example after someone changed the page in App Builder).
#   ./scripts/retrieve.sh                                   # everything in the manifest
#   ./scripts/retrieve.sh donor360 FlexiPage:Donor_360_Contact   # just one component
set -euo pipefail
cd "$(dirname "$0")/.."
ORG="${1:-donor360}"
METADATA="${2:-}"

if [ -n "$METADATA" ]; then
  echo "> sf project retrieve start --metadata $METADATA"
  sf project retrieve start --metadata "$METADATA" --target-org "$ORG"
else
  echo "> sf project retrieve start --manifest manifest/package.xml"
  sf project retrieve start --manifest manifest/package.xml --target-org "$ORG"
fi

echo; echo "What changed compared with Git:"
git status --short force-app
