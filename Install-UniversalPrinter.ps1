<#
.SYNOPSIS
    OTS Universal Printer Installer
.DESCRIPTION
    Installs a local TCP/IP printer using the OTS driver catalogue.
    Supports existing ZIP packages and pinned official Ricoh downloads.
.NOTES
    Run as SYSTEM in 64-bit Windows PowerShell on x64 Windows.
    Setting a user's default printer requires a separate user-context action.
.VERSION
    3.0
#>
param(
    [string]$CatalogueUrl = 'https://raw.githubusercontent.com/CurtisOTS/printerdrivers/main/drivers-universal.json'
)

$ErrorActionPreference = 'Stop'
$RepositoryUrl = 'https://raw.githubusercontent.com/CurtisOTS/printerdrivers/main'
$WorkPath = Join-Path $env:TEMP ("OTS-Printer-" + [guid]::NewGuid())

function Write-PrinterLog {
    param([string]$Message)
    Write-Output "[OTS Printer] $Message"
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
    if ($env:printerName -match '[*?\[\]]') {
        throw 'Printer name must not contain wildcard characters.'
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
    if ($env:setDefaultPrinter -and $env:setDefaultPrinter -notin @('Yes','No')) {
        throw 'Invalid setDefaultPrinter.'
    }

    Write-PrinterLog 'Loading driver catalogue.'
    $Catalogue = Invoke-RestMethod -Uri $CatalogueUrl
    $Driver = $Catalogue.PSObject.Properties[$env:printerModel].Value
    if (-not $Driver -or -not $Driver.DriverName -or -not $Driver.INFFile -or
        $Driver.SHA256 -notmatch '^[a-fA-F0-9]{64}$' -or
        $Driver.PackageType -notin @('Zip','RicohSfxZip')) {
        throw "Unknown or incomplete printer model: $env:printerModel"
    }
    Write-PrinterLog "Model: $env:printerModel | Driver: $($Driver.DriverName) | IP: $Ip"

    if ($Driver.PackageType -eq 'Zip') {
        if (-not $Driver.DriverFile -or $Driver.DriverFile -notmatch '^[a-zA-Z0-9_.-]+\.zip$') {
            throw 'Invalid repository ZIP filename.'
        }
        $DownloadUrl = "$RepositoryUrl/$($Driver.DriverFile)"
    } else {
        $Uri = [uri]$Driver.DriverURL
        if ($Uri.Scheme -ne 'https' -or $Uri.Host -ne 'support.ricoh.com') {
            throw 'Driver URL must be an HTTPS Ricoh support URL.'
        }
        $DownloadUrl = $Uri.AbsoluteUri
    }

    if (-not (Get-PrinterDriver | Where-Object Name -EQ $Driver.DriverName)) {
        New-Item -ItemType Directory -Path $WorkPath | Out-Null
        $Package = Join-Path $WorkPath 'package'
        $Extract = Join-Path $WorkPath 'Extracted'
        Write-PrinterLog 'Downloading driver package.'
        Invoke-WebRequest -Uri $DownloadUrl -OutFile $Package -UseBasicParsing
        if ((Get-FileHash -Path $Package -Algorithm SHA256).Hash -ne $Driver.SHA256) {
            throw 'Driver package SHA256 mismatch.'
        }
        Write-PrinterLog 'SHA256 verified.'
        if ($Driver.PackageType -eq 'Zip') {
            # Expand-Archive requires a .zip extension in Windows PowerShell.
            $Zip = Join-Path $WorkPath 'package.zip'
            Move-Item -LiteralPath $Package -Destination $Zip
            Expand-Archive -LiteralPath $Zip -DestinationPath $Extract
        } else {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            [IO.Compression.ZipFile]::ExtractToDirectory($Package, $Extract)
        }
        $Inf = @(Get-ChildItem -Path $Extract -Recurse -File | Where-Object Name -EQ $Driver.INFFile)
        if ($Inf.Count -ne 1) {
            throw "Expected one $($Driver.INFFile), found $($Inf.Count)."
        }
        & pnputil.exe /add-driver $Inf[0].FullName
        if ($LASTEXITCODE -notin @(0,3010)) {
            throw "PnPUtil failed with exit code $LASTEXITCODE."
        }
        Add-PrinterDriver -Name $Driver.DriverName
        if (-not (Get-PrinterDriver | Where-Object Name -EQ $Driver.DriverName)) {
            throw 'Printer driver registration failed.'
        }
        Write-PrinterLog 'Driver installed.'
    } else {
        Write-PrinterLog 'Reusing installed driver.'
    }

    $PortName = 'IP_' + $Ip.ToString()
    $Port = Get-PrinterPort | Where-Object Name -EQ $PortName
    if (-not $Port) {
        Add-PrinterPort -Name $PortName -PrinterHostAddress $Ip.ToString()
        Write-PrinterLog 'TCP/IP port created.'
    } elseif ($Port.PrinterHostAddress -ne $Ip.ToString()) {
        throw "Existing port $PortName points to a different address."
    }

    $Printer = Get-Printer | Where-Object Name -EQ $env:printerName
    if ($Printer) {
        if ($Printer.Type -ne 'Local') { throw 'A printer connection already uses this name.' }
        if ($Printer.DriverName -ne $Driver.DriverName -or $Printer.PortName -ne $PortName) {
            if ($Printer.Shared) { throw 'Refusing to change a shared printer queue.' }
            Set-Printer -Name $env:printerName -DriverName $Driver.DriverName -PortName $PortName
            Write-PrinterLog 'Existing printer updated.'
        }
    } else {
        Add-Printer -Name $env:printerName -DriverName $Driver.DriverName -PortName $PortName
        Write-PrinterLog 'Printer created.'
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
            throw 'Requested colour setting was not retained.'
        }
        if ($env:duplexMode -and $Settings.DuplexingMode.ToString() -ne $env:duplexMode) {
            throw 'Requested duplex setting was not retained.'
        }
        Write-PrinterLog "Verified colour: $($Settings.Color) | Duplex: $($Settings.DuplexingMode)"
    }
    if ($env:setDefaultPrinter -eq 'Yes') {
        Write-Warning 'Default printer is pending. Run Set-OTSDefaultPrinter.ps1 as the intended user.'
    }
    Write-PrinterLog 'Deployment completed successfully.'
} catch {
    Write-Output "[OTS Printer] ERROR: $($_.Exception.Message)"
    exit 1
} finally {
    if (Test-Path $WorkPath) {
        Remove-Item -LiteralPath $WorkPath -Recurse -Force -ErrorAction SilentlyContinue
    }
}
