# Dot-sourced inside Init-App in place of $script:App.Run(). Fake clock where time matters.
$script:fails = 0
function Check([string]$what, [bool]$ok) { if ($ok) { Write-Host "PASS  $what" } else { Write-Host "FAIL  $what"; $script:fails++ } }
$global:FakeNow = [datetime]'2026-03-03T12:00:00'
function global:Get-Date { $global:FakeNow }
function T($id, $time, $repeat, $date) {
    [pscustomobject]@{ Id = $id; Title = $id; Description = ''; Time = $time; Repeat = $repeat; Days = @(); Date = $date; Completed = @{}; Notify = $true; Sound = $false; RemindBefore = 0 }
}
function CloseAll { foreach ($w in @($script:OpenToasts)) { Close-Toast $w } }
function View($id) { @($script:TaskList.ItemsSource | Where-Object { $_.Id -eq $id })[0] }
function Celebrate-Confetti {}
try {
    CloseAll
    $script:SoundEnabled = $false

    # --- tasks.json
    [IO.File]::WriteAllText($script:DataFile, '[{"Id":"a","Title":"old","Time":"08:00","Repeat":"Daily"},{"Id":"b","Title":"full","Time":"09:00","Repeat":"Daily","Completed":{"2026-03-01":true}}]')
    Load-Tasks
    Check 'load: a task with missing fields does not empty the list' ($script:Tasks.Count -eq 2 -and $script:Tasks[0].Notify -and $script:Tasks[0].Completed.Count -eq 0 -and $script:Tasks[1].Completed.Count -eq 1)
    Save-Tasks; Load-Tasks
    Check 'load: survives a save and reload' ($script:Tasks.Count -eq 2 -and $script:Tasks[1].Completed.ContainsKey('2026-03-01'))
    [IO.File]::WriteAllText($script:DataFile, '[{"Id":"a","Tit')
    Load-Tasks; Save-Tasks
    Check 'load: a damaged file is kept as a backup' ($script:TasksBackup -and [IO.File]::ReadAllText($script:TasksBackup) -eq '[{"Id":"a","Tit')
    $script:TasksBackup = ''
    [IO.File]::WriteAllText($script:DataFile, '[]'); Load-Tasks
    Check 'load: an empty list is not an error' ($script:Tasks.Count -eq 0 -and -not $script:TasksBackup)

    # --- times
    Check 'time: 24:00 and 25:10 are rejected' ($null -eq (Get-TimeSpanSafe '24:00') -and $null -eq (Get-TimeSpanSafe '25:10'))
    Check 'time: 00:00 and 23:59 are valid' ($null -ne (Get-TimeSpanSafe '00:00') -and $null -ne (Get-TimeSpanSafe '23:59'))

    # --- quick add
    $global:FakeNow = [datetime]'2026-03-03T23:45:00'
    $script:QuickBox.Text = 'late'; Add-QuickTask
    Check 'quick add: 23:45 plus half an hour is tomorrow' ($script:Tasks[0].Time -eq '00:15' -and $script:Tasks[0].Date -eq '2026-03-04')
    On-Tick
    Check 'quick add: it does not remind right away' ($script:OpenToasts.Count -eq 0)
    $script:QuickBox.Text = 'call 9:05'; Add-QuickTask
    Check 'quick add: typed time' ($script:Tasks[1].Title -eq 'call' -and $script:Tasks[1].Time -eq '09:05' -and $script:Tasks[1].Date -eq '2026-03-03')
    CloseAll

    # --- one-time tasks
    $global:FakeNow = [datetime]'2026-03-03T12:00:00'
    $script:Tasks = @((T 'past' '10:00' 'Once' '2026-03-03'), (T 'next' '10:00' 'Once' '2026-03-04')); $script:NotifiedIds = @{}; $script:Snoozed = @{}
    $script:Filter = 'all'
    Mark-TaskDone 'past' $true -Silent; Mark-TaskDone 'next' $true -Silent
    $global:FakeNow = [datetime]'2026-03-04T10:01:00'
    On-Tick; Refresh-List
    Check 'once: still done the next day' ((View 'past').IsDone)
    Check 'once: ticked ahead of time stays silent on its day' ((View 'next').IsDone -and $script:OpenToasts.Count -eq 0)
    Mark-TaskDone 'past' $false
    Check 'once: can be reopened on a later day' (-not (View 'past').IsDone)
    $script:Tasks[1].Date = '2026-03-09'; Refresh-List
    Check 'once: moving it to a later date reopens it' (-not (View 'next').IsDone)

    # --- header and streak
    $before = $script:TopDate.Text
    $global:FakeNow = [datetime]'2026-03-05T00:01:00'; Refresh-List
    Check 'header: the date follows midnight' ($script:TopDate.Text -ne $before)
    $d = T 'd' '10:00' 'Daily' ''
    $d.Completed = @{ '2026-03-04' = $true; '2026-03-03' = $true }
    $script:Tasks = @($d)
    Check 'streak: kept while today is in progress' ((Get-Streak) -eq 2)
    $d.Completed['2026-03-05'] = $true
    Check 'streak: today is added' ((Get-Streak) -eq 3)
    $d.Completed = @{ '2026-03-03' = $true }
    Check 'streak: a missed day breaks it' ((Get-Streak) -eq 0)

    # --- notification position at 150% scaling
    function Get-DpiScale { 1.5 }
    $d.Completed = @{}; $script:NotifiedIds = @{}; $global:FakeNow = [datetime]'2026-03-05T10:01:00'
    On-Tick
    $w = @($script:OpenToasts)[0]
    $w.UpdateLayout(); Reposition-Toasts
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    Check 'position: inside the screen at 150%' ((($w.Left + $w.ActualWidth) * 1.5) -le $wa.Right -and (($w.Top + $w.ActualHeight) * 1.5) -le $wa.Bottom)
    Check 'position: not tied to the main window' ($null -eq $w.Owner)
    CloseAll

    # --- an error message on top of the edit dialog must not leave it waiting forever
    $script:Tasks = @(); $script:step = 0; $script:msgSeen = $false
    # Two timers: a timer does not tick again while its own handler waits for the message.
    $script:t = New-Object System.Windows.Threading.DispatcherTimer
    $script:t.Interval = [TimeSpan]::FromMilliseconds(500)
    $script:t.Add_Tick({ $script:t.Stop(); & $script:DlgSaveAction })      # empty title: shows the error
    $script:t2 = New-Object System.Windows.Threading.DispatcherTimer
    $script:t2.Interval = [TimeSpan]::FromMilliseconds(1500)
    $script:t2.Add_Tick({
        $script:step++
        if ($script:step -eq 1) {
            $script:msgSeen = $script:DlgMsgContent.Visibility -eq 'Visible'
            $ok = @($script:DlgMsgContent.Children)[-1].Children[0]
            $ok.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
        } else {
            $script:t2.Stop()
            $script:dlgRowsPanel.Children[0].Children[0].Text = 'fixed'
            & $script:DlgSaveAction
        }
    })
    # Without the fix Show-TaskDialog never returns, so a watchdog reports it.
    $script:dog = New-Object System.Windows.Threading.DispatcherTimer
    $script:dog.Interval = [TimeSpan]::FromSeconds(15)
    $script:dog.Add_Tick({ Write-Host 'FAIL  dialog: never returned after an error message'; [Environment]::Exit($script:fails + 1) })
    $script:t.Start(); $script:t2.Start(); $script:dog.Start()
    Show-TaskDialog $null '' '9:05'
    $script:dog.Stop()
    Check 'dialog: closes after an error message was shown' ($script:msgSeen -and $script:Tasks.Count -eq 1 -and $script:Tasks[0].Time -eq '09:05')
} catch {
    Write-Host "FAIL  test crashed: $($_.Exception.Message) $($_.ScriptStackTrace)"; $script:fails++
}
[Environment]::Exit($script:fails)
