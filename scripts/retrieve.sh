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

# The org returns Apex and LWC files with CRLF and no final newline. Put back any file
# whose only difference is line endings or trailing whitespace, so git shows real changes only.
for f in $(git diff --name-only -- force-app); do
  if [ "$(git show "HEAD:$f" | tr -d '\r' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}')" = "$(tr -d '\r' < "$f" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}')" ]; then
    git checkout -- "$f"
  fi
done

echo; echo "What changed compared with Git:"
git status --short force-app
