<#
.SYNOPSIS
    Replaces every literal occurrence of text in a file.

.DESCRIPTION
    Replaces every case-sensitive occurrence of the text supplied to -Out with
    the text supplied to -Put. The file is updated in place. The extension is
    not restricted, so the function can be used with text files such as .txt,
    .md, .cpp, .c, .java, .py, and .go.

    Files with a byte-order mark are read and written using the detected
    encoding. Files without a byte-order mark are treated as UTF-8.

.PARAMETER Path
    Path to one existing text file to update.

.PARAMETER Put
    Replacement text to write in place of each matching occurrence.

.PARAMETER Out
    Literal, case-sensitive text to find and replace.

.EXAMPLE
    Import-Module .\models\replace.psm1
    Invoke-ReplaceText -Path .\names.txt -Put "ken roth" -Out "ali lafi"

    Replaces every occurrence of "ali lafi" in names.txt with "ken roth".

.EXAMPLE
    Invoke-ReplaceText -Path .\src\main.cpp -Put 'std::string' -Out 'char*'

    Replaces every occurrence of the literal text "char*" in main.cpp.

.NOTES
    This function treats file contents as plain text; it does not parse or
    validate the syntax of source-code or markup files. Use it with text files,
    not binary files.
#>

function Invoke-ReplaceText {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Put,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Out
    )

    $resolvedPath = Resolve-Path -LiteralPath $Path -ErrorAction Stop
    if ($resolvedPath.Provider.Name -ne 'FileSystem') {
        throw "Path must refer to a file-system text file: '$Path'."
    }

    $filePath = $resolvedPath.ProviderPath
    if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
        throw "Path is not a file: '$Path'."
    }

    $reader = $null
    try {
        $reader = [System.IO.StreamReader]::new(
            $filePath,
            [System.Text.UTF8Encoding]::new($false),
            $true
        )
        $content = $reader.ReadToEnd()
        $encoding = $reader.CurrentEncoding
    }
    finally {
        if ($null -ne $reader) {
            $reader.Dispose()
        }
    }

    $matchCount = 0
    $searchIndex = 0
    while (($matchIndex = $content.IndexOf(
                $Out,
                $searchIndex,
                [System.StringComparison]::Ordinal
            )) -ge 0) {
        $matchCount++
        $searchIndex = $matchIndex + $Out.Length
    }

    if ($matchCount -eq 0) {
        Write-Warning "No exact matches for '$Out' were found in '$filePath'. The file was not changed."
        return
    }

    $updatedContent = $content.Replace($Out, $Put)
    [System.IO.File]::WriteAllText($filePath, $updatedContent, $encoding)

    Write-Output "Replaced $matchCount occurrence(s) in '$filePath'."
}

Export-ModuleMember -Function Invoke-ReplaceText
