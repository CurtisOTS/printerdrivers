<#
.SYNOPSIS
    OTS Ricoh printer installer using official Ricoh downloads.
.DESCRIPTION
    Downloads a pinned Ricoh self-extracting ZIP, verifies SHA256 and
    extracts its ZIP payload without executing the vendor installer.
    Run elevated in NinjaOne on x64 Windows. Test on OTS-SANDBOX first.
.NOTES
    Requires ricoh-driver-sources.json at the repository root.
    Default printers must be set in the intended user's context.
#>
param(
    [string]$SourceUrl = 'https://raw.githubusercontent.com/CurtisOTS/printerdrivers/main/ricoh-driver-sources.json'
)
$ErrorActionPreference = 'Stop'
$WorkPath = Join-Path $env:TEMP ("OTS-Ricoh-" + [guid]::NewGuid())
function Write-PrinterLog {
    param([string]$Message)
    Write-Output "[OTS Ricoh] $Message"
}
try {
    if (-not [Environment]::Is64BitProcess -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') {
        throw 'Run in 64-bit PowerShell on x64 Windows.'
    }
    foreach ($Variable in @('ipAddress','printerName','printerModel')) {
        if ([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($Variable))) {
            throw "Missing Ninja variable: $Variable"
        }
    }
    $Ip = $null
    if (-not [Net.IPAddress]::TryParse($env:ipAddress, [ref]$Ip) -or
        $Ip.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork) {
        throw 'An IPv4 address is required.'
    }
    if ($env:colourMode -and $env:colourMode -notin @('Colour','BlackAndWhite')) {
        throw 'Invalid colourMode.'
    }
    if ($env:duplexMode -and $env:duplexMode -notin @('OneSided','TwoSidedLongEdge','TwoSidedShortEdge')) {
        throw 'Invalid duplexMode.'
    }
    $Catalogue = Invoke-RestMethod -Uri $SourceUrl
    $Driver = $Catalogue.PSObject.Properties[$env:printerModel].Value
    if (-not $Driver -or -not $Driver.DriverName -or -not $Driver.INFFile -or
        $Driver.SHA256 -notmatch '^[a-fA-F0-9]{64}$') {
        throw 'Unknown or incomplete printer model.'
    }
    $Uri = [uri]$Driver.DriverURL
    if ($Uri.Scheme -ne 'https' -or $Uri.Host -ne 'support.ricoh.com') {
        throw 'Driver URL must be an HTTPS Ricoh support URL.'
    }
    $InstalledDriver = Get-PrinterDriver | Where-Object Name -EQ $Driver.DriverName
    if (-not $InstalledDriver) {
        New-Item -ItemType Directory -Path $WorkPath | Out-Null
        $Exe = Join-Path $WorkPath 'source.exe'
        $Extract = Join-Path $WorkPath 'Extracted'
        Invoke-WebRequest -Uri $Uri.AbsoluteUri -OutFile $Exe -UseBasicParsing
        if ((Get-FileHash -Path $Exe -Algorithm SHA256).Hash -ne $Driver.SHA256) {
            throw 'Ricoh package SHA256 mismatch.'
        }

        # Ricoh's pinned installers contain ZIP payloads. Extract without execution.
        # The archive includes a PE prefix and may have a signing trailer.
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($Exe, $Extract)
        $Inf = @(Get-ChildItem -Path $Extract -Recurse -File | Where-Object Name -EQ $Driver.INFFile)
        if ($Inf.Count -ne 1) { throw "Expected one $($Driver.INFFile), found $($Inf.Count)." }
        & pnputil.exe /add-driver $Inf[0].FullName
        if ($LASTEXITCODE -notin @(0,3010)) { throw "PnPUtil failed: $LASTEXITCODE" }
        Add-PrinterDriver -Name $Driver.DriverName
        if (-not (Get-PrinterDriver | Where-Object Name -EQ $Driver.DriverName)) {
            throw 'Printer driver registration failed.'
        }
    }
    $PortName = 'IP_' + $Ip.ToString()
    $Port = Get-PrinterPort | Where-Object Name -EQ $PortName
    if (-not $Port) {
        Add-PrinterPort -Name $PortName -PrinterHostAddress $Ip.ToString()
    } elseif ($Port.PrinterHostAddress -ne $Ip.ToString()) {
        throw "Port $PortName points to a different address."
    }
    $Printer = Get-Printer | Where-Object Name -EQ $env:printerName
    if ($Printer) {
        if ($Printer.Type -ne 'Local') { throw 'An existing connection uses this printer name.' }
        if ($Printer.DriverName -ne $Driver.DriverName -or $Printer.PortName -ne $PortName) {
            Set-Printer -Name $env:printerName -DriverName $Driver.DriverName -PortName $PortName
        }
    } else {
        Add-Printer -Name $env:printerName -DriverName $Driver.DriverName -PortName $PortName
    }
    if ($env:colourMode) {
        Set-PrintConfiguration -PrinterName $env:printerName -Color ($env:colourMode -eq 'Colour')
    }
    if ($env:duplexMode) {
        Set-PrintConfiguration -PrinterName $env:printerName -DuplexingMode $env:duplexMode
    }
    $Printer = Get-Printer | Where-Object Name -EQ $env:printerName
    if (-not $Printer -or $Printer.DriverName -ne $Driver.DriverName -or $Printer.PortName -ne $PortName) {
        throw 'Printer verification failed.'
    }
    if ($env:colourMode -or $env:duplexMode) {
        $Settings = Get-PrintConfiguration -PrinterName $env:printerName
        if ($env:colourMode -and $Settings.Color -ne ($env:colourMode -eq 'Colour')) {
            throw 'Colour setting was not retained.'
        }
        if ($env:duplexMode -and $Settings.DuplexingMode.ToString() -ne $env:duplexMode) {
            throw 'Duplex setting was not retained.'
        }
    }
    if ($env:setDefaultPrinter -eq 'Yes') {
        Write-Warning 'Set the default printer separately in the signed-in user context.'
    }
    Write-PrinterLog 'Deployment completed successfully.'
} catch {
    Write-Output "[OTS Ricoh] ERROR: $($_.Exception.Message)"
    exit 1
} finally {
    if (Test-Path $WorkPath) {
        Remove-Item -Path $WorkPath -Recurse -Force -ErrorAction SilentlyContinue
    }
}
