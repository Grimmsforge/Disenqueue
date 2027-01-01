# validate.ps1 - Checks the source TOC and the finished package.
# Usage:
#   ./validate.ps1                     # build, then validate dist/Disenqueue-<version>.zip
#   ./validate.ps1 -SkipBuild          # validate the existing package in dist/
#   ./validate.ps1 -ZipPath some.zip   # validate a package built elsewhere, such as in CI

param(
    [switch]$SkipBuild,
    [string]$ZipPath
)

$ErrorActionPreference = "Stop"

$root = Split-Path $PSScriptRoot -Parent
$tocPath = Join-Path $root "Disenqueue.toc"

# Retail live, Retail PTR, Mists of Pandaria Classic
$expectedInterfaces = @("120107", "120200", "50504")

function Assert-Condition {
    param(
        [bool]$Condition,
        [string]$Message
    )

    if (-not $Condition) {
        throw "Validation failed: $Message"
    }
}

function Get-TocEntries {
    param([string]$Content)

    return @(
        $Content -split "`r?`n" |
            ForEach-Object { $_.Trim() } |
            Where-Object { $_ -and -not $_.StartsWith("#") }
    )
}

function Assert-Interfaces {
    param([string]$Content, [string]$Name)

    Assert-Condition ($Content -match "(?m)^## Interface:\s*([\d, ]+)") "$Name has no interface version."
    $found = @($Matches[1] -split "," | ForEach-Object { $_.Trim() })
    Assert-Condition (($found -join ",") -eq ($expectedInterfaces -join ",")) "$Name lists interface $($found -join ', '), expected $($expectedInterfaces -join ', ')."
}

# --- Source ---
$tocContent = [System.IO.File]::ReadAllText($tocPath)
Assert-Condition ($tocContent -match "## Version:\s*(\d+\.\d+\.\d+)") "Disenqueue.toc has no semantic version."
$version = $Matches[1]
Assert-Interfaces $tocContent "Disenqueue.toc"

$tocEntries = Get-TocEntries $tocContent
foreach ($entry in $tocEntries) {
    Assert-Condition (Test-Path (Join-Path $root $entry)) "TOC entry '$entry' is missing from the source tree."
}
foreach ($folder in @("adapters", "core", "lib", "locales", "ui")) {
    foreach ($file in Get-ChildItem (Join-Path $root $folder) -Filter *.lua) {
        Assert-Condition ($tocEntries -contains "$folder/$($file.Name)") "$folder/$($file.Name) is not listed in the TOC, so the game would not load it."
    }
}

# --- Package ---
if (-not $ZipPath) {
    if (-not $SkipBuild) {
        & (Join-Path $PSScriptRoot "build.ps1")
    }
    $ZipPath = Join-Path (Join-Path $root "dist") "Disenqueue-$version.zip"
}
Assert-Condition (Test-Path $ZipPath) "Missing package '$ZipPath'."

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$archive = [System.IO.Compression.ZipFile]::OpenRead((Resolve-Path $ZipPath).Path)
try {
    $entries = @{}
    foreach ($entry in $archive.Entries) {
        Assert-Condition (-not $entry.FullName.Contains("\")) "'$($entry.FullName)' uses backslashes, which breaks unpacking outside Windows."
        Assert-Condition ($entry.FullName.StartsWith("Disenqueue/")) "'$($entry.FullName)' is outside the Disenqueue folder."
        Assert-Condition ($entry.FullName -notmatch "^Disenqueue/(docs|scripts|tests|dist|\.)") "Development file '$($entry.FullName)' was packaged."
        $entries[$entry.FullName] = $entry
    }

    function Read-Entry([string]$Name) {
        Assert-Condition $entries.ContainsKey("Disenqueue/$Name") "The package is missing '$Name'."
        $reader = New-Object System.IO.StreamReader($entries["Disenqueue/$Name"].Open())
        try { return $reader.ReadToEnd().Replace("`r`n", "`n") } finally { $reader.Dispose() }
    }

    $packagedToc = Read-Entry "Disenqueue.toc"
    Assert-Interfaces $packagedToc "The packaged TOC"
    Assert-Condition (((Get-TocEntries $packagedToc) -join "|") -eq ($tocEntries -join "|")) "The packaged TOC lists different files."
    foreach ($entry in $tocEntries) {
        $source = [System.IO.File]::ReadAllText((Join-Path $root $entry)).Replace("`r`n", "`n")
        Assert-Condition ((Read-Entry $entry) -ceq $source) "'$entry' in the package differs from the source."
    }
    foreach ($folder in @("Fonts", "icons", "logos")) {
        foreach ($file in Get-ChildItem (Join-Path $root $folder) -File | Where-Object { $_.Extension -in @(".ttf", ".tga", ".txt") }) {
            Assert-Condition $entries.ContainsKey("Disenqueue/$folder/$($file.Name)") "The package is missing '$folder/$($file.Name)'."
        }
    }
    foreach ($name in @("LICENSE", "NOTICE")) {
        Assert-Condition $entries.ContainsKey("Disenqueue/$name") "The package is missing '$name'."
    }
} finally {
    $archive.Dispose()
}

Write-Host "Validation passed for Disenqueue v$version (interface $($expectedInterfaces -join ', '))." -ForegroundColor Cyan
