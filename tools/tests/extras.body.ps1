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
function CloseAll { foreach ($w in @($script:OpenToasts)) { Close-Toast $w } }
function Views { @($script:TaskList.ItemsSource) }
function View($id) { @(Views | Where-Object { $_.Id -eq $id })[0] }
function Reset-State { CloseAll; $script:NotifiedIds = @{}; $script:Snoozed = @{}; $script:LastShown = @{}; $script:DeferredToasts = @() }
function Pump([int]$ms) {
    $script:pf = New-Object System.Windows.Threading.DispatcherFrame
    $script:pt = New-Object System.Windows.Threading.DispatcherTimer
    $script:pt.Interval = [TimeSpan]::FromMilliseconds($ms)
    $script:pt.Add_Tick({ $script:pt.Stop(); $script:pf.Continue = $false })
    $script:pt.Start(); [System.Windows.Threading.Dispatcher]::PushFrame($script:pf)
}
# Runs $act while the modal dialog opened by $open is showing.
function During([scriptblock]$open, [scriptblock]$act) {
    $script:act = $act
    $script:dt = New-Object System.Windows.Threading.DispatcherTimer
    $script:dt.Interval = [TimeSpan]::FromMilliseconds(500)
    $script:dt.Add_Tick({ $script:dt.Stop(); try { & $script:act } catch { Write-Host "FAIL  $($_.Exception.Message)"; $script:fails++; Close-DialogOverlay } })
    $script:dt.Start(); & $open
}
function Press-Ok { @($script:DlgMsgContent.Children)[-1].Children[0].RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) }
function Celebrate-Confetti {}
function Test-FullscreenActive { $false }
try {
    $script:SoundEnabled = $false
    Reset-State

    # --- quick text and the shortcut window
    $q = ConvertFrom-QuickText 'דוח מחר 10:00 #עבודה !'
    Check 'quick: category and importance' ("$($q.Title)|$($q.Category)|$($q.Important)|$($q.Date)" -eq 'דוח|עבודה|True|2026-03-04')
    $q = ConvertFrom-QuickText 'לסדר ארון מתישהו'
    Check 'quick: someday' ("$($q.Title)|$($q.Repeat)" -eq 'לסדר ארון|Someday')
    Check 'quick: plain text is untouched' ((ConvertFrom-QuickText 'הידד! הצלחנו 10:00').Title -eq 'הידד! הצלחנו')
    Check 'quick: summary line' ((Get-QuickSummary 'דוח מחר 10:00 #עבודה !') -eq 'דוח · מחר 10:00 · עבודה · חשוב')
    Check 'shortcut: registered' (Set-Hotkey $true)
    Add-Type -Namespace T -Name Msg -MemberDefinition '[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l);'
    $script:quickOpened = $false
    $script:Hotkey.Add_Pressed({ $script:quickOpened = $null -ne $script:QuickWin })
    [void][T.Msg]::PostMessage($script:Hotkey.Handle, 0x0312, [IntPtr]1, [IntPtr]::Zero)
    Pump 800
    Check 'shortcut: opens the quick window' $script:quickOpened
    Close-QuickWindow
    Check 'shortcut: window closes cleanly' ($null -eq $script:QuickWin)

    # --- skip one day
    $script:Tasks = @((T 'd' '13:00' 'Daily')); $script:Tasks[0].Completed = @{ '2026-03-02' = $true; '2026-03-01' = $true }
    $script:Filter = 'today'; Refresh-List
    Show-CardMenu $script:AddBtn $script:Tasks[0]
    Check 'skip: offered for a repeating task' ($script:CardMenu.Items.Count -eq 3); $script:CardMenu.IsOpen = $false
    Skip-Today 'd'
    At '2026-03-03T13:01:00'
    Check 'skip: hidden and silent today' (@(Views).Count -eq 0 -and $script:OpenToasts.Count -eq 0)
    $script:Tasks[0].Completed['2026-03-04'] = $true
    $global:FakeNow = [datetime]'2026-03-04T12:00:00'
    Check 'skip: the streak goes on' ((Get-Streak) -eq 3)
    $global:FakeNow = [datetime]'2026-03-03T12:00:00'
    Undo-Remove
    Check 'skip: undo' (@(Views).Count -eq 1)

    # --- steps
    $script:Tasks = @((T 'once' '18:00' 'Once' '2026-03-03'), (T 'daily' '18:00' 'Daily'))
    foreach ($t in $script:Tasks) { $t.Steps = @([pscustomobject]@{ Text = 'one'; Done = '' }, [pscustomobject]@{ Text = 'two'; Done = '' }) }
    Switch-Step 'once' 0; Switch-Step 'daily' 0
    Load-Tasks; Refresh-List
    Check 'steps: tick is saved and counted' ((View 'once').Steps[0].IsDone -and (View 'once').SubText -like '*1 מתוך 2*')
    $global:FakeNow = [datetime]'2026-03-04T12:00:00'; Refresh-List
    Check 'steps: a repeating task starts over the next day' ((View 'once').Steps[0].IsDone -and -not (View 'daily').Steps[0].IsDone)
    $global:FakeNow = [datetime]'2026-03-03T12:00:00'
    During { Show-TaskDialog $script:Tasks[0] } { & $script:DlgSaveAction }
    Check 'steps: editing keeps the ticks' ((@($script:Tasks[0].Steps).Count -eq 2) -and $script:Tasks[0].Steps[0].Done -eq '2026-03-03')

    # --- categories, importance, someday
    $script:Tasks = @((T 'a' '18:00' 'Daily'), (T 'b' '18:00' 'Daily'), (T 's' '09:00' 'Someday'))
    $script:Tasks[1].Important = $true; $script:Tasks[1].Category = 'עבודה'
    Refresh-List
    Check 'important: listed first' (((Views).Id -join ',') -eq 'b,a')
    $script:CatFilter = 'עבודה'; Refresh-List
    Check 'category: filter' (((Views).Id -join ',') -eq 'b' -and $script:CatBtn.Visibility -eq 'Visible')
    $script:CatFilter = ''; $script:Filter = 'someday'; Refresh-List
    Check 'someday: has its own list' (((Views).Id -join ',') -eq 's')
    Mark-TaskDone 's' $true -Silent; $global:FakeNow = [datetime]'2026-03-05T12:00:00'; Refresh-List
    Check 'someday: stays done' ((View 's').IsDone)
    $script:Filter = 'today'; $global:FakeNow = [datetime]'2026-03-03T12:00:00'
    During { Show-TaskDialog $script:Tasks[2] } { & $script:DlgSaveAction }
    Check 'someday: survives the edit dialog' ($script:Tasks[2].Repeat -eq 'Someday')

    Reset-State
    $imp = T 'imp' '14:00' 'Daily'; $imp.Important = $true
    $script:Tasks = @($imp, (T 'plain' '14:00' 'Daily'))
    At '2026-03-03T14:00:30'
    Check 'important: first reminder' ($script:OpenToasts.Count -eq 1)
    At '2026-03-03T14:20:00'
    Check 'important: no second window while one is open' ($script:OpenToasts.Count -eq 1)
    CloseAll; $script:LastShown['imp'] = $global:FakeNow
    At '2026-03-03T14:25:00'
    Check 'important: quiet for 10 minutes' ($script:OpenToasts.Count -eq 0)
    At '2026-03-03T14:30:30'
    Check 'important: comes back, alone' ($script:OpenToasts.Count -eq 1 -and (@($script:OpenToasts[0].Tag.TaskIds) -join ',') -eq 'imp')
    CloseAll; Mark-TaskDone 'imp' $true -Silent
    At '2026-03-03T15:30:00'
    Check 'important: stops when done' ($script:OpenToasts.Count -eq 0)

    # --- links
    $l = @(Get-Links 'see https://www.example.com/a?b=1, and http://x.org. file:///c:/x javascript:alert(1)')
    Check 'links: only web addresses' ($l.Count -eq 2 -and $l[0].Url -eq 'https://www.example.com/a?b=1' -and $l[0].Text -eq 'example.com' -and $l[1].Url -eq 'http://x.org/')

    # --- morning summary
    Reset-State
    $script:Tasks = @((T 'm' '18:00' 'Daily'), (T 'late' '10:00' 'Once' '2026-03-09'))
    $script:MorningOn = $true; $script:MorningDay = ''
    At '2026-03-10T07:59:00'
    Check 'morning: not before 08:00' ($script:OpenToasts.Count -eq 0)
    At '2026-03-10T08:00:30'
    Check 'morning: shows the day' ($script:OpenToasts.Count -eq 1 -and $script:OpenToasts[0].Tag.Display -eq '1 משימות להיום, 1 באיחור')
    CloseAll; $script:MorningDay = ''; Load-Settings
    At '2026-03-10T08:05:00'
    Check 'morning: once a day, also after a restart' ($script:OpenToasts.Count -eq 0)
    $script:MorningOn = $false

    # --- week and month
    $w = T 'w' '18:00' 'Daily'; $w.Created = '2026-03-08'; $w.Completed = @{ '2026-03-08' = $true }; $w.SnoozeDays = @('2026-03-09', '2026-03-09', '2026-01-01')
    $script:Tasks = @($w)
    $s = Get-WeekStats
    Check 'week: counts only days since the task was created' ((($s.Days | ForEach-Object { "$($_.Done)/$($_.Total)" }) -join ' ') -eq '0/0 0/0 0/0 0/0 1/1 0/1 0/1')
    Check 'week: repeatedly postponed' ($s.Delayed.Count -eq 1 -and $s.Delayed[0].Count -eq 2)
    $script:seen = $false
    During { Show-WeekDialog } { $script:seen = $true; Press-Ok }
    Check 'week: dialog opens and closes' ($script:seen -and $script:DlgOverlay.Visibility -eq 'Collapsed')
    $script:cells = 0
    During { Show-MonthDialog } { $script:MonthFirst = [datetime]'2026-02-01'; $script:MonthDay = $script:MonthFirst; Update-MonthView; $script:cells = @($script:MonthBox.Children[1].Children | Where-Object { $_ -is [System.Windows.Controls.Button] }).Count; Press-Ok }
    Check 'month: a button for every day' ($script:cells -eq 28)

    # --- calendar file
    $w.Skipped = @('2026-03-12'); $w.Category = 'בית'
    $out = Export-IcsText
    $script:Tasks = @(); [void](Import-IcsText $out)
    Check 'ics: category and skipped day' ($out -match 'EXDATE:20260312T180000' -and $script:Tasks[0].Category -eq 'בית')

    # --- size
    $width = $script:Window.Width
    Set-Scale 130
    Check 'size: the window grows and stays on screen' ([math]::Abs($script:Window.Width - $width * 1.3) -lt 1 -and $script:Window.Top -ge 0)
    Set-Scale 100
    Check 'size: and returns' ([math]::Abs($script:Window.Width - $width) -lt 1)
} catch {
    Write-Host "FAIL  test crashed: $($_.Exception.Message) $($_.ScriptStackTrace)"; $script:fails++
}
[Environment]::Exit($script:fails)
