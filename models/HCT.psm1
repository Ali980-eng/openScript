function Get-InfoCPU {
    Get-CimInstance Win32_Processor
}

function Get-InfoRAM {
    Get-CimInstance Win32_PhysicalMemory
}

function Get-InfoBIOS {
    Get-CimInstance Win32_BIOS
}

function Get-InfoGPU {
    Get-CimInstance Win32_VideoController
}

function Get-InfoFullReport {
    Get-ComputerInfo
}
