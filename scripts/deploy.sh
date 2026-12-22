#!/usr/bin/env bash
# Deploy the Donor 360 app to an org, give yourself access, and optionally load demo data.
#   ./scripts/deploy.sh                 # deploy to the org with alias donor360
#   ./scripts/deploy.sh myorg --seed    # deploy to "myorg" and load demo data
set -euo pipefail
cd "$(dirname "$0")/.."
ORG="${1:-donor360}"
SEED="${2:-}"

run() { echo; echo "> sf $*"; sf "$@"; }

# 0. Install Time Warp (open-source timeline-lwc, namespace bmpyrckt) if it isn't there yet.
#    The Contact page's Interactions tab uses its timeline component.
TIME_WARP=04tIg0000004fiDIAQ   # Time Warp v1.15
TW=$(sf data query --use-tooling-api --target-org "$ORG" --json \
  --query "SELECT Id FROM InstalledSubscriberPackage WHERE SubscriberPackage.NamespacePrefix = 'bmpyrckt'" \
  | node -e "let s='';process.stdin.on('data',d=>s+=d).on('end',()=>console.log(JSON.parse(s).result.totalSize))")
if [ "$TW" -gt 0 ]; then
  echo; echo "Time Warp is already installed."
else
  run package install --package "$TIME_WARP" --wait 20 --no-prompt --security-type AllUsers --target-org "$ORG"
fi

# 1. Deploy all metadata in the manifest (Developer Edition requires Apex tests to pass).
run project deploy start --manifest manifest/package.xml --test-level RunLocalTests --wait 30 --target-org "$ORG"

# 2. Assign the permission set, unless you already have it.
ME=$(sf org display --target-org "$ORG" --json | node -e "let s='';process.stdin.on('data',d=>s+=d).on('end',()=>console.log(JSON.parse(s).result.username))")
COUNT=$(sf data query --target-org "$ORG" --json \
  --query "SELECT COUNT() FROM PermissionSetAssignment WHERE PermissionSet.Name = 'Donor_360' AND Assignee.Username = '$ME'" \
  | node -e "let s='';process.stdin.on('data',d=>s+=d).on('end',()=>console.log(JSON.parse(s).result.totalSize))")
if [ "$COUNT" -gt 0 ]; then
  echo; echo "Donor_360 permission set is already assigned to $ME."
else
  run org assign permset --name Donor_360 --target-org "$ORG"
fi
# Time Warp's own permission set. Ignore the error if it's already assigned.
sf org assign permset --name bmpyrckt__Timeline_User --target-org "$ORG" >/dev/null 2>&1 || true

# 3. Optional demo data.
if [ "$SEED" = "--seed" ]; then
  run apex run --file scripts/apex/seed-demo-data.apex --target-org "$ORG"
  run apex run --file scripts/apex/seed-panels-data.apex --target-org "$ORG"
  run apex run --file scripts/apex/seed-console-data.apex --target-org "$ORG"
  run apex run --file scripts/apex/seed-interactions-data.apex --target-org "$ORG"
fi

echo; echo "Done. Open the app with: sf org open --path lightning/app/c__Donor_360 --target-org $ORG"
