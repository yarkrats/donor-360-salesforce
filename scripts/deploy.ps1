<#
.SYNOPSIS
  Deploy the Donor 360 app to an org, give yourself access, and optionally load demo data.
.EXAMPLE
  ./scripts/deploy.ps1                       # deploy to the default org
  ./scripts/deploy.ps1 -TargetOrg donor360 -Seed
#>
param(
    [string]$TargetOrg = "donor360",   # alias from: sf org login web --alias donor360
    [switch]$Seed                      # also run the seed scripts (Apex, dates relative to today)
)
$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)

function Invoke-Sf {
    Write-Host "`n> sf $($args -join ' ')" -ForegroundColor Cyan
    & sf @args
    if ($LASTEXITCODE -ne 0) { throw "sf $($args[0]) $($args[1]) $($args[2]) failed (exit $LASTEXITCODE)" }
}

# 0. Install Time Warp (open-source timeline-lwc, namespace bmpyrckt) if it isn't there yet.
#    The Contact page's Interactions tab uses its timeline component.
$TimeWarp = "04tIg0000004fiDIAQ"   # Time Warp v1.15
$twQuery = "SELECT Id FROM InstalledSubscriberPackage WHERE SubscriberPackage.NamespacePrefix = 'bmpyrckt'"
$twCount = (& sf data query --use-tooling-api --query $twQuery --target-org $TargetOrg --json | ConvertFrom-Json).result.totalSize
if ($twCount -gt 0) {
    Write-Host "`nTime Warp is already installed." -ForegroundColor Green
} else {
    Invoke-Sf package install --package $TimeWarp --wait 20 --no-prompt --security-type AllUsers --target-org $TargetOrg
}

# 1. Deploy all metadata in the manifest. Orgs that count as production (Developer
#    Edition included) require the Apex tests to pass with 75% coverage.
Invoke-Sf project deploy start --manifest manifest/package.xml --test-level RunLocalTests --wait 30 --target-org $TargetOrg

# 2. Assign the permission set, unless you already have it.
$me = (& sf org display --target-org $TargetOrg --json | ConvertFrom-Json).result.username
$query = "SELECT COUNT() FROM PermissionSetAssignment WHERE PermissionSet.Name = 'Donor_360' AND Assignee.Username = '$me'"
$assigned = (& sf data query --query $query --target-org $TargetOrg --json | ConvertFrom-Json).result.totalSize
if ($assigned -gt 0) {
    Write-Host "`nDonor_360 permission set is already assigned to $me." -ForegroundColor Green
} else {
    Invoke-Sf org assign permset --name Donor_360 --target-org $TargetOrg
}
# Time Warp's own permission set. Ignore the error if it's already assigned.
& sf org assign permset --name bmpyrckt__Timeline_User --target-org $TargetOrg 2>$null | Out-Null

# 3. Optional demo data.
if ($Seed) {
    Invoke-Sf apex run --file scripts/apex/seed-demo-data.apex --target-org $TargetOrg
    Invoke-Sf apex run --file scripts/apex/seed-panels-data.apex --target-org $TargetOrg
    Invoke-Sf apex run --file scripts/apex/seed-console-data.apex --target-org $TargetOrg
    Invoke-Sf apex run --file scripts/apex/seed-interactions-data.apex --target-org $TargetOrg
}

Write-Host "`nDone. Open the app with: sf org open --path lightning/app/c__Donor_360 --target-org $TargetOrg" -ForegroundColor Green
