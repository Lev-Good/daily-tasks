# Usage: run.ps1 -Body <test body> [-Script <path to DailyTasks.ps1>]. Exit code = number of failed checks.
param([string]$Body = 'snooze-midnight', [string]$Script = 'DailyTasks.ps1', [switch]$HebrewCalendar)
$utf8 = New-Object System.Text.UTF8Encoding($true)
$dir = Join-Path ([IO.Path]::GetTempPath()) ('snooze-' + [Guid]::NewGuid())
New-Item -ItemType Directory -Force -Path $dir | Out-Null
Copy-Item DailyTasks.ico -Destination $dir
$src = [IO.File]::ReadAllText((Resolve-Path $Script), [Text.Encoding]::UTF8)
# [datetime]::Today cannot be faked, so older versions are redirected to the fake clock.
$src = $src.Replace('[datetime]::Today', '(Get-Date).Date')
$src = $src.Replace('$script:App.Run()', '. (Join-Path $PSScriptRoot ''body.ps1'')')
if ($HebrewCalendar) {
    $line = "`nSet-GregorianCulture`n"
    if (-not $src.Replace("`r", '').Contains($line)) { Write-Host 'FAIL  Set-GregorianCulture is not called'; exit 98 }
    $src = $src.Replace("`r", '').Replace($line, @'

$hc = New-Object System.Globalization.CultureInfo('he-IL'); $hc.DateTimeFormat.Calendar = New-Object System.Globalization.HebrewCalendar
[System.Threading.Thread]::CurrentThread.CurrentCulture = $hc
$script:RawToday = (Get-Date).ToString('yyyy-MM-dd')
Set-GregorianCulture

'@)
}
[IO.File]::WriteAllText("$dir\DailyTasks.ps1", $src, $utf8)
[IO.File]::WriteAllText("$dir\body.ps1", [IO.File]::ReadAllText((Resolve-Path "tools\tests\$Body.body.ps1"), [Text.Encoding]::UTF8), $utf8)
[IO.File]::WriteAllText("$dir\settings.json", '{"SampleAdded":true,"Sound":false}', $utf8)
$p = Start-Process powershell.exe -PassThru -NoNewWindow -ArgumentList '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', "$dir\DailyTasks.ps1", '--autostart'
$null = $p.Handle
if (-not $p.WaitForExit(120000)) { $p.Kill(); Write-Host 'FAIL  timed out'; exit 99 }
exit $p.ExitCode
