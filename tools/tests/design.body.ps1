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

    # Scrolling
    $script:Tasks = @(1..30 | ForEach-Object { T "t$_" '23:00' $false }); Refresh-List; Pump 300
    $sv = Get-TaskScrollViewer
    function Wheel([int]$delta, [int]$times) {
        for ($i = 0; $i -lt $times; $i++) {
            $e = New-Object System.Windows.Input.MouseWheelEventArgs([System.Windows.Input.Mouse]::PrimaryDevice, 0, $delta)
            $e.RoutedEvent = [System.Windows.UIElement]::MouseWheelEvent;
            $sv.RaiseEvent($e); $sv.UpdateLayout()
        }
        Pump 50
    }
    function Key([string]$key, $on = $script:Window) {
        $e = New-Object System.Windows.Input.KeyEventArgs([System.Windows.Input.Keyboard]::PrimaryDevice, [System.Windows.PresentationSource]::FromVisual($on), 0, $key)
        $e.RoutedEvent = [System.Windows.UIElement]::PreviewKeyDownEvent; $on.RaiseEvent($e); Pump 50; $e.Handled
    }
    $one = 16 * [System.Windows.SystemParameters]::WheelScrollLines
    $sv.ScrollToTop(); Pump 50; Wheel -120 1; $notch = $sv.VerticalOffset
    $sv.ScrollToTop(); Pump 50; Wheel -12 10; $tiny = $sv.VerticalOffset
    Check "scroll: ten tiny touch moves equal one wheel step ($tiny, $notch)" ([math]::Abs($notch - $one) -lt 1 -and [math]::Abs($tiny - $one) -lt 1)
    Wheel 120 3; Check 'scroll: up again, stops at the top' ($sv.VerticalOffset -eq 0)
    [void](Key 'Down'); $a = $sv.VerticalOffset; [void](Key 'Down'); $b = $sv.VerticalOffset; [void](Key 'Up')
    Check "keys: arrows ($a, $b, $($sv.VerticalOffset))" ($a -eq 48 -and $b -eq 96 -and $sv.VerticalOffset -eq 48)
    [void](Key 'End'); $end = $sv.VerticalOffset -ge $sv.ScrollableHeight - 1; [void](Key 'PageUp'); $pg = $sv.VerticalOffset -lt $sv.ScrollableHeight - 50; [void](Key 'Home')
    Check 'keys: End, Page Up, Home' ($end -and $pg -and $sv.VerticalOffset -eq 0)
    # What is really at the top of the list, and where: "title offset".
    function TopCard {
        foreach ($v in $script:TaskList.ItemsSource) {
            $c = $script:TaskList.ItemContainerGenerator.ContainerFromItem($v)
            if ($null -eq $c -or -not $c.IsVisible) { continue }
            $y = $c.TranslatePoint((New-Object System.Windows.Point(0, 0)), $script:TaskList).Y
            if ($y + $c.ActualHeight -gt 0) { return "$($v.Title) $([math]::Round($y))" }
        }
    }
    foreach ($count in 30, 120) {
        $script:Tasks = @(1..$count | ForEach-Object { $t = T "n$_" '23:00' $false; if ($_ % 3 -eq 0) { $t.Description = 'a longer card' }; $t }); $script:ShownList = ''; Refresh-List; Pump 200
        $sv.ScrollToVerticalOffset(700); Pump 100; $was = TopCard; $watch = [Diagnostics.Stopwatch]::StartNew()
        for ($i = 0; $i -lt 6; $i++) { Refresh-List; $script:TaskList.UpdateLayout() }; $ms = [int]($watch.ElapsedMilliseconds / 6); Pump 100; $is = TopCard
        Check "scroll: six refreshes of $count tasks stay in place ($was / $is, $ms ms each)" ($was -eq $is)
    }
    $script:Tasks = @(1..30 | ForEach-Object { T "t$_" '23:00' $false }); $script:ShownList = ''; Refresh-List; Pump 200
    [void](Key 'Down'); [void](Key 'Down'); Refresh-List; Pump 100; $kept = $sv.VerticalOffset
    $script:Filter = 'all'; Refresh-List; Pump 100; $other = $sv.VerticalOffset; $script:Filter = 'today'; Refresh-List; Pump 100
    Check "scroll: a refresh keeps the place, another list starts at the top ($kept, $other)" ($kept -eq 96 -and $other -eq 0 -and $sv.VerticalOffset -eq 0)
    $script:QuickBox.Text = 'abc'
    Check 'keys: arrows also from the text line, Home stays with the text' ((Key 'Down' $script:QuickBox) -and $sv.VerticalOffset -eq 48 -and -not (Key 'Home' $script:QuickBox) -and -not (Key 'A' $script:QuickBox))
    $script:QuickBox.Text = ''
    $script:DlgOverlay.Visibility = 'Visible'
    Check 'keys: an open dialog keeps its keys' (-not (Key 'Down') -and $sv.VerticalOffset -eq 48)
    $script:DlgOverlay.Visibility = 'Collapsed'
    $sp.IsOpen = $true; Pump 200
    Check 'keys: settings keep their keys' (-not (Key 'Down' $script:SoundVolumeSlider) -and $sv.VerticalOffset -eq 48); $sp.IsOpen = $false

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
