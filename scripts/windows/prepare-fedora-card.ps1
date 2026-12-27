<#
Erases one card and gives it a 16 GB FAT32 partition FEDORA45, which the
laptop's firmware can start from, and an exFAT partition for the rest. Run
elevated. It stops unless the disk is a USB disk of exactly the given number,
serial number and size, so that no other disk can be hit.
  prepare-fedora-card.ps1 -Number N -Serial NNN -Size NNN -Log FILE
With -Offset it formats only the partition that starts there.
#>
param(
    [Parameter(Mandatory)][int]$Number,
    [Parameter(Mandatory)][string]$Serial,
    [Parameter(Mandatory)][long]$Size,
    [Parameter(Mandatory)][string]$Log,
    [long]$Offset = 0
)
$ErrorActionPreference = 'Stop'
Start-Transcript -Path $Log -Force | Out-Null
try {
    $d = Get-Disk -Number $Number
    if ($d.BusType -ne 'USB' -or $d.IsBoot -or $d.IsSystem) { throw "disk $Number is not a plain USB disk" }
    if ($d.SerialNumber.Trim() -ne $Serial -or $d.Size -ne $Size) { throw "disk $Number is another disk: $($d.SerialNumber) $($d.Size)" }
    if ($Offset) {
        $p = @(Get-Partition -DiskNumber $Number | Where-Object { $_.Offset -eq $Offset })
        if ($p.Count -ne 1 -or $p[0].Size -lt 4GB -or $p[0].Size -gt 32GB) { throw "no partition of 4 to 32 GB starts at $Offset" }
        if ($p[0].IsActive) { throw 'this is the partition the stick starts from' }
        "Formatting only partition $($p[0].PartitionNumber), $($p[0].DriveLetter):, $($p[0].Size) bytes"
        Set-Partition -DiskNumber $Number -PartitionNumber $p[0].PartitionNumber -MbrType 12
        Format-Volume -Partition $p[0] -FileSystem FAT32 -NewFileSystemLabel 'FEDORA45' -Confirm:$false | Out-Null
        Get-Partition -DiskNumber $Number | Format-Table PartitionNumber, DriveLetter, Type, Offset, Size -AutoSize
        'RESULT: OK'
        return
    }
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
