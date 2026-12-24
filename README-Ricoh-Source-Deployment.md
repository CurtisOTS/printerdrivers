# OTS Universal Printer Installer

Install-UniversalPrinter.ps1 supports the nine existing Ricoh selections and fifteen additional selections in drivers-universal.json. It runs as SYSTEM in 64-bit Windows PowerShell on x64 Windows. The older scripts and catalogues remain available for existing deployments.

## NinjaOne setup

1. Copy Install-UniversalPrinter.ps1 into the NinjaOne Automation Library.
2. Run as System using 64-bit PowerShell.
3. Keep the variables ipAddress, printerName, printerModel, setDefaultPrinter, colourMode and duplexMode.
4. Add the exact keys from drivers-universal.json to the printerModel dropdown.

Before merging this PR, change the CatalogueUrl default in the script from /main/drivers-universal.json to /feature/ricoh-fleet-sources/drivers-universal.json. After merging, use the default /main/ URL. Legacy ZIP files are downloaded from main.

## Default printers

The SYSTEM installer logs a warning if setDefaultPrinter is Yes. Run Set-OTSDefaultPrinter.ps1 as the intended logged-in user with the same printerName after installation to set and verify the default. Windows automatic default printer management can subsequently change it.

## Packages

Existing ZIP packages are downloaded from the OTS repository and checked against SHA256. New Ricoh packages download directly from support.ricoh.com and are checked against SHA256 before extracting the ZIP payload without running the vendor EXE. The catalogue pins exact versions. Update the hash and validate the INF when changing a package. Review Ricoh licensing before deployment.

## Testing

Test an existing model such as Ricoh_IM_C2010 and a new one such as Ricoh_IM_C3010 on OTS-SANDBOX. Verify the queue, actual printer IP, colour and duplex settings, then print a physical duplex test. Test rerunning with the same queue name. Existing shared queues are protected from driver or port changes.

The model names, INF files and package hashes were checked against the downloaded archives. Windows installation and physical printing still require validation for each package family. IM CW2200 uses PostScript. M C240FW and ambiguous inventory labels remain unsupported pending verification.
