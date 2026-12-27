<#
Erases one card and gives it a 16 GB FAT32 partition FEDORA45, which the
laptop's firmware can start from, and an exFAT partition for the rest. Run
elevated. It stops unless the disk is a USB disk of exactly the given number,
serial number and size, so that no other disk can be hit.
  prepare-fedora-card.ps1 -Number N -Serial NNN -Size NNN -Log FILE
#>
param(
    [Parameter(Mandatory)][int]$Number,
    [Parameter(Mandatory)][string]$Serial,
    [Parameter(Mandatory)][long]$Size,
    [Parameter(Mandatory)][string]$Log
)
$ErrorActionPreference = 'Stop'
Start-Transcript -Path $Log -Force | Out-Null
try {
    $d = Get-Disk -Number $Number
    if ($d.BusType -ne 'USB' -or $d.IsBoot -or $d.IsSystem) { throw "disk $Number is not a plain USB disk" }
    if ($d.SerialNumber.Trim() -ne $Serial -or $d.Size -ne $Size) { throw "disk $Number is another disk: $($d.SerialNumber) $($d.Size)" }
    if ($d.FriendlyName -match 'SanDisk') { throw 'this is the boot stick' }
    "Erasing disk ${Number}: $($d.FriendlyName), $($d.Size) bytes"
    Clear-Disk -Number $Number -RemoveData -RemoveOEM -Confirm:$false
    if ((Get-Disk -Number $Number).PartitionStyle -eq 'RAW') { Initialize-Disk -Number $Number -PartitionStyle MBR }
    $p = New-Partition -DiskNumber $Number -Size 16GB -MbrType FAT32 -IsActive -AssignDriveLetter
    Format-Volume -Partition $p -FileSystem FAT32 -NewFileSystemLabel 'FEDORA45' -Confirm:$false | Out-Null
    $q = New-Partition -DiskNumber $Number -UseMaximumSize -AssignDriveLetter
    Format-Volume -Partition $q -FileSystem exFAT -NewFileSystemLabel 'SD' -Confirm:$false | Out-Null
    Get-Partition -DiskNumber $Number | Format-Table PartitionNumber, DriveLetter, Type, Size -AutoSize
    'RESULT: OK'
} catch {
    "RESULT: FAILED: $_"
} finally {
    Stop-Transcript | Out-Null
}
