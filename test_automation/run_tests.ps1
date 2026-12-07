# Runs all of FeedTech's automatic tests without any input and saves the results (see README.md).
#   powershell -ExecutionPolicy Bypass -File run_tests.ps1 [-Device ID] [-Tests all|unit|widget|integration] [-Out FOLDER] [-Package]
# The work is in run_tests.mjs, which run_tests.sh uses too, so both do exactly the same.
param(
    [string]$Device,
    [ValidateSet('all', 'unit', 'widget', 'integration')][string]$Tests = 'all',
    [string]$Out,
    [switch]$Package
)

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    Write-Host 'Node.js 20 or newer is needed and was not found: https://nodejs.org'
    exit 2
}
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$options = @('--tests', $Tests)
if ($Device) { $options += '--device', $Device }
if ($Out) { $options += '--out', $Out }
if ($Package) { $options += '--package' }
& node (Join-Path $PSScriptRoot 'run_tests.mjs') @options
exit $LASTEXITCODE
