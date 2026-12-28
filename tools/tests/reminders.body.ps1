# Dot-sourced inside Init-App in place of $script:App.Run(). Fake clock, as in snooze-midnight.
$script:fails = 0
function Check([string]$what, [bool]$ok) { if ($ok) { Write-Host "PASS  $what" } else { Write-Host "FAIL  $what"; $script:fails++ } }
function global:Get-Date { $global:FakeNow }
function At([datetime]$when) { $global:FakeNow = $when; On-Tick }
function LastToast { @($script:OpenToasts)[-1] }
function CloseAll { foreach ($w in @($script:OpenToasts)) { Close-Toast $w } }
function Restart { $script:Snoozed = @{}; $script:NotifiedIds = @{}; Load-Settings; return @(Initialize-Notified) }
function T($id, $time, $remind) {
    [pscustomobject]@{ Id = $id; Title = $id; Description = ''; Time = $time; Repeat = 'Daily'; Days = @(); Date = ''; Completed = @{}; Notify = $true; Sound = $false; RemindBefore = $remind }
}
try {
    $d = [datetime]'2026-03-03'
    CloseAll

    # --- snooze survives closing the app
    $script:Tasks = @((T 'a' '10:00' 0)); $script:NotifiedIds = @{}; $script:Snoozed = @{}
    At ($d.AddHours(10).AddSeconds(30))
    Snooze-Toast (LastToast) 30
    $global:FakeNow = $d.AddHours(10).AddMinutes(10)
    $missed = Restart
    Check 'restart: snooze is restored' ($script:Snoozed.ContainsKey('a'))
    Check 'restart: snoozed task is not reported as missed' ($missed -notcontains 'a')
    At ($d.AddHours(10).AddMinutes(20))
    Check 'restart: still silent before the snooze ends' ($script:OpenToasts.Count -eq 0)
    At ($d.AddHours(10).AddMinutes(32))
    Check 'restart: snoozed reminder returns' ($script:OpenToasts.Count -eq 1)
    Snooze-Toast (LastToast) 5
    $global:FakeNow = $d.AddDays(3)
    $null = Restart
    Check 'restart: a snooze days old is dropped' ($script:Snoozed.Count -eq 0)

    # --- early reminder on the previous evening
    CloseAll
    $script:Tasks = @((T 'n' '00:05' 10)); $script:NotifiedIds = @{}; $script:Snoozed = @{}
    $next = $d.AddDays(1).ToString('yyyy-MM-dd')
    $script:NotifiedIds[$d.ToString('yyyy-MM-dd')] = @('n')
    At ($d.AddHours(23).AddMinutes(50))
    Check 'early: silent at 23:50' ($script:OpenToasts.Count -eq 0)
    At ($d.AddHours(23).AddMinutes(55).AddSeconds(30))
    Check 'early: reminds at 23:55 the evening before' ($script:OpenToasts.Count -eq 1 -and (LastToast).Tag.Day -eq $next)
    CloseAll
    At ($d.AddDays(1).AddMinutes(1))
    Check 'early: does not repeat after midnight' ($script:OpenToasts.Count -eq 0)

    # --- "done" inside a multi-task notification
    CloseAll
    $script:Tasks = @((T 'x' '09:00' 0), (T 'y' '09:00' 0)); $script:NotifiedIds = @{}; $script:Snoozed = @{}
    At ($d.AddDays(2).AddHours(9).AddSeconds(30))
    function FindRows($el) {
        if ($el -is [System.Windows.Controls.Button] -and $el.Tag -eq 'ToastRowDone') { return $el }
        foreach ($c in [System.Windows.LogicalTreeHelper]::GetChildren($el)) { if ($c -is [System.Windows.DependencyObject]) { FindRows $c } }
    }
    $row = @(FindRows (LastToast))[0]
    Handle-RowDone $row
    Check 'toast row: task is marked done' ((Find-TaskById $row.DataContext.Id).Completed.Count -eq 1)
    Check 'toast row: tick is shown' ([int][char]$row.Content.Children[0].Text -eq 0xE930)
    CloseAll

    # --- what counts as fullscreen
    $global:FakeNow = $d.AddDays(5).AddHours(12)
    $shell = [DailyTasksFullscreen]::GetShellWindow()
    if ($shell -ne [IntPtr]::Zero) {
        $r = New-Object DailyTasksFullscreen+RECT
        [void][DailyTasksFullscreen]::GetWindowRect($shell, [ref]$r)
        Write-Host "desktop rect: $($r.Left),$($r.Top),$($r.Right),$($r.Bottom); screen: $([System.Windows.Forms.Screen]::FromHandle($shell).Bounds)"
        Check 'fullscreen: the desktop does not count' (-not (Test-FullscreenWindow $shell))
    } else { Write-Host 'SKIP  no shell window on this machine' }
    function Probe($style) {
        $w = New-Object System.Windows.Window
        $w.WindowStyle = $style; $w.ResizeMode = 'NoResize'; $w.WindowState = 'Maximized'
        $w.Show()
        $h = (New-Object System.Windows.Interop.WindowInteropHelper($w)).Handle
        $res = Test-FullscreenWindow $h
        $w.Close()
        return $res
    }
    Check 'fullscreen: a borderless full screen window counts' (Probe 'None')
    Check 'fullscreen: a maximized window with a title bar does not' (-not (Probe 'SingleBorderWindow'))

    # --- a notification held back by fullscreen comes back
    $script:Tasks = @((T 'f' '09:00' 0)); $script:NotifiedIds = @{}; $script:Snoozed = @{}
    $script:ShowToastsFullscreen = $false
    function Test-FullscreenActive { $global:Busy }
    $global:Busy = $true
    At ($d.AddDays(6).AddHours(9).AddSeconds(30))
    Check 'deferred: nothing shown during fullscreen' ($script:OpenToasts.Count -eq 0)
    $global:Busy = $false
    At ($d.AddDays(6).AddHours(9).AddMinutes(5))
    Check 'deferred: shown after fullscreen ends' ($script:OpenToasts.Count -eq 1)
    CloseAll
} catch {
    Write-Host "FAIL  test crashed: $($_.Exception.Message) $($_.ScriptStackTrace)"; $script:fails++
}
[Environment]::Exit($script:fails)
