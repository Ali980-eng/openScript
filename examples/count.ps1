$samplePath = Join-Path $PSScriptRoot 'sample.cpp'
$arguments = @{ Paths = @($samplePath) } | ConvertTo-Json -Compress
$entryPoint = Join-Path $PSScriptRoot '..\script\count.ps1'

& $entryPoint CountAllLines $arguments
