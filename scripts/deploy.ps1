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

# 1. Deploy all metadata in the manifest. Orgs that count as production (Developer
#    Edition included) require the Apex tests to pass with 75% coverage.
Invoke-Sf project deploy start --manifest manifest/package.xml --test-level RunLocalTests --wait 30 --target-org $TargetOrg

# 2. Assign the permission set. A second run says it's already assigned; that's fine.
Write-Host "`n> sf org assign permset --name Donor_360" -ForegroundColor Cyan
& sf org assign permset --name Donor_360 --target-org $TargetOrg
if ($LASTEXITCODE -ne 0) { Write-Host "(Already assigned, or see the message above.)" -ForegroundColor Yellow }

# 3. Optional demo data.
if ($Seed) {
    Invoke-Sf apex run --file scripts/apex/seed-demo-data.apex --target-org $TargetOrg
    Invoke-Sf apex run --file scripts/apex/seed-panels-data.apex --target-org $TargetOrg
}

Write-Host "`nDone. Open the app with: sf org open --path lightning/app/c__Donor_360 --target-org $TargetOrg" -ForegroundColor Green
