# Windows Day-0 Capture Scripts

**DEVELOPMENT STATUS: prepared, statically tested, and exercised on the target in both non-elevated and elevated metadata passes; ACPICA table capture and combined `iasl` decompilation completed, with platform topology review pending.**

These scripts perform a read-only metadata snapshot of the factory Windows environment. They do NOT install software, modify registry, change drivers, or alter UEFI variables.

## Prerequisites
- Windows PowerShell 5.1 (No PowerShell Core / 7 required)
- Administrator privileges (recommended for ACPI, Power, and Registry capture)
- Offline execution is fully supported and recommended.

## Usage (Preflight)
Run this first to verify compatibility and free space without changing anything:
```powershell
.\day0-capture.ps1 -Preflight -OutputPath E:\day0-metadata
```

## Usage (Pass 1)
```powershell
.\day0-capture.ps1 -OutputPath E:\day0-metadata
```

If `acpidump.exe` and `iasl.exe` are in a tools directory, add `-AcpiToolsPath <directory>`; the elevated capture discovers both, saves the binary tables, and runs the combined ASL decompilation.

## Usage (Pass 2 - Firmware/Driver Preservation)
```powershell
.\day0-capture.ps1 -OutputPath E:\day0-preservation -ExportDrivers -CopyFirmware
```

**Note:** The generated output may contain sensitive serials or proprietary blobs. Keep it secure and do not commit it to public version control.

## `power-profile.ps1`

Watts on battery, the twin of `scripts/linux/glymur-ssd/check-power.sh`: idle at the darkest
and the brightest screen, and with all cores busy, about 4 minutes. `-Connected` measures a
minute with everything plugged in and prints what the last sleeps cost and which devices
reported errors. It changes only the screen's brightness, and puts it back.
