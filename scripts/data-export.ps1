<#
.SYNOPSIS
  Export the Donor 360 demo records from an org into data/demo as JSON (sObject tree format + a plan).
.DESCRIPTION
  The queries live in data/queries, one file per object, parents before children.
  Lookups between exported records (gift -> donor, member -> campaign) become references,
  so data-import can recreate the whole web of records in any org.
.EXAMPLE
  ./scripts/data-export.ps1 -TargetOrg donor360
#>
param([string]$TargetOrg = "donor360")
$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)

$queries = Get-ChildItem data/queries/*.soql | Sort-Object Name
$queryArgs = @()
foreach ($q in $queries) { $queryArgs += @("--query", $q.FullName) }

if (Test-Path data/demo) { Remove-Item data/demo -Recurse -Force }
Write-Host "> sf data export tree --plan --output-dir data/demo ($($queries.Count) queries)" -ForegroundColor Cyan
& sf data export tree @queryArgs --plan --output-dir data/demo --target-org $TargetOrg
if ($LASTEXITCODE -ne 0) { throw "Export failed (exit $LASTEXITCODE)" }

Write-Host "`nExported files:" -ForegroundColor Green
Get-ChildItem data/demo | Format-Table Name, Length
