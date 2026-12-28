[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Function,

    [Parameter(Position = 1)]
    [string]$ArgumentsJson = '{}'
)

& (Join-Path $PSScriptRoot '.invoke-model.ps1') -ModelName 'autoDoc' -FunctionName $Function -ArgumentsJson $ArgumentsJson
