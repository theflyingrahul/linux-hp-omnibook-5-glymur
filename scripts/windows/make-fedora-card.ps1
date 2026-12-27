<#
Finishes the Fedora card in one go: asks once for administrator rights to
partition it (prepare-fedora-card.ps1), copies the prepared files, checks every
one, and says when it can be pulled out. Run it as yourself, from the repository:
  powershell -ExecutionPolicy Bypass -File scripts\windows\make-fedora-card.ps1 -Serial NNN -Size NNN
#>
param(
    [Parameter(Mandatory)][string]$Serial,
    [Parameter(Mandatory)][long]$Size,
    [string]$Source = '.work\fedora\card'
)
$ErrorActionPreference = 'Stop'
$src = (Resolve-Path $Source).Path
$sums = "$src.sha256"
$log = Join-Path (Split-Path $src) 'card-setup.log'
if (-not (Test-Path $sums)) { throw "no $sums" }
$d = @(Get-Disk | Where-Object { $_.BusType -eq 'USB' -and $_.SerialNumber.Trim() -eq $Serial -and $_.Size -eq $Size })
if ($d.Count -ne 1) { throw 'the card is not plugged in, or there are two like it' }
$v = Get-Partition -DiskNumber $d[0].Number -ErrorAction SilentlyContinue | Get-Volume | Where-Object { $_.FileSystemLabel -eq 'FEDORA45' }
if (-not $v) {
    "Partitioning disk $($d[0].Number), $($d[0].FriendlyName). Windows asks for permission now."
    Remove-Item $log -ErrorAction SilentlyContinue
    $s = Join-Path $PSScriptRoot 'prepare-fedora-card.ps1'
    Start-Process powershell.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$s`" -Number $($d[0].Number) -Serial $Serial -Size $Size -Log `"$log`""
    if (-not (Select-String -Path $log -Pattern '^RESULT: OK' -Quiet)) { Get-Content $log; throw 'partitioning failed' }
    Start-Sleep 3
    $v = Get-Partition -DiskNumber $d[0].Number | Get-Volume | Where-Object { $_.FileSystemLabel -eq 'FEDORA45' }
}
$dst = "$($v.DriveLetter):\"
"Copying to $dst (3 GB) ..."
robocopy $src $dst /E /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "copying failed ($LASTEXITCODE)" }
Write-VolumeCache -DriveLetter $v.DriveLetter
'Checking every file ...'
$bad = 0; $n = 0
foreach ($line in Get-Content $sums) {
    $h, $f = $line -split '\s+\*?\./', 2
    $n++
    if ((Get-FileHash (Join-Path $dst $f) -Algorithm SHA256).Hash -ne $h) { "DIFFERS: $f"; $bad++ }
}
if ($bad -or $n -lt 8) { throw "$bad of $n files are wrong" }
"RESULT: OK, $n files. Eject the card in Windows before pulling it out."
