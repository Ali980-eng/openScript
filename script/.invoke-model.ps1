param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('autoDoc', 'clear_text', 'count', 'GUI', 'HCT', 'project', 'replace', 'staticCheck', 'staticData', 'test')]
    [string]$ModelName,

    [string]$FunctionName,

    [string]$ArgumentsJson = '{}'
)

$ErrorActionPreference = 'Stop'
$modulePath = Join-Path -Path $PSScriptRoot -ChildPath (Join-Path -Path '..\models' -ChildPath "$ModelName.psm1")

try {
    $module = Import-Module -Name $modulePath -PassThru -Force -ErrorAction Stop
    $commands = @(Get-Command -Module $module.Name -CommandType Function)

    if ([string]::IsNullOrWhiteSpace($FunctionName)) {
        $commands | Select-Object -ExpandProperty Name | Sort-Object
        return
    }

    $command = $commands | Where-Object Name -EQ $FunctionName | Select-Object -First 1
    if ($null -eq $command) {
        throw "Function '$FunctionName' is not exported by model '$ModelName'."
    }

    $arguments = ConvertFrom-Json -InputObject $ArgumentsJson -AsHashtable -ErrorAction Stop
    if ($arguments -isnot [System.Collections.IDictionary]) {
        throw 'ArgumentsJson must contain a JSON object with named parameters.'
    }

    foreach ($key in $arguments.Keys) {
        if (-not $command.Parameters.ContainsKey([string]$key)) {
            throw "Unknown parameter '$key' for '$FunctionName'."
        }
    }

    & $command @arguments
}
catch {
    Write-Error $_
    exit 1
}
