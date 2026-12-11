<#
.SYNOPSIS
  Pull the Donor 360 metadata down from an org (for example after someone changed the page in App Builder).
.EXAMPLE
  ./scripts/retrieve.ps1
  ./scripts/retrieve.ps1 -TargetOrg donor360 -Metadata "FlexiPage:Donor_360_Contact"
#>
param(
    [string]$TargetOrg = "donor360",
    [string]$Metadata = ""   # optional: retrieve just one thing, e.g. "FlexiPage:Donor_360_Contact"
)
$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)

if ($Metadata) {
    Write-Host "> sf project retrieve start --metadata $Metadata" -ForegroundColor Cyan
    & sf project retrieve start --metadata $Metadata --target-org $TargetOrg
} else {
    Write-Host "> sf project retrieve start --manifest manifest/package.xml" -ForegroundColor Cyan
    & sf project retrieve start --manifest manifest/package.xml --target-org $TargetOrg
}
if ($LASTEXITCODE -ne 0) { throw "Retrieve failed (exit $LASTEXITCODE)" }

Write-Host "`nWhat changed compared with Git:" -ForegroundColor Green
& git status --short force-app
