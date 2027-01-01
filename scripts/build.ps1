# build.ps1 - Builds dist/Disenqueue-<version>.zip, one package for every supported client.
# Releases are built and uploaded by GitHub Actions; use this for local testing.
# Usage:
#   ./build.ps1                # build only
#   ./build.ps1 -Bump patch    # 1.0.0 -> 1.0.1, then build
#   ./build.ps1 -Bump minor    # 1.0.0 -> 1.1.0, then build
#   ./build.ps1 -Bump major    # 1.0.0 -> 2.0.0, then build

param(
    [ValidateSet("major", "minor", "patch")]
    [string]$Bump
)

$ErrorActionPreference = "Stop"

$root = Split-Path $PSScriptRoot -Parent
$tocFile = Join-Path $root "Disenqueue.toc"
$coreFile = Join-Path (Join-Path $root "core") "Core.lua"
$distDir = Join-Path $root "dist"

# Windows PowerShell reads and writes files as ANSI by default, which garbles UTF-8 text.
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Utf8([string]$Path) { return [System.IO.File]::ReadAllText($Path, $utf8) }
function Write-Utf8([string]$Path, [string]$Text) { [System.IO.File]::WriteAllText($Path, $Text, $utf8) }

$tocContent = Read-Utf8 $tocFile
if ($tocContent -notmatch '## Version:\s*(\d+)\.(\d+)\.(\d+)') {
    throw "Could not parse version from Disenqueue.toc"
}
$major = [int]$Matches[1]
$minor = [int]$Matches[2]
$patch = [int]$Matches[3]
$version = "$major.$minor.$patch"

# --- Version bump ---
if ($Bump) {
    $old = $version
    switch ($Bump) {
        "major" { $major++; $minor = 0; $patch = 0 }
        "minor" { $minor++; $patch = 0 }
        "patch" { $patch++ }
    }
    $version = "$major.$minor.$patch"

    $oldCoreLine = "ns.ADDON_VERSION = `"$old`""
    $coreContent = Read-Utf8 $coreFile
    if (-not $coreContent.Contains($oldCoreLine)) {
        throw "core/Core.lua does not contain '$oldCoreLine'"
    }
    Write-Utf8 $coreFile $coreContent.Replace($oldCoreLine, "ns.ADDON_VERSION = `"$version`"")
    $tocContent = $tocContent -replace "## Version:\s*$([regex]::Escape($old))", "## Version: $version"
    Write-Utf8 $tocFile $tocContent

    Write-Host "Version bumped: $old -> $version" -ForegroundColor Cyan
}

# --- Collect files ---
# Code comes from the TOC, so a file the game would not load is never packaged. Keep the
# rest in step with the ignore list in .pkgmeta.
$files = @("Disenqueue.toc", "Bindings.xml", "CHANGELOG.md", "LICENSE", "NOTICE")
$files += $tocContent -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith("#") }
foreach ($folder in @("Fonts", "icons", "logos")) {
    $files += Get-ChildItem (Join-Path $root $folder) -File |
        Where-Object { $_.Extension -notin @(".png", ".svg", ".psd") } |
        ForEach-Object { "$folder/$($_.Name)" }
}

# --- Build ---
if (Test-Path $distDir) {
    Remove-Item $distDir -Recurse -Force
}
New-Item -ItemType Directory -Path $distDir -Force | Out-Null

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$zipPath = Join-Path $distDir "Disenqueue-$version.zip"
$zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($file in $files) {
        # Entry names must use forward slashes, which ZipFile.CreateFromDirectory does not
        # do on Windows PowerShell.
        $source = Join-Path $root $file
        $name = "Disenqueue/" + $file.Replace("\", "/")
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, $source, $name, [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
    }
} finally {
    $zip.Dispose()
}

Write-Host "Built dist/Disenqueue-$version.zip ($($files.Count) files)" -ForegroundColor Green
