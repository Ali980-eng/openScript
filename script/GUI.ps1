[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Function,

    [Parameter(Position = 1)]
    [string]$ArgumentsJson = '{}',

    [switch]$ShowForm,

    [string]$Title = 'Windows Forms Application',

    [ValidateRange(1, 32767)]
    [int]$Width = 500,

    [ValidateRange(1, 32767)]
    [int]$Height = 300,

    [string]$BackColor = 'White'
)

if ($ShowForm) {
    try {
        Import-Module (Join-Path $PSScriptRoot '..\models\GUI.psm1') -Force -ErrorAction Stop
        $form = New-GuiForm -Title $Title -Width $Width -Height $Height -BackColor $BackColor
        Show-GuiForm -Form $form
    }
    catch {
        Write-Error $_
        exit 1
    }
    return
}

& (Join-Path $PSScriptRoot '.invoke-model.ps1') -ModelName 'GUI' -FunctionName $Function -ArgumentsJson $ArgumentsJson
