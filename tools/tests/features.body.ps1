# Dot-sourced inside Init-App in place of $script:App.Run(). Fake clock: Tuesday 2026-03-03, 12:00.
$script:fails = 0
function Check([string]$what, [bool]$ok) { if ($ok) { Write-Host "PASS  $what" } else { Write-Host "FAIL  $what"; $script:fails++ } }
$global:FakeNow = [datetime]'2026-03-03T12:00:00'
function global:Get-Date { $global:FakeNow }
function At([string]$when) { $global:FakeNow = [datetime]$when; On-Tick }
function T($id, $time, $repeat, $date, $every = 0, $remind = 0) {
    [pscustomobject]@{ Id = $id; Title = $id; Description = ''; Time = $time; Repeat = $repeat; Days = @(); Date = $date; Every = $every; Completed = @{}; Notify = $true; Sound = $false; RemindBefore = $remind }
}
function CloseAll { foreach ($w in @($script:OpenToasts)) { Close-Toast $w } }
function Views { @($script:TaskList.ItemsSource) }
function Reset-State { CloseAll; $script:NotifiedIds = @{}; $script:Snoozed = @{} }
function Quick([string]$text, [string]$expected) {
    $q = ConvertFrom-QuickText $text
    $got = "$($q.Title)|$($q.Date)|$($q.Time)|$($q.Repeat)|$($q.Days -join ',')|$($q.Every)"
    Check "quick: $text" ($got -eq $expected)
    if ($got -ne $expected) { Write-Host "      got $got" }
}
function Celebrate-Confetti {}
try {
    $script:SoundEnabled = $false
    Reset-State

    # --- free text
    Quick 'לשלם ארנונה מחר 10:00' 'לשלם ארנונה|2026-03-04|10:00|Once||0'
    Quick 'לשלם ארנונה מחר' 'לשלם ארנונה|2026-03-04|09:00|Once||0'
    Quick 'שיחה ביום חמישי ב-16:30' 'שיחה|2026-03-05|16:30|Once||0'
    Quick 'שיחה יום שלישי 10:00' 'שיחה|2026-03-10|10:00|Once||0'
    Quick 'ויטמין כל יום 08:00' 'ויטמין|2026-03-03|08:00|Daily||0'
    Quick 'שיעור כל יום שני בשעה 20' 'שיעור|2026-03-03|20:00|Weekly|1|0'
    Quick 'השקיה כל 3 ימים 07:00' 'השקיה|2026-03-03|07:00|Interval||3'
    Quick 'שכירות כל חודש 09:00' 'שכירות|2026-03-03|09:00|Monthly||0'
    Quick 'קניות לשבת 18:00' 'קניות לשבת|2026-03-03|18:00|Once||0'
    Quick 'סתם משימה' 'סתם משימה|2026-03-03|12:30|Once||0'
    $script:Tasks = @(); $script:QuickBox.Text = 'ויטמין כל יום 08:00'; Add-QuickTask; On-Tick
    Check 'quick: a daily task whose hour passed starts tomorrow' ($script:OpenToasts.Count -eq 0)
    At '2026-03-04T08:00:30'
    Check 'quick: and reminds then' ($script:OpenToasts.Count -eq 1)

    # --- schedules
    $m = T 'm' '09:00' 'Monthly' '2026-01-31'
    Check 'monthly: the 31st falls on the last day' ((Test-TaskOnDate $m ([datetime]'2026-02-28')) -and (Test-TaskOnDate $m ([datetime]'2026-03-31')) -and -not (Test-TaskOnDate $m ([datetime]'2026-03-28')))
    Check 'monthly: not before the start date' (-not (Test-TaskOnDate $m ([datetime]'2025-12-31')))
    $y = T 'y' '09:00' 'Yearly' '2024-02-29'
    Check 'yearly: 29 February' ((Test-TaskOnDate $y ([datetime]'2026-02-28')) -and (Test-TaskOnDate $y ([datetime]'2028-02-29')) -and -not (Test-TaskOnDate $y ([datetime]'2026-03-28')))
    $i = T 'i' '09:00' 'Interval' '2026-03-01' 3
    Check 'interval: every 3 days' ((Test-TaskOnDate $i ([datetime]'2026-03-04')) -and -not (Test-TaskOnDate $i ([datetime]'2026-03-05')))

    # --- calendar files
    $global:FakeNow = [datetime]'2026-03-03T12:00:00'
    $script:Tasks = @($m, $y, $i, (T 'm5' '09:00' 'Monthly' '2026-01-05' 0 60))
    $out = Export-IcsText
    $script:Tasks = @()
    $r = Import-IcsText $out
    Check 'ics: new schedules survive a round trip' ($r.Added -eq 4 -and (($script:Tasks | ForEach-Object { "$($_.Repeat) $($_.Date) $($_.Every) $($_.RemindBefore)" }) -join ';') -eq 'Monthly 2026-01-31 0 0;Yearly 2024-02-29 0 0;Interval 2026-03-01 3 0;Monthly 2026-01-05 0 60')

    # --- overdue tasks stay on the list
    Reset-State
    $script:Tasks = @((T 'yesterday' '10:00' 'Once' '2026-03-02'), (T 'old' '10:00' 'Once' '2025-12-01'), (T 'today' '18:00' 'Once' '2026-03-03'))
    $script:Filter = 'today'; Refresh-List
    Check 'overdue: yesterday is listed first, very old is not' (((Views).Id -join ',') -eq 'yesterday,today' -and (Views)[0].HeaderText -eq 'באיחור')
    Mark-TaskDone 'yesterday' $true -Silent
    Check 'overdue: done moves it to the done group for today' ((@(Views | Where-Object { $_.Id -eq 'yesterday' })[0]).IsDone)
    $global:FakeNow = [datetime]'2026-03-04T12:00:00'; Refresh-List
    Check 'overdue: and it is gone the next day' (((Views).Id -join ',') -eq 'today')

    # --- delete and undo
    $script:Tasks = @((T 'a' '10:00' 'Daily' ''), (T 'b' '10:00' 'Daily' ''), (T 'c' '10:00' 'Daily' ''))
    $script:Tasks[1] | Add-Member -NotePropertyName ExternalId -NotePropertyValue 'todoist:77'
    Remove-Task 'b'
    Check 'delete: at once, with an undo bar' (($script:Tasks.Id -join ',') -eq 'a,c' -and $script:UndoBar.Visibility -eq 'Visible' -and $script:TodoistHidden -contains '77')
    Undo-Remove
    Check 'undo: the task is back in its place' (($script:Tasks.Id -join ',') -eq 'a,b,c' -and $script:UndoBar.Visibility -eq 'Collapsed' -and $script:TodoistHidden -notcontains '77')

    # --- backups
    $dir = Join-Path $PSScriptRoot 'backups'
    if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
    Save-Tasks
    foreach ($n in 1..9) { $global:FakeNow = ([datetime]'2026-03-10').AddDays($n); $script:BackupDay = ''; Backup-Tasks }
    Check 'backup: the last seven days are kept' (@(Get-Backups).Count -eq 7 -and @(Get-Backups)[0].Name -eq 'tasks-2026-03-19.json')
    $script:Tasks = @(); Save-Tasks
    Check 'backup: restore' ((Restore-Backup @(Get-Backups)[0].FullName) -and ($script:Tasks.Id -join ',') -eq 'a,b,c')
    [IO.File]::WriteAllText((Join-Path $dir 'bad.json'), '[{')
    Check 'backup: a damaged file changes nothing' (-not (Restore-Backup (Join-Path $dir 'bad.json')) -and $script:Tasks.Count -eq 3)
    Show-BackupMenu
    Check 'backup: menu lists the days' ($script:CardMenu.Items.Count -eq 7 -and $script:CardMenu.Items[0].Header -like '19/03/2026*3*')
    $script:CardMenu.IsOpen = $false

    # --- reminders a day before, snooze until the morning
    Reset-State
    $script:Tasks = @((T 'exam' '10:00' 'Once' '2026-04-02' 0 1440))
    At '2026-04-01T09:59:00'
    Check 'day before: silent earlier' ($script:OpenToasts.Count -eq 0)
    At '2026-04-01T10:00:30'
    Check 'day before: reminds' ($script:OpenToasts.Count -eq 1)
    CloseAll; $script:NotifiedIds = @{}; Load-Settings; $missed = @(Initialize-Notified); On-Tick
    Check 'day before: not repeated after a restart' ($missed.Count -eq 0 -and $script:OpenToasts.Count -eq 0)
    $global:FakeNow = [datetime]'2026-04-02T08:00:00'
    $script:NotifiedIds = @{}; Load-Settings; $missed = @(Initialize-Notified); On-Tick
    Check 'day before: a restart on the day itself does not call it missed' ($missed.Count -eq 0 -and $script:OpenToasts.Count -eq 0)

    Reset-State
    $script:Tasks = @((T 's' '20:00' 'Once' '2026-04-05'))
    At '2026-04-05T20:00:30'
    Snooze-Toast @($script:OpenToasts)[0] 0
    At '2026-04-06T07:59:00'
    Check 'snooze: quiet until the morning' ($script:OpenToasts.Count -eq 0)
    At '2026-04-06T08:01:00'
    Check 'snooze: back at 08:00' ($script:OpenToasts.Count -eq 1)
    CloseAll

    # --- dialog: notes and a repeating schedule
    $global:FakeNow = [datetime]'2026-03-03T12:00:00'
    $script:Tasks = @((T 'e' '10:00' 'Interval' '2026-03-01' 4 1440)); $script:Tasks[0].Description = "one`ntwo"
    $script:t = New-Object System.Windows.Threading.DispatcherTimer
    $script:t.Interval = [TimeSpan]::FromMilliseconds(500)
    $script:t.Add_Tick({ $script:t.Stop(); & $script:DlgSaveAction })
    $script:t.Start(); Show-TaskDialog $script:Tasks[0]
    $e = $script:Tasks[0]
    Check 'dialog: saving without changes keeps everything' ("$($e.Repeat) $($e.Date) $($e.Every) $($e.RemindBefore) $($e.Time)" -eq 'Interval 2026-03-01 4 1440 10:00' -and $e.Description -eq "one`ntwo")
    $script:t.Start(); $q = ConvertFrom-QuickText 'שיעור כל יום שני 20:00'; Show-TaskDialog $null $q.Title '' $q
    Check 'dialog: continues a quick entry' ($script:Tasks.Count -eq 2 -and $script:Tasks[1].Repeat -eq 'Weekly' -and ($script:Tasks[1].Days -join ',') -eq '1' -and $script:Tasks[1].Time -eq '20:00')

    # --- theme
    Set-ThemeMode 'light'; $card = $script:Window.FindResource('T_CARD').Color.ToString()
    Set-ThemeMode 'dark'
    Check 'theme: switches at once' ($card -eq '#FFFFFFFF' -and $script:QuickBox.Foreground.Color.ToString() -eq '#FFE7E9EF')

    # --- update file
    $f = Join-Path $PSScriptRoot 'setup.bin'; [IO.File]::WriteAllText($f, 'abc')
    $good = 'sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
    Check 'update: matching checksum is accepted' (Test-InstallerDigest $f $good)
    [IO.File]::WriteAllText($f, 'abd')
    Check 'update: changed file or missing checksum is refused' (-not (Test-InstallerDigest $f $good) -and -not (Test-InstallerDigest $f ''))
} catch {
    Write-Host "FAIL  test crashed: $($_.Exception.Message) $($_.ScriptStackTrace)"; $script:fails++
}
[Environment]::Exit($script:fails)
