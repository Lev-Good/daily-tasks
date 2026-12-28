# Dot-sourced inside Init-App in place of $script:App.Run().
$script:fails = 0
function Check([string]$what, [bool]$ok) { if ($ok) { Write-Host "PASS  $what" } else { Write-Host "FAIL  $what"; $script:fails++ } }
function Pump([int]$ms) {
    $f = New-Object System.Windows.Threading.DispatcherFrame
    $t = New-Object System.Windows.Threading.DispatcherTimer
    $t.Interval = [TimeSpan]::FromMilliseconds($ms)
    $script:pf = $f; $script:pt = $t
    $t.Add_Tick({ $script:pt.Stop(); $script:pf.Continue = $false })
    $t.Start()
    [System.Windows.Threading.Dispatcher]::PushFrame($f)
}
function WaitSync { foreach ($i in 1..120) { if ($null -eq $script:TodoistJob) { return }; Pump 500 } }
function Find($ext) { @($script:Tasks | Where-Object { $_.ExternalId -eq $ext }) | Select-Object -First 1 }

try {
    # --- calendar files
    $tomorrow = (Get-Date).AddDays(1).ToString('yyyyMMdd')
    $ics = @"
BEGIN:VCALENDAR
BEGIN:VEVENT
UID:a
DTSTART:${tomorrow}T083000
SUMMARY:שיעור\, פרק א
DESCRIPTION:שורה ראשונה\nשורה
  שנייה
BEGIN:VALARM
TRIGGER:-PT10M
DESCRIPTION:אחר
END:VALARM
END:VEVENT
BEGIN:VEVENT
UID:b
DTSTART;TZID=Asia/Jerusalem:20200105T070000
RRULE:FREQ=WEEKLY;BYDAY=SU,TU
SUMMARY:שבועי
END:VEVENT
BEGIN:VTODO
UID:c
DUE;VALUE=DATE:$tomorrow
SUMMARY:ללא שעה
END:VTODO
BEGIN:VEVENT
UID:d
DTSTART:${tomorrow}T090000
RRULE:FREQ=MONTHLY;BYDAY=1MO
SUMMARY:חודשי
END:VEVENT
BEGIN:VEVENT
UID:e
DTSTART:20200101T090000
SUMMARY:ישן
END:VEVENT
END:VCALENDAR
"@
    $script:Tasks = @()
    $r = Import-IcsText $ics
    Check 'ics: 3 imported, 2 skipped' ($r.Added -eq 3 -and $r.Skipped -eq 2)
    $a = Find 'ics:a'
    Check 'ics: title, folded description, time, reminder' ($a.Title -eq 'שיעור, פרק א' -and $a.Description -eq "שורה ראשונה`nשורה שנייה" -and $a.Time -eq '08:30' -and $a.RemindBefore -eq 10)
    Check 'ics: weekly days' ((Find 'ics:b').Repeat -eq 'Weekly' -and ((Find 'ics:b').Days -join ',') -eq '0,2')
    Check 'ics: date only is quiet' ((Find 'ics:c').Notify -eq $false)
    Check 'ics: importing again adds nothing' ((Import-IcsText $ics).Added -eq 0)

    $out = Export-IcsText
    Check 'ics: exported lines are at most 75 bytes' (@($out -split "`r`n" | Where-Object { [Text.Encoding]::UTF8.GetByteCount($_) -gt 75 }).Count -eq 0)
    Check 'ics: own export is not imported twice' ((Import-IcsText $out).Added -eq 0)
    $script:Tasks = @()
    $r2 = Import-IcsText $out
    $back = @($script:Tasks | Where-Object { $_.Title -eq 'שיעור, פרק א' })[0]
    Check 'ics: round trip' ($r2.Added -eq 3 -and $back.Time -eq '08:30' -and $back.RemindBefore -eq 10 -and $back.Description -eq $a.Description)

    # --- settings are rewritten, not only created
    $script:ThemeMode = 'dark'; Save-Settings
    $script:ThemeMode = 'light'; Save-Settings
    Check 'settings: second save lands on disk' ((Get-Content $script:SettingsFile -Raw | ConvertFrom-Json).Theme -eq 'light')

    # --- Todoist against a local stand-in server
    $port = 8765
    $log = Join-Path $PSScriptRoot 'posts.log'
    $server = Start-Job -ArgumentList $port, $log, (Get-Date).AddDays(1).ToString('yyyy-MM-dd') -ScriptBlock {
        param($port, $log, $day)
        $l = New-Object System.Net.HttpListener
        $l.Prefixes.Add("http://localhost:$port/"); $l.Start()
        $closed = @{}
        while ($true) {
            $c = $l.GetContext(); $q = $c.Request
            if ($q.Url.AbsolutePath -eq '/quit') { $c.Response.Close(); $l.Stop(); break }
            $code = 200; $body = ''
            if ($q.Headers['Authorization'] -ne 'Bearer good') { $code = 401 }
            elseif ($q.HttpMethod -eq 'POST') {
                Add-Content -Path $log -Value $q.Url.AbsolutePath
                if ($q.Url.AbsolutePath -match '/tasks/(\w+)/close') { $closed[$Matches[1]] = $true }
                $code = 204
            } else {
                $one = @{ id = 't1'; content = 'משימה מהענן'; description = ''; due = @{ date = "${day}T10:15:00"; is_recurring = $false } }
                $two = @{ id = 't2'; content = 'בלי שעה'; description = ''; due = @{ date = $day; is_recurring = $false } }
                $three = @{ id = 't3'; content = 'בלי תאריך'; description = ''; due = $null }
                if ($q.QueryString['cursor']) { $page = @{ results = @($two, $three); next_cursor = $null } }
                else { $page = @{ results = @($one); next_cursor = 'p2' } }
                $page.results = @($page.results | Where-Object { -not $closed[$_.id] })
                $body = ConvertTo-Json -InputObject $page -Depth 6
            }
            $c.Response.StatusCode = $code
            if ($code -ne 204) {
                $bytes = [Text.Encoding]::UTF8.GetBytes($body)
                $c.Response.ContentType = 'application/json'
                $c.Response.OutputStream.Write($bytes, 0, $bytes.Length)
            }
            $c.Response.Close()
        }
    }
    Start-Sleep -Seconds 4
    $script:Tasks = @(); $script:TodoistBase = "http://localhost:$port/api/v1"
    $script:TodoistToken = Protect-Token 'good'
    Check 'todoist: token is stored encrypted' ($script:TodoistToken -ne 'good' -and (Unprotect-Token $script:TodoistToken) -eq 'good')
    Start-TodoistSync; WaitSync
    Check 'todoist: both pages, Hebrew intact' ($script:Tasks.Count -eq 2 -and (Find 'todoist:t1').Title -eq 'משימה מהענן')
    Check 'todoist: time kept; no time means quiet' ((Find 'todoist:t1').Time -eq '10:15' -and (Find 'todoist:t2').Notify -eq $false)
    Mark-TaskDone (Find 'todoist:t1').Id $true -Silent; WaitSync
    Check 'todoist: check is sent as close' ((Get-Content $log) -contains '/api/v1/tasks/t1/close' -and $script:TodoistPendingClose.Count -eq 0)
    Check 'todoist: ticked task stays for today' ($null -ne (Find 'todoist:t1'))

    $script:TodoistBase = 'http://localhost:9/api/v1'
    Mark-TaskDone (Find 'todoist:t2').Id $true -Silent; WaitSync
    Check 'todoist: offline check stays queued' ($script:TodoistPendingClose -contains 't2' -and $null -ne (Find 'todoist:t2'))
    $script:TodoistPendingClose = @(); Load-Settings
    Check 'todoist: queue survives a restart' ($script:TodoistPendingClose -contains 't2')
    $script:TodoistBase = "http://localhost:$port/api/v1"
    Start-TodoistSync; WaitSync
    Check 'todoist: queued check is sent when back online' ((Get-Content $log) -contains '/api/v1/tasks/t2/close' -and $script:TodoistPendingClose.Count -eq 0)

    Check 'ui: settings buttons exist' ($null -ne $script:TodoistBtn -and $script:TodoistBtn.Content -eq 'חיבור ל-Todoist' -or $script:TodoistBtn.Content -eq 'סנכרון Todoist')
    Disconnect-Todoist
    Check 'todoist: disconnect keeps tasks as local' ($script:Tasks.Count -eq 2 -and -not (Find 'todoist:t1') -and -not $script:TodoistToken)
    # Stop-Job cannot interrupt a blocking GetContext, so ask the server to quit.
    try { $null = Invoke-WebRequest -UseBasicParsing -Uri "http://localhost:$port/quit" -TimeoutSec 5 } catch {}
} catch {
    Write-Host "FAIL  test crashed: $($_.Exception.Message) $($_.ScriptStackTrace)"; $script:fails++
}
[Environment]::Exit($script:fails)
