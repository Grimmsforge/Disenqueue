# test.ps1 - Runs the test suite, and luacheck when it is installed.
# Usage:
#   ./test.ps1                 # everything
#   ./test.ps1 combat          # only tests whose name contains "combat"
#
# The suite needs Lua 5.1 on the PATH, or Python with the lupa package (pip install lupa).

param([string]$Filter = "")

$ErrorActionPreference = "Stop"
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    $lua = @("lua5.1", "lua51", "luajit", "lua") | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue } | Select-Object -First 1
    if ($lua) {
        & $lua tests/run.lua $Filter
    } elseif (Get-Command python -ErrorAction SilentlyContinue) {
        & python tests/run_lupa.py $Filter
    } else {
        throw "Install Lua 5.1, or Python and then 'pip install lupa'."
    }
    $failed = $LASTEXITCODE -ne 0

    if (Get-Command luacheck -ErrorAction SilentlyContinue) {
        & luacheck .
        $failed = $failed -or $LASTEXITCODE -ne 0
    } else {
        Write-Host "luacheck is not installed, so linting was skipped. CI runs it." -ForegroundColor Yellow
    }
    if ($failed) { exit 1 }
} finally {
    Pop-Location
}
