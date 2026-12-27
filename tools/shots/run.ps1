$ErrorActionPreference = 'Stop'
$env:SHOTS_OUT = Join-Path $PWD 'shots'
New-Item -ItemType Directory -Force -Path $env:SHOTS_OUT | Out-Null
$today = (Get-Date).ToString('yyyy-MM-dd')
$utf8 = New-Object System.Text.UTF8Encoding($true)
function T($id, $title, $desc, $time, $done) {
    $c = @{}; if ($done) { $c[$today] = $true }
    @{ Id = $id; Title = $title; Description = $desc; Time = $time; Repeat = 'Daily'; Days = @(); Date = $today; Completed = $c; Notify = $true; Sound = $false; RemindBefore = 0 }
}
$tasks = @(
    (T '1' 'תפילת שחרית' '' '07:00' $true),
    (T '2' 'להתקשר לספק לגבי ההזמנה' 'לבדוק מועד אספקה' '23:30' $false),
    (T '3' 'דף יומי' '' '23:45' $false),
    (T '4' 'לשלם חשבון חשמל' 'עד סוף השבוע' '00:05' $false)
)
foreach ($theme in 'light', 'dark') {
    $env:SHOTS_THEME = $theme
    $dir = Join-Path $env:RUNNER_TEMP "app-$theme"
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Copy-Item DailyTasks.ico, tools/shots/capture.ps1 -Destination $dir
    $src = [IO.File]::ReadAllText((Join-Path $PWD 'DailyTasks.ps1'), [Text.Encoding]::UTF8)
    if ($src -notmatch '\$script:App\.Run\(\)') { throw 'startup line not found' }
    $src = $src.Replace('$script:App.Run()', '. (Join-Path $PSScriptRoot ''capture.ps1'')')
    [IO.File]::WriteAllText("$dir\DailyTasks.ps1", $src, $utf8)
    [IO.File]::WriteAllText("$dir\capture.ps1", [IO.File]::ReadAllText("$PWD\tools\shots\capture.ps1", [Text.Encoding]::UTF8), $utf8)
    [IO.File]::WriteAllText("$dir\tasks.json", (ConvertTo-Json -InputObject $tasks -Depth 4), $utf8)
    [IO.File]::WriteAllText("$dir\settings.json", (ConvertTo-Json @{ Theme = $theme; SampleAdded = $true; Sound = $false }), $utf8)
    $p = Start-Process powershell.exe -PassThru -NoNewWindow -ArgumentList '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', "$dir\DailyTasks.ps1", '--show'
    if (-not $p.WaitForExit(120000)) { $p.Kill(); Write-Host "$theme timed out" }
    Get-Content "$dir\error.log" -Encoding UTF8 -ErrorAction SilentlyContinue
}
