# Build VidSink for Windows. Run this on Windows, in PowerShell.
#   .\build.ps1          builds the installer and the portable exe
#   .\build.ps1 -Run     starts the app after the checks

param([switch]$Run)

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

Write-Host '1/4  Packages'
if (Test-Path node_modules\electron\dist\electron.exe) {
  Write-Host '     already installed'
} else {
  npm install --no-audit --no-fund
  node node_modules\electron\install.js
}

Write-Host '2/4  Icons'
node scripts\make-icons.js

Write-Host '3/4  Logic tests'
npm test
if ($LASTEXITCODE -ne 0) { throw 'The logic tests failed' }

Write-Host '4/4  Installer'
npm run dist
if ($LASTEXITCODE -ne 0) { throw 'The package step failed' }

Write-Host ''
Write-Host "Done. Look in $PSScriptRoot\dist"
Get-ChildItem dist -Filter *.exe -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "  $($_.Name)" }

if ($Run) { npm start }
