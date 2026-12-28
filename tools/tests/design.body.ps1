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
