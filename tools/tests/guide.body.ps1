# Dot-sourced inside Init-App in place of $script:App.Run(). Fake clock: Tuesday 2026-03-03, 12:00.
$script:fails = 0
function Check([string]$what, [bool]$ok) { if ($ok) { Write-Host "PASS  $what" } else { Write-Host "FAIL  $what"; $script:fails++ } }
$global:FakeNow = [datetime]'2026-03-03T12:00:00'
function global:Get-Date { $global:FakeNow }
function At([string]$when) { $global:FakeNow = [datetime]$when; On-Tick }
function T($id, $time, $repeat, $date = '') {
    $t = [pscustomobject]@{ Id = $id; Title = $id; Time = $time; Repeat = $repeat; Date = $date; Completed = @{}; Sound = $false }
    Add-MissingFields $t; $t
}
function Click($b) { $b.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) }
function Pump([int]$ms) {
    $script:pf = New-Object System.Windows.Threading.DispatcherFrame
    $script:pt = New-Object System.Windows.Threading.DispatcherTimer
    $script:pt.Interval = [TimeSpan]::FromMilliseconds($ms)
    $script:pt.Add_Tick({ $script:pt.Stop(); $script:pf.Continue = $false })
    $script:pt.Start(); [System.Windows.Threading.Dispatcher]::PushFrame($script:pf)
}
# What the mouse would reach in the middle of an element.
function Hit($el) {
    $p = $el.TranslatePoint((New-Object System.Windows.Point(($el.ActualWidth / 2), ($el.ActualHeight / 2))), $script:Window)
    $x = $script:Window.InputHitTest($p)
    while ($null -ne $x) { if ($x -eq $el) { return $true }; if ($x -isnot [System.Windows.Media.Visual]) { return $false }; $x = [System.Windows.Media.VisualTreeHelper]::GetParent($x) }
    return $false
}
function Celebrate-Confetti {}
function Test-FullscreenActive { $false }
try {
    $script:SoundEnabled = $false
    $mine = T 'mine' '18:00' 'Daily'
    $script:Tasks = @($mine); $script:Filter = 'week'; Refresh-List; Pump 1000
    Check 'guide: does not start by itself for existing users' ($script:TourStep -eq -1 -and $script:TourLayer.Visibility -eq 'Collapsed')

    Click $script:GuideBtn
    Check 'guide: menu lists the topics' ($script:CardMenu.Items.Count -eq $script:TourSteps.Count - 1)
    $script:CardMenu.IsOpen = $false

    Start-Tour 0; Pump 300
    Check 'guide: opens' ($script:TourLayer.IsVisible -and $script:TourCount.Text -eq "1 מתוך $($script:TourSteps.Count)")
    Click $script:TourNextBtn; Pump 300
    Check 'guide: the lit control can be used' (Hit $script:QuickBox)
    Check 'guide: the rest is covered' (-not (Hit $script:FiltAll))
    Check 'guide: nothing done yet' ($script:TourDone.Visibility -eq 'Collapsed')
    Click $script:TourTries.Children[0]
    Check 'guide: example is typed' ($script:QuickBox.Text -eq 'לשתות מים כל יום 21:00')
    Add-QuickTask; Pump 300
    Check 'guide: praises once the task was added' ($script:TourDone.Visibility -eq 'Visible' -and $script:Tasks.Count -eq 2)

    Click $script:TourNextBtn; Pump 300
    foreach ($b in @($script:TourTries.Children)) { Click $b; Add-QuickTask }
    Check 'guide: all examples are understood' ((@($script:Tasks | Select-Object -Skip 2 | ForEach-Object { "$($_.Title)/$($_.Repeat)" }) -join ',') -eq 'להגיש דוח/Once,שיעור/Weekly,לסדר ארון/Someday')
    $own = 'משימה אמיתית שלי'; $script:QuickBox.Text = $own; Add-QuickTask

    Click $script:TourNextBtn; Pump 300
    $card = Get-TourTaskCard
    Check 'guide: a practice card is lit, not a real task' ($null -ne $card -and $card.DataContext.Practice -and $card.DataContext.Title -eq 'לשתות מים')
    Mark-TaskDone $card.DataContext.Id $true -Silent; Pump 300
    Check 'guide: praises a ticked task' ($script:TourDone.Visibility -eq 'Visible')
    Click $script:TourPrevBtn
    Check 'guide: back' ($script:TourStep -eq 2)

    # Every step fits in the window, in every size.
    foreach ($scale in 100, 130) {
        Set-Scale $scale
        $bad = @()
        for ($i = 0; $i -lt $script:TourSteps.Count; $i++) {
            Show-TourStep $i; Pump 250
            $c = $script:TourCard
            $top = $c.Margin.Top; $bottom = $top + $c.ActualHeight
            if ($top -lt 0 -or $bottom -gt $script:TourLayer.ActualHeight + 1) { $bad += "$i outside ($top..$bottom of $($script:TourLayer.ActualHeight))" }
            if ($script:TourSteps[$i].Target) {
                $r = $script:TourRing
                if ($r.Visibility -ne 'Visible') { $bad += "$i no target" }
                elseif ($top -lt $r.Margin.Top + $r.Height -and $bottom -gt $r.Margin.Top) { $bad += "$i hides its target" }
            }
        }
        Check "guide: every step fits at $scale% $($bad -join '; ')" ($bad.Count -eq 0)
    }
    Set-Scale 100

    $at = [array]::IndexOf(@($script:TourSteps | ForEach-Object { $_.Title }), 'התראות')
    Show-TourStep $at; Click $script:TourTries.Children[0]; Pump 300
    Check 'guide: sample notification' ($script:OpenToasts.Count -eq 1)
    Snooze-Toast $script:OpenToasts[0] 5
    Click $script:TourTries.Children[0]; Pump 300

    Save-Tasks; Load-Tasks; Remove-PracticeTasks
    Check 'guide: leftovers are cleaned at the next start' (($script:Tasks.Title -join ',') -eq "mine,$own")
    Show-TourStep $at; Click $script:TourTries.Children[0]; Pump 200
    Show-TourStep $script:TourSteps.Count
    Check 'guide: closes and cleans up' ($script:TourLayer.Visibility -eq 'Collapsed' -and ($script:Tasks.Title -join ',') -eq "mine,$own" -and $script:OpenToasts.Count -eq 0 -and $script:Snoozed.Count -eq 0)
    Load-Tasks
    Check 'guide: real tasks are saved untouched' (($script:Tasks.Title -join ',') -eq "mine,$own" -and $script:Tasks[0].Completed.Count -eq 0)

    $script:Tasks = @(); $script:SampleAdded = $false; Ensure-FirstRunSample
    Check 'guide: offered on the first run' $script:TourPending
    Check 'guide: log has no errors' (-not (Test-Path (Join-Path $PSScriptRoot 'error.log')) -or [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'error.log')) -notmatch 'Tour:')
} catch {
    Write-Host "FAIL  test crashed: $($_.Exception.Message) $($_.ScriptStackTrace)"; $script:fails++
}
[Environment]::Exit($script:fails)
