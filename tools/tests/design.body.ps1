# Dot-sourced inside Init-App in place of $script:App.Run(): behaviour of the redesigned screens.
$script:fails = 0
function Check([string]$what, [bool]$ok) { if ($ok) { Write-Host "PASS  $what" } else { Write-Host "FAIL  $what"; $script:fails++ } }
try {
    function T($id, $time, $done) {
        $c = @{}; if ($done) { $c[(Get-TodayStr)] = $true }
        [pscustomobject]@{ Id = $id; Title = $id; Description = ''; Time = $time; Repeat = 'Daily'; Days = @(); Date = ''; Completed = $c; Notify = $false; Sound = $false; RemindBefore = 0 }
    }
    $script:Tasks = @((T 'done' '00:00' $true), (T 'later' '23:59' $false), (T 'late' '00:00' $false))
    $script:Filter = 'today'; Refresh-List
    $v = @($script:TaskList.ItemsSource)
    Check 'list: overdue, then later, then done' (($v.Id -join ',') -eq 'late,later,done')
    Check 'list: group headers' (($v.HeaderText -join ',') -eq 'באיחור,בהמשך היום,הושלמו')

    Set-RingValue 0;   Check 'ring: empty at 0%' ($null -eq $script:HeroArc.Data)
    Set-RingValue 100; Check 'ring: drawn at 100%' ($null -ne $script:HeroArc.Data)

    Move-TaskTo 2 0
    Check 'drag: reorder moves the task' (($script:Tasks.Id -join ',') -eq 'late,done,later')

    Show-CardMenu $script:AddBtn $script:Tasks[0]
    Check 'card menu: edit first, delete last' ($script:CardMenu.Items[0].Header -eq 'עריכה' -and $script:CardMenu.Items[$script:CardMenu.Items.Count - 1].Header -eq 'מחיקה')
    $script:CardMenu.IsOpen = $false

    $click = New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)
    $script:PinBtn.RaiseEvent($click)
    Check 'pin: window stays on top' ($script:Window.Topmost)
    $script:Pinned = $false; Load-Settings
    Check 'pin: choice is saved' ($script:Pinned)
    $script:PinBtn.RaiseEvent($click)
    Check 'pin: second click releases' (-not $script:Window.Topmost)

    Check 'sound button is inside settings' ($null -ne $script:SoundBtn)

    function Pump([int]$ms) {
        $script:pf = New-Object System.Windows.Threading.DispatcherFrame
        $script:pt = New-Object System.Windows.Threading.DispatcherTimer
        $script:pt.Interval = [TimeSpan]::FromMilliseconds($ms)
        $script:pt.Add_Tick({ $script:pt.Stop(); $script:pf.Continue = $false })
        $script:pt.Start(); [System.Windows.Threading.Dispatcher]::PushFrame($script:pf)
    }
    $sp = $script:SettingsPopup
    function Pages { (@('General', 'Alerts', 'View', 'Tools') | Where-Object { $sp.FindName("Settings$_").Visibility -eq 'Visible' }) -join ',' }
    $script:SettingsBtn.IsChecked = $true; $script:SettingsBtn.RaiseEvent($click); Pump 300
    Check 'settings: opens on the first tab' ($sp.IsOpen -and (Pages) -eq 'General' -and -not $script:SettingsBtn.IsHitTestVisible)
    $size = $sp.Child.ActualHeight; $seen = @(); $same = $true; $cut = @()
    foreach ($n in 'Alerts', 'View', 'Tools', 'General') {
        $sp.FindName("Tab$n").IsChecked = $true; Pump 100
        $seen += Pages
        if ($sp.Child.ActualHeight -ne $size) { $same = $false }
        if ($script:SettingsScroll.ComputedVerticalScrollBarVisibility -ne 'Collapsed') { $cut += $n }
    }
    Check "settings: one page at a time, one size ($size)" (($seen -join ' ') -eq 'Alerts View Tools General' -and $same)
    Check 'settings: everything fits without scrolling' ($cut.Count -eq 0)
    $before = $script:HebrewOn
    $sw = $sp.FindName('HebrewCheck'); $sw.IsChecked = -not $before; $sw.RaiseEvent($click)
    Check 'settings: switch still works' ($script:HebrewOn -ne $before); $sw.IsChecked = $before; $sw.RaiseEvent($click)
    $sp.FindName('Scale130Btn').RaiseEvent($click); Pump 200
    $screen = (Get-WorkArea ([System.Windows.Forms.Screen]::PrimaryScreen)).Height
    Check "settings: the largest size fits the screen ($($sp.Child.RenderSize.Height * 1.3) of $screen)" ($sp.Child.RenderSize.Height * 1.3 -le $screen)
    $sp.FindName('Scale100Btn').RaiseEvent($click); Pump 200
    $sp.FindName('SettingsCloseBtn').RaiseEvent($click); Pump 200
    Check 'settings: X closes and frees the button' (-not $sp.IsOpen -and -not $script:SettingsBtn.IsChecked -and $script:SettingsBtn.IsHitTestVisible)

    # The dialog blocks in a nested frame, so it is filled and saved from a timer.
    $script:Tasks = @()
    $script:t = New-Object System.Windows.Threading.DispatcherTimer
    $script:t.Interval = [TimeSpan]::FromMilliseconds(600)
    $script:t.Add_Tick({ $script:t.Stop(); & $script:DlgSaveAction })
    $script:t.Start()
    Show-TaskDialog $null 'from dialog' '12:34'
    Check 'dialog: saves a new task' ($script:Tasks.Count -eq 1 -and $script:Tasks[0].Time -eq '12:34' -and $script:Tasks[0].Title -eq 'from dialog' -and $script:Tasks[0].Notify)
} catch {
    Write-Host "FAIL  test crashed: $($_.Exception.Message) $($_.ScriptStackTrace)"; $script:fails++
}
[Environment]::Exit($script:fails)
