<#
.SYNOPSIS
    Set the installed printer as the current user's default.
.NOTES
    Run as the logged-in user in NinjaOne after the SYSTEM installer.
    Uses the printerName environment variable.
#>
$ErrorActionPreference = 'Stop'
try {
    $Identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    if ($Identity.IsSystem -or $Identity.Name -match '\\(LOCAL SERVICE|NETWORK SERVICE)$') {
        throw 'Run this script as the intended logged-in user.'
    }
    if ([string]::IsNullOrWhiteSpace($env:printerName)) {
        throw 'Missing Ninja variable: printerName'
    }
    $Printer = Get-CimInstance Win32_Printer | Where-Object Name -EQ $env:printerName
    if (-not $Printer) { throw "Printer not found: $env:printerName" }
    (New-Object -ComObject WScript.Network).SetDefaultPrinter($env:printerName)
    $Default = Get-CimInstance Win32_Printer | Where-Object { $_.Name -eq $env:printerName -and $_.Default }
    if (-not $Default) { throw 'Windows did not retain the default printer.' }
    Write-Output "[OTS Printer] Default printer set for $($Identity.Name)."
} catch {
    Write-Output "[OTS Printer] ERROR: $($_.Exception.Message)"
    exit 1
}
