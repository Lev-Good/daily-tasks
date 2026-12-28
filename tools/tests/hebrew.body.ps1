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
function During([scriptblock]$open, [scriptblock]$act) {
    $script:act = $act
    $script:dt = New-Object System.Windows.Threading.DispatcherTimer
    $script:dt.Interval = [TimeSpan]::FromMilliseconds(400)
    $script:dt.Add_Tick({ $script:dt.Stop(); try { & $script:act } catch { Write-Host "FAIL  $($_.Exception.Message) $($_.ScriptStackTrace)"; $script:fails++; Close-DialogOverlay } })
    $script:dt.Start(); & $open
}
function Dates($t, $count) { (@(Get-HebrewDays $t (Get-Date).Date $count) | ForEach-Object { $_.ToString('yyyy-MM-dd') }) -join ' ' }
function HT($repeat, $date, $adar = 2, $short = 'last') { $t = T 'h' '18:00' $repeat $date; $t.HebrewAdar = $adar; $t.HebrewShort = $short; $t }
function Quick($text) { $q = ConvertFrom-QuickText $text; "$($q.Title)|$($q.Repeat)|$($q.Date)|$($q.Time)" }
try {
    $script:SoundEnabled = $false

    # Expected values below were computed with another library (pyluach), not with this app.
    $hash = [int64]0; $n = 0; $d = [datetime]'1900-01-01'
    while ($d -lt [datetime]'2200-01-01') {
        $h = Get-HebrewDate $d
        $hash = ($hash * 31 + $h.Year * 10000 + $h.Month * 100 + $h.Day) % 1000000007
        if ($n % 40 -eq 0 -and (ConvertFrom-HebrewDate $h.Year $h.Month $h.Day) -ne $d) { Check "hebrew: back to $d" $false }
        $n++; $d = $d.AddDays(5)
    }
    Check "hebrew: 21915 days over 300 years match ($n, $hash)" ($n -eq 21915 -and $hash -eq 540892376)
    Check 'hebrew: letters' (((1, 9, 15, 16, 20, 21, 30, 5786, 5750, 5800 | ForEach-Object { Format-HebrewNumber $_ }) -join ' ') -eq 'א׳ ט׳ ט״ו ט״ז כ׳ כ״א ל׳ תשפ״ו תש״נ ת״ת')
    $days = 'א׳ ב׳ ג׳ ד׳ ה׳ ו׳ ז׳ ח׳ ט׳ י׳ י״א י״ב י״ג י״ד ט״ו ט״ז י״ז י״ח י״ט כ׳ כ״א כ״ב כ״ג כ״ד כ״ה כ״ו כ״ז כ״ח כ״ט ל׳'
    Check 'hebrew: every day of the month' (((1..30 | ForEach-Object { Format-HebrewNumber $_ }) -join ' ') -eq $days)
    Check 'hebrew: years' (((5715, 5716, 5717, 5719, 5744, 5787 | ForEach-Object { Format-HebrewNumber $_ }) -join ' ') -eq 'תשט״ו תשט״ז תשי״ז תשי״ט תשמ״ד תשפ״ז')
    $read = @(for ($i = 1; $i -le 30; $i++) { (Find-HebrewDate "x $(@($days -split ' ')[$i - 1]) בניסן").Day })
    Check 'quick: every day of the month is understood' (($read -join ' ') -eq ((1..30) -join ' '))
    Check 'hebrew: text of a day' ((Format-HebrewDate ([datetime]'2026-03-03') -Year) -eq 'י״ד באדר תשפ״ו' -and (Format-HebrewDate ([datetime]'2027-03-16')) -eq 'ז׳ באדר ב׳')
    Check 'hebrew: out of range is empty, not an error' ((Format-HebrewDate ([datetime]'1500-01-01')) -eq '' -and $null -eq (Get-HebrewDate $null))

    Check 'yearly: Adar, second month in a leap year' ((Dates (HT 'HebrewYearly' '2026-02-24') 5) -eq '2027-03-16 2028-03-05 2029-02-22 2030-03-12 2031-03-02')
    Check 'yearly: Adar, first month' ((Dates (HT 'HebrewYearly' '2026-02-24' 1) 5) -eq '2027-02-14 2028-03-05 2029-02-22 2030-02-10 2031-03-02')
    Check 'yearly: Adar, both months' ((Dates (HT 'HebrewYearly' '2026-02-24' 3) 4) -eq '2027-02-14 2027-03-16 2028-03-05 2029-02-22')
    Check 'yearly: Adar II in regular years is Adar' ((Dates (HT 'HebrewYearly' '2024-03-17') 3) -eq '2027-03-16 2028-03-05 2029-02-22')
    Check 'yearly: Adar I in regular years is Adar' ((Dates (HT 'HebrewYearly' '2024-02-16') 3) -eq '2027-02-14 2028-03-05 2029-02-22')
    Check 'yearly: 30 Heshvan, last day' ((Dates (HT 'HebrewYearly' '2026-11-10') 5) -eq '2026-11-10 2027-11-30 2028-11-18 2029-11-07 2030-11-26')
    Check 'yearly: 30 Heshvan, next day' ((Dates (HT 'HebrewYearly' '2026-11-10' 2 'next') 5) -eq '2026-11-10 2027-11-30 2028-11-19 2029-11-08 2030-11-26')
    Check 'yearly: nothing before its first day' (-not (Test-TaskOnDate (HT 'HebrewYearly' '2027-12-24') ([datetime]'2026-12-05')))
    Check 'monthly: 15th' ((Dates (HT 'HebrewMonthly' '2026-02-02') 3) -eq '2026-03-04 2026-04-02 2026-05-02')
    $m = @((Dates (HT 'HebrewMonthly' '2026-02-17') 12) -split ' '); $m2 = @((Dates (HT 'HebrewMonthly' '2026-02-17' 2 'next') 12) -split ' ')
    Check 'monthly: 30th, once in every month' ($m.Count -eq 12 -and $m2.Count -eq 12 -and $m -contains '2026-04-17' -and $m2 -contains '2026-04-17' -and $m[0] -eq '2026-03-18' -and $m2[0] -eq '2026-03-19')

    # Fake today: 14 Adar 5786.
    Check 'quick: Hebrew date' ((Quick 'סיום מסכת כ"ה בכסלו 20:00') -eq 'סיום מסכת|Once|2026-12-05|20:00')
    Check 'quick: every year' ((Quick 'יום הולדת לסבא כל שנה י״ב בניסן') -eq 'יום הולדת לסבא|HebrewYearly|2026-03-30|09:00')
    Check 'quick: past year as a birth date' ((Quick "יום הולדת כל שנה י`"ב בניסן תש`"נ") -eq 'יום הולדת|HebrewYearly|1990-04-07|09:00')
    Check 'quick: every month' ((Quick 'תשלום כל חודש ט"ו בשבט') -eq 'תשלום|HebrewMonthly|2027-01-23|09:00')
    Check 'quick: today, then next year' ((Quick 'משלוח י״ד באדר 18:00') -eq 'משלוח|Once|2026-03-03|18:00' -and (Quick 'משלוח י״ד באדר 08:00') -eq 'משלוח|Once|2027-03-23|08:00')
    Check 'quick: Adar I and II' ((Quick "א ז' באדר א' 10:00") -eq 'א|Once|2027-02-14|10:00' -and (Quick "א ז' באדר ב' 10:00") -eq 'א|Once|2027-03-16|10:00')
    foreach ($plain in 'פגישה עם אב הבית מחר 10:00', 'לקנות ספר על ניסן מחר 10:00', 'לדבר עם רב באדר מחר 10:00', 'שיעור על תמוז מחר 10:00') {
        Check "quick: ordinary words stay ($plain)" ((Quick $plain) -eq (($plain -replace ' מחר 10:00', '') + '|Once|2026-03-04|10:00'))
    }
    Check 'quick: a word after the month is not a year' ((Quick 'כ״ה בכסלו תורה 10:00') -eq 'תורה|Once|2026-12-05|10:00')
    Check 'quick: summary line' ((Get-QuickSummary 'אזכרה כל שנה ז׳ באדר 10:00') -eq 'אזכרה · כל שנה, ז׳ באדר (16.3.2027) 10:00')

    # A date that does not exist every year must not skip the years without it.
    $global:FakeNow = [datetime]'2027-12-20T12:00:00'
    Check 'quick yearly: Adar I counts in regular years too' ((Quick "א כל שנה ז' באדר א' 10:00") -eq 'א|HebrewYearly|2027-02-14|10:00' -and (Dates (HT 'HebrewYearly' '2027-02-14') 3) -eq '2028-03-05 2029-02-22 2030-02-10')
    $global:FakeNow = [datetime]'2028-01-10T12:00:00'
    Check 'quick yearly: 30 Heshvan counts in short years too' ((Quick 'א כל שנה ל׳ בחשוון 10:00') -eq 'א|HebrewYearly|2027-11-30|10:00' -and (Dates (HT 'HebrewYearly' '2027-11-30') 1) -eq '2028-11-18')
    $global:FakeNow = [datetime]'2026-03-03T12:00:00'
    Check 'quick yearly: Adar stays open to the choice of custom' ((Quick 'א כל שנה ז׳ באדר 10:00') -eq 'א|HebrewYearly|2026-02-24|10:00')
    Check 'quick monthly: day only' ((Quick 'תשלום כל חודש בט״ו 10:00') -eq 'תשלום|HebrewMonthly|2026-03-04|10:00' -and (Quick "תשלום כל ט`"ו בחודש 10:00") -eq 'תשלום|HebrewMonthly|2026-03-04|10:00')
    Check 'quick monthly: the 30th starts this month' ((Quick 'תשלום כל ל׳ בחודש 10:00') -eq 'תשלום|HebrewMonthly|2026-02-17|10:00')
    Check 'quick monthly: ordinary words stay Gregorian' ((Quick 'פגישה כל חודש עם דני 10:00') -eq 'פגישה עם דני|Monthly|2026-03-03|10:00' -and (Quick 'דוח כל חודש בבית 10:00') -eq 'דוח בבית|Monthly|2026-03-03|10:00')
    Check 'quick: fitting weekday is taken, another one stays visible' ((Quick 'שיעור ביום שבת כ״ה בכסלו 20:00') -eq 'שיעור|Once|2026-12-05|20:00' -and (Quick 'שיעור יום שני כ״ה בכסלו 20:00') -eq 'שיעור יום שני|Once|2026-12-05|20:00')
    Check 'quick: a date beside "every day" is not lost' ((Quick 'שיעור כל יום כ״ה בכסלו 20:00') -eq 'שיעור כ״ה בכסלו|Daily|2026-03-03|20:00')
    Check 'quick: "ל" before the month' ((Quick 'א כ״ה לכסלו 10:00') -eq 'א|Once|2026-12-05|10:00' -and (Quick 'א י״ד לחודש ניסן 10:00') -eq 'א|Once|2026-04-01|10:00')

    # Every day of a regular and a leap year, written in letters and read back.
    $bad = @()
    for ($d = [datetime]'2025-09-23'; $d -lt [datetime]'2027-10-02'; $d = $d.AddDays(1)) {
        $got = Quick "א $(Format-HebrewDate $d -Year) 10:00"
        if ($got -ne "א|Once|$($d.ToString('yyyy-MM-dd'))|10:00") { $bad += "$($d.ToString('yyyy-MM-dd')) $got" }
    }
    Check "sync: 739 written dates come back ($($bad.Count) wrong, $($bad | Select-Object -First 3))" ($bad.Count -eq 0)

    # Whole rules against the independent library: every anchor of two years over a 19 year cycle.
    $hash = [int64]0; $n = 0
    for ($d = [datetime]'2025-09-23'; $d -lt [datetime]'2027-10-02'; $d = $d.AddDays(1)) {
        $h = Get-HebrewDate $d
        $special = $h.Day -eq 30 -or $h.Month -eq 14
        foreach ($adar in $(if ($special) { 1, 2, 3 } else { 2 })) { foreach ($short in $(if ($special) { 'last', 'next' } else { 'last' })) {
            $t = [pscustomobject]@{ Repeat = 'HebrewYearly'; Date = $d.ToString('yyyy-MM-dd'); HebrewAdar = $adar; HebrewShort = $short }
            for ($y = 5788; $y -lt 5807; $y++) { foreach ($x in Get-HebrewYearDays $t $y) { $hash = ($hash * 31 + $x.Year * 10000 + $x.Month * 100 + $x.Day) % 1000000007; $n++ } }
        } }
    }
    Check "sync: yearly rules, 18532 results match ($n, $hash)" ($n -eq 18532 -and $hash -eq 548431493)
    $hash = [int64]0; $n = 0
    $four = (HT 'HebrewMonthly' '2026-02-18'), (HT 'HebrewMonthly' '2026-02-16'), (HT 'HebrewMonthly' '2026-02-17'), (HT 'HebrewMonthly' '2026-02-17' 2 'next')
    for ($d = [datetime]'2026-10-01'; $d -lt [datetime]'2032-10-01'; $d = $d.AddDays(1)) {
        for ($k = 0; $k -lt 4; $k++) { if (Test-TaskOnDate $four[$k] $d) { $hash = ($hash * 31 + $k * 100000000 + $d.Year * 10000 + $d.Month * 100 + $d.Day) % 1000000007; $n++ } }
    }
    Check "sync: monthly rules over six years match ($n, $hash)" ($n -eq 296 -and $hash -eq 971083486)
    $hash = [int64]0; $n = 0
    for ($d = [datetime]'2020-01-01'; $d -lt [datetime]'2060-01-01'; $d = $d.AddDays(1)) { $h = Get-HebrewDate $d; $hash = ($hash * 31 + $h.Year * 10000 + $h.Month * 100 + $h.Day) % 1000000007; $n++ }
    Check "sync: every single day of 40 years matches ($n, $hash)" ($n -eq 14610 -and $hash -eq 699089607)

    # Both sides of the dialog.
    $script:Tasks = @((HT 'HebrewYearly' '2024-02-16'))
    $script:seen = @{ Bad = @(); N = 0 }
    During { Show-TaskDialog $script:Tasks[0] } {
        function Pick($i, $tag) { $hebBoxes[$i].SelectedItem = @($hebBoxes[$i].Items | Where-Object { $_.Tag -eq $tag })[0] }
        function Now3 { ($hebBoxes | ForEach-Object { $_.SelectedItem.Tag }) -join '/' }
        $script:seen.Text = $onceDate.Text
        # Adar I of a leap year, moved to a regular year and back.
        Pick 2 5786; $script:seen.Regular = "$(Now3) $($adarBox.SelectedIndex)"
        Pick 2 5787; $script:seen.Leap = Now3
        # 30 Heshvan 5787, then a year in which it has 29 days.
        $onceDate.SelectedDate = [datetime]'2026-11-10'; $before = $hebNote.Text
        Pick 2 5786; $script:seen.Moved = "$(Now3) $($hebNote.Text -like '*אין ל׳*') $($before -like '*אין ל׳*')"
        $repeatBox.SelectedIndex = 2; $script:seen.MovedOnce = "$($hebNote.Visibility) $($hebNote.Text -like '*המועדים*')"
        $onceDate.SelectedDate = [datetime]'2026-11-11'; $script:seen.After = [string]$hebNote.Visibility
        $repeatBox.SelectedIndex = 8
        for ($d = [datetime]'2025-09-23'; $d -lt [datetime]'2030-10-01'; $d = $d.AddDays(47)) {
            $h = Get-HebrewDate $d
            $onceDate.SelectedDate = $d
            if ((Now3) -ne "$($h.Day)/$($h.Month)/$($h.Year)") { $script:seen.Bad += "to $d" }
            $onceDate.SelectedDate = [datetime]'2024-02-16'
            Pick 2 $h.Year; Pick 1 $h.Month; Pick 0 $h.Day
            if ($onceDate.SelectedDate -ne $d) { $script:seen.Bad += "from $d" }
            $script:seen.N++
        }
        Close-DialogOverlay
    }
    Check "dialog sync: $($script:seen.N) dates in both directions ($($script:seen.Bad -join ', '))" ($script:seen.N -ge 39 -and $script:seen.Bad.Count -eq 0)
    Check "dialog sync: day before month ($($script:seen.Text))" ($script:seen.Text -match '^16\D0?2\D2024$')
    Check "dialog sync: Adar I survives a regular year ($($script:seen.Regular), $($script:seen.Leap))" ($script:seen.Regular -eq '7/14/5786 0' -and $script:seen.Leap -eq '7/6/5787')
    Check "dialog sync: a missing 30th is said aloud ($($script:seen.Moved), $($script:seen.MovedOnce), $($script:seen.After))" ($script:seen.Moved -eq '29/2/5786 True False' -and $script:seen.MovedOnce -eq 'Visible False' -and $script:seen.After -eq 'Collapsed')

    # The day before, as the dialog advises.
    $script:NotifiedIds = @{}; $script:Tasks = @((HT 'HebrewYearly' '2025-03-15')); $script:Tasks[0].Notify = $true; $script:Tasks[0].RemindBefore = 1440
    $global:FakeNow = [datetime]'2026-03-03T17:59:00'; On-Tick; $early = $script:OpenToasts.Count
    $global:FakeNow = [datetime]'2026-03-03T18:00:20'; On-Tick
    Check 'reminder: a day before the Hebrew day, once' ($early -eq 0 -and $script:OpenToasts.Count -eq 1); foreach ($w in @($script:OpenToasts)) { Close-Toast $w }
    $global:FakeNow = [datetime]'2026-03-03T12:00:00'; $script:NotifiedIds = @{}

    # Whatever calendar Windows uses, the Gregorian side stays Gregorian. The second CI step sets the Hebrew one.
    if ($env:HEBREW_WINDOWS) {
        $raw = New-Object System.Globalization.CultureInfo('he-IL')
        Check "windows calendar: Windows itself is Hebrew now ($(([datetime]'2026-03-03').ToString('d MMMM yyyy', $raw)))" ($raw.DateTimeFormat.Calendar -is [System.Globalization.HebrewCalendar])
    }
    $script:inTimer = ''
    $script:q1 = New-Object System.Windows.Threading.DispatcherTimer; $script:q1.Interval = [TimeSpan]::FromMilliseconds(20)
    $script:q1.Add_Tick({ $script:q1.Stop(); $script:inTimer = Get-TodayStr }); $script:q1.Start(); Pump 300
    Check 'windows calendar: also inside timers and clicks' ($script:inTimer -eq '2026-03-03')
    Refresh-List
    Check "windows calendar: header month ($($script:TopDate.Text))" ($script:TopDate.Text -eq 'יום שלישי, י״ד באדר · 3 במרץ')
    $wrong = 0; $heb = New-Object System.Globalization.CultureInfo('he-IL'); $heb.DateTimeFormat.Calendar = New-Object System.Globalization.HebrewCalendar
    for ($d = [datetime]'2025-09-23'; $d -lt [datetime]'2027-10-02'; $d = $d.AddDays(1)) { if ((Repair-Day $d.ToString('yyyy-MM-dd', $heb)) -ne $d.ToString('yyyy-MM-dd')) { $wrong++ } }
    Check "windows calendar: all 739 old spellings are repaired ($wrong wrong)" ($wrong -eq 0)

    # Screens
    $script:Tasks = @((HT 'HebrewYearly' '2025-03-14')); $script:Filter = 'today'; Refresh-List
    Check 'list: yearly task shows on its Hebrew day' (@($script:TaskList.ItemsSource).Count -eq 1 -and @($script:TaskList.ItemsSource)[0].SubText -eq 'כל שנה, י״ד באדר')
    Check 'header: both dates' ($script:TopDate.Text -like '*י״ד באדר · 3*' -and $script:TopDate.ToolTip -like '*ט״ו באדר*')
    $script:HebrewOn = $false; Refresh-List
    Check 'header: can be switched off' ($script:TopDate.Text -notlike '*אדר*'); $script:HebrewOn = $true

    $script:Tasks = @((HT 'HebrewYearly' '2026-02-24'))
    $script:seen = @{}
    During { Show-TaskDialog $script:Tasks[0] } {
        $script:seen.Row = ($hebBoxes | ForEach-Object { $_.SelectedItem.Content }) -join ' '
        $script:seen.Adar = "$($adarBox.Visibility) $($shortBox.Visibility)"
        $script:seen.Note = $hebNote.Text
        $adarBox.SelectedIndex = 0
        $script:seen.Note1 = $hebNote.Text
        # 7 Adar 5786 -> 7 Kislev 5786 -> 30 Kislev 5786
        $hebBoxes[1].SelectedItem = @($hebBoxes[1].Items | Where-Object { $_.Tag -eq 3 })[0]; Pump 50
        $script:seen.Month = $onceDate.SelectedDate
        $hebBoxes[0].SelectedIndex = 29; Pump 50
        $script:seen.Day = $onceDate.SelectedDate; $script:seen.Short = "$($adarBox.Visibility) $($shortBox.Visibility)"
        $hebBoxes[2].SelectedItem = @($hebBoxes[2].Items | Where-Object { $_.Tag -eq 5790 })[0]; Pump 50
        $script:seen.Year = $onceDate.SelectedDate
        $onceDate.SelectedDate = [datetime]'2026-02-24'; Pump 50
        $script:seen.Back = ($hebBoxes | ForEach-Object { $_.SelectedItem.Content }) -join ' '
        & $script:DlgSaveAction
    }
    Check 'dialog: opens on the Hebrew date' ($script:seen.Row -eq 'ז׳ אדר תשפ״ו' -and $script:seen.Adar -eq 'Visible Collapsed')
    Check 'dialog: next days follow the choice' ($script:seen.Note -like '*16.3.2027*' -and $script:seen.Note1 -like '*14.2.2027*')
    Check 'dialog: choosing month, day and year' ($script:seen.Month -eq [datetime]'2025-11-27' -and $script:seen.Day -eq [datetime]'2025-12-20' -and $script:seen.Short -eq 'Collapsed Visible')
    Check 'dialog: a day that does not exist becomes the 29th' ($script:seen.Year -eq [datetime]'2029-12-06')
    Check 'dialog: Gregorian side updates the Hebrew one' ($script:seen.Back -eq 'ז׳ אדר תשפ״ו')
    Load-Tasks
    Check 'dialog: saved' ($script:Tasks[0].Repeat -eq 'HebrewYearly' -and $script:Tasks[0].Date -eq '2026-02-24' -and $script:Tasks[0].HebrewAdar -eq 1)
    $script:cells = ''
    During { Show-MonthDialog } { $script:cells = ($script:MonthBox.Children[0].Children[2].Text -replace "`n", ' ') + '|' + $script:MonthBox.Children[2].Text; Close-DialogOverlay }
    Check 'month view: Hebrew title and day' ($script:cells -like 'מרץ 2026 אדר-ניסן תשפ״ו|יום שלישי, 3 במרץ · י״ד באדר תשפ״ו')

    # Reminder
    $script:NotifiedIds = @{}; $script:Tasks = @((HT 'HebrewYearly' '2025-03-14')); $script:Tasks[0].Time = '13:00'; $script:Tasks[0].Notify = $true
    $global:FakeNow = [datetime]'2026-03-03T13:00:20'; On-Tick
    Check 'reminder: comes on the Hebrew day' ($script:OpenToasts.Count -eq 1); foreach ($w in @($script:OpenToasts)) { Close-Toast $w }
    $global:FakeNow = [datetime]'2026-03-03T12:00:00'

    # Calendar files
    $script:Tasks = @((HT 'HebrewYearly' '2026-02-24' 3))
    $ics = Export-IcsText
    Check 'ics: ten real days' (([regex]::Matches($ics, 'BEGIN:VEVENT')).Count -eq 10 -and $ics -match 'DTSTART:20270316T180000')
    $again = Import-IcsText $ics
    Check 'ics: own file is not imported twice' ($again.Added -eq 0 -and $script:Tasks.Count -eq 1)
    $script:Tasks = @(); $back = Import-IcsText $ics
    Check 'ics: comes back as one task' ($back.Added -eq 1 -and $script:Tasks[0].Repeat -eq 'HebrewYearly' -and $script:Tasks[0].Date -eq '2026-02-24' -and $script:Tasks[0].HebrewAdar -eq 3)

    # Hebrew calendar chosen in Windows
    $he = New-Object System.Globalization.CultureInfo('he-IL'); $he.DateTimeFormat.Calendar = New-Object System.Globalization.HebrewCalendar
    $old = [System.Threading.Thread]::CurrentThread.CurrentCulture
    $written = ([datetime]'2027-03-16').ToString('yyyy-MM-dd', $he)
    [System.Threading.Thread]::CurrentThread.CurrentCulture = $he
    Set-GregorianCulture
    Check 'windows calendar: days are stored in digits' ((Get-TodayStr) -eq '2026-03-03')
    [System.Threading.Thread]::CurrentThread.CurrentCulture = $old
    Check "windows calendar: old text is repaired ($written)" ($written -notmatch '^\d{4}-' -and (Repair-Day $written) -eq '2027-03-16' -and (Repair-Day '') -eq '')

    # Search
    Click $script:SearchToggleBtn; $script:SearchBox.Text = 'zzz'
    Check 'search: opens and filters' ($script:SearchWrap.Visibility -eq 'Visible' -and @($script:TaskList.ItemsSource).Count -eq 0)
    Click $script:SearchClearBtn
    Check 'search: X closes and clears' ($script:SearchWrap.Visibility -eq 'Collapsed' -and $script:SearchBox.Text -eq '')
    Click $script:SearchToggleBtn; Click $script:SearchClearBtn
    Check 'search: X closes an empty box too' ($script:SearchWrap.Visibility -eq 'Collapsed')

    # Sounds
    $all = @(@(Get-SoundProfiles) + $script:SuccessProfile)
    foreach ($p in $all) {
        $b = [IO.File]::ReadAllBytes((Get-SoundPath $p.Id)); $c = ($b.Length - 44) / 2; $v = New-Object 'int16[]' $c; [Buffer]::BlockCopy($b, 44, $v, 0, $c * 2)
        $peak = ($v | Measure-Object -Maximum).Maximum
        Check "sound $($p.Id): not clipped, silent at both ends (peak $peak)" ($peak -gt 3000 -and $peak -lt 21000 -and [math]::Abs($v[0]) -lt 60 -and [math]::Abs($v[$c - 1]) -lt 60)
    }
    $script:SettingsPopup.IsOpen = $true; Pump 300
    Check 'sound list' ($script:SoundPickCombo.Items.Count -eq 8); $script:SettingsPopup.IsOpen = $false

    # Deleting every task
    $script:TodoistHidden = @('1'); $x = T 'x' '18:00' 'Daily'; $y = T 'y' '18:00' 'Daily'; $y | Add-Member ExternalId 'todoist:77'
    $script:Tasks = @($x, $y)
    During { Show-DeleteAllDialog } { Click @($script:DlgMsgContent.Children)[-1].Children[0] }
    Check 'delete all: cancel keeps everything' ($script:Tasks.Count -eq 2)
    During { Show-DeleteAllDialog } { Click @($script:DlgMsgContent.Children)[-1].Children[1] }
    Check 'delete all: list is empty, Todoist ones stay hidden' ($script:Tasks.Count -eq 0 -and ($script:TodoistHidden -join ',') -eq '1,77')
    Undo-Remove
    Check 'delete all: undo' ($script:Tasks.Count -eq 2 -and ($script:TodoistHidden -join ',') -eq '1')
    [void](Remove-AllTasks); Load-Tasks; $empty = @($script:Tasks).Count
    [void](Restore-Backup @(Get-Backups)[0].FullName)
    Check 'delete all: backup of today brings all back' ($empty -eq 0 -and ($script:Tasks.Title -join ',') -eq 'x,y')

    # Full reset
    $script:restarted = 0
    function Restart-App { $script:restarted++ }
    $keep = Join-Path $PSScriptRoot 'my-notes.txt'; [IO.File]::WriteAllText($keep, 'x'); Save-Settings
    During { Show-ResetDialog } { Click @($script:DlgMsgContent.Children)[-1].Children[1]; $script:dt.Interval = [TimeSpan]::FromMilliseconds(300); $script:act = { Click @($script:DlgMsgContent.Children)[-1].Children[0] }; $script:dt.Start() }
    Check 'reset: not without the word' ($script:restarted -eq 0 -and (Test-Path $script:DataFile))
    $lock = [IO.File]::Open($script:DataFile, 'Open', 'Read', 'None')
    During { Reset-App } { Click @($script:DlgMsgContent.Children)[-1].Children[0] }
    $lock.Dispose()
    Check 'reset: a locked file is reported, nothing is lost' ($script:restarted -eq 0 -and -not $script:NoSave -and $script:Tasks.Count -eq 2 -and (Test-Path $script:SettingsFile))
    During { Show-ResetDialog } { $script:ResetWord.Text = 'איפוס'; Click @($script:DlgMsgContent.Children)[-1].Children[1] }
    Save-Tasks; Save-Settings
    Check 'reset: all data is gone and stays gone' ($script:restarted -eq 1 -and -not (Test-Path $script:DataFile) -and -not (Test-Path $script:SettingsFile) -and @(Get-Backups).Count -eq 0)
    Check 'reset: other files are left alone' (Test-Path $keep)
} catch {
    Write-Host "FAIL  test crashed: $($_.Exception.Message) $($_.ScriptStackTrace)"; $script:fails++
}
[Environment]::Exit($script:fails)
