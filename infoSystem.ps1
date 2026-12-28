<#
.SYNOPSIS
    infoSystem - Retrieve project version, license, brief, help, or library documentation.

.DESCRIPTION
    This script accepts a command and an optional path.
    --version         : Display the project name and version.
    --license         : Display the content of the project license file.
    --brief           : Display the short project brief.
    --help            : Display general usage help.
    --help <path>     : Display documentation for a specific library or source file.

.PARAMETER Command
    The command: --version, --license, --brief, or --help

.PARAMETER Path
    Optional file path for --help command

.EXAMPLE
    .\infoSystem.ps1 --version
    .\infoSystem.ps1 --license
    .\infoSystem.ps1 --brief
    .\infoSystem.ps1 --help
    .\infoSystem.ps1 --help src/main.c
    .\infoSystem.ps1 --help lib/example.psm1
#>

param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet('--version', '--license', '--brief', '--help')]
    [string]$Command,

    [Parameter(Position = 1)]
    [string]$Path = $null
)

# ===================== Global Settings =====================
# Leave ProjectName empty to automatically use the project root folder name.
$script:ProjectName = "openScript"
$script:Version     = "beta 0.0.8"

if ([string]::IsNullOrWhiteSpace($script:ProjectName)) {
    $script:ProjectName = Split-Path -Path $PSScriptRoot -Leaf
}

# Allow overriding version via VERSION or documentation/version.txt if present
foreach ($verCandidate in @(
    (Join-Path -Path $PSScriptRoot -ChildPath "VERSION"),
    (Join-Path -Path $PSScriptRoot -ChildPath (Join-Path -Path "documentation" -ChildPath "version.txt"))
)) {
    if (Test-Path -LiteralPath $verCandidate -PathType Leaf) {
        $verContent = (Get-Content -LiteralPath $verCandidate -Raw -Encoding UTF8).Trim()
        if (-not [string]::IsNullOrWhiteSpace($verContent)) {
            $script:Version = $verContent
            break
        }
    }
}

$script:DocRoot   = Join-Path -Path $PSScriptRoot -ChildPath (Join-Path -Path "documentation" -ChildPath "text")
$script:BriefFile = Join-Path -Path $PSScriptRoot -ChildPath (Join-Path -Path "documentation" -ChildPath "brief.txt")

$script:LicenseFile = $null
foreach ($licCandidate in @(
    (Join-Path -Path $PSScriptRoot -ChildPath "LICENSE"),
    (Join-Path -Path $PSScriptRoot -ChildPath "LICENSE.md"),
    (Join-Path -Path $PSScriptRoot -ChildPath "LICENSE.txt"),
    (Join-Path -Path $PSScriptRoot -ChildPath (Join-Path -Path "documentation" -ChildPath "lic.txt"))
)) {
    if (Test-Path -LiteralPath $licCandidate -PathType Leaf) {
        $script:LicenseFile = $licCandidate
        break
    }
}

# ===================== Helper Functions =====================

function Show-Version {
    Write-Host "$script:ProjectName version $script:Version" -ForegroundColor Green
}

function Show-License {
    if ($script:LicenseFile -and (Test-Path -LiteralPath $script:LicenseFile -PathType Leaf)) {
        Write-Host "`n=== LICENSE ===`n" -ForegroundColor Yellow
        Get-Content -LiteralPath $script:LicenseFile -Encoding UTF8 | ForEach-Object { Write-Host $_ }
    }
    else {
        Write-Error "License file not found in '$PSScriptRoot'."
        Write-Host "Please create a LICENSE file in the project root directory." -ForegroundColor Red
    }
}

function Show-Brief {
    if (Test-Path -LiteralPath $script:BriefFile -PathType Leaf) {
        Write-Host "`n=============== BRIEF ===============`n" -ForegroundColor Yellow
        Get-Content -LiteralPath $script:BriefFile -Encoding UTF8 | ForEach-Object { Write-Host $_ }
    }
    else {
        Write-Error "Brief file not found: $script:BriefFile"
        Write-Host "Please create a brief.txt file in the 'documentation' folder." -ForegroundColor Red
    }
}

function Show-Help {
    $helpText = @"
===========================================
        $script:ProjectName - Information System
===========================================

Usage:
    .\infoSystem.ps1 --version
    .\infoSystem.ps1 --license
    .\infoSystem.ps1 --brief
    .\infoSystem.ps1 --help
    .\infoSystem.ps1 --help <path>

Options:
    --version               : Show project version.
    --license               : Show license content (from LICENSE).
    --brief                 : Show project brief (from documentation/brief.txt).
    --help                  : Show this help message.
    --help <path>           : Show documentation for a specific file.
                              <path> is the file path relative to the project root
                              (e.g., src/main.c or lib/example.psm1).
                              The script looks for documentation at:
                              documentation/text/<path_without_extension>.txt

Examples:
    .\infoSystem.ps1 --help src/main.c
    .\infoSystem.ps1 --help lib/example.psm1

Note:
    - The documentation root folder is 'documentation/text' relative to the script location.
    - Path separators can be '/' or '\' and are handled correctly.
    - Any file extension is replaced with .txt when locating documentation.
"@
    Write-Host $helpText -ForegroundColor White
}

function Show-Documentation {
    param([string]$LibraryPath)

    $trimmedPath = $LibraryPath.Trim() -replace '^[./\\]+', ''
    if ([string]::IsNullOrWhiteSpace($trimmedPath)) {
        Write-Error "Please provide a valid file path for --help."
        exit 1
    }

    # Normalize path separators to the current OS separator
    $normalizedPath = $trimmedPath -replace '[/\\]', [System.IO.Path]::DirectorySeparatorChar

    # Replace extension (or append .txt if no extension)
    $docRelativeTxt = [System.IO.Path]::ChangeExtension($normalizedPath, '.txt')

    # Build the documentation file path inside documentation/text
    $docRelativeDisplay = Join-Path -Path (Join-Path -Path "documentation" -ChildPath "text") -ChildPath $docRelativeTxt
    $docFullPath = Join-Path -Path $script:DocRoot -ChildPath $docRelativeTxt

    Write-Host "Looking for documentation of: $LibraryPath" -ForegroundColor Cyan
    Write-Host "Expected documentation file: $docRelativeDisplay" -ForegroundColor DarkGray

    if (Test-Path -LiteralPath $docFullPath -PathType Leaf) {
        Write-Host "`n=== Documentation for: $LibraryPath ===`n" -ForegroundColor Yellow
        Get-Content -LiteralPath $docFullPath -Encoding UTF8 | ForEach-Object { Write-Host $_ }
    }
    else {
        Write-Error "Documentation file not found: $docRelativeDisplay"
        Write-Host "Please ensure the file exists at: $docFullPath" -ForegroundColor Red
        exit 1
    }
}

# ===================== Main Logic =====================

switch ($Command) {
    '--version' { Show-Version }
    '--license' { Show-License }
    '--brief'   { Show-Brief }
    '--help' {
        if ($Path) {
            Show-Documentation -LibraryPath $Path
        }
        else {
            Show-Help
        }
    }
}
