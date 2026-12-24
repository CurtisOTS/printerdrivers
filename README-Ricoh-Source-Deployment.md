# Ricoh direct-download deployment

The new catalogue contains 15 additional model selections. Packages download directly from Ricoh over HTTPS and are pinned by SHA256. No Ricoh binaries are committed. Review the applicable Ricoh licence terms before deployment.

## Testing

Run Install-RicohFromSource.ps1 in elevated 64-bit Windows PowerShell on an x64 test device. Set the same Ninja environment variables as the existing installer.

| Variable | Example |
| --- | --- |
| ipAddress | 10.0.0.101 |
| printerName | Reception Ricoh |
| printerModel | Ricoh_IM_C3010 |
| colourMode | Colour |
| duplexMode | TwoSidedLongEdge |
| setDefaultPrinter | No |

The script defaults to the catalogue on main. Before merging, pass -SourceUrl with the raw URL of the catalogue on this branch when testing. The script expects a local TCP/IP queue and reports requested user defaults as pending. Set the user's default printer separately in their session.

The source script is separate from the existing installer and drivers.json. Existing selections remain unchanged. Add the new model keys from ricoh-driver-sources.json to the Ninja dropdown when testing.

## Notes

- IM CW2200 uses the Ricoh PostScript driver. Check device compatibility and options before deployment.
- M C240FW's available download is a RAR/MSI package and is not supported by this ZIP-based installer. It remains pending.
- C2500H appears in Ricoh documentation as a toner designation. Confirm the actual printer model before mapping it to IM C2500.
- C4500LT and other ambiguous inventory names need confirmation.
- The SHA256 values are for the downloaded Ricoh EXE files, not extracted archives. A changed upstream package requires review and a new hash.
- Driver names and INF entries were checked against the downloaded packages. Windows installation, printing and device-specific duplex behaviour still require testing on OTS-SANDBOX.
