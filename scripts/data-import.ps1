<#
.SYNOPSIS
  Import the Donor 360 demo records in data/demo into an org.
.DESCRIPTION
  Uses the plan file written by data-export, so parents are inserted before children
  and references are wired up. Use -Reset to delete existing demo records first,
  otherwise you'll get duplicates.
.EXAMPLE
  ./scripts/data-import.ps1 -TargetOrg donor360 -Reset
#>
param(
    [string]$TargetOrg = "donor360",
    [switch]$Reset   # delete existing demo records first (scripts/apex/delete-demo-data.apex)
)
$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)

$plan = Get-ChildItem data/demo/*plan.json | Select-Object -First 1
if (-not $plan) { throw "No plan file in data/demo. Run ./scripts/data-export.ps1 first." }

if ($Reset) {
    Write-Host "> sf apex run --file scripts/apex/delete-demo-data.apex" -ForegroundColor Cyan
    & sf apex run --file scripts/apex/delete-demo-data.apex --target-org $TargetOrg
    if ($LASTEXITCODE -ne 0) { throw "Reset failed (exit $LASTEXITCODE)" }
}

Write-Host "> sf data import tree --plan $($plan.Name)" -ForegroundColor Cyan
& sf data import tree --plan $plan.FullName --target-org $TargetOrg
if ($LASTEXITCODE -ne 0) { throw "Import failed (exit $LASTEXITCODE)" }
Write-Host "`nDone." -ForegroundColor Green
