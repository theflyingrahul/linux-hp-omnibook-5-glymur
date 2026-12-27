<#
Finishes the Fedora card in one go: asks once for administrator rights to
partition it (prepare-fedora-card.ps1), copies the prepared files, checks every
one, and says when it can be pulled out. Run it as yourself, from the repository:
  powershell -ExecutionPolicy Bypass -File scripts\windows\make-fedora-card.ps1 -Serial NNN -Size NNN
With -Offset it erases only the partition that starts there (Get-Partition shows
the offset) and leaves the rest of the disk alone, for a stick with other systems.
#>
param(
    [Parameter(Mandatory)][string]$Serial,
    [Parameter(Mandatory)][long]$Size,
    [long]$Offset = 0,
    [string]$Source = '.work\fedora\card'
)
$ErrorActionPreference = 'Stop'

# Writes 64 MB and reads them back past Windows' cache. A bad card, reader or
# port shows here and not halfway through 3 GB or, worse, in the installer.
function Test-Card([string]$Root) {
    $file = Join-Path $Root 'card-test.bin'
    $since = Get-Date
    $data = New-Object byte[] 1MB
    (New-Object Random).NextBytes($data)
    $sha = [Security.Cryptography.SHA256]::Create()
    $want = [BitConverter]::ToString($sha.ComputeHash($data))
    $why = $null
    $clock = [Diagnostics.Stopwatch]::StartNew()
    try {
        $f = New-Object IO.FileStream($file, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::None, [int]1MB, [IO.FileOptions]::WriteThrough)
        try {
            for ($i = 0; $i -lt 64; $i++) {
                $f.Write($data, 0, 1MB)
                if ($clock.Elapsed.TotalSeconds -gt 60) { throw "only $($i + 1) MB written in a minute" }
            }
        } finally { $f.Close() }
        $speed = 64 / $clock.Elapsed.TotalSeconds
        $f = New-Object IO.FileStream($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read, [int]1MB, [IO.FileOptions]0x20000000)
        try {
            for ($i = 0; $i -lt 64; $i++) {
                $n = $f.Read($data, 0, 1MB)
                if ($n -ne 1MB -or [BitConverter]::ToString($sha.ComputeHash($data)) -ne $want) { throw "MB $i came back damaged" }
            }
        } finally { $f.Close() }
        'The card passed: 64 MB written at {0:n0} MB/s and read back intact.' -f $speed | Out-Host
    } catch { $why = $_.Exception.Message }
    Remove-Item $file -ErrorAction SilentlyContinue
    $logged = @(Get-WinEvent -FilterHashtable @{LogName = 'System'; ProviderName = 'disk'; StartTime = $since} -ErrorAction SilentlyContinue |
        Where-Object { $_.Message -match "Harddisk$($d[0].Number)\\|Disk $($d[0].Number) " }).Count
    if ($why -or $logged) {
        throw "The card, its reader or the USB port is faulty ($why; Windows logged $logged disk errors). Try another port, then another reader, then another card."
    }
}

# The hash of what is on the card, not of what Windows still has in memory
function Get-CardHash([string]$File) {
    $f = New-Object IO.FileStream($File, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read, [int]1MB, [IO.FileOptions]0x20000000)
    $sha = [Security.Cryptography.SHA256]::Create()
    $buf = New-Object byte[] 1MB
    try {
        do {
            $n = $f.Read($buf, 0, 1MB)
            [void]$sha.TransformBlock($buf, 0, $n, $null, 0)
        } while ($n -eq 1MB)
    } finally { $f.Close() }
    [void]$sha.TransformFinalBlock($buf, 0, 0)
    ([BitConverter]::ToString($sha.Hash) -replace '-').ToLower()
}

$src = (Resolve-Path $Source).Path
$sums = "$src.sha256"
$log = Join-Path (Split-Path $src) 'card-setup.log'
if (-not (Test-Path $sums)) { throw "no $sums" }
$d = @(Get-Disk | Where-Object { $_.BusType -eq 'USB' -and "$($_.SerialNumber)".Trim() -eq $Serial -and $_.Size -eq $Size })
if ($d.Count -ne 1) { throw 'the card is not plugged in, or there are two like it' }
$all = @(Get-Partition -DiskNumber $d[0].Number -ErrorAction SilentlyContinue |
    Where-Object { -not $Offset -or $_.Offset -eq $Offset } | Get-Volume)
if ($Offset -and $all.Count -ne 1) { throw "no volume starts at $Offset" }
$v = $all | Where-Object { $_.FileSystemLabel -eq 'FEDORA45' }
# A whole card has both partitions, or an earlier try stopped halfway: start over
if (-not $v -or -not ($Offset -or ($all | Where-Object { $_.FileSystemLabel -eq 'SD' }))) {
    if ($v) { Test-Card "$($v.DriveLetter):\" }
    "Preparing disk $($d[0].Number), $($d[0].FriendlyName). Windows asks for permission now."
    Remove-Item $log -ErrorAction SilentlyContinue
    $s = Join-Path $PSScriptRoot 'prepare-fedora-card.ps1'
    Start-Process powershell.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$s`" -Number $($d[0].Number) -Serial $Serial -Size $Size -Offset $Offset -Log `"$log`""
    if (-not (Select-String -Path $log -Pattern '^RESULT: OK' -Quiet)) { Get-Content $log; throw 'partitioning failed. "Invalid Parameter" or a time-out here usually means a faulty card, reader or port.' }
    Start-Sleep 3
    $v = Get-Partition -DiskNumber $d[0].Number | Where-Object { -not $Offset -or $_.Offset -eq $Offset } |
        Get-Volume | Where-Object { $_.FileSystemLabel -eq 'FEDORA45' }
}
$dst = "$($v.DriveLetter):\"
Test-Card $dst
"Copying to $dst (3 GB) ..."
robocopy $src $dst /E /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "copying failed ($LASTEXITCODE)" }
Write-VolumeCache -DriveLetter $v.DriveLetter
'Checking every file ...'
$bad = 0; $n = 0
foreach ($line in Get-Content $sums) {
    $h, $f = $line -split '\s+\*?\./', 2
    $n++
    if ((Get-CardHash (Join-Path $dst $f)) -ne $h) { "DIFFERS: $f"; $bad++ }
}
if ($bad -or $n -lt 8) { throw "$bad of $n files are wrong" }
"RESULT: OK, $n files. Eject the card in Windows before pulling it out."
