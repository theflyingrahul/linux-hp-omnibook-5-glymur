# Power on battery, the Windows twin of scripts/linux/glymur-ssd/check-power.sh.
#   powershell -ExecutionPolicy Bypass -File scripts\windows\power-profile.ps1
#   ... -Connected    only a minute idle, then what the last sleeps cost and which
#                     devices reported errors: for a test with everything plugged in
# Changes only the screen's brightness, and puts it back. Windows PowerShell 5.1.
param([switch]$Connected, [int]$Seconds = 40)
$ErrorActionPreference = 'Stop'

function Get-Battery { Get-CimInstance -Namespace root/wmi -ClassName BatteryStatus | Select-Object -First 1 }
function Set-Brightness([int]$Level) {
    $m = Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBrightnessMethods | Select-Object -First 1
    Invoke-CimMethod -InputObject $m -MethodName WmiSetBrightness -Arguments @{ Timeout = [uint32]0; Brightness = [byte]$Level } | Out-Null
}
# The battery's reading lags, so the first 20 s do not count
function Measure-Phase([string]$Name, [int]$Length) {
    Start-Sleep -Seconds 20
    $watts = @(); $meter = @(); $clock = @()
    $end = (Get-Date).AddSeconds($Length)
    while ((Get-Date) -lt $end) {
        $s = (Get-Counter '\Energy Meter(*)\Power', '\Processor Information(_Total)\% Processor Performance' -SampleInterval 4).CounterSamples
        $meter += $s | Where-Object { $_.Path -like '*energy meter*' }
        $clock += ($s | Where-Object { $_.Path -like '*performance' }).CookedValue
        $watts += (Get-Battery).DischargeRate / 1000
    }
    $line = '{0,-22} battery {1,5:N2} W |' -f $Name, ($watts | Measure-Object -Average).Average
    foreach ($n in 'system', 'soc', 'cpu_cluster_0', 'cpu_cluster_1', 'gpu', 'usbc_total') {
        $v = ($meter | Where-Object InstanceName -eq $n | Measure-Object CookedValue -Average).Average / 1000
        $line += ' {0} {1:N2}' -f $n, $v
    }
    $line + (' | CPU {0:N0} % of its base speed' -f ($clock | Measure-Object -Average).Average)
}

if ((Get-Battery).PowerOnline) { Write-Output 'Unplug the charger first.'; exit 1 }
'USB devices:'
Get-PnpDevice -PresentOnly | Where-Object InstanceId -match '^USB\\VID' | ForEach-Object { "  $($_.FriendlyName) ($($_.Status))" } | Sort-Object -Unique
'monitors: ' + (@(Get-PnpDevice -PresentOnly -Class Monitor | ForEach-Object FriendlyName) -join ', ')

if ($Connected) {
    'Hands off for a minute.'
    Measure-Phase 'everything connected' $Seconds
    $xml = Join-Path $env:TEMP 'power-profile-battery.xml'
    powercfg /batteryreport /xml /duration 1 /output $xml | Out-Null
    [xml]$r = Get-Content $xml; Remove-Item $xml
    'last sleeps on battery of 4 minutes or more:'
    $r.BatteryReport.RecentUsage.UsageEntry |
        Where-Object { $_.EntryType -eq 'ConnectedStandby' -and $_.Ac -eq '0' -and [double]$_.Duration -ge 2.4e9 } |
        Select-Object -Last 4 | ForEach-Object {
            $h = [double]$_.Duration / 3.6e10
            '  {0}  {1,4:N0} min  {2:N2} W' -f $_.LocalTimestamp, ($h * 60), ([double]$_.Discharge / 1000 / $h)
        }
    'USB, disk and display errors and warnings of the last hour:'
    $e = Get-WinEvent -FilterHashtable @{ LogName = 'System'; Level = 1, 2, 3; StartTime = (Get-Date).AddHours(-1) } -ErrorAction SilentlyContinue |
        Where-Object ProviderName -match 'usb|ucx|ucm|disk|storahci|stornvme|display|qcdx|kernel-pnp|kernel-power'
    if ($e) { $e | Group-Object ProviderName, Id | ForEach-Object { "  $($_.Count) x $($_.Name)" } } else { '  none' }
    exit 0
}

$old = (Get-CimInstance -Namespace root/wmi -ClassName WmiMonitorBrightness | Select-Object -First 1).CurrentBrightness
$load = @()
try {
    'Hands off for 4 minutes. Watts:'
    Set-Brightness 0; Measure-Phase 'idle, darkest' $Seconds
    Set-Brightness 100; Measure-Phase 'idle, brightest' 30
    Set-Brightness 0
    $load = 1..[Environment]::ProcessorCount | ForEach-Object {
        Start-Process powershell.exe -PassThru -WindowStyle Hidden -ArgumentList '-NoProfile', '-Command', 'while ($true) { }'
    }
    Measure-Phase 'full load, all cores' 45
} finally {
    $load | ForEach-Object { Stop-Process -Id $_.Id -Force -Confirm:$false -ErrorAction SilentlyContinue }
    Set-Brightness $old
}
