<#
.SYNOPSIS
    Reads and updates typed values in staticdata.txt.

.DESCRIPTION
    Each non-empty, non-comment line in staticdata.txt uses this format:
    name:type:value

    Supported types are b, c, u8-u64, i8-i64, and s. A value may contain
    colons; only the first two delimiters are treated as separators. The file
    is created beside this script when it does not exist.

    Arithmetic on integer and c values supports -add, -sub, -mult, -div,
    -mod, and -pow; these display a result without saving it. The matching
    *equ commands save the result. -inc and -dec also save their result.
    For b values, -and, -or, -xor, and -not display a result, while their
    *equ forms save it. String values do not support operations.

.EXAMPLE
    Import-Module .\models\staticData.psm1
    Invoke-StaticData -init enabled -type b -value true
    Invoke-StaticData -get enabled
    Invoke-StaticData -set enabled -value true
    Invoke-StaticData -reset enabled -value false
    Invoke-StaticData -inc count
    Invoke-StaticData -add count -value 5
    Invoke-StaticData -addequ count -value otherCount
    Invoke-StaticData -and enabled -value otherFlag
    Invoke-StaticData -andequ enabled -value true
#>

function Invoke-StaticData {
    [CmdletBinding()]
    param(
        [switch]$init,
        [switch]$get,
        [switch]$set,
        [switch]$reset,
        [switch]$inc,
        [switch]$dec,
        [switch]$add,
        [switch]$sub,
        [switch]$mult,
        [switch]$div,
        [switch]$mod,
        [switch]$pow,
        [switch]$addequ,
        [switch]$subequ,
        [switch]$multequ,
        [switch]$divequ,
        [switch]$modequ,
        [switch]$powequ,
        [switch]$and,
        [switch]$or,
        [switch]$xor,
        [switch]$not,
        [switch]$andequ,
        [switch]$orequ,
        [switch]$xorequ,
        [switch]$notequ,

        [Parameter(Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [string]$Type,

        [AllowEmptyString()]
        [string]$value
    )

$actions = @(
    if ($init) { 'init' }
    if ($get) { 'get' }
    if ($set) { 'set' }
    if ($reset) { 'reset' }
    if ($inc) { 'inc' }
    if ($dec) { 'dec' }
    if ($add) { 'add' }
    if ($sub) { 'sub' }
    if ($mult) { 'mult' }
    if ($div) { 'div' }
    if ($mod) { 'mod' }
    if ($pow) { 'pow' }
    if ($addequ) { 'addequ' }
    if ($subequ) { 'subequ' }
    if ($multequ) { 'multequ' }
    if ($divequ) { 'divequ' }
    if ($modequ) { 'modequ' }
    if ($powequ) { 'powequ' }
    if ($and) { 'and' }
    if ($or) { 'or' }
    if ($xor) { 'xor' }
    if ($not) { 'not' }
    if ($andequ) { 'andequ' }
    if ($orequ) { 'orequ' }
    if ($xorequ) { 'xorequ' }
    if ($notequ) { 'notequ' }
)

if ($actions.Count -ne 1) {
    throw 'Specify exactly one action.'
}
if ([string]::IsNullOrWhiteSpace($Name)) {
    throw 'Specify a variable name.'
}
$action = $actions[0]
$valueActions = @(
    'init', 'set', 'reset',
    'add', 'sub', 'mult', 'div', 'mod', 'pow',
    'addequ', 'subequ', 'multequ', 'divequ', 'modequ', 'powequ',
    'and', 'or', 'xor', 'andequ', 'orequ', 'xorequ'
)
if (($action -in $valueActions) -and -not $PSBoundParameters.ContainsKey('value')) {
    throw "Specify -value when using -$action."
}
if (($actions[0] -eq 'init') -and -not $PSBoundParameters.ContainsKey('Type')) {
    throw 'Specify -type when using -init.'
}
if (($actions[0] -ne 'init') -and $PSBoundParameters.ContainsKey('Type')) {
    throw 'Specify -type only when using -init.'
}
if (($action -notin $valueActions) -and $PSBoundParameters.ContainsKey('value')) {
    throw "Do not specify -value when using -$action."
}
if ($Name -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') {
    throw "Invalid variable name '$Name'. Use letters, digits, and underscores; the first character must be a letter or underscore."
}

$dataPath = Join-Path -Path $PSScriptRoot -ChildPath 'staticdata.txt'
if (-not (Test-Path -LiteralPath $dataPath)) {
    [System.IO.File]::WriteAllText($dataPath, '', [System.Text.UTF8Encoding]::new($false))
}

function Assert-ValueMatchesType {
    param(
        [Parameter(Mandatory)]
        [string]$Type,
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Value
    )

    if ($Type -eq 'b') {
        if ($Value -notmatch '^(?i:true|false)$') {
            throw "Value '$Value' is invalid for type 'b'; use true or false."
        }
        return
    }

    if ($Type -eq 'c') {
        $null = ConvertTo-UnicodeScalar -Value $Value
        return
    }

    if ($Type -eq 's') {
        return
    }

    if ($Type -notmatch '^(u|i)(8|16|32|64)$') {
        throw "Unsupported data type '$Type'."
    }
    $typeClass = $Matches[1]
    $bits = [int]$Matches[2]
    if ($Value -notmatch '^[+-]?\d+$') {
        throw "Value '$Value' is not an integer for type '$Type'."
    }

    $number = [System.Numerics.BigInteger]::Parse(
        $Value,
        [System.Globalization.CultureInfo]::InvariantCulture
    )
    $power = if ($typeClass -eq 'u') { $bits } else { $bits - 1 }
    $boundary = [System.Numerics.BigInteger]::Pow([System.Numerics.BigInteger]2, $power)
    if ($typeClass -eq 'u') {
        $minimum = [System.Numerics.BigInteger]::Zero
        $maximum = $boundary - 1
    }
    else {
        $minimum = -$boundary
        $maximum = $boundary - 1
    }

    if ($number -lt $minimum -or $number -gt $maximum) {
        throw "Value '$Value' is outside the range for type '$Type' ($minimum to $maximum)."
    }
}

function ConvertTo-UnicodeScalar {
    param([Parameter(Mandatory)][string]$Value)

    if ($Value.Length -eq 1 -and -not [char]::IsSurrogate($Value[0])) {
        return [int]$Value[0]
    }
    if ($Value.Length -eq 2 -and [char]::IsSurrogatePair($Value, 0)) {
        return [char]::ConvertToUtf32($Value, 0)
    }
    throw "Value for type 'c' must be exactly one Unicode scalar value."
}

function ConvertFrom-UnicodeScalar {
    param([Parameter(Mandatory)][System.Numerics.BigInteger]$Value)

    if ($Value -lt 0 -or $Value -gt 0x10FFFF -or ($Value -ge 0xD800 -and $Value -le 0xDFFF)) {
        throw "Result '$Value' is not a valid Unicode scalar value."
    }
    return [char]::ConvertFromUtf32([int]$Value)
}

function Resolve-Operand {
    param(
        [Parameter(Mandatory)][string]$Operand,
        [Parameter(Mandatory)][object[]]$Entries
    )

    if ($Operand -match '^[+-]?\d+$') {
        return [pscustomobject]@{ Type = 'n'; Value = $Operand }
    }
    if ($Operand -match '^(?i:true|false)$') {
        return [pscustomobject]@{ Type = 'b'; Value = $Operand.ToLowerInvariant() }
    }
    if ($Operand -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') {
        throw "Operand '$Operand' must be an integer, Boolean, or variable name."
    }

    $found = @($Entries | Where-Object { $_.Name -ceq $Operand })
    if ($found.Count -eq 0) {
        throw "Operand variable '$Operand' was not found."
    }
    if ($found.Count -gt 1) {
        throw "Operand variable '$Operand' is defined more than once."
    }
    if ($found[0].Type -eq 's') {
        throw "String variable '$Operand' cannot be used in an operation."
    }
    return $found[0]
}

function ConvertTo-IntegerValue {
    param(
        [Parameter(Mandatory)][string]$Type,
        [Parameter(Mandatory)][string]$Value
    )

    if ($Type -eq 'c') {
        return [System.Numerics.BigInteger](ConvertTo-UnicodeScalar -Value $Value)
    }
    return [System.Numerics.BigInteger]::Parse(
        $Value,
        [System.Globalization.CultureInfo]::InvariantCulture
    )
}

function Invoke-BigIntegerPower {
    param(
        [Parameter(Mandatory)][System.Numerics.BigInteger]$Base,
        [Parameter(Mandatory)][System.Numerics.BigInteger]$Exponent
    )

    if ($Exponent -lt 0) {
        throw 'Power requires a non-negative integer exponent.'
    }
    if ($Exponent -eq 0) {
        return [System.Numerics.BigInteger]::One
    }
    if ($Base -eq 0) {
        return [System.Numerics.BigInteger]::Zero
    }
    if ($Base -eq 1) {
        return [System.Numerics.BigInteger]::One
    }
    if ($Base -eq -1) {
        return if (($Exponent % 2) -eq 0) {
            [System.Numerics.BigInteger]::One
        } else {
            [System.Numerics.BigInteger](-1)
        }
    }
    if ($Exponent -gt 64) {
        throw 'Power result is outside the supported integer range.'
    }
    return [System.Numerics.BigInteger]::Pow($Base, [int]$Exponent)
}

$lines = [System.IO.File]::ReadAllLines($dataPath, [System.Text.Encoding]::UTF8)
$matchesFound = [System.Collections.Generic.List[int]]::new()
$entries = [System.Collections.Generic.List[object]]::new()

for ($index = 0; $index -lt $lines.Length; $index++) {
    $line = $lines[$index]
    if ([string]::IsNullOrWhiteSpace($line) -or $line.TrimStart().StartsWith('#')) {
        continue
    }

    $firstSeparator = $line.IndexOf(':')
    $secondSeparator = if ($firstSeparator -ge 0) { $line.IndexOf(':', $firstSeparator + 1) } else { -1 }
    if ($firstSeparator -le 0 -or $secondSeparator -lt 0) {
        throw "Invalid entry on line $($index + 1) in '$dataPath'; expected name:type:value."
    }

    $entryName = $line.Substring(0, $firstSeparator)
    $entryType = $line.Substring($firstSeparator + 1, $secondSeparator - $firstSeparator - 1)
    $entryValue = $line.Substring($secondSeparator + 1)
    if ($entryName -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') {
        throw "Invalid variable name '$entryName' on line $($index + 1)."
    }
    Assert-ValueMatchesType -Type $entryType -Value $entryValue
    $entries.Add([pscustomobject]@{
        Name = $entryName
        Type = $entryType
        Value = $entryValue
        Line = $index
    })
    if ($entryName -ceq $Name) {
        $matchesFound.Add($index)
    }
}

if ($action -eq 'init') {
    if ($matchesFound.Count -gt 0) {
        throw "Variable '$Name' already exists in '$dataPath'."
    }

    Assert-ValueMatchesType -Type $Type -Value $value
    $lines += "${Name}:${Type}:${value}"
    [System.IO.File]::WriteAllLines($dataPath, $lines, [System.Text.UTF8Encoding]::new($false))
    Write-Output "Variable '$Name' initialized as '$Type' with value '$value'."
    return
}

if ($matchesFound.Count -eq 0) {
    throw "Variable '$Name' was not found in '$dataPath'."
}
if ($matchesFound.Count -gt 1) {
    throw "Variable '$Name' is defined more than once in '$dataPath'."
}

$entry = $entries | Where-Object { $_.Line -eq $matchesFound[0] }
if ($action -eq 'get') {
    Write-Output $entry.Value
    return
}

if ($action -in @('set', 'reset')) {
    Assert-ValueMatchesType -Type $entry.Type -Value $value
    $newValue = $value
}
elseif ($action -in @('and', 'or', 'xor', 'not', 'andequ', 'orequ', 'xorequ', 'notequ')) {
    if ($entry.Type -ne 'b') {
        throw "Logical operations require a variable of type 'b'; '$Name' is type '$($entry.Type)'."
    }

    $leftBoolean = [bool]::Parse($entry.Value)
    if ($action -in @('not', 'notequ')) {
        $resultBoolean = -not $leftBoolean
    }
    else {
        $operand = Resolve-Operand -Operand $value -Entries @($entries)
        if ($operand.Type -ne 'b') {
            throw "Logical operation '$action' requires a Boolean value or a variable of type 'b'."
        }
        $rightBoolean = [bool]::Parse($operand.Value)
        switch ($action) {
            { $_ -in @('and', 'andequ') } { $resultBoolean = $leftBoolean -and $rightBoolean; break }
            { $_ -in @('or', 'orequ') } { $resultBoolean = $leftBoolean -or $rightBoolean; break }
            default { $resultBoolean = $leftBoolean -xor $rightBoolean }
        }
    }
    $newValue = $resultBoolean.ToString().ToLowerInvariant()
}
else {
    if ($entry.Type -eq 's' -or $entry.Type -eq 'b') {
        throw "Arithmetic operations require an integer or Unicode character variable; '$Name' is type '$($entry.Type)'."
    }

    $leftNumber = ConvertTo-IntegerValue -Type $entry.Type -Value $entry.Value
    if ($action -eq 'inc') {
        $resultNumber = $leftNumber + 1
    }
    elseif ($action -eq 'dec') {
        $resultNumber = $leftNumber - 1
    }
    else {
        $operand = Resolve-Operand -Operand $value -Entries @($entries)
        if ($operand.Type -eq 'b') {
            throw "Arithmetic operation '$action' requires an integer or character value."
        }
        $rightNumber = ConvertTo-IntegerValue -Type $operand.Type -Value $operand.Value

        switch ($action) {
            { $_ -in @('add', 'addequ') } { $resultNumber = $leftNumber + $rightNumber; break }
            { $_ -in @('sub', 'subequ') } { $resultNumber = $leftNumber - $rightNumber; break }
            { $_ -in @('mult', 'multequ') } { $resultNumber = $leftNumber * $rightNumber; break }
            { $_ -in @('div', 'divequ') } {
                if ($rightNumber -eq 0) { throw 'Division by zero is not allowed.' }
                $resultNumber = $leftNumber / $rightNumber
                break
            }
            { $_ -in @('mod', 'modequ') } {
                if ($rightNumber -eq 0) { throw 'Modulo by zero is not allowed.' }
                $resultNumber = $leftNumber % $rightNumber
                break
            }
            { $_ -in @('pow', 'powequ') } {
                $resultNumber = Invoke-BigIntegerPower -Base $leftNumber -Exponent $rightNumber
                break
            }
            default { throw "Unsupported operation '$action'." }
        }
    }

    if ($entry.Type -eq 'c') {
        $newValue = ConvertFrom-UnicodeScalar -Value $resultNumber
    }
    else {
        $newValue = $resultNumber.ToString([System.Globalization.CultureInfo]::InvariantCulture)
        Assert-ValueMatchesType -Type $entry.Type -Value $newValue
    }
}

$savingActions = @(
    'set', 'reset', 'inc', 'dec',
    'addequ', 'subequ', 'multequ', 'divequ', 'modequ', 'powequ',
    'andequ', 'orequ', 'xorequ', 'notequ'
)
if ($action -in $savingActions) {
    $secondSeparator = $lines[$entry.Line].IndexOf(':', $lines[$entry.Line].IndexOf(':') + 1)
    $lines[$entry.Line] = $lines[$entry.Line].Substring(0, $secondSeparator + 1) + $newValue
    [System.IO.File]::WriteAllLines($dataPath, $lines, [System.Text.UTF8Encoding]::new($false))
}
Write-Output $newValue
}

Export-ModuleMember -Function Invoke-StaticData
