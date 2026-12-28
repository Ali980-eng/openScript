# ============================================================
# MODULE: project.psm1
# Description: Scaffold a standard project directory structure
#              with starter files (LICENSE, README.md, infoSystem.ps1, git_update.sh).
# Usage:
#   Import-Module .\models\project.psm1
#   New-Project
#   New-Project -Name "myApp"
#   new-project -Name "myApp" -Path "C:\Projects" -Description "My awesome app"
# ============================================================

$script:Utf8NoBom = New-Object System.Text.UTF8Encoding $false
$script:RepoRoot  = Split-Path -Path $PSScriptRoot -Parent

# ===================== PRIVATE HELPERS =====================

function Write-ProjectFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Content,

        [ValidateSet('Native', 'LF')]
        [string]$LineEnding = 'Native'
    )

    $normalized = $Content -replace "`r`n", "`n"
    if ($LineEnding -eq 'Native') {
        $normalized = $normalized -replace "`n", [Environment]::NewLine
    }
    $normalized = $normalized.TrimEnd("`r", "`n") + $(if ($LineEnding -eq 'LF') { "`n" } else { [Environment]::NewLine })

    [System.IO.File]::WriteAllText($FilePath, $normalized, $script:Utf8NoBom)
}

function Get-ProjectNameValidationError {
    param([string]$Candidate)

    if ([string]::IsNullOrWhiteSpace($Candidate)) {
        return "Project name cannot be empty."
    }

    $trimmed = $Candidate.Trim()
    if ($trimmed -in @('.', '..')) {
        return "Project name cannot be '.' or '..'."
    }

    if ($trimmed.IndexOfAny([System.IO.Path]::GetInvalidFileNameChars()) -ge 0 -or $trimmed -match '[/\\]') {
        return "Project name '$trimmed' contains invalid path or filename characters."
    }

    $reserved = @('CON', 'PRN', 'AUX', 'NUL', 'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9', 'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9')
    if ($reserved -contains $trimmed.ToUpperInvariant()) {
        return "Project name '$trimmed' is a reserved system name."
    }

    return $null
}

function Read-ProjectNameFromUser {
    while ($true) {
        $inputName = Read-Host "Enter project name"
        $err = Get-ProjectNameValidationError -Candidate $inputName
        if (-not $err) {
            return $inputName.Trim()
        }
        Write-Warning $err
    }
}

function Resolve-ProjectAuthor {
    param([string]$ExplicitAuthor)

    if (-not [string]::IsNullOrWhiteSpace($ExplicitAuthor)) {
        return $ExplicitAuthor.Trim()
    }

    if (Get-Command git -ErrorAction SilentlyContinue) {
        try {
            $gitAuthor = (git config user.name 2>$null | Select-Object -First 1)
            if (-not [string]::IsNullOrWhiteSpace($gitAuthor)) {
                return $gitAuthor.Trim()
            }
        }
        catch { }
    }

    if (-not [string]::IsNullOrWhiteSpace($env:USERNAME)) {
        return $env:USERNAME.Trim()
    }

    return "Author"
}

function Get-TemplateFromRepoRoot {
    param([string]$FileName)

    $candidate = Join-Path -Path $script:RepoRoot -ChildPath $FileName
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
        return (Get-Content -LiteralPath $candidate -Raw -Encoding UTF8)
    }
    return $null
}

function Get-InfoSystemTemplate {
    param([string]$Version)

    $repoTemplate = Get-TemplateFromRepoRoot -FileName "infoSystem.ps1"
    if ($repoTemplate) {
        # Update only the default version value so the new project starts at its own version
        $updated = [regex]::Replace(
            $repoTemplate,
            '(?m)^(\$script:Version\s*=\s*)"[^"]*"',
            "`$1`"$Version`""
        )
        return $updated
    }

    $fallback = @'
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
$script:ProjectName = ""
$script:Version     = "__VERSION__"

if ([string]::IsNullOrWhiteSpace($script:ProjectName)) {
    $script:ProjectName = Split-Path -Path $PSScriptRoot -Leaf
}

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

    $normalizedPath = $trimmedPath -replace '[/\\]', [System.IO.Path]::DirectorySeparatorChar
    $docRelativeTxt = [System.IO.Path]::ChangeExtension($normalizedPath, '.txt')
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
'@
    return $fallback.Replace('__VERSION__', $Version)
}

function Get-GitUpdateTemplate {
    $repoTemplate = Get-TemplateFromRepoRoot -FileName "git_update.sh"
    if ($repoTemplate) {
        return $repoTemplate
    }

    return @'
#!/usr/bin/env bash
# git_update.sh — shortcut for add + commit + push
#
# Usage:
#   ./git_update.sh <path1> [path2 ...] -- <commit_message> <remote_url> <branch>
#
# Example:
#   ./git_update.sh . src/ -- "fix bug" git@github.com:user/repo.git main

set -e

ARGS=("$@")
SEP=-1

for i in "${!ARGS[@]}"; do
    if [ "${ARGS[$i]}" = "--" ]; then
        SEP=$i
        break
    fi
done

if [ "$SEP" -eq -1 ]; then
    echo "Error: missing '--' separator." >&2
    echo "Usage: $0 <path1> [path2 ...] -- <commit_message> <remote_url> <branch>" >&2
    exit 1
fi

PATHS=("${ARGS[@]:0:$SEP}")
REST=("${ARGS[@]:$((SEP + 1))}")

if [ "${#PATHS[@]}" -lt 1 ]; then
    echo "Error: at least one path is required before '--'." >&2
    exit 1
fi

if [ "${#REST[@]}" -ne 3 ]; then
    echo "Error: exactly three arguments must follow '--': message, url, branch." >&2
    echo "Usage: $0 <path1> [path2 ...] -- <commit_message> <remote_url> <branch>" >&2
    exit 1
fi

MSG="${REST[0]}"
URL="${REST[1]}"
BRANCH="${REST[2]}"

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "Error: current directory is not a git repository." >&2
    exit 1
fi

echo "» staging: ${PATHS[*]}"
git add -- "${PATHS[@]}"

if git diff --cached --quiet; then
    echo "» nothing to commit, skipping commit step."
else
    echo "» committing: $MSG"
    git commit -m "$MSG"
fi

echo "» pushing to $URL (branch: $BRANCH)"
git push "$URL" "$BRANCH"

echo "✓ done."
'@
}

function Get-LicenseTemplate {
    param(
        [ValidateSet('Apache-2.0', 'MIT')]
        [string]$LicenseType,
        [string]$Author
    )

    $year = (Get-Date).Year

    if ($LicenseType -eq 'MIT') {
        return @"
MIT License

Copyright (c) $year $Author

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
"@
    }

    $repoLicense = Get-TemplateFromRepoRoot -FileName "LICENSE"
    if ($repoLicense -and $repoLicense -match 'Apache License') {
        return [regex]::Replace(
            $repoLicense,
            '(?m)^(\s*)Copyright\s+.*$',
            "`$1Copyright $year $Author"
        )
    }

    return @"
                                 Apache License
                           Version 2.0, January 2004
                        http://www.apache.org/licenses/

   TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION

   Copyright $year $Author

   Licensed under the Apache License, Version 2.0 (the "License");
   you may not use this file except in compliance with the License.
   You may obtain a copy of the License at

       http://www.apache.org/licenses/LICENSE-2.0

   Unless required by applicable law or agreed to in writing, software
   distributed under the License is distributed on an "AS IS" BASIS,
   WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
   See the License for the specific language governing permissions and
   limitations under the License.
"@
}

function Get-ReadmeTemplate {
    param(
        [string]$ProjectName,
        [string]$Description,
        [string]$LicenseType
    )

    $descText = if ([string]::IsNullOrWhiteSpace($Description)) {
        "$ProjectName project."
    } else {
        $Description.Trim()
    }

    return @"
# $ProjectName

$descText

## Project Structure

``````text
$ProjectName/
├── bin/             # Compiled binaries and executable outputs
├── documentation/   # Project documentation and text docs (documentation/text/)
├── help/            # User guides and reference help files
├── include/         # Header files and public interfaces
├── lib/             # Libraries and reusable modules
├── src/             # Source code
├── LICENSE          # Project license ($LicenseType)
├── README.md        # Project overview
├── infoSystem.ps1   # Project info, version, license, brief, and doc viewer
└── git_update.sh    # Git add, commit, and push helper script
``````

## Usage

### Info System (`infoSystem.ps1`)

``````powershell
.\infoSystem.ps1 --version
.\infoSystem.ps1 --license
.\infoSystem.ps1 --brief
.\infoSystem.ps1 --help
.\infoSystem.ps1 --help src/main.c
``````

### Git Update (`git_update.sh`)

``````bash
./git_update.sh . -- "initial commit" <remote_url> main
``````

## License

Licensed under the $LicenseType License. See [LICENSE](LICENSE) for details.
"@
}

function Get-BriefTemplate {
    param(
        [string]$ProjectName,
        [string]$Description
    )

    if (-not [string]::IsNullOrWhiteSpace($Description)) {
        return $Description.Trim()
    }
    return "$ProjectName - Add a short summary of your project here."
}

# ===================== PUBLIC FUNCTIONS =====================

<#
.SYNOPSIS
    Create a new project directory with standard folders and starter files.

.DESCRIPTION
    Prompts the user for a project name (if -Name is not provided), creates the
    project directory, and initializes the standard folders (lib, src, include,
    documentation, help, bin) and files (LICENSE, README.md, infoSystem.ps1,
    git_update.sh, documentation/brief.txt).

.PARAMETER Name
    Name of the new project. If omitted, prompts the user interactively.

.PARAMETER Path
    Parent directory where the project folder will be created. Defaults to the current directory.

.PARAMETER Description
    Optional short description written to README.md and documentation/brief.txt.

.PARAMETER Author
    Author name used in the LICENSE copyright notice. Defaults to git user.name or current user.

.PARAMETER Version
    Initial version string written into infoSystem.ps1. Defaults to "0.1.0".

.PARAMETER License
    License template to generate: 'Apache-2.0' (default) or 'MIT'.

.PARAMETER GitInit
    Initialize a git repository in the new project directory.

.PARAMETER Force
    Overwrite starter files if the project directory already exists.

.EXAMPLE
    New-Project

.EXAMPLE
    new-project -Name "MyApp" -Description "Sample C++ project" -License MIT
#>
function New-Project {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Name,

        [Parameter(Position = 1)]
        [string]$Path = (Get-Location).ProviderPath,

        [string]$Description = "",

        [string]$Author = "",

        [string]$Version = "0.1.0",

        [ValidateSet('Apache-2.0', 'MIT')]
        [string]$License = 'Apache-2.0',

        [switch]$GitInit,

        [switch]$Force
    )

    if ([string]::IsNullOrWhiteSpace($Name)) {
        $Name = Read-ProjectNameFromUser
    }
    else {
        $validationError = Get-ProjectNameValidationError -Candidate $Name
        if ($validationError) {
            Write-Error $validationError
            return
        }
        $Name = $Name.Trim()
    }

    if ([string]::IsNullOrWhiteSpace($Path)) {
        $Path = (Get-Location).ProviderPath
    }

    $resolvedBasePath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if (Test-Path -LiteralPath $resolvedBasePath -PathType Leaf) {
        Write-Error "Destination path '$resolvedBasePath' is a file, not a directory."
        return
    }
    if (-not (Test-Path -LiteralPath $resolvedBasePath -PathType Container)) {
        New-Item -ItemType Directory -Path $resolvedBasePath -Force | Out-Null
    }

    $projectDir = Join-Path -Path $resolvedBasePath -ChildPath $Name
    if (Test-Path -LiteralPath $projectDir) {
        if (Test-Path -LiteralPath $projectDir -PathType Leaf) {
            Write-Error "A file named '$Name' already exists at '$resolvedBasePath'."
            return
        }
        if (-not $Force) {
            Write-Error "Project directory '$projectDir' already exists. Use -Force to update or overwrite starter files."
            return
        }
    }

    $resolvedAuthor = Resolve-ProjectAuthor -ExplicitAuthor $Author

    Write-Host "Creating project '$Name' at: $projectDir" -ForegroundColor Cyan

    # Create project root and standard subdirectories
    New-Item -ItemType Directory -Path $projectDir -Force | Out-Null

    $directories = @(
        'lib',
        'src',
        'include',
        'documentation',
        (Join-Path -Path 'documentation' -ChildPath 'text'),
        'help',
        'bin'
    )

    foreach ($dir in $directories) {
        $fullSubDir = Join-Path -Path $projectDir -ChildPath $dir
        New-Item -ItemType Directory -Path $fullSubDir -Force | Out-Null
    }

    # Create starter files
    $filesToWrite = @(
        @{
            RelativePath = 'LICENSE'
            Content      = Get-LicenseTemplate -LicenseType $License -Author $resolvedAuthor
            LineEnding   = 'Native'
        },
        @{
            RelativePath = 'README.md'
            Content      = Get-ReadmeTemplate -ProjectName $Name -Description $Description -LicenseType $License
            LineEnding   = 'Native'
        },
        @{
            RelativePath = 'infoSystem.ps1'
            Content      = Get-InfoSystemTemplate -Version $Version
            LineEnding   = 'Native'
        },
        @{
            RelativePath = 'git_update.sh'
            Content      = Get-GitUpdateTemplate
            LineEnding   = 'LF'
        },
        @{
            RelativePath = (Join-Path -Path 'documentation' -ChildPath 'brief.txt')
            Content      = Get-BriefTemplate -ProjectName $Name -Description $Description
            LineEnding   = 'Native'
        }
    )

    foreach ($fileSpec in $filesToWrite) {
        $targetFile = Join-Path -Path $projectDir -ChildPath $fileSpec.RelativePath
        Write-ProjectFile -FilePath $targetFile -Content $fileSpec.Content -LineEnding $fileSpec.LineEnding
    }

    if ($GitInit) {
        if (Get-Command git -ErrorAction SilentlyContinue) {
            git -C $projectDir init | Out-Null
            if ($LASTEXITCODE -eq 0) {
                Write-Host "Initialized git repository in $projectDir" -ForegroundColor Green
            }
            else {
                Write-Warning "Failed to initialize git repository in '$projectDir'."
            }
        }
        else {
            Write-Warning "git is not installed or not in PATH; skipped -GitInit."
        }
    }

    Write-Host ""
    Write-Host "Project '$Name' created successfully!" -ForegroundColor Green
    Write-Host "Location: $projectDir" -ForegroundColor Yellow
    Write-Host "Directories: lib, src, include, documentation (+ documentation/text), help, bin" -ForegroundColor White
    Write-Host "Files: LICENSE, README.md, infoSystem.ps1, git_update.sh, documentation/brief.txt" -ForegroundColor White
}

Export-ModuleMember -Function New-Project
