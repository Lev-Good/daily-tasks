Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

# Enable DPI awareness so the WPF window is crisp on high-DPI displays (must run before any window is created)
try {
    Add-Type -TypeDefinition @"
using System.Runtime.InteropServices;
public static class DailyTasksDpi {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
"@ -ErrorAction Stop
    [void][DailyTasksDpi]::SetProcessDPIAware()
} catch {}

try {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class DailyTasksFullscreen {
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern IntPtr GetShellWindow();
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int index);
    [DllImport("user32.dll", CharSet = CharSet.Auto)] public static extern int GetClassName(IntPtr h, System.Text.StringBuilder name, int max);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
"@ -ErrorAction Stop
} catch {}

# System-wide shortcut: a hidden window that receives WM_HOTKEY.
try {
    Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;
public class DailyTasksHotkey : NativeWindow {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint key);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
    public event EventHandler Pressed;
    bool on;
    public bool Register(uint mods, uint key) {
        if (Handle == IntPtr.Zero) CreateHandle(new CreateParams());
        if (!on) on = RegisterHotKey(Handle, 1, mods, key);
        return on;
    }
    public void Unregister() { if (on) { UnregisterHotKey(Handle, 1); on = false; } }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x0312 && Pressed != null) Pressed(this, EventArgs.Empty);
        base.WndProc(ref m);
    }
}
"@ -ErrorAction Stop
} catch {}

# Stored days are always yyyy-MM-dd in the Gregorian calendar. With the Hebrew calendar
# chosen in Windows, ToString would otherwise write other digits into tasks.json.
function Set-GregorianCulture {
    try {
        $c = [Globalization.CultureInfo][System.Threading.Thread]::CurrentThread.CurrentCulture.Clone()
        $c.DateTimeFormat.Calendar = New-Object System.Globalization.GregorianCalendar
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $c
    } catch {}
}
Set-GregorianCulture

# Hebrew month and weekday names, always of the Gregorian calendar (a Hebrew calendar
# chosen in Windows would otherwise replace it here too).
function Get-HebrewCulture {
    $c = New-Object System.Globalization.CultureInfo('he-IL', $false)
    $c.DateTimeFormat.Calendar = New-Object System.Globalization.GregorianCalendar
    return $c
}

# Single instance: the first process owns the mutex; a second launch asks the
# running instance to show its window and exits. Every step is guarded - if the
# mutex cannot be created at all (locked-down machine) the app still starts
# instead of dying silently.
try {
    $mutex = New-Object System.Threading.Mutex($false, 'Global\DailyTasksApp_Hebrew')
    if (-not $mutex.WaitOne(0, $false)) {
        try {
            $ev = New-Object System.Threading.EventWaitHandle($false, 'AutoReset', 'Global\DailyTasksApp_Show')
            [void]$ev.Set()
            $ev.Dispose()
        } catch {}
        exit
    }
} catch {}

# Launch mode: a manual launch (desktop/Start shortcut or double-click) passes
# --show via the launcher, so the window is always shown even when "start
# minimized" is enabled. Only the Startup shortcut passes --autostart, which
# honors that setting on automatic boot launch.
$script:AutoStart = $args -contains '--autostart'
$script:BootArgs = ($args -join ' ')

$script:DataFile = Join-Path $PSScriptRoot 'tasks.json'
$script:SettingsFile = Join-Path $PSScriptRoot 'settings.json'
$script:SoundEnabled = $true
$script:NotifySound = 'chime'
$script:NotifyVolume = 70
$script:NotifyPlayer = $null
$script:NotifyPlaying = $false
$script:StartMinimized = $false
$script:Pinned = $false
$script:HotkeyOn = $true
$script:Hotkey = $null
$script:QuickWin = $null
$script:MorningOn = $false
$script:MorningDay = ''
$script:UiScale = 100
$script:CatFilter = ''
$script:LastShown = @{}
$script:TourStep = -1
$script:TourPending = $false
$script:HebrewOn = $true
$script:ShownList = ''
$script:NoSave = $false
$script:ShowToastsFullscreen = $false
$script:Filter = 'today'
$script:ThemeMode = 'auto'
$script:IsDark = $false
$script:SampleAdded = $false
$script:TodoistBase = 'https://api.todoist.com/api/v1'
$script:TodoistToken = ''
$script:TodoistPendingClose = @()
$script:TodoistPendingReopen = @()
$script:TodoistHidden = @()
$script:TodoistJob = $null
$script:TodoistLastSync = [datetime]::MinValue
$script:SurfaceCard = '#FFFFFF'
$script:ThemeTokens = @{}
$script:MissedShown = $false
$script:Tasks = @()
$script:TasksBackup = ''
$script:BackupDay = ''
$script:Undo = $null
$script:Snoozed = @{}
$script:OpenToasts = @()
$script:DeferredToasts = @()
$script:DlgOverlay = $null
$script:DlgContent = $null
$script:DlgMsgContent = $null
$script:DlgMsgWasOpen = $false
$script:DlgFrame = $null
$script:DlgResult = $null
$script:DlgSaveAction = $null
$script:NotifiedIds = @{}
$script:NotifiedDate = ''
$script:LastMinute = ''
$script:Exiting = $false
$script:EntranceTimer = $null
$script:InstallExitTimer = $null
$script:UiErrorShown = $false
$script:Tray = $null
$script:App = $null
$script:AppVersion = '1.8.2'
$script:UpdateUrl = 'https://api.github.com/repos/Lev-Good/daily-tasks/releases/latest'
$script:UpdateJob = $null
$script:UpdateTimer = $null
$script:UpdateChecking = $false
$script:UpdateManual = $false
$script:UpdatePhase = 'idle'
$script:UpdateMsg = $null
$script:UpdateDlBtn = $null
$script:UpdateLaterBtn = $null
$script:DownloadJob = $null
$script:DownloadTimer = $null
$script:DownloadTarget = ''
$script:DownloadDigest = ''
$script:SoundPlayers = New-Object System.Collections.ArrayList

function Get-TodayStr {
    (Get-Date).ToString('yyyy-MM-dd')
}

$script:NeutralMap = @{
    '#111827' = '#E7E9EF'; '#171B26' = '#E7E9EF'; '#374151' = '#C9CED9'; '#6B7280' = '#999FAE'
    '#E5E7EB' = '#2E3341'; '#E6E8EF' = '#2E3341'; '#F3F4F6' = '#2B303D'; '#9CA3AF' = '#5A6274'
    '#C7CBD1' = '#3A404E'; '#D1D5DB' = '#3A404E'; '#EEF2FF' = '#2A2F42'; '#E0E7FF' = '#2A2F42'
}

function Get-Brush([string]$hex) {
    $key = $hex.ToUpper()
    if ($script:IsDark -and $script:NeutralMap.ContainsKey($key)) { $hex = $script:NeutralMap[$key] }
    $hex = $hex.TrimStart('#')
    $r = [Convert]::ToByte($hex.Substring(0, 2), 16)
    $g = [Convert]::ToByte($hex.Substring(2, 2), 16)
    $b = [Convert]::ToByte($hex.Substring(4, 2), 16)
    return New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]::FromRgb($r, $g, $b))
}

# Colors are looked up at run time, so a theme change applies to open windows at once.
function Resolve-ThemeXaml([string]$s) {
    foreach ($k in $script:ThemeTokens.Keys) {
        $s = $s.Replace('@' + $k + '@', '{DynamicResource T_' + $k + '}')
    }
    return $s
}

function Test-DarkTheme {
    if ($script:ThemeMode -eq 'dark') { return $true }
    if ($script:ThemeMode -eq 'light') { return $false }
    try {
        return ((Get-ItemPropertyValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction Stop) -eq 0)
    } catch { return $false }
}

function Apply-Theme {
    $script:IsDark = Test-DarkTheme
    if ($script:IsDark) {
        $script:ThemeTokens = @{
            'BG' = '#15171E'; 'CARD' = '#1F222B'; 'CARDDONE' = '#1A1D26'; 'BORDER' = '#2E3341'
            'TEXT' = '#E7E9EF'; 'TEXT2' = '#C9CED9'; 'MUT' = '#999FAE'
            'TINT' = '#2A2F42'; 'HERO1' = '#1E2330'; 'HERO2' = '#191D27'; 'TRACK' = '#333A49'
            'PILL' = '#262B37'; 'GHOST' = '#363C4C'; 'HOVER' = '#2B303D'; 'HOVER2' = '#363C4B'
            'THUMB' = '#3A404E'; 'THUMBH' = '#5A6274'; 'THUMBD' = '#6E7687'; 'INPUT' = '#15171E'
            'ACCENT' = '#818CF8'; 'LATE' = '#FF8A8A'
        }
    } else {
        $script:ThemeTokens = @{
            'BG' = '#F2F3F7'; 'CARD' = '#FFFFFF'; 'CARDDONE' = '#F6F7F9'; 'BORDER' = '#E6E8EF'
            'TEXT' = '#111827'; 'TEXT2' = '#374151'; 'MUT' = '#6B7280'
            'TINT' = '#EEF2FF'; 'HERO1' = '#FAF9FF'; 'HERO2' = '#F2F3FA'; 'TRACK' = '#E6E7F2'
            'PILL' = '#F0F1F5'; 'GHOST' = '#C9CCD6'; 'HOVER' = '#F3F4F6'; 'HOVER2' = '#E5E7EB'
            'THUMB' = '#C9CDD4'; 'THUMBH' = '#9CA3AF'; 'THUMBD' = '#6B7280'; 'INPUT' = '#FFFFFF'
            'ACCENT' = '#4F46E5'; 'LATE' = '#C62F2F'
        }
    }
    $script:SurfaceCard = $script:ThemeTokens['CARD']
    $conv = New-Object System.Windows.Media.BrushConverter
    foreach ($k in $script:ThemeTokens.Keys) {
        $brush = $conv.ConvertFromInvariantString($script:ThemeTokens[$k])
        $brush.Freeze()
        $script:App.Resources["T_$k"] = $brush
    }
}

# Minimal error log for diagnostics (capped size)
function Write-Log([string]$msg) {
    try {
        $p = Join-Path $PSScriptRoot 'error.log'
        [System.IO.File]::AppendAllText($p, (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + ' ' + $msg + [Environment]::NewLine)
        $fi = Get-Item -LiteralPath $p -ErrorAction SilentlyContinue
        if ($null -ne $fi -and $fi.Length -gt 262144) {
            $tail = Get-Content -LiteralPath $p -Tail 400
            [System.IO.File]::WriteAllLines($p, $tail, (New-Object System.Text.UTF8Encoding($false)))
        }
    } catch {}
}

# Last resort when something goes wrong: never fail silently. Shows the error (RTL)
# and points at error.log so the user can report something useful. The wording of
# $lead differs between a startup failure and an error during a running session.
function Show-FatalError([string]$detail, [string]$lead = 'משימות יומיות לא הצליחה לעלות.') {
    $logPath = Join-Path $PSScriptRoot 'error.log'
    $msg = "$lead`r`n`r`n$detail`r`n`r`nפרטים מלאים נשמרו בקובץ:`r`n$logPath"
    try {
        $opts = [System.Windows.Forms.MessageBoxOptions]::RtlReading -bor [System.Windows.Forms.MessageBoxOptions]::RightAlign
        # NOTE: argument 5 is a MessageBoxDefaultButton. Passing a MessageBoxOptions
        # value there throws, and the dialog silently fell back to an LTR English box.
        [System.Windows.Forms.MessageBox]::Show(
            $msg,
            'משימות יומיות - שגיאה',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error,
            [System.Windows.Forms.MessageBoxDefaultButton]::Button1,
            $opts) | Out-Null
    } catch {
        try {
            [void][System.Reflection.Assembly]::LoadWithPartialName('System.Windows.Forms')
            [System.Windows.Forms.MessageBox]::Show($msg, 'DailyTasks error', 'OK', 'Error') | Out-Null
        } catch {}
    }
}

# Safe time parsing: returns a TimeSpan or $null when the string is invalid (legacy/corrupt data)
function Get-TimeSpanSafe([string]$s) {
    $ts = [TimeSpan]::Zero
    # .NET reads "24:00" as 24 days, so anything outside a single day is rejected.
    if ([TimeSpan]::TryParse([string]$s, [ref]$ts) -and $ts -ge [TimeSpan]::Zero -and $ts.TotalDays -lt 1) { return $ts }
    return $null
}

# Writes to a temp file and swaps it in, so a crash or a forced close never leaves
# a truncated file behind.
function Write-FileAtomic([string]$path, [string]$text) {
    $enc = New-Object System.Text.UTF8Encoding($false)
    $tmp = $path + '.tmp'
    try {
        [System.IO.File]::WriteAllText($tmp, $text, $enc)
        if (Test-Path -LiteralPath $path) {
            try {
                # $null would be coerced to "" for a [string] parameter and File.Replace
                # then fails with "The path is not of a legal form". NullString is a real null.
                [System.IO.File]::Replace($tmp, $path, [System.Management.Automation.Language.NullString]::Value)
            } catch {
                # No Replace support / locked target: still land the data, then drop the temp.
                [System.IO.File]::Copy($tmp, $path, $true)
                [System.IO.File]::Delete($tmp)
            }
        } else {
            [System.IO.File]::Move($tmp, $path)
        }
    } catch {
        Write-Log ('Write-FileAtomic: ' + $_.Exception.Message)
        [System.IO.File]::WriteAllText($path, $text, $enc)
    }
}

# ---------------------------------------------------------------------------
# Hebrew dates. Only the Gregorian day is stored; the Hebrew one is worked out from it
# by .NET's own HebrewCalendar, offline. It covers the years 1583-2239.
# ---------------------------------------------------------------------------
$script:HebCal = New-Object System.Globalization.HebrewCalendar
# Position = number of the month in a leap year, so a name always means the same number.
$script:HebMonths = @('', 'תשרי', 'חשוון', 'כסלו', 'טבת', 'שבט', 'אדר א׳', 'אדר ב׳', 'ניסן', 'אייר', 'סיוון', 'תמוז', 'אב', 'אלול', 'אדר')

# Month: 1-13 as in a leap year (6 = Adar I, 7 = Adar II), 14 = Adar of a regular year.
function Get-HebrewDate($d) {
    if ($null -eq $d -or $d -lt $script:HebCal.MinSupportedDateTime -or $d -gt $script:HebCal.MaxSupportedDateTime) { return $null }
    $y = $script:HebCal.GetYear($d)
    $m = $script:HebCal.GetMonth($d)
    if (-not $script:HebCal.IsLeapYear($y)) { if ($m -eq 6) { $m = 14 } elseif ($m -gt 6) { $m++ } }
    return [pscustomobject]@{ Year = $y; Month = $m; Day = $script:HebCal.GetDayOfMonth($d) }
}

# The calendar's own number of a month in that year; 0 when the year has no such month.
function Get-HebrewMonthNumber([int]$year, [int]$month) {
    if ($script:HebCal.IsLeapYear($year)) { if ($month -eq 14) { return 0 }; return $month }
    if ($month -eq 14) { return 6 }
    if ($month -eq 6 -or $month -eq 7) { return 0 }
    if ($month -gt 7) { return $month - 1 }
    return $month
}

# Gregorian day of a Hebrew date, or nothing when there is no such date.
function ConvertFrom-HebrewDate([int]$year, [int]$month, [int]$day) {
    if ($year -lt 5344 -or $year -gt 5998) { return $null }
    $m = Get-HebrewMonthNumber $year $month
    if ($m -eq 0 -or $day -lt 1 -or $day -gt $script:HebCal.GetDaysInMonth($year, $m)) { return $null }
    return $script:HebCal.ToDateTime($year, $m, $day, 0, 0, 0, 0)
}

# 15 -> ט״ו. Years are written without the thousands, as is usual.
function Format-HebrewNumber([int]$n) {
    $n = $n % 1000
    $text = ''
    foreach ($p in @(400, 'ת'), @(300, 'ש'), @(200, 'ר'), @(100, 'ק'), @(90, 'צ'), @(80, 'פ'), @(70, 'ע'), @(60, 'ס'), @(50, 'נ'), @(40, 'מ'), @(30, 'ל'), @(20, 'כ'), @(10, 'י'), @(9, 'ט'), @(8, 'ח'), @(7, 'ז'), @(6, 'ו'), @(5, 'ה'), @(4, 'ד'), @(3, 'ג'), @(2, 'ב'), @(1, 'א')) {
        # 15 and 16 are written 9+6 and 9+7; 17-19 are regular.
        if ($n -eq 15 -or $n -eq 16) { $text += 'ט'; $n -= 9 }
        while ($n -ge $p[0]) { $text += $p[1]; $n -= $p[0] }
    }
    if ($text.Length -le 1) { return $text + [char]0x05F3 }
    return $text.Insert($text.Length - 1, [string][char]0x05F4)
}

function Format-HebrewDate($d, [switch]$Year) {
    $h = Get-HebrewDate $d
    if ($null -eq $h) { return '' }
    $text = (Format-HebrewNumber $h.Day) + ' ב' + $script:HebMonths[$h.Month]
    if ($Year) { $text += ' ' + (Format-HebrewNumber $h.Year) }
    return $text
}

# The days on which a yearly Hebrew task falls in one Hebrew year.
function Get-HebrewYearDays($t, [int]$year) {
    $start = Get-TaskDate $t
    if ($null -eq $start) { return }
    $h = Get-HebrewDate $start
    if ($null -eq $h) { return }
    $months = @($h.Month)
    if ($script:HebCal.IsLeapYear($year)) {
        # Adar of a regular year: the user chose the first, the second or both (3).
        if ($h.Month -eq 14) { $months = switch ([int]$t.HebrewAdar) { 1 { 6 } 3 { 6, 7 } default { 7 } } }
    } elseif ($h.Month -eq 6 -or $h.Month -eq 7) { $months = @(14) }
    foreach ($m in @($months)) {
        $d = ConvertFrom-HebrewDate $year $m $h.Day
        if ($null -eq $d) {
            # The 30th in a year in which that month has 29 days.
            $d = ConvertFrom-HebrewDate $year $m 29
            if ($null -ne $d -and $t.HebrewShort -eq 'next') { $d = $d.AddDays(1) }
        }
        if ($null -ne $d) { $d }
    }
}

function Test-HebrewOnDate($t, [datetime]$day) {
    $h = Get-HebrewDate $day
    if ($null -eq $h) { return $false }
    if ($t.Repeat -eq 'HebrewYearly') { return @(Get-HebrewYearDays $t $h.Year) -contains $day.Date }
    $start = Get-HebrewDate (Get-TaskDate $t)
    if ($null -eq $start) { return $false }
    if ($start.Day -le 29) { return $h.Day -eq $start.Day }
    if ($h.Day -eq 30) { return $true }
    # A month of 29 days: on its last day, or on the first of the next month.
    if ($t.HebrewShort -eq 'next') { return $h.Day -eq 1 -and (Get-HebrewDate $day.AddDays(-1)).Day -eq 29 }
    return $h.Day -eq 29 -and (Get-HebrewDate $day.AddDays(1)).Day -eq 1
}

# The first days from $from on, at most $count of them.
function Get-HebrewDays($t, [datetime]$from, [int]$count) {
    $start = Get-TaskDate $t
    if ($null -eq $start) { return }
    if ($start -gt $from) { $from = $start }
    $h = Get-HebrewDate $from
    if ($null -eq $h) { return }
    if ($t.Repeat -eq 'HebrewYearly') {
        $days = @(for ($y = $h.Year; $y -le $h.Year + $count; $y++) { Get-HebrewYearDays $t $y })
        return @($days | Where-Object { $_ -ge $from.Date } | Select-Object -First $count)
    }
    $days = @()
    for ($d = $from.Date; $days.Count -lt $count -and $d -lt $script:HebCal.MaxSupportedDateTime.AddDays(-2); $d = $d.AddDays(1)) {
        if (Test-HebrewOnDate $t $d) { $days += $d }
    }
    return $days
}

# "ט״ו" -> 15; 0 when it is not a day of a month.
function ConvertFrom-HebrewDay([string]$text) {
    $plain = $text -replace '["''\u05F3\u05F4\u201D\u2019]', ''
    for ($i = 1; $i -le 30; $i++) { if (((Format-HebrewNumber $i) -replace '[\u05F3\u05F4]', '') -eq $plain) { return $i } }
    return 0
}

# Finds "כ״ה בכסלו", with or without a year. Returns the matched text, month, day and year (0 = none).
function Find-HebrewDate([string]$text) {
    $q = '["''\u05F3\u05F4\u201D\u2019]'
    $months = 'תשרי|מר[ -]?חשוו?ן|חשוו?ן|כסלי?ו|טבת|שבט|אדר\s+(?:א|ב|ראשון|שני)(?![א-ת])' + $q + '?|אדר|ניסן|אייר|סיוו?ן|תמוז|(?:מנחם[ -])?אב|אלול'
    foreach ($m in [regex]::Matches($text, "(?<![^\s(])ב?-?((?:[א-ת]${q}?){1,3})\s+([בל]?)(?:חודש\s+)?(${months})(?:\s+(ה?${q}?ת[א-ת]{1,2}${q}[א-ת]))?(?![א-ת""])")) {
        $raw = $m.Groups[1].Value
        # Without quotes and without "ב" these could be ordinary words.
        if ($raw -notmatch $q -and $m.Groups[2].Value -ne 'ב') { continue }
        $day = ConvertFrom-HebrewDay $raw
        if ($day -eq 0) { continue }
        $name = $m.Groups[3].Value -replace $q, '' -replace '\s+', ' '
        $month = switch -Regex ($name) {
            'תשרי' { 1 } 'חשו' { 2 } 'כסל' { 3 } 'טבת' { 4 } 'שבט' { 5 }
            '^אדר (א|ראשון)$' { 6 } '^אדר (ב|שני)$' { 7 } '^אדר$' { 14 }
            'ניסן' { 8 } 'אייר' { 9 } 'סיו' { 10 } 'תמוז' { 11 } 'אב$' { 12 } 'אלול' { 13 }
        }
        $year = 0
        if ($m.Groups[4].Success) {
            $letters = $m.Groups[4].Value -replace $q, '' -replace '^ה(?=ת)', ''
            $values = @{}; $v = 1
            foreach ($c in 'אבגדהוזחט'.ToCharArray()) { $values[$c] = $v++ }
            $v = 10; foreach ($c in 'יכלמנסעפצ'.ToCharArray()) { $values[$c] = $v; $v += 10 }
            $v = 100; foreach ($c in 'קרשת'.ToCharArray()) { $values[$c] = $v; $v += 100 }
            $values[[char]'ן'] = 50; $values[[char]'ך'] = 20; $values[[char]'ם'] = 40; $values[[char]'ף'] = 80; $values[[char]'ץ'] = 90
            $year = 5000
            foreach ($c in $letters.ToCharArray()) { $year += [int]$values[$c] }
        }
        return [pscustomobject]@{ Text = $m.Value; Day = $day; Month = [int]$month; Year = $year }
    }
    return $null
}

# The Gregorian day meant by a found date. Without a year: the nearest one that is not over.
function Resolve-HebrewDate($found, [datetime]$from) {
    $h = Get-HebrewDate $from
    foreach ($y in $(if ($found.Year) { $found.Year } else { $h.Year..($h.Year + 20) })) {
        $m = $found.Month
        $leap = $script:HebCal.IsLeapYear($y)
        if ($m -eq 14 -and $leap) { $m = 7 }
        elseif (($m -eq 6 -or $m -eq 7) -and -not $leap -and $found.Year) { $m = 14 }
        $d = ConvertFrom-HebrewDate $y $m $found.Day
        if ($null -ne $d -and ($found.Year -or $d -ge $from.Date)) { return $d }
    }
    return $null
}

# The day from which a repeating task counts. Normally the next such date. But a date that
# does not exist every year (Adar I, the 30th) would then skip the years until it does,
# so in that case the task counts from the last time the date existed.
function Get-HebrewAnchor([string]$repeat, $past, $next, [datetime]$from) {
    if ($null -eq $past) { return $next }
    $probe = [pscustomobject]@{ Repeat = $repeat; Date = $past.ToString('yyyy-MM-dd'); HebrewAdar = 2; HebrewShort = 'last' }
    if ($null -ne $next -and @(Get-HebrewDays $probe $from 1)[0] -eq $next) { return $next }
    return $past
}

function Resolve-HebrewYearly($found, [datetime]$from) {
    if ($found.Year) { return Resolve-HebrewDate $found $from }
    $year = (Get-HebrewDate $from).Year
    $past = $null; $next = $null
    for ($y = $year; $null -eq $past -and $y -gt $year - 40; $y--) {
        $d = ConvertFrom-HebrewDate $y $found.Month $found.Day
        if ($null -ne $d -and $d -lt $from.Date) { $past = $d }
    }
    for ($y = $year; $null -eq $next -and $y -lt $year + 40; $y++) {
        $d = ConvertFrom-HebrewDate $y $found.Month $found.Day
        if ($null -ne $d -and $d -ge $from.Date) { $next = $d }
    }
    return Get-HebrewAnchor 'HebrewYearly' $past $next $from
}

function Resolve-HebrewMonthly([int]$day, [datetime]$from) {
    $next = $from.Date
    while ((Get-HebrewDate $next).Day -ne $day) { $next = $next.AddDays(1) }
    $past = $from.Date.AddDays(-1)
    while ((Get-HebrewDate $past).Day -ne $day) { $past = $past.AddDays(-1) }
    return Get-HebrewAnchor 'HebrewMonthly' $past $next $from
}

# Assigning to a property that does not exist throws, so missing ones are added.
function Add-MissingFields($t) {
    $defaults = @{
        Id = [guid]::NewGuid().ToString(); Title = ''; Description = ''; Time = ''; Repeat = 'Once'; Days = @()
        Date = ''; Every = 0; HebrewAdar = 2; HebrewShort = 'last'; Completed = $null; Notify = $true; Sound = $true; RemindBefore = 0
        Steps = @(); Skipped = @(); Category = ''; Important = $false; Created = ''; SnoozeDays = @()
    }
    foreach ($name in $defaults.Keys) {
        if (-not $t.PSObject.Properties[$name]) { $t | Add-Member -NotePropertyName $name -NotePropertyValue $defaults[$name] }
    }
}

# Versions before 1.8.0 wrote days in Hebrew letters when Windows used the Hebrew calendar.
function Repair-Day([string]$day) {
    if (-not $day -or $day -match '^\d{4}-\d{2}-\d{2}$') { return $day }
    try {
        $he = New-Object System.Globalization.CultureInfo('he-IL')
        $he.DateTimeFormat.Calendar = $script:HebCal
        return [datetime]::ParseExact($day, 'yyyy-MM-dd', $he).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
    } catch { return $day }
}

# Returns the tasks of a file, or throws when it cannot be read.
function Read-TaskFile([string]$path) {
    $raw = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
    if ([string]::IsNullOrWhiteSpace($raw)) { return }
    # Note: ConvertFrom-Json on '[]' returns $null in Windows PowerShell 5.1.
    $parsed = $raw | ConvertFrom-Json
    foreach ($t in @($parsed)) {
        if ($null -eq $t) { continue }
        if ($t -isnot [System.Management.Automation.PSCustomObject]) { throw "unexpected content in $path" }
        Add-MissingFields $t
        $comp = @{}
        if ($null -ne $t.Completed) {
            foreach ($p in $t.Completed.PSObject.Properties) { $comp[(Repair-Day $p.Name)] = [bool]$p.Value }
        }
        $t.Completed = $comp
        $t.Date = Repair-Day ([string]$t.Date)
        foreach ($name in 'Skipped', 'SnoozeDays') { $t.$name = @($t.$name | Where-Object { $_ } | ForEach-Object { Repair-Day ([string]$_) }) }
        $t
    }
}

function Load-Tasks {
    if (-not (Test-Path -LiteralPath $script:DataFile)) { return }
    try {
        $script:Tasks = @(Read-TaskFile $script:DataFile)
    } catch {
        Write-Log ('Load-Tasks: ' + $_.Exception.Message)
        $script:Tasks = @()
        # The next save overwrites tasks.json, so keep the unreadable file.
        try {
            $backup = $script:DataFile + '.' + (Get-Date).ToString('yyyyMMdd-HHmmss') + '.bak'
            [System.IO.File]::Copy($script:DataFile, $backup, $true)
            $script:TasksBackup = $backup
        } catch { Write-Log ('Load-Tasks backup: ' + $_.Exception.Message) }
    }
}

# One copy of tasks.json per day; the last seven are kept.
function Backup-Tasks {
    $day = (Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
    if ($script:BackupDay -eq $day -or @($script:Tasks).Count -eq 0) { return }
    try {
        $dir = Join-Path $PSScriptRoot 'backups'
        [void][System.IO.Directory]::CreateDirectory($dir)
        $file = Join-Path $dir "tasks-$day.json"
        if (-not (Test-Path -LiteralPath $file)) { [System.IO.File]::Copy($script:DataFile, $file) }
        $script:BackupDay = $day
        foreach ($old in @(Get-Backups | Select-Object -Skip 7)) { [System.IO.File]::Delete($old.FullName) }
    } catch { Write-Log ('Backup-Tasks: ' + $_.Exception.Message) }
}

# Newest first.
function Get-Backups {
    Get-ChildItem -Path (Join-Path $PSScriptRoot 'backups') -Filter 'tasks-*.json' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^tasks-\d{4}-\d{2}-\d{2}\.json$' } | Sort-Object Name -Descending
}

# Deletes the whole list. The list is first saved as today's backup, so "שחזור מגיבוי" brings it back.
function Remove-AllTasks {
    $list = @($script:Tasks)
    if ($list.Count -eq 0) { return $true }
    try {
        Save-Tasks
        $dir = Join-Path $PSScriptRoot 'backups'
        [void][System.IO.Directory]::CreateDirectory($dir)
        $day = (Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        $file = Join-Path $dir "tasks-$day.json"
        [System.IO.File]::Copy($script:DataFile, $file, $true)
        if (@(Read-TaskFile $file).Count -ne $list.Count) { throw 'the backup does not hold every task' }
        $script:BackupDay = $day
    } catch {
        Write-Log ('Remove-AllTasks: ' + $_.Exception.Message)
        return $false
    }
    foreach ($win in @($script:OpenToasts)) { Close-Toast $win }
    $script:DeferredToasts = @()
    $script:Snoozed = @{}
    $hidden = @($script:TodoistHidden)
    # Deleting here does not delete in Todoist, so remember not to bring them back.
    $script:TodoistHidden = $hidden + @($list | Where-Object { [string]$_.ExternalId -like 'todoist:*' } | ForEach-Object { ([string]$_.ExternalId).Substring(8) })
    $script:Tasks = @()
    Save-Tasks
    Save-Settings
    Refresh-List
    Show-UndoBar "נמחקו $($list.Count) משימות" @{ All = $list; Hidden = $hidden }
    return $true
}

function Show-DeleteAllDialog {
    $n = @($script:Tasks).Count
    if ($n -eq 0) { [void](Show-MessageDialog 'אין משימות למחיקה.' 'מחיקת כל המשימות'); return }
    $text = "למחוק את כל $n המשימות?`nההגדרות יישארו. המשימות יישמרו בגיבוי של היום, ואפשר יהיה להחזיר אותן דרך ""שחזור מגיבוי"" במשך כשבוע."
    if (@($script:Tasks | Where-Object { [string]$_.ExternalId -like 'todoist:*' }).Count) { $text += "`nמשימות מ-Todoist יוסרו רק מכאן, ולא מ-Todoist עצמו." }
    if ((Show-MessageDialog $text 'מחיקת כל המשימות' -Confirm -OkText 'מחיקה') -ne 'yes') { return }
    if (-not (Remove-AllTasks)) { [void](Show-MessageDialog 'לא ניתן היה ליצור גיבוי, ולכן שום משימה לא נמחקה.' 'מחיקת כל המשימות') }
}

# Everything the app wrote about the user. Nothing else in the folder is touched.
function Get-UserDataFiles {
    foreach ($pattern in 'tasks.json', 'tasks.json.*', 'settings.json', 'settings.json.*', 'error.log', 'launcher.log') {
        Get-ChildItem -LiteralPath $PSScriptRoot -Filter $pattern -File -Force -ErrorAction SilentlyContinue
    }
    Get-Backups
}

# Returns the names of the files that could not be deleted.
function Clear-UserData {
    foreach ($f in @(Get-UserDataFiles)) { try { [System.IO.File]::Delete($f.FullName) } catch {} }
    return @(Get-UserDataFiles | Where-Object { $_.Name -ne 'launcher.log' } | ForEach-Object { $_.Name } | Select-Object -Unique)
}

function Show-ResetDialog {
    $box = New-Object System.Windows.Controls.StackPanel
    $box.Children.Add((New-Text "יימחקו לתמיד כל המשימות, ההיסטוריה, ההגדרות, החיבור ל-Todoist וגם הגיבויים. התוכנה תיפתח מחדש כאילו הותקנה עכשיו.`nאי אפשר לבטל את הפעולה." 14 'TEXT2')) > $null
    $ask = New-Text 'לאישור, כתבו את המילה איפוס:' 13 'TEXT' 'SemiBold'
    $ask.Margin = New-Object System.Windows.Thickness(0, 12, 0, 6)
    $box.Children.Add($ask) > $null
    $script:ResetWord = New-Object System.Windows.Controls.TextBox
    $box.Children.Add($script:ResetWord) > $null
    if ((Show-MessageDialog $box 'איפוס התוכנה' -Confirm -OkText 'איפוס') -ne 'yes') { return }
    if ($script:ResetWord.Text.Trim() -ne 'איפוס') { [void](Show-MessageDialog 'המילה לא נכתבה, ולכן שום דבר לא נמחק.' 'איפוס התוכנה'); return }
    Reset-App
}

function Reset-App {
    # Ends the running sync first, and from here on nothing is written back.
    try { if ($null -ne $script:TodoistJob) { Remove-Job $script:TodoistJob -Force } } catch {}
    $script:NoSave = $true
    $left = @(Clear-UserData)
    if ($left.Count -gt 0) {
        $script:NoSave = $false
        Save-Tasks
        Save-Settings
        [void](Show-MessageDialog "האיפוס לא הושלם. קבצים שלא נמחקו: $($left -join ', ')`nייתכן שהם פתוחים בתוכנה אחרת." 'איפוס התוכנה')
        return
    }
    Restart-App
}

# The mutex is given up first, or the new copy would only wake this one and exit.
function Restart-App {
    try { if ($null -ne $script:ShowEvent) { $script:ShowEvent.Dispose(); $script:ShowEvent = $null } } catch {}
    try { $mutex.ReleaseMutex(); $mutex.Dispose() } catch { Write-Log ('Restart-App: ' + $_.Exception.Message) }
    $exe = Join-Path $PSScriptRoot 'DailyTasks.exe'
    try {
        if (Test-Path -LiteralPath $exe) { Start-Process -FilePath $exe -ArgumentList '--show' -WorkingDirectory $PSScriptRoot }
        else { Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', ('"' + (Join-Path $PSScriptRoot 'DailyTasks.ps1') + '"'), '--show' }
    } catch { Write-Log ('Restart-App: ' + $_.Exception.Message) }
    Exit-App
}

function Restore-Backup([string]$path) {
    try {
        $list = @(Read-TaskFile $path)
        # The list being replaced is kept too, in case the wrong day was chosen.
        if (Test-Path -LiteralPath $script:DataFile) { [System.IO.File]::Copy($script:DataFile, $script:DataFile + '.before-restore.bak', $true) }
        $script:Tasks = $list
        Hide-UndoBar
        Save-Tasks
        [void](Initialize-Notified)
        Refresh-List
        return $true
    } catch {
        Write-Log ('Restore-Backup: ' + $_.Exception.Message)
        return $false
    }
}

function Show-BackupMenu {
    $entries = @()
    foreach ($f in @(Get-Backups)) {
        try { $n = @(Read-TaskFile $f.FullName).Count } catch { continue }
        $entries += , @(($f.Name.Substring(14, 2) + '/' + $f.Name.Substring(11, 2) + '/' + $f.Name.Substring(6, 4) + " · $n משימות"), $f.FullName)
    }
    if ($entries.Count -eq 0) { [void](Show-MessageDialog 'עדיין אין גיבויים. גיבוי נוצר פעם ביום.' 'שחזור מגיבוי'); return }
    Show-Menu $script:SettingsBtn $entries {
        $path = [string]$this.Tag
        if ((Show-MessageDialog "להחליף את הרשימה הנוכחית בגיבוי מתאריך $(([string]$this.Header -split ' ')[0])?" 'שחזור מגיבוי' -Confirm -OkText 'שחזור') -ne 'yes') { return }
        if (-not (Restore-Backup $path)) { [void](Show-MessageDialog 'לא ניתן לשחזר את הגיבוי.' 'שחזור מגיבוי') }
    }
}

function Save-Tasks {
    if ($script:NoSave) { return }
    try {
        # Keep the full completion history so the streak counter is never cut short.
        $json = $script:Tasks | ConvertTo-Json -Depth 8
        if ([string]::IsNullOrWhiteSpace($json)) { $json = '[]' }
        Write-FileAtomic $script:DataFile $json
    } catch { Write-Log ('Save-Tasks: ' + $_.Exception.Message) }
}

function Load-Settings {
    if (Test-Path -LiteralPath $script:SettingsFile) {
        try {
            $s = Get-Content -LiteralPath $script:SettingsFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($null -ne $s -and $null -ne $s.Sound) { $script:SoundEnabled = [bool]$s.Sound }
            if ($null -ne $s -and $null -ne $s.StartMinimized) { $script:StartMinimized = [bool]$s.StartMinimized }
            if ($null -ne $s -and $null -ne $s.Pinned) { $script:Pinned = [bool]$s.Pinned }
            if ($null -ne $s -and $null -ne $s.ShowToastsFullscreen) { $script:ShowToastsFullscreen = [bool]$s.ShowToastsFullscreen }
            if ($null -ne $s -and $null -ne $s.Hebrew) { $script:HebrewOn = [bool]$s.Hebrew }
            if ($null -ne $s -and $null -ne $s.Hotkey) { $script:HotkeyOn = [bool]$s.Hotkey }
            if ($null -ne $s -and $null -ne $s.Morning) { $script:MorningOn = [bool]$s.Morning }
            if ($null -ne $s -and $s.MorningDay) { $script:MorningDay = [string]$s.MorningDay }
            if ($null -ne $s -and @(100, 115, 130) -contains $s.UiScale) { $script:UiScale = [int]$s.UiScale }
            if ($null -ne $s -and $null -ne $s.Theme) { $script:ThemeMode = [string]$s.Theme }
            if ($null -ne $s -and $null -ne $s.NotifySound) { $script:NotifySound = [string]$s.NotifySound }
            if ($null -ne $s -and $null -ne $s.NotifyVolume) { $script:NotifyVolume = [int]$s.NotifyVolume }
            if ($null -ne $s -and $null -ne $s.SampleAdded) { $script:SampleAdded = [bool]$s.SampleAdded }
            if ($null -ne $s -and $s.TodoistToken) { $script:TodoistToken = [string]$s.TodoistToken }
            foreach ($n in 'TodoistPendingClose', 'TodoistPendingReopen', 'TodoistHidden') {
                if ($null -ne $s -and $s.$n) { Set-Variable -Scope Script -Name $n -Value @($s.$n | ForEach-Object { [string]$_ }) }
            }
            if ($null -ne $s) { Import-Snoozed $s.Snoozed }
            foreach ($n in @($s.Notified)) {
                if ($null -ne $n -and [string]::CompareOrdinal([string]$n.Day, (Get-TodayStr)) -ge 0) { $script:NotifiedIds[[string]$n.Day] = @($n.Ids | ForEach-Object { [string]$_ }) }
            }
        } catch { Write-Log ('Load-Settings: ' + $_.Exception.Message) }
    }
    # Normalize loaded values against the available sound profiles.
    try {
        $ids = @(Get-SoundProfiles | ForEach-Object { $_.Id })
        if ($ids -notcontains $script:NotifySound) { $script:NotifySound = 'chime' }
    } catch { $script:NotifySound = 'chime' }
    if ($script:NotifyVolume -lt 0 -or $script:NotifyVolume -gt 100) { $script:NotifyVolume = 70 }
}

# Reminders already shown for today and tomorrow, so a restart does not repeat them.
function Export-Notified {
    foreach ($day in @($script:NotifiedIds.Keys)) {
        if ([string]::CompareOrdinal([string]$day, (Get-TodayStr)) -ge 0) { [pscustomobject]@{ Day = [string]$day; Ids = @($script:NotifiedIds[$day] | Where-Object { $_ }) } }
    }
}

function Export-Snoozed {
    foreach ($id in @($script:Snoozed.Keys)) {
        $e = $script:Snoozed[$id]
        [pscustomobject]@{ Id = [string]$id; Until = $e.Until.ToString('s'); Day = [string]$e.Day }
    }
}

function Import-Snoozed($list) {
    $script:Snoozed = @{}
    foreach ($e in @($list)) {
        if ($null -eq $e -or -not $e.Id) { continue }
        try { $until = [datetime]::ParseExact([string]$e.Until, 's', [Globalization.CultureInfo]::InvariantCulture) } catch { continue }
        # A snooze that ran out more than a day ago is stale news.
        if ($until -lt (Get-Date).AddHours(-24)) { continue }
        $script:Snoozed[[string]$e.Id] = [pscustomobject]@{ Until = $until; Day = [string]$e.Day }
    }
}

function Save-Settings {
    if ($script:NoSave) { return }
    try {
        $s = [pscustomobject]@{ Sound = [bool]$script:SoundEnabled; NotifySound = [string]$script:NotifySound; NotifyVolume = [int]$script:NotifyVolume; StartMinimized = [bool]$script:StartMinimized; ShowToastsFullscreen = [bool]$script:ShowToastsFullscreen; Theme = [string]$script:ThemeMode; SampleAdded = [bool]$script:SampleAdded; TodoistToken = [string]$script:TodoistToken; TodoistPendingClose = @($script:TodoistPendingClose); TodoistPendingReopen = @($script:TodoistPendingReopen); TodoistHidden = @($script:TodoistHidden); Snoozed = @(Export-Snoozed); Notified = @(Export-Notified); Hebrew = [bool]$script:HebrewOn; Hotkey = [bool]$script:HotkeyOn; Morning = [bool]$script:MorningOn; MorningDay = [string]$script:MorningDay; UiScale = [int]$script:UiScale; Pinned = [bool]$script:Pinned }
        $json = $s | ConvertTo-Json -Depth 5
        Write-FileAtomic $script:SettingsFile $json
    } catch { Write-Log ('Save-Settings: ' + $_.Exception.Message) }
}

# First launch: seed a single sample task so the app opens with something to do.
# Runs only when the list is empty AND no sample was ever added (flag persisted in
# settings.json), so it never reappears after the user deletes it or already has tasks.
function Ensure-FirstRunSample {
    if ($script:SampleAdded) { return }
    if ($script:Tasks.Count -gt 0) { return }
    try {
        $when = (Get-Date).AddMinutes(30)
        $script:Tasks += [pscustomobject]@{
            Id = [guid]::NewGuid().ToString()
            Title = 'הצטרפות לפורום העורכים התורניים'
            Description = 'https://editorforum.levtov.uk/'
            Time = $when.ToString('HH:mm')
            Repeat = 'Once'
            Days = @()
            Date = $when.ToString('yyyy-MM-dd')
            Notify = $false
            Sound = $true
            RemindBefore = 0
            Completed = @{}
        }
        $script:SampleAdded = $true
        $script:TourPending = $true
        Save-Tasks
        Save-Settings
        Write-Log 'First-run sample task added'
    } catch { Write-Log ('Ensure-FirstRunSample: ' + $_.Exception.Message) }
}

function Find-TaskById([string]$id) {
    return @($script:Tasks | Where-Object { $_.Id -eq $id } | Select-Object -First 1)
}

# Every sound is computed here, so no recording is shipped or downloaded. Each note is a
# sum of soft partials that fade at their own pace, as in a real instrument, with a light
# room echo. All sounds are brought to the same loudness, and none starts or ends abruptly.
try {
    Add-Type -ErrorAction Stop -TypeDefinition @"
using System;
using System.IO;
public static class DailyTasksSynth {
    const int Rate = 44100;
    // notes: frequency, start, gain. partials: ratio, amplitude, fade in seconds.
    public static double[] Render(double[] notes, double[] partials, double attack, double length, double wet) {
        int n = (int)(Rate * length);
        double[] dry = new double[n];
        for (int k = 0; k + 2 < notes.Length; k += 3) {
            int from = (int)(notes[k + 1] * Rate);
            for (int p = 0; p + 2 < partials.Length; p += 3) {
                double f = notes[k] * partials[p];
                if (f > 9000) continue;
                double amp = notes[k + 2] * partials[p + 1];
                // Low notes ring longer than high ones.
                double fade = partials[p + 2] * Math.Pow(440.0 / notes[k], 0.35);
                double step = 2 * Math.PI * f / Rate;
                for (int i = from; i < n; i++) {
                    double t = (i - from) / (double)Rate;
                    double rise = t < attack ? 0.5 - 0.5 * Math.Cos(Math.PI * t / attack) : 1;
                    dry[i] += amp * rise * Math.Exp(-t / fade) * Math.Sin(step * (i - from));
                }
            }
        }
        double[] room = new double[n];
        foreach (int delay in new int[] { 1557, 1617, 1491, 1422 }) {
            double[] line = new double[delay];
            double low = 0;
            for (int i = 0, j = 0; i < n; i++, j = (j + 1) % delay) {
                double y = line[j];
                low = y * 0.6 + low * 0.4;
                line[j] = dry[i] + low * 0.8;
                room[i] += y * 0.25;
            }
        }
        foreach (int delay in new int[] { 556, 225 }) {
            double[] line = new double[delay];
            for (int i = 0, j = 0; i < n; i++, j = (j + 1) % delay) {
                double y = line[j], x = room[i];
                line[j] = x + y * 0.5;
                room[i] = y - x * 0.5;
            }
        }
        double peak = 0, loud = 0, sum = 0;
        int window = Rate * 2 / 5, tail = Rate * 3 / 10;
        for (int i = 0; i < n; i++) {
            dry[i] = dry[i] * (1 - wet) + room[i] * wet;
            if (i >= n - tail) dry[i] *= 0.5 + 0.5 * Math.Cos(Math.PI * (i - (n - tail)) / (double)tail);
            peak = Math.Max(peak, Math.Abs(dry[i]));
            sum += dry[i] * dry[i];
            if (i >= window) sum -= dry[i - window] * dry[i - window];
            loud = Math.Max(loud, sum);
        }
        double gain = Math.Min(0.13 / Math.Sqrt(loud / window), 0.6 / peak);
        for (int i = 0; i < n; i++) dry[i] *= gain;
        return dry;
    }
    public static void Write(string path, double[] notes, double[] partials, double attack, double length, double wet) {
        double[] v = Render(notes, partials, attack, length, wet);
        MemoryStream ms = new MemoryStream();
        BinaryWriter w = new BinaryWriter(ms);
        w.Write(0x46464952); w.Write(36 + v.Length * 2); w.Write(0x45564157);
        w.Write(0x20746D66); w.Write(16); w.Write((short)1); w.Write((short)1); w.Write(Rate); w.Write(Rate * 2); w.Write((short)2); w.Write((short)16);
        w.Write(0x61746164); w.Write(v.Length * 2);
        foreach (double x in v) w.Write((short)Math.Round(x * 32767));
        w.Flush();
        File.WriteAllBytes(path, ms.ToArray());
    }
}
"@
} catch {}

$script:Instruments = @{
    bell = @{ Attack = 0.006; Partials = @(1, 1, 0.9, 2, 0.28, 0.55, 3, 0.1, 0.3, 4.16, 0.04, 0.15) }
    wood = @{ Attack = 0.004; Partials = @(1, 1, 0.34, 2, 0.06, 0.2, 3.98, 0.12, 0.07) }
    harp = @{ Attack = 0.005; Partials = @(1, 1, 0.75, 2, 0.36, 0.4, 3, 0.16, 0.22, 4, 0.07, 0.13, 5, 0.03, 0.08) }
    glass = @{ Attack = 0.012; Partials = @(1, 1, 0.8, 2, 0.1, 0.4, 3, 0.02, 0.2) }
    pad = @{ Attack = 0.11; Partials = @(1, 0.6, 0.95, 1.003, 0.6, 0.95, 2, 0.14, 0.6, 3, 0.04, 0.4) }
}

function Get-SoundProfiles {
    return @(
        [pscustomobject]@{ Id = 'chime';   Name = 'פעמון רך';   Kind = 'bell';  Length = 2.6; Notes = @(523.25, 0, 0.8, 783.99, 0.24, 1) }
        [pscustomobject]@{ Id = 'harp';    Name = 'נבל';        Kind = 'harp';  Length = 2.6; Notes = @(261.63, 0, 0.7, 392, 0.1, 0.75, 523.25, 0.2, 0.8, 659.26, 0.3, 0.9, 783.99, 0.42, 0.9) }
        [pscustomobject]@{ Id = 'marimba'; Name = 'מרימבה';     Kind = 'wood';  Length = 1.8; Notes = @(392, 0, 0.9, 523.25, 0.15, 0.9, 659.26, 0.3, 1, 523.25, 0.52, 0.7) }
        [pscustomobject]@{ Id = 'dream';   Name = 'חלום';       Kind = 'pad';   Length = 3.0; Notes = @(349.23, 0, 0.8, 440, 0.18, 0.8, 523.25, 0.36, 0.8, 659.26, 0.54, 0.8) }
        [pscustomobject]@{ Id = 'sunrise'; Name = 'זריחה';      Kind = 'pad';   Length = 3.0; Notes = @(261.63, 0, 0.9, 392, 0.3, 0.8, 659.26, 0.6, 0.8) }
        [pscustomobject]@{ Id = 'bells';   Name = 'שלושה פעמונים'; Kind = 'bell'; Length = 2.8; Notes = @(783.99, 0, 0.8, 659.26, 0.26, 0.8, 523.25, 0.52, 1) }
        [pscustomobject]@{ Id = 'drops';   Name = 'טיפות';      Kind = 'glass'; Length = 2.2; Notes = @(880, 0, 0.8, 659.26, 0.2, 0.8, 739.99, 0.4, 0.9) }
        [pscustomobject]@{ Id = 'gentle';  Name = 'עדין מאוד';  Kind = 'glass'; Length = 2.4; Notes = @(392, 0, 0.8, 523.25, 0.34, 0.8) }
    )
}
$script:SuccessProfile = [pscustomobject]@{ Id = 'success'; Kind = 'harp'; Length = 2.6; Notes = @(523.25, 0, 0.8, 659.26, 0.11, 0.8, 783.99, 0.22, 0.9, 1046.5, 0.36, 0.9) }

# The number changes whenever the sounds do, so files of older versions are not played.
function Get-SoundPath([string]$id) {
    return Join-Path (Join-Path $PSScriptRoot 'sounds') "$id-2.wav"
}

function Ensure-AllSounds {
    try {
        $dir = Join-Path $PSScriptRoot 'sounds'
        [void][System.IO.Directory]::CreateDirectory($dir)
        foreach ($p in @(Get-SoundProfiles) + $script:SuccessProfile) {
            $path = Get-SoundPath $p.Id
            if (Test-Path -LiteralPath $path) { continue }
            $kind = $script:Instruments[$p.Kind]
            [DailyTasksSynth]::Write($path, [double[]]$p.Notes, [double[]]$kind.Partials, $kind.Attack, $p.Length, 0.22)
        }
        foreach ($old in 'wind', 'chime', 'marimba', 'drops', 'pulse', 'dream', 'sunrise', 'bells', 'bloom', 'horizon', 'default', 'crystal', 'gentle') {
            [System.IO.File]::Delete((Join-Path $dir "$old.wav"))
        }
        foreach ($old in 'sound', 'success') { [System.IO.File]::Delete((Join-Path $PSScriptRoot "$old.wav")) }
    } catch { Write-Log ('Ensure-AllSounds: ' + $_.Exception.Message) }
}

function Play-WavFile([string]$path) {
    try {
        $p = New-Object System.Media.SoundPlayer($path)
        [void]$script:SoundPlayers.Add($p)
        $p.Play()
        # Sounds are short; keep only the most recent players to avoid an unbounded list.
        while ($script:SoundPlayers.Count -gt 5) {
            $old = $script:SoundPlayers[0]
            try { $old.Dispose() } catch {}
            $script:SoundPlayers.RemoveAt(0)
        }
    } catch {}
}

# WPF MediaPlayer gives real volume control (0..1) which SoundPlayer cannot do.
# A single persistent player is reused so previews can be stopped/restarted cleanly.
function Get-NotifyPlayer {
    if ($null -eq $script:NotifyPlayer -or -not $script:NotifyPlayer.GetType()) {
        try {
            $p = New-Object System.Windows.Media.MediaPlayer
            $p.Volume = [math]::Max(0.0, [math]::Min(1.0, $script:NotifyVolume / 100.0))
            $p.Add_MediaEnded({ $script:NotifyPlaying = $false })
            $p.Add_MediaFailed({ $script:NotifyPlaying = $false })
            $script:NotifyPlayer = $p
        } catch { $script:NotifyPlayer = $null }
    }
    return $script:NotifyPlayer
}

function Play-NotifySound([string]$soundId) {
    if (-not $script:SoundEnabled) { return }
    try {
        $id = [string]$soundId
        $ids = @(Get-SoundProfiles | ForEach-Object { $_.Id })
        if ($ids -notcontains $id -and $id -ne 'success') { $id = 'chime' }
        $wav = Get-SoundPath $id
        if (-not (Test-Path -LiteralPath $wav)) { Ensure-AllSounds }
        $p = Get-NotifyPlayer
        if ($null -eq $p) {
            if (Test-Path -LiteralPath $wav) { Play-WavFile $wav }
            else { try { [System.Media.SystemSounds]::Exclamation.Play() } catch {} }
            return
        }
        try { $p.Stop() } catch {}
        try { $p.Close() } catch {}
        $script:NotifyPlaying = $true
        $p.Open([uri]::new($wav))
        $p.Volume = [math]::Max(0.0, [math]::Min(1.0, $script:NotifyVolume / 100.0))
        $p.Play()
    } catch {
        try { [System.Media.SystemSounds]::Exclamation.Play() } catch {}
    }
}

function Play-TaskSound {
    Play-NotifySound $script:NotifySound
}

function Play-SuccessSound {
    Play-NotifySound 'success'
}

function Get-Streak {
    $dailyTasks = @($script:Tasks | Where-Object { $_.Repeat -eq 'Daily' })
    if ($dailyTasks.Count -eq 0) { return 0 }
    $streak = 0
    for ($i = 0; $i -lt 365; $i++) {
        $dateStr = (Get-Date).Date.AddDays(-$i).ToString('yyyy-MM-dd')
        $allDone = $true
        $did = $false
        foreach ($t in $dailyTasks) {
            if ($t.Completed.ContainsKey($dateStr)) { $did = $true }
            elseif (@($t.Skipped) -notcontains $dateStr) { $allDone = $false; break }
        }
        # A day on which everything was skipped neither adds to the streak nor breaks it.
        if ($allDone) { if ($did) { $streak++ } }
        elseif ($i -gt 0) { break }   # today is still in progress and does not break the streak
    }
    return $streak
}

function Get-StartupShortcut {
    Join-Path ([Environment]::GetFolderPath('Startup')) 'DailyTasks.lnk'
}

function Set-AutoStart([bool]$on) {
    try {
        $lnk = Get-StartupShortcut
        if ($on) {
            $ws = New-Object -ComObject WScript.Shell
            $sc = $ws.CreateShortcut($lnk)
            $runner = Join-Path $PSScriptRoot 'DailyTasks.exe'
            if (Test-Path -LiteralPath $runner) {
                $sc.TargetPath = $runner
                $sc.Arguments = '--autostart'
                $sc.IconLocation = "$runner,0"
            } else {
                $sc.TargetPath = 'powershell.exe'
                $sc.Arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $PSScriptRoot + '\DailyTasks.ps1" --autostart'
            }
            $sc.WorkingDirectory = $PSScriptRoot
            $sc.Description = 'משימות יומיות'
            $sc.Save()
        } else {
            if (Test-Path -LiteralPath $lnk) { Remove-Item -LiteralPath $lnk -Force }
        }
    } catch {}
}

# Older installs created the Startup shortcut without any arguments. Without
# --autostart the launcher treats every launch as a manual one and would show the
# window at boot even when "start minimized" is enabled, so repair the shortcut.
function Ensure-AutoStartArgs {
    try {
        $lnk = Get-StartupShortcut
        if (Test-Path -LiteralPath $lnk) {
            $ws = New-Object -ComObject WScript.Shell
            $sc = $ws.CreateShortcut($lnk)
            if ([string]$sc.Arguments -notmatch '--autostart') {
                $sc.Arguments = '--autostart'
                $sc.Save()
            }
        }
    } catch {}
}

function Get-TaskDate($t) {
    $d = [datetime]::MinValue
    if ([datetime]::TryParseExact([string]$t.Date, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { return $d }
    return $null
}

# Whether the schedule of a task includes the given day.
function Test-TaskOnDate($t, [datetime]$day) {
    if ($t.Repeat -eq 'Someday') { return $false }
    if (@($t.Skipped).Count -gt 0 -and @($t.Skipped) -contains $day.ToString('yyyy-MM-dd')) { return $false }
    if ($t.Repeat -eq 'Weekly') { return (@($t.Days) -contains [int]$day.DayOfWeek) }
    if ($t.Repeat -like 'Hebrew*') {
        $start = Get-TaskDate $t
        return $null -ne $start -and $day.Date -ge $start -and (Test-HebrewOnDate $t $day.Date)
    }
    if (@('Once', 'Monthly', 'Yearly', 'Interval') -notcontains $t.Repeat) { return $true }
    $start = Get-TaskDate $t
    if ($null -eq $start) { return $false }
    if ($t.Repeat -eq 'Once') { return $day.Date -eq $start }
    if ($day.Date -lt $start) { return $false }
    if ($t.Repeat -eq 'Interval') { return ([int]($day.Date - $start).TotalDays % [math]::Max(1, [int]$t.Every)) -eq 0 }
    if ($t.Repeat -eq 'Yearly' -and $day.Month -ne $start.Month) { return $false }
    # The 31st falls on the last day of shorter months.
    return $day.Day -eq [math]::Min($start.Day, [datetime]::DaysInMonth($day.Year, $day.Month))
}

# A one-time task that was not done stays on today's list for up to 30 days.
function Test-Overdue($t) {
    if ($t.Repeat -ne 'Once') { return $false }
    $d = Get-TaskDate $t
    $today = (Get-Date).Date
    if ($null -eq $d -or $d -ge $today -or $d -lt $today.AddDays(-30)) { return $false }
    return ($t.Completed.ContainsKey((Get-TodayStr)) -or -not (Test-TaskDone $t))
}

function Test-TodayTask($t) {
    return ((Test-TaskOnDate $t (Get-Date).Date) -or (Test-Overdue $t))
}

# A one-time task stays done after the day it was ticked. Ticks older than its date
# belong to an earlier schedule (moved task, recurring Todoist task) and do not count.
function Test-TaskDone($t) {
    if ($t.Repeat -eq 'Someday') { return $t.Completed.Count -gt 0 }
    if ($t.Repeat -ne 'Once' -or -not $t.Date) { return $t.Completed.ContainsKey((Get-TodayStr)) }
    foreach ($k in $t.Completed.Keys) {
        if ([string]::CompareOrdinal([string]$k, [string]$t.Date) -ge 0) { return $true }
    }
    return $false
}

# Whether a task falls inside the date range of the active filter (Today / Tomorrow / Week / All)
function Test-InFilter($t, [datetime]$fromD, [datetime]$toD) {
    if ($fromD -eq [datetime]::MinValue) { return $true }
    for ($d = $fromD; $d -le $toD; $d = $d.AddDays(1)) {
        if (Test-TaskOnDate $t $d) { return $true }
    }
    return $false
}

$script:DefaultCategories = @('בית', 'עבודה', 'לימודים')

function Get-Categories {
    $used = @($script:Tasks | ForEach-Object { [string]$_.Category } | Where-Object { $_ -and $script:DefaultCategories -notcontains $_ } | Sort-Object -Unique)
    return @($script:DefaultCategories) + $used
}

# The color follows from the name, so nothing has to be stored.
function Get-CategoryColor([string]$name) {
    $colors = @('#D97706', '#0284C7', '#059669', '#DB2777', '#8B5CF6', '#DC2626', '#65A30D', '#0891B2')
    $i = [array]::IndexOf($script:DefaultCategories, $name)
    if ($i -lt 0) {
        $sum = 0
        foreach ($c in $name.ToCharArray()) { $sum += [int]$c }
        $i = 3 + $sum % 5
    }
    return $colors[$i]
}

# A step of a repeating task is ticked for one day; of a one-time task, for good.
function Test-StepDone($t, $step) {
    if (@('Once', 'Someday') -contains $t.Repeat) { return [bool]$step.Done }
    return [string]$step.Done -eq (Get-TodayStr)
}

function Switch-Step([string]$id, [int]$index) {
    $t = Find-TaskById $id
    if ($null -eq $t -or $index -ge @($t.Steps).Count) { return }
    $step = @($t.Steps)[$index]
    $step.Done = if (Test-StepDone $t $step) { '' } else { Get-TodayStr }
    Save-Tasks
    Refresh-List
}

# Web addresses in the title or the notes. Only http and https are ever opened.
function Get-Links([string]$text) {
    $seen = @()
    foreach ($m in [regex]::Matches($text, 'https?://[^\s<>"]+')) {
        $url = $m.Value.TrimEnd('.', ',', ';', ')', '!', '?')
        $uri = $null
        if ($seen -contains $url -or -not [uri]::TryCreate($url, 'Absolute', [ref]$uri)) { continue }
        $seen += $url
        [pscustomobject]@{ Url = $uri.AbsoluteUri; Text = $uri.Host -replace '^www\.', '' }
        if ($seen.Count -ge 3) { break }
    }
}

function Open-Link([string]$url) {
    if ($url -notmatch '^https?://') { return }
    try { Start-Process $url } catch { Write-Log ('Open-Link: ' + $_.Exception.Message) }
}

# Skips today's occurrence of a repeating task, or brings it back.
function Skip-Today([string]$id) {
    $t = Find-TaskById $id
    if ($null -eq $t) { return }
    Add-MissingFields $t
    $t.Skipped = @($t.Skipped) + (Get-TodayStr)
    if ($script:Snoozed.ContainsKey($id)) { $script:Snoozed.Remove($id); Save-Settings }
    Save-Tasks
    Refresh-List
    Show-UndoBar "'$($t.Title)' לא תופיע היום" @{ Skip = $id; Day = (Get-TodayStr) }
}

function Resume-Day([string]$id, [string]$day) {
    $t = Find-TaskById $id
    if ($null -eq $t) { return }
    $t.Skipped = @($t.Skipped | Where-Object { $_ -ne $day })
    Save-Tasks
    Refresh-List
}

function New-TaskView($t, $today, [bool]$isToday) {
    $letters = 'א','ב','ג','ד','ה','ו','ש'
    switch ($t.Repeat) {
        'Daily' { $repeatLabel = 'כל יום' }
        'Weekly' { $repeatLabel = ($t.Days | ForEach-Object { $letters[$_] }) -join ', ' }
        'Once' { $repeatLabel = 'חד-פעמי' }
        'Monthly' { $repeatLabel = "כל חודש ב-$((Get-TaskDate $t).Day)" }
        'Yearly' { $repeatLabel = "כל שנה ב-$((Get-TaskDate $t).ToString('d.M'))" }
        'Interval' { $repeatLabel = "כל $($t.Every) ימים" }
        'Someday' { $repeatLabel = '' }
        'HebrewMonthly' { $repeatLabel = 'כל חודש עברי, ' + (Format-HebrewNumber (Get-HebrewDate (Get-TaskDate $t)).Day) }
        'HebrewYearly' { $repeatLabel = 'כל שנה, ' + (Format-HebrewDate (Get-TaskDate $t)) }
        default { $repeatLabel = $t.Repeat }
    }
    $overdue = Test-Overdue $t
    if ($overdue) { $repeatLabel = 'מתאריך ' + (Get-TaskDate $t).ToString('d.M') }
    elseif ($script:HebrewOn -and $t.Repeat -eq 'Once' -and -not $isToday) { $repeatLabel += ', ' + (Get-TaskDate $t).ToString('d.M') + ', ' + (Format-HebrewDate (Get-TaskDate $t)) }
    # Long notes are shortened on the card; the dialog shows them in full.
    $links = @(Get-Links ($t.Title + ' ' + $t.Description))
    $note = ([string]$t.Description -replace 'https?://[^\s<>"]+', '' -replace '\s+', ' ').Trim()
    $steps = @()
    foreach ($st in @($t.Steps | Where-Object { $_ })) { $steps += [pscustomobject]@{ Id = $t.Id; StepIndex = $steps.Count; Text = $st.Text; IsDone = (Test-StepDone $t $st) } }
    $stepCount = if ($steps.Count) { "$(@($steps | Where-Object { $_.IsDone }).Count) מתוך $($steps.Count)" } else { '' }
    if ($note.Length -gt 120) { $note = $note.Substring(0, 120) + '…' }
    $isDone = Test-TaskDone $t
    $isLate = $false
    if ($isDone) {
        $timeBrush = $script:ThemeTokens['MUT']; $timeLeft = if ($t.Completed.ContainsKey($today)) { 'הושלם היום' } else { 'הושלם' }; $timeLeftBrush = '#10B981'
    } elseif ($isToday) {
        $ts = Get-TimeSpanSafe $t.Time
        if ($null -eq $ts) {
            $timeLeft = ''; $timeBrush = $script:ThemeTokens['MUT']; $timeLeftBrush = $script:ThemeTokens['MUT']
        } else {
            $tgt = if ($overdue) { (Get-TaskDate $t).Add($ts) } else { (Get-Date).Date.Add($ts) }
            $diff = $tgt - (Get-Date)
            if ($diff.TotalSeconds -gt 0 -and $diff.TotalHours -ge 1) {
                $timeLeft = 'בעוד ' + [math]::Ceiling($diff.TotalHours) + ' שעות'
                $timeBrush = $script:ThemeTokens['TEXT']; $timeLeftBrush = $script:ThemeTokens['MUT']
            } elseif ($diff.TotalSeconds -gt 0) {
                $min = [math]::Max(1, [int][math]::Ceiling($diff.TotalMinutes))
                $timeLeft = 'בעוד ' + $min + ' דקות'
                $timeBrush = $script:ThemeTokens['TEXT']; $timeLeftBrush = $script:ThemeTokens['MUT']
            } else {
                $timeLeft = 'הגיע הזמן / באיחור'
                $timeBrush = $script:ThemeTokens['LATE']; $timeLeftBrush = $script:ThemeTokens['LATE']
                $isLate = $true
            }
        }
    } else {
        $timeLeft = ''
        $timeBrush = $script:ThemeTokens['MUT']; $timeLeftBrush = $script:ThemeTokens['MUT']
    }
    return [pscustomobject]@{
        Id = $t.Id
        Title = $t.Title
        Description = $t.Description
        Time = $t.Time
        TimeDisplay = if ($t.Repeat -eq 'Someday') { '' } else { $t.Time }
        Practice = [bool]$t.Practice
        Important = [bool]$t.Important
        ImportantText = if ($t.Important) { 'חשוב' + [string][char]0xA0 + [char]0xA0 } else { '' }
        CatText = [string]$t.Category
        CatBrush = if ($t.Category) { Get-CategoryColor $t.Category } else { $script:ThemeTokens['MUT'] }
        TagVisibility = if ($t.Important -or $t.Category) { 'Visible' } else { 'Collapsed' }
        Steps = [object[]]$steps
        Links = [object[]]$links
        TimeLeftText = $timeLeft
        TimeBrush = $timeBrush
        TimeLeftBrush = $timeLeftBrush
        RepeatDisplay = $repeatLabel
        BellVisibility = if ($t.Notify) { 'Visible' } else { 'Collapsed' }
        DescVisibility = if ($t.Description) { 'Visible' } else { 'Collapsed' }
        IsDone = $isDone
        IsLate = $isLate
        SubText = (@($note, $repeatLabel, $stepCount) | Where-Object { $_ }) -join ' · '
        SubBrush = if ($isLate) { $script:ThemeTokens['LATE'] } else { $script:ThemeTokens['MUT'] }
        CheckBrush = if ($isLate) { $script:ThemeTokens['LATE'] } else { $script:ThemeTokens['GHOST'] }
        HeaderText = ''
        HeaderVisibility = 'Collapsed'
        HeaderBrush = $script:ThemeTokens['MUT']
    }
}

function Get-TaskScrollViewer {
    # The standard list template gives its scroll viewer no name, so it is found by type.
    $x = $script:TaskList
    while ($null -ne $x -and $x -isnot [System.Windows.Controls.ScrollViewer]) {
        $x = if ([System.Windows.Media.VisualTreeHelper]::GetChildrenCount($x) -gt 0) { [System.Windows.Media.VisualTreeHelper]::GetChild($x, 0) } else { $null }
    }
    return $x
}

# Draws the progress ring clockwise from 12 o'clock (62x62 box, stroke 7).
# Pinned = the window stays above other programs' windows.
function Update-PinButton {
    $script:Window.Topmost = [bool]$script:Pinned
    if ($script:Pinned) {
        $script:PinBtn.Content = [string][char]0xE840
        $script:PinBtn.Foreground = Get-Brush $script:ThemeTokens['ACCENT']
        $script:PinBtn.ToolTip = 'ביטול הנעיצה'
    } else {
        $script:PinBtn.Content = [string][char]0xE718
        $script:PinBtn.Foreground = Get-Brush $script:ThemeTokens['TEXT2']
        $script:PinBtn.ToolTip = 'נעיצה: החלון יישאר מעל חלונות אחרים'
    }
}

function Set-RingValue([double]$pct) {
    if ($null -eq $script:HeroArc) { return }
    if ($pct -le 0) { $script:HeroArc.Data = $null; return }
    $angle = [math]::Min($pct, 99.99) / 100 * 2 * [math]::PI
    $x = 31 + 27.5 * [math]::Sin($angle)
    $y = 31 - 27.5 * [math]::Cos($angle)
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $large = if ($pct -gt 50) { 1 } else { 0 }
    $script:HeroArc.Data = [System.Windows.Media.Geometry]::Parse([string]::Format($inv, 'M 31,3.5 A 27.5,27.5 0 {0} 1 {1:0.###},{2:0.###}', $large, $x, $y))
}

# WPF moves a whole wheel step for every wheel message, however small. Touchpads and touch
# mice send dozens of tiny ones, so lists flew by. Here each message moves by its real size.
function Invoke-WheelScroll($sv, $e) {
    if ($e.Handled -or $sv.ScrollableHeight -le 0 -or $sv.TemplatedParent -is [System.Windows.Controls.Primitives.TextBoxBase]) { return }
    # Drop-down lists count in items, not in pixels.
    if ($sv.CanContentScroll -and $sv.TemplatedParent -ne $script:TaskList) { return }
    $lines = [System.Windows.SystemParameters]::WheelScrollLines
    $step = if ($lines -lt 0) { $sv.ViewportHeight } else { 16.0 * $lines }
    $sv.ScrollToVerticalOffset($sv.VerticalOffset - $e.Delta / 120.0 * $step)
    $e.Handled = $true
}

# Arrows, Page Up/Down, Home and End scroll the tasks, also while a text box has the focus.
function Invoke-KeyScroll($e) {
    if ($e.Handled -or [int][System.Windows.Input.Keyboard]::Modifiers -ne 0) { return }
    if ($script:DlgOverlay.Visibility -eq 'Visible' -or $script:TourStep -ge 0) { return }
    # Keys of an open menu or of the settings panel pass here too; they are not for the list.
    $from = $e.OriginalSource
    if ($from -is [System.Windows.Media.Visual]) {
        $source = [System.Windows.PresentationSource]::FromVisual($from)
        if ($null -ne $source -and $source.RootVisual -ne $script:Window) { return }
    }
    $sv = Get-TaskScrollViewer
    if ($null -eq $sv) { return }
    # Holding a key repeats it about 30 times a second, so then each move is small.
    $step = if ($e.IsRepeat) { 16 } else { 48 }
    $to = switch ([string]$e.Key) {
        'Up' { $sv.VerticalOffset - $step }
        'Down' { $sv.VerticalOffset + $step }
        { $_ -eq 'PageUp' -or $_ -eq 'Prior' } { $sv.VerticalOffset - $sv.ViewportHeight * 0.85 }
        { $_ -eq 'PageDown' -or $_ -eq 'Next' } { $sv.VerticalOffset + $sv.ViewportHeight * 0.85 }
        'Home' { 0 }
        'End' { $sv.ScrollableHeight }
    }
    if ($null -eq $to) { return }
    # In a text that is being written, Home and End move the cursor.
    if (@('Home', 'End') -contains [string]$e.Key -and $from -is [System.Windows.Controls.TextBox] -and $from.Text) { return }
    $sv.ScrollToVerticalOffset($to)
    $e.Handled = $true
}

# The first card in view and its distance from the top of the list.
function Get-TopCard([string]$id = '') {
    foreach ($v in $script:TaskList.ItemsSource) {
        if ($id -and $v.Id -ne $id) { continue }
        $c = $script:TaskList.ItemContainerGenerator.ContainerFromItem($v)
        if ($null -eq $c -or -not $c.IsVisible) { continue }
        $y = $c.TranslatePoint((New-Object System.Windows.Point(0, 0)), $script:TaskList).Y
        if ($id -or $y + $c.ActualHeight -gt 0) { return @{ Id = $v.Id; Y = $y } }
    }
}

function Refresh-List {
    if ($null -eq $script:TaskList) { return }
    try {
        # The app stays open for days, so the date in the header follows the clock.
        $now = Get-Date
        $he = Get-HebrewCulture
        if ($script:HebrewOn) {
            $script:TopDate.Text = $now.ToString('dddd, ', $he) + (Format-HebrewDate $now) + ' · ' + $now.ToString('d בMMMM', $he)
            $script:TopDate.ToolTip = (Format-HebrewDate $now -Year) + "`nמהערב, אחרי השקיעה: " + (Format-HebrewDate $now.AddDays(1) -Year)
        } else { $script:TopDate.Text = $now.ToString('dddd, d בMMMM', $he); $script:TopDate.ToolTip = $null }
        $today = Get-TodayStr
        $todayD = (Get-Date).Date
        $fromD = $todayD; $toD = $todayD
        switch ($script:Filter) {
            'tomorrow' { $fromD = $todayD.AddDays(1); $toD = $fromD }
            'week' { $toD = $todayD.AddDays(6) }
            'all' { $fromD = [datetime]::MinValue; $toD = [datetime]::MaxValue }
        }
        $q = $script:SearchBox.Text.Trim().ToLower()
        $sv = Get-TaskScrollViewer
        $offset = 0.0
        # The place is kept when the same list is refreshed; another list starts at its top.
        $shown = "$($script:Filter)|$($script:CatFilter)|$q"
        if ($null -ne $sv -and $shown -eq $script:ShownList) { $offset = $sv.VerticalOffset }
        $script:ShownList = $shown
        $top = if ($offset -gt 0 -and [System.Windows.Controls.VirtualizingPanel]::GetIsVirtualizing($script:TaskList)) { Get-TopCard } else { $null }
        $anyCategory = @($script:Tasks | Where-Object { $_.Category }).Count -gt 0
        if (-not $anyCategory) { $script:CatFilter = '' }
        $script:CatBtn.Visibility = if ($anyCategory) { 'Visible' } else { 'Collapsed' }
        $script:CatBtn.Content = 'קטגוריה: ' + $(if ($script:CatFilter) { $script:CatFilter } else { 'הכל' })
        $views = @()
        $totalToday = 0
        $doneToday = 0
        $orderIdx = 0
        foreach ($t in $script:Tasks) {
            $isToday = Test-TodayTask $t
            if ($isToday) {
                $totalToday++
                if ($t.Completed.ContainsKey($today)) { $doneToday++ }
            }
            if ($script:Filter -eq 'someday') { if ($t.Repeat -ne 'Someday') { continue } }
            elseif (-not (Test-InFilter $t $fromD $toD) -and -not ($script:Filter -ne 'tomorrow' -and (Test-Overdue $t))) { continue }
            if ($script:CatFilter -and [string]$t.Category -ne $script:CatFilter) { continue }
            if ($q) {
                $hay = ($t.Title + ' ' + $t.Description).ToLower()
                if (-not $hay.Contains($q)) { continue }
            }
            $v = New-TaskView $t $today $isToday
            $v | Add-Member -NotePropertyName OrderIndex -NotePropertyValue $orderIdx
            $views += $v
            $orderIdx++
        }
        # Overdue first, done last; within each group the order is the user's manual order (drag to reorder).
        $rank = { if ($_.IsDone) { 2 } elseif ($script:Filter -eq 'today' -and -not $_.IsLate) { 1 } else { 0 } }
        $views = @($views | Sort-Object -Property @{Expression = $rank; Ascending = $true}, @{Expression = { -not $_.Important }; Ascending = $true}, @{Expression = { $_.OrderIndex }; Ascending = $true})
        $last = ''
        foreach ($v in $views) {
            $name = if ($v.IsDone) { 'הושלמו' } elseif ($script:Filter -ne 'today') { '' } elseif ($v.IsLate) { 'באיחור' } else { 'בהמשך היום' }
            if ($name -and $name -ne $last) {
                $v.HeaderText = $name
                $v.HeaderVisibility = 'Visible'
                if ($v.IsLate -and -not $v.IsDone) { $v.HeaderBrush = $script:ThemeTokens['LATE'] }
            }
            $last = $name
        }
        # Virtualizing only estimates the height of cards out of view, so the place moved a
        # little with every refresh. Up to 80 cards are all measured instead; in a longer list
        # the card that was at the top is put back in its place below.
        [System.Windows.Controls.VirtualizingPanel]::SetIsVirtualizing($script:TaskList, $views.Count -gt 80)
        $script:TaskList.ItemsSource = [object[]]$views
        if ($null -ne $sv -and $script:TaskList.Items.Count -gt 0) {
            if ($offset -gt 0) { $script:TaskList.UpdateLayout() }
            $sv.ScrollToVerticalOffset($offset)
            if ($null -ne $top) {
                $script:TaskList.UpdateLayout()
                $at = Get-TopCard $top.Id
                # A larger distance means that the card itself moved, for example when it was done.
                if ($null -ne $at -and [math]::Abs($at.Y - $top.Y) -lt 60) { $sv.ScrollToVerticalOffset($sv.VerticalOffset + $at.Y - $top.Y) }
            }
        }
        $script:EmptyMsg.Visibility = if ($views.Count -eq 0) { 'Visible' } else { 'Collapsed' }
        $script:FilterSummary.Text = "$($views.Count) משימות מוצגות"
        $pct = if ($totalToday -gt 0) { [int][math]::Floor(100 * $doneToday / $totalToday) } else { 0 }
        $script:HeroText.Text = if ($totalToday -gt 0) { "$doneToday מתוך $totalToday הושלמו" } else { 'אין משימות להיום' }
        $cur = [double]$script:HeroBar.Value
        if ([math]::Abs($cur - $pct) -gt 0.5) {
            $anim = New-Object System.Windows.Media.Animation.DoubleAnimation($cur, $pct, [TimeSpan]::FromMilliseconds(700))
            $ease = New-Object System.Windows.Media.Animation.QuadraticEase
            $ease.EasingMode = 'EaseOut'
            $anim.EasingFunction = $ease
            $script:HeroBar.BeginAnimation([System.Windows.Controls.Primitives.RangeBase]::ValueProperty, $anim)
        } else {
            $script:HeroBar.Value = $pct
        }
        $script:HeroPct.Text = "$pct%"
        $streak = Get-Streak
        $script:HeroStreak.Text = if ($streak -gt 0) { "רצף: $(if ($streak -eq 1) { 'יום אחד' } else { "$streak ימים" })" } else { '' }
        if ($totalToday -eq 0) { $script:HeroHint.Text = 'הוסיפו משימה ותתחילו לתכנן את היום' }
        elseif ($pct -eq 100) { $script:HeroHint.Text = 'כל המשימות הושלמו - יום מצוין!' }
        elseif ($pct -ge 50) { $script:HeroHint.Text = 'עבודה טובה - ממשיכים קדימה' }
        elseif ($doneToday -gt 0) { $script:HeroHint.Text = 'התחלה טובה - ממשיכים' }
        else { $script:HeroHint.Text = 'מתחילים את היום עם המשימות' }
    } catch { Write-Log ('Refresh-List: ' + $_.Exception.ToString()) }
}

function Handle-ListClick($s, $e) {
    $src = $e.OriginalSource
    while ($null -ne $src -and -not ($src -is [System.Windows.Controls.Primitives.ButtonBase])) {
        $src = [System.Windows.Media.VisualTreeHelper]::GetParent($src)
    }
    if ($null -eq $src) { return }
    $view = $src.DataContext
    if ($null -eq $view) { return }
    if ($view.PSObject.Properties['Url']) { Open-Link $view.Url; return }
    if ($view.PSObject.Properties['StepIndex']) { Switch-Step $view.Id $view.StepIndex; return }
    $t = Find-TaskById $view.Id
    if ($null -eq $t) { return }
    if ($src -is [System.Windows.Controls.CheckBox]) {
        if (Test-TaskDone $t) { Mark-TaskDone $t.Id $false } else { Mark-TaskDone $t.Id $true }
        return
    }
    switch ($src.Name) {
        'MoreBtn' { Show-CardMenu $src $t }
    }
}

# Deletes at once and offers to undo for a few seconds.
function Remove-Task([string]$id) {
    $t = Find-TaskById $id
    if ($null -eq $t) { return }
    $index = [array]::IndexOf(@($script:Tasks | ForEach-Object { $_.Id }), $t.Id)
    $script:Tasks = @($script:Tasks | Where-Object { $_.Id -ne $t.Id })
    if ([string]$t.ExternalId -like 'todoist:*') {
        # Deleting here does not delete in Todoist, so remember not to bring it back.
        $script:TodoistHidden = @($script:TodoistHidden) + ([string]$t.ExternalId).Substring(8)
        Save-Settings
    }
    Save-Tasks
    Refresh-List
    Show-UndoBar "המשימה '$($t.Title)' נמחקה" @{ Task = $t; Index = $index }
}

# $undo: @{ Task; Index } for a deleted task, @{ Skip; Day } for a skipped day.
function Show-UndoBar([string]$text, $undo) {
    $script:Undo = $undo
    $script:UndoText.Text = $text
    $script:UndoBar.Visibility = 'Visible'
    if ($null -eq $script:UndoTimer) {
        $script:UndoTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:UndoTimer.Interval = [TimeSpan]::FromSeconds(8)
        $script:UndoTimer.Add_Tick({ Hide-UndoBar })
    }
    $script:UndoTimer.Stop()
    $script:UndoTimer.Start()
}

function Hide-UndoBar {
    if ($null -ne $script:UndoTimer) { $script:UndoTimer.Stop() }
    $script:Undo = $null
    $script:UndoBar.Visibility = 'Collapsed'
}

function Undo-Remove {
    $u = $script:Undo
    Hide-UndoBar
    if ($null -eq $u) { return }
    if ($u.Skip) { Resume-Day $u.Skip $u.Day; return }
    if ($u.All) {
        # Tasks added since then stay.
        $script:Tasks = @($u.All) + @($script:Tasks)
        $script:TodoistHidden = @($u.Hidden)
        Save-Tasks
        Save-Settings
        Refresh-List
        return
    }
    $list = [System.Collections.ArrayList]@($script:Tasks)
    $list.Insert([math]::Min($u.Index, $list.Count), $u.Task)
    $script:Tasks = @($list.ToArray())
    if ([string]$u.Task.ExternalId -like 'todoist:*') {
        $ext = ([string]$u.Task.ExternalId).Substring(8)
        $script:TodoistHidden = @($script:TodoistHidden | Where-Object { $_ -ne $ext })
        Save-Settings
    }
    Save-Tasks
    Refresh-List
}

# Entries are pairs of label and tag; the handler reads $this.Tag.
function Show-Menu($target, $entries, [scriptblock]$onClick) {
    $menu = New-Object System.Windows.Controls.ContextMenu
    $menu.Style = $script:Window.FindResource('CardMenu')
    $menu.FlowDirection = 'RightToLeft'
    foreach ($entry in $entries) {
        $item = New-Object System.Windows.Controls.MenuItem
        $item.Style = $script:Window.FindResource('CardMenuItem')
        $item.Header = $entry[0]
        $item.Tag = $entry[1]
        $item.Add_Click($onClick)
        $menu.Items.Add($item) > $null
    }
    $script:CardMenu = $menu
    $menu.PlacementTarget = $target
    $menu.Placement = 'Bottom'
    $menu.IsOpen = $true
}

function Show-CardMenu($button, $task) {
    $id = [string]$task.Id
    $entries = @(, @('עריכה', @('Edit', $id)))
    if (@('Once', 'Someday') -notcontains $task.Repeat) {
        if (@($task.Skipped) -contains (Get-TodayStr)) { $entries += , @('ביטול הדילוג על היום', @('Resume', $id)) }
        elseif ((Test-TodayTask $task) -and -not (Test-TaskDone $task)) { $entries += , @('לא היום', @('Skip', $id)) }
    }
    $entries += , @('מחיקה', @('Delete', $id))
    Show-Menu $button $entries {
        $action, $id = $this.Tag
        if ($action -eq 'Edit') { $t = Find-TaskById $id; if ($null -ne $t) { Show-TaskDialog $t } }
        elseif ($action -eq 'Skip') { Skip-Today $id }
        elseif ($action -eq 'Resume') { Resume-Day $id (Get-TodayStr) }
        else { Remove-Task $id }
    }
}

function Mark-TaskDone([string]$id, [bool]$done = $true, [switch]$Silent, [string]$day = '') {
    $t = Find-TaskById $id
    if ($null -eq $t) { return }
    $today = Get-TodayStr
    if (-not $day) {
        $day = $today
        # Ticked ahead of time: record it on its own date, or it would remind again that day.
        if ($t.Repeat -eq 'Once' -and [string]::CompareOrdinal([string]$t.Date, $today) -gt 0) { $day = [string]$t.Date }
    }
    if ($done) { $t.Completed[$day] = $true }
    elseif (@('Once', 'Someday') -contains $t.Repeat) { $t.Completed = @{} }
    else { $t.Completed.Remove($day) }
    Save-Tasks
    Add-TodoistChange $t $done
    if ($done -and -not $Silent) {
        $todayTasks = @($script:Tasks | Where-Object { Test-TodayTask $_ })
        if ($todayTasks.Count -gt 0) {
            $remaining = @($todayTasks | Where-Object { -not $_.Completed.ContainsKey($today) })
            if ($remaining.Count -eq 0 -and (Test-TodayTask $t)) {
                Celebrate-Confetti 90 'כל המשימות הושלמו!' -Dim
                Play-SuccessSound
            } else {
                Celebrate-Confetti 20 ''
            }
        }
    }
    Refresh-List
}

function Add-DialogRow {
    $rowsPanel = $script:dlgRowsPanel
    if ($null -eq $rowsPanel) { return }
    if ($rowsPanel.Children.Count -ge 20) { return }
    # A Grid (star column + auto column) instead of a horizontal StackPanel: a
    # horizontal StackPanel measures its children with unlimited width, so the
    # title box asked for the full single-line width of the text and a long title
    # was clipped at the edge of the dialog instead of wrapping. The star column
    # gives the box a bounded width, and with TextWrapping='Wrap' the box grows
    # onto as many lines as the text needs.
    $row = New-Object System.Windows.Controls.Grid
    $row.Margin = New-Object System.Windows.Thickness(0, 6, 0, 6)
    $row.HorizontalAlignment = 'Stretch'
    $colTitle = New-Object System.Windows.Controls.ColumnDefinition
    $colTitle.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $colRemove = New-Object System.Windows.Controls.ColumnDefinition
    $colRemove.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Auto)
    $row.ColumnDefinitions.Add($colTitle) > $null
    $row.ColumnDefinitions.Add($colRemove) > $null

    $titleBox = New-Object System.Windows.Controls.TextBox
    $titleBox.HorizontalAlignment = 'Stretch'
    $titleBox.FontSize = 14
    $titleBox.Padding = New-Object System.Windows.Thickness(10, 8, 10, 8)
    # Show the whole title: wrap long text onto extra lines and let the field grow
    # with it, instead of cutting the text off inside the field.
    $titleBox.TextWrapping = 'Wrap'
    $titleBox.AcceptsReturn = $false
    $titleBox.MinLines = 1
    $titleBox.VerticalContentAlignment = 'Center'
    $titleBox.ToolTip = 'שם המשימה'

    $removeBtn = New-Object System.Windows.Controls.Button
    $removeBtn.Content = '✕'
    $removeBtn.Width = 26
    $removeBtn.Height = 26
    $removeBtn.FontSize = 11
    # Aligned with the FIRST line of the (possibly multi-line) title box.
    $removeBtn.VerticalAlignment = 'Top'
    $removeBtn.Margin = New-Object System.Windows.Thickness(6, 6, 0, 0)
    $removeBtn.Style = $script:IconBtnStyle
    $removeBtn.Add_Click({
        $btn = $_.Source
        $row = $btn.Parent
        $panel = $row.Parent
        $panel.Children.Remove($row)
    })

    [System.Windows.Controls.Grid]::SetColumn($titleBox, 0)
    $row.Children.Add($titleBox) > $null
    [System.Windows.Controls.Grid]::SetColumn($removeBtn, 1)
    $row.Children.Add($removeBtn) > $null
    $rowsPanel.Children.Add($row) > $null
}

# $preset: the result of ConvertFrom-QuickText, when the dialog continues a quick entry.
function Show-TaskDialog($existing, [string]$initialTitle = '', [string]$initialTime = '', $preset = $null) {
    $source = if ($null -ne $existing) { $existing } else { $preset }
    if ($null -eq $script:DlgContent) { return }
    $script:DlgContent.Children.Clear()
    $script:DlgResult = $null
    $script:DlgSaveAction = $null

    $outer = New-Object System.Windows.Controls.StackPanel
    $outer.Margin = New-Object System.Windows.Thickness(0)
    $outer.HorizontalAlignment = 'Stretch'

    $head = New-Object System.Windows.Controls.DockPanel
    $head.Margin = New-Object System.Windows.Thickness(0, 0, 0, 6)
    $xBtn = New-Object System.Windows.Controls.Button
    $xBtn.Content = [string][char]0xE711
    $xBtn.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe MDL2 Assets')
    $xBtn.Width = 30
    $xBtn.Height = 30
    $xBtn.Style = $script:IconBtnStyle
    $xBtn.ToolTip = 'סגירה'
    $xBtn.Add_Click({ Close-DialogOverlay })
    # In a right-to-left panel "Right" is the far (visual left) side.
    [System.Windows.Controls.DockPanel]::SetDock($xBtn, 'Right')
    $head.Children.Add($xBtn) > $null
    $header = New-Object System.Windows.Controls.TextBlock
    $header.Text = if ($null -eq $existing) { 'משימה חדשה' } else { 'עריכת משימה' }
    $header.FontSize = 20
    $header.FontWeight = 'Bold'
    $header.Foreground = Get-Brush '#111827'
    $header.VerticalAlignment = 'Center'
    $head.Children.Add($header) > $null
    $outer.Children.Add($head) > $null

    function New-FieldLabel([string]$text) {
        $lbl = New-Object System.Windows.Controls.TextBlock
        $lbl.Text = $text
        $lbl.FontSize = 13
        $lbl.FontWeight = 'SemiBold'
        $lbl.Foreground = Get-Brush '#6B7280'
        $lbl.Margin = New-Object System.Windows.Thickness(0, 12, 0, 5)
        return $lbl
    }
    # Two equal columns with a gap; returns the two stacks to fill.
    function New-FieldPair($parent) {
        $grid = New-Object System.Windows.Controls.Grid
        foreach ($w in 1, 0, 1) {
            $col = New-Object System.Windows.Controls.ColumnDefinition
            $col.Width = if ($w) { New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star) } else { New-Object System.Windows.GridLength(10) }
            $grid.ColumnDefinitions.Add($col) > $null
        }
        foreach ($i in 0, 2) {
            $stack = New-Object System.Windows.Controls.StackPanel
            [System.Windows.Controls.Grid]::SetColumn($stack, $i)
            $grid.Children.Add($stack) > $null
        }
        $parent.Children.Add($grid) > $null
        return @($grid.Children[0], $grid.Children[1])
    }

    $fieldsPanel = New-Object System.Windows.Controls.StackPanel

    $timeBox = New-Object System.Windows.Controls.TextBox
    $defaultDate = (Get-Date).Date
    if ($null -ne $source) { $timeBox.Text = $source.Time }
    elseif ($initialTime -and (Get-TimeSpanSafe $initialTime)) { $timeBox.Text = $initialTime }
    else {
        # Half an hour from now can already be tomorrow.
        $soon = (Get-Date).AddMinutes(30)
        $timeBox.Text = $soon.ToString('HH:mm')
        $defaultDate = $soon.Date
    }
    $timeBox.FontSize = 15
    $timeBox.Padding = New-Object System.Windows.Thickness(8, 6, 8, 6)
    $timeBox.Height = 38
    $timeBox.FlowDirection = 'LeftToRight'
    $timeBox.TextAlignment = 'Right'
    $timeBox.VerticalContentAlignment = 'Center'

    $repeatBox = New-Object System.Windows.Controls.ComboBox
    $repeatBox.FontSize = 14
    $repeatBox.Height = 38
    $repeatBox.Items.Add('כל יום') > $null
    $repeatBox.Items.Add('שבועי') > $null
    $repeatBox.Items.Add('חד-פעמי') > $null
    $repeatBox.Items.Add('חודשי') > $null
    $repeatBox.Items.Add('שנתי') > $null
    $repeatBox.Items.Add('כל כמה ימים') > $null
    $repeatBox.Items.Add('מתישהו (בלי תאריך)') > $null
    $repeatBox.Items.Add('חודשי עברי') > $null
    $repeatBox.Items.Add('שנתי עברי') > $null
    $repeatKinds = @('Daily', 'Weekly', 'Once', 'Monthly', 'Yearly', 'Interval', 'Someday', 'HebrewMonthly', 'HebrewYearly')
    if ($null -ne $source) {
        $repeatBox.SelectedIndex = [math]::Max(0, [array]::IndexOf($repeatKinds, [string]$source.Repeat))
    } else {
        $repeatBox.SelectedIndex = 2
    }

    $daysPanel = New-Object System.Windows.Controls.WrapPanel
    $daysPanel.Orientation = 'Horizontal'
    $daysPanel.Margin = New-Object System.Windows.Thickness(0, 0, 0, 4)
    $daysPanel.Visibility = if ($repeatBox.SelectedIndex -eq 1) { 'Visible' } else { 'Collapsed' }
    $dayLabels = @('א', 'ב', 'ג', 'ד', 'ה', 'ו', 'ש')
    $dayChecks = @()
    for ($i = 0; $i -lt 7; $i++) {
        $cb = New-Object System.Windows.Controls.CheckBox
        $cb.Content = $dayLabels[$i]
        $cb.FontSize = 13
        $cb.Margin = New-Object System.Windows.Thickness(0, 0, 14, 0)
        $cb.Tag = $i
        if ($null -ne $source -and $source.Repeat -eq 'Weekly') {
            $cb.IsChecked = $source.Days -contains $i
        } else {
            $cb.IsChecked = ($i -eq [int](Get-Date).DayOfWeek)
        }
        $dayChecks += $cb
        $daysPanel.Children.Add($cb) > $null
    }

    $onceDate = New-Object System.Windows.Controls.DatePicker
    # Day before month, as it is written in Israel; the default is the American order.
    $onceDate.Language = [System.Windows.Markup.XmlLanguage]::GetLanguage('he-IL')
    $onceDate.FontSize = 14
    $onceDate.Height = 38
    $onceDate.VerticalContentAlignment = 'Center'
    $onceDate.SelectedDateFormat = 'Short'
    if ($null -ne $source -and $source.Date -and $repeatBox.SelectedIndex -ge 2) { $onceDate.SelectedDate = Get-TaskDate $source }
    if ($null -eq $onceDate.SelectedDate) {
        $onceDate.SelectedDate = $defaultDate
    }

    $notifyCheck = New-Object System.Windows.Controls.CheckBox
    $notifyCheck.Style = $script:Window.FindResource('SwitchStyle')
    $notifyCheck.ToolTip = 'הצגת הודעה קופצת'
    $notifyCheck.IsChecked = $true
    if ($null -ne $existing) { $notifyCheck.IsChecked = $existing.Notify }

    $remindBox = New-Object System.Windows.Controls.ComboBox
    $remindBox.FontSize = 14
    $remindBox.Height = 38
    $remindBox.Items.Add('בזמן') > $null
    $remindBox.Items.Add('5 דקות לפני') > $null
    $remindBox.Items.Add('10 דקות לפני') > $null
    $remindBox.Items.Add('30 דקות לפני') > $null
    $remindBox.Items.Add('שעה לפני') > $null
    $remindBox.Items.Add('יום לפני') > $null
    $remindValues = @(0, 5, 10, 30, 60, 1440)
    $remindBox.SelectedIndex = 0
    if ($null -ne $existing) {
        $remindBox.SelectedIndex = [math]::Max(0, [array]::IndexOf($remindValues, [int]$existing.RemindBefore))
    }

    $first = New-FieldPair $fieldsPanel
    $first[0].Children.Add((New-FieldLabel 'שעה')) > $null
    $first[0].Children.Add($timeBox) > $null
    $dateLabel = New-FieldLabel 'תאריך'
    $first[1].Children.Add($dateLabel) > $null
    $first[1].Children.Add($onceDate) > $null

    # The same day in Hebrew letters. Changing either side changes the other.
    $hebLabel = New-FieldLabel 'תאריך עברי'
    $hebRow = New-Object System.Windows.Controls.Grid
    foreach ($w in 10, 14, 13) {
        $col = New-Object System.Windows.Controls.ColumnDefinition
        $col.Width = New-Object System.Windows.GridLength($w, [System.Windows.GridUnitType]::Star)
        $hebRow.ColumnDefinitions.Add($col) > $null
    }
    $hebBoxes = @(for ($i = 0; $i -lt 3; $i++) {
        $box = New-Object System.Windows.Controls.ComboBox
        $box.FontSize = 14
        $box.Height = 38
        if ($i -lt 2) { $box.Margin = New-Object System.Windows.Thickness(0, 0, 6, 0) }
        [System.Windows.Controls.Grid]::SetColumn($box, $i)
        $hebRow.Children.Add($box) > $null
        $box
    })
    $hebNote = New-Object System.Windows.Controls.TextBlock
    $hebNote.FontSize = 12.5
    $hebNote.TextWrapping = 'Wrap'
    $hebNote.Foreground = Get-Brush '#6B7280'
    $hebNote.Margin = New-Object System.Windows.Thickness(0, 6, 0, 0)
    $adarLabel = New-FieldLabel 'בשנה מעוברת'
    $adarBox = New-Object System.Windows.Controls.ComboBox
    foreach ($x in 'באדר א׳', 'באדר ב׳', 'בשני החודשים') { $adarBox.Items.Add($x) > $null }
    $shortLabel = New-FieldLabel 'כשאין ל׳ בחודש'
    $shortBox = New-Object System.Windows.Controls.ComboBox
    foreach ($x in 'בכ״ט, היום האחרון בחודש', 'בא׳ בחודש שאחריו') { $shortBox.Items.Add($x) > $null }
    foreach ($box in $adarBox, $shortBox) { $box.FontSize = 14; $box.Height = 38 }
    $adarBox.SelectedIndex = 1
    $shortBox.SelectedIndex = 0
    if ($null -ne $source) {
        if (@(1, 2, 3) -contains $source.HebrewAdar) { $adarBox.SelectedIndex = [int]$source.HebrewAdar - 1 }
        if ($source.HebrewShort -eq 'next') { $shortBox.SelectedIndex = 1 }
    }
    foreach ($x in $hebLabel, $hebRow, $hebNote, $adarLabel, $adarBox, $shortLabel, $shortBox) { $fieldsPanel.Children.Add($x) > $null }

    $script:HebSync = $false
    $script:HebReading = $false
    $script:HebMoved = $false
    function Add-HebrewItem($box, [string]$text, [int]$value, [int]$selected) {
        $item = New-Object System.Windows.Controls.ComboBoxItem
        $item.Content = $text
        $item.Tag = $value
        $box.Items.Add($item) > $null
        if ($value -eq $selected) { $box.SelectedItem = $item }
    }
    # Fills the three lists for the chosen Gregorian day.
    function Update-HebrewRow {
        if ($script:HebSync) { return }
        $script:HebSync = $true
        try {
            foreach ($box in $hebBoxes) { $box.Items.Clear() }
            $h = if ($null -ne $onceDate.SelectedDate) { Get-HebrewDate $onceDate.SelectedDate } else { $null }
            if ($null -ne $h) {
                $length = $script:HebCal.GetDaysInMonth($h.Year, (Get-HebrewMonthNumber $h.Year $h.Month))
                for ($i = 1; $i -le $length; $i++) { Add-HebrewItem $hebBoxes[0] (Format-HebrewNumber $i) $i $h.Day }
                foreach ($m in 1, 2, 3, 4, 5, 14, 6, 7, 8, 9, 10, 11, 12, 13) {
                    if ((Get-HebrewMonthNumber $h.Year $m) -gt 0) { Add-HebrewItem $hebBoxes[1] $script:HebMonths[$m] $m $h.Month }
                }
                $this_year = (Get-HebrewDate (Get-Date)).Year
                for ($y = [math]::Min($h.Year, $this_year - 120); $y -le [math]::Max($h.Year, $this_year + 10); $y++) { Add-HebrewItem $hebBoxes[2] (Format-HebrewNumber $y) $y $h.Year }
            }
        } finally { $script:HebSync = $false }
        Update-HebrewNote
    }
    function Read-HebrewRow {
        if ($script:HebSync -or @($hebBoxes | Where-Object { $null -eq $_.SelectedItem }).Count -gt 0) { return }
        $day = [int]$hebBoxes[0].SelectedItem.Tag; $month = [int]$hebBoxes[1].SelectedItem.Tag; $year = [int]$hebBoxes[2].SelectedItem.Tag
        # Adar changes its name between regular and leap years. The choice below keeps which one it was.
        if ((Get-HebrewMonthNumber $year $month) -eq 0) {
            if ($month -eq 14) { $month = if ($adarBox.SelectedIndex -eq 0) { 6 } else { 7 } }
            else { $adarBox.SelectedIndex = $month - 6; $month = 14 }
        }
        $script:HebReading = $true
        try {
            $d = ConvertFrom-HebrewDate $year $month $day
            $script:HebMoved = $null -eq $d
            if ($null -eq $d) { $d = ConvertFrom-HebrewDate $year $month 29 }
            if ($null -ne $d) { $onceDate.SelectedDate = $d }
        } finally { $script:HebReading = $false }
    }
    # Shows the choices only when they matter, and the next real days.
    function Update-HebrewNote {
        $kind = [string]$repeatKinds[$repeatBox.SelectedIndex]
        $h = if ($null -ne $onceDate.SelectedDate) { Get-HebrewDate $onceDate.SelectedDate } else { $null }
        $on = $kind -like 'Hebrew*' -and $null -ne $h
        $adar = if ($on -and $kind -eq 'HebrewYearly' -and $h.Month -eq 14) { 'Visible' } else { 'Collapsed' }
        $adarLabel.Visibility = $adar; $adarBox.Visibility = $adar
        $short = if ($on -and $h.Day -eq 30) { 'Visible' } else { 'Collapsed' }
        $shortLabel.Visibility = $short; $shortBox.Visibility = $short
        $moved = $script:HebMoved -and $hebRow.Visibility -eq 'Visible'
        $hebNote.Visibility = if ($on -or $moved) { 'Visible' } else { 'Collapsed' }
        $hebNote.Text = if ($moved) { 'בחודש הזה באותה שנה אין ל׳, ולכן נבחר כ״ט. אם התאריך הוא ל׳, בחרו שנה שיש בה ל׳ בחודש.' } else { '' }
        if (-not $on) { return }
        $probe = [pscustomobject]@{ Repeat = $kind; Date = $onceDate.SelectedDate.ToString('yyyy-MM-dd'); HebrewAdar = $adarBox.SelectedIndex + 1; HebrewShort = @('last', 'next')[$shortBox.SelectedIndex] }
        $next = @(Get-HebrewDays $probe (Get-Date).Date 3)
        if ($moved) { $hebNote.Text += "`n" }
        $hebNote.Text += 'המועדים הבאים: ' + (($next | ForEach-Object { $_.ToString('d.M.yyyy') }) -join ', ') + "`nההתראה היא ביום עצמו. לתזכורת מהערב שלפניו, בחרו ""יום לפני""."
        if ($adar -eq 'Visible' -or $short -eq 'Visible') { $hebNote.Text += "`nהמנהגים בזה שונים. בחרו לפי מנהגכם." }
    }
    $onceDate.Add_SelectedDateChanged({ if (-not $script:HebReading) { $script:HebMoved = $false }; Update-HebrewRow })
    foreach ($box in $hebBoxes) { $box.Add_SelectionChanged({ Read-HebrewRow }) }
    foreach ($box in $adarBox, $shortBox) { $box.Add_SelectionChanged({ Update-HebrewNote }) }

    $second = New-FieldPair $fieldsPanel
    $second[0].Children.Add((New-FieldLabel 'חזרה')) > $null
    $second[0].Children.Add($repeatBox) > $null
    $second[1].Children.Add((New-FieldLabel 'תזכורת')) > $null
    $second[1].Children.Add($remindBox) > $null

    $daysLabel = New-FieldLabel 'ימים'
    $fieldsPanel.Children.Add($daysLabel) > $null
    $fieldsPanel.Children.Add($daysPanel) > $null

    $everyLabel = New-FieldLabel 'כל כמה ימים?'
    $fieldsPanel.Children.Add($everyLabel) > $null
    $everyBox = New-Object System.Windows.Controls.TextBox
    $everyBox.Height = 38
    $everyBox.Width = 90
    $everyBox.HorizontalAlignment = 'Left'
    $everyBox.MaxLength = 3
    $everyBox.Text = if ($null -ne $source -and [int]$source.Every -ge 2) { [string]$source.Every } else { '2' }
    $fieldsPanel.Children.Add($everyBox) > $null

    $notifyRow = New-Object System.Windows.Controls.DockPanel
    $notifyRow.Margin = New-Object System.Windows.Thickness(0, 16, 0, 0)
    [System.Windows.Controls.DockPanel]::SetDock($notifyCheck, 'Right')
    $notifyRow.Children.Add($notifyCheck) > $null
    $notifyText = New-Object System.Windows.Controls.TextBlock
    $notifyText.Text = 'התראה'
    $notifyText.FontSize = 14
    $notifyText.FontWeight = 'SemiBold'
    $notifyText.Foreground = Get-Brush '#111827'
    $notifyText.VerticalAlignment = 'Center'
    $notifyRow.Children.Add($notifyText) > $null
    $fieldsPanel.Children.Add($notifyRow) > $null

    function Update-RepeatRows {
        $daysPanel.Visibility = 'Collapsed'
        $onceDate.Visibility = 'Collapsed'
        $daysLabel.Visibility = 'Collapsed'
        $dateLabel.Visibility = 'Collapsed'
        $everyLabel.Visibility = 'Collapsed'
        $everyBox.Visibility = 'Collapsed'
        $kind = $repeatBox.SelectedIndex
        if ($kind -eq 1) { $daysPanel.Visibility = 'Visible'; $daysLabel.Visibility = 'Visible' }
        if ($kind -eq 5) { $everyLabel.Visibility = 'Visible'; $everyBox.Visibility = 'Visible' }
        $dated = if ($kind -eq 6) { 'Collapsed' } else { 'Visible' }
        $first[0].Visibility = $dated
        $second[1].Visibility = $dated
        $notifyRow.Visibility = $dated
        $isHebrew = $kind -ge 7
        $hebShown = if ($isHebrew -or ($script:HebrewOn -and $kind -ge 2 -and $kind -le 5)) { 'Visible' } else { 'Collapsed' }
        $hebLabel.Visibility = $hebShown; $hebRow.Visibility = $hebShown
        if (($kind -ge 2 -and $kind -le 5) -or $isHebrew) {
            $onceDate.Visibility = 'Visible'; $dateLabel.Visibility = 'Visible'
            $dateLabel.Text = if ($kind -eq 2) { 'תאריך' } else { 'החל מתאריך' }
        }
    }
    Update-RepeatRows
    Update-HebrewRow
    $repeatBox.Add_SelectionChanged({ Update-RepeatRows; Update-HebrewNote })

    $outer.Children.Add((New-FieldLabel 'מה צריך לעשות?')) > $null

    $rowsPanel = New-Object System.Windows.Controls.StackPanel
    $rowsPanel.Margin = New-Object System.Windows.Thickness(0, 0, 0, 4)
    $outer.Children.Add($rowsPanel) > $null
    $script:dlgRowsPanel = $rowsPanel

    $addRowBtn = New-Object System.Windows.Controls.Button
    $addRowBtn.Content = '+ משימה נוספת באותה שעה'
    $addRowBtn.FontSize = 13
    $addRowBtn.Style = $script:IconBtnStyle
    $addRowBtn.Foreground = Get-Brush $script:ThemeTokens['ACCENT']
    $addRowBtn.FontWeight = 'SemiBold'
    $addRowBtn.HorizontalAlignment = 'Left'
    $addRowBtn.Add_Click({ Add-DialogRow })
    $outer.Children.Add($addRowBtn) > $null

    $noteBox = New-Object System.Windows.Controls.TextBox
    $noteBox.TextWrapping = 'Wrap'
    $noteBox.AcceptsReturn = $true
    $noteBox.MaxLines = 5
    $noteBox.VerticalScrollBarVisibility = 'Auto'
    $noteBox.Padding = New-Object System.Windows.Thickness(10, 7, 10, 7)
    if ($null -ne $existing) { $noteBox.Text = [string]$existing.Description }
    $noteLabel = New-FieldLabel 'הערות'
    if ($null -ne $existing -and [string]$existing.ExternalId -like 'todoist:*') {
        # Every sync brings the text from Todoist, so an edit here would be lost.
        $noteBox.IsReadOnly = $true
        $noteLabel.Text = 'הערות (נערכות ב-Todoist)'
    }
    $outer.Children.Add($noteLabel) > $null
    $outer.Children.Add($noteBox) > $null

    $stepsBox = New-Object System.Windows.Controls.TextBox
    $stepsBox.TextWrapping = 'Wrap'
    $stepsBox.AcceptsReturn = $true
    $stepsBox.MaxLines = 6
    $stepsBox.VerticalScrollBarVisibility = 'Auto'
    $stepsBox.Padding = New-Object System.Windows.Thickness(10, 7, 10, 7)
    if ($null -ne $existing) { $stepsBox.Text = @($existing.Steps | Where-Object { $_ } | ForEach-Object { $_.Text }) -join "`r`n" }
    $outer.Children.Add((New-FieldLabel 'תתי-משימות (אחת בכל שורה)')) > $null
    $outer.Children.Add($stepsBox) > $null

    $third = New-FieldPair $outer
    $catNames = @(Get-Categories)
    $catBox = New-Object System.Windows.Controls.ComboBox
    $catBox.FontSize = 14
    $catBox.Height = 38
    foreach ($c in @('ללא') + $catNames + @('חדשה...')) { $catBox.Items.Add($c) > $null }
    $catBox.SelectedIndex = 0
    $newCatBox = New-Object System.Windows.Controls.TextBox
    $newCatBox.Height = 38
    $newCatBox.MaxLength = 20
    $newCatBox.Margin = New-Object System.Windows.Thickness(0, 6, 0, 0)
    $newCatBox.Visibility = 'Collapsed'
    $newCatBox.ToolTip = 'שם הקטגוריה החדשה'
    if ($null -ne $source -and $source.Category) {
        $at = [array]::IndexOf($catNames, [string]$source.Category)
        if ($at -ge 0) { $catBox.SelectedIndex = $at + 1 }
        else { $catBox.SelectedIndex = $catBox.Items.Count - 1; $newCatBox.Text = $source.Category; $newCatBox.Visibility = 'Visible' }
    }
    $catBox.Add_SelectionChanged({ $newCatBox.Visibility = if ($catBox.SelectedIndex -eq $catBox.Items.Count - 1) { 'Visible' } else { 'Collapsed' } })
    $third[0].Children.Add((New-FieldLabel 'קטגוריה')) > $null
    $third[0].Children.Add($catBox) > $null
    $third[0].Children.Add($newCatBox) > $null
    $importantCheck = New-Object System.Windows.Controls.CheckBox
    $importantCheck.Style = $script:Window.FindResource('SwitchStyle')
    $importantCheck.HorizontalAlignment = 'Left'
    $importantCheck.Margin = New-Object System.Windows.Thickness(0, 8, 0, 0)
    $importantCheck.ToolTip = 'מופיעה ראשונה, ומזכירה שוב כל 10 דקות עד שמסמנים אותה'
    $importantCheck.IsChecked = ($null -ne $source -and [bool]$source.Important)
    $third[1].Children.Add((New-FieldLabel 'משימה חשובה')) > $null
    $third[1].Children.Add($importantCheck) > $null

    $outer.Children.Add($fieldsPanel) > $null

    $btnBar = New-Object System.Windows.Controls.Grid
    $btnBar.Margin = New-Object System.Windows.Thickness(0, 18, 0, 0)
    foreach ($w in 2, 1) {
        $col = New-Object System.Windows.Controls.ColumnDefinition
        $col.Width = New-Object System.Windows.GridLength($w, [System.Windows.GridUnitType]::Star)
        $btnBar.ColumnDefinitions.Add($col) > $null
    }

    $cancelBtn = New-Object System.Windows.Controls.Button
    $cancelBtn.Content = 'ביטול'
    $cancelBtn.Height = 40
    $cancelBtn.FontSize = 14
    $cancelBtn.Margin = New-Object System.Windows.Thickness(0, 0, 0, 0)
    $cancelBtn.Style = $script:SecondaryBtnStyle
    $cancelBtn.Add_Click({ Close-DialogOverlay })
    [System.Windows.Controls.Grid]::SetColumn($cancelBtn, 1)
    $btnBar.Children.Add($cancelBtn) > $null

    $saveBtn = New-Object System.Windows.Controls.Button
    $saveBtn.Content = if ($null -eq $existing) { 'הוספה' } else { 'שמירה' }
    $saveBtn.Height = 40
    $saveBtn.Margin = New-Object System.Windows.Thickness(0, 0, 10, 0)
    [System.Windows.Controls.Grid]::SetColumn($saveBtn, 0)
    $saveBtn.FontSize = 14
    $saveBtn.Style = $script:PrimaryBtnStyle
    $saveAction = {
        $timeStr = $timeBox.Text.Trim()
        if (-not ($timeStr -match '^\d{1,2}:\d{2}$') -or $null -eq (Get-TimeSpanSafe $timeStr)) {
            Show-MessageDialog 'נא להזין שעה תקינה בפורמט HH:MM' 'שגיאה'
            return
        }
        $timeStr = (Get-TimeSpanSafe $timeStr).ToString('hh\:mm')
        $titles = @()
        foreach ($child in $rowsPanel.Children) {
            $boxes = @()
            foreach ($c in $child.Children) { $boxes += $c }
            if ($boxes.Count -ge 1) {
                $tl = $boxes[0].Text.Trim()
                if ($tl) { $titles += $tl }
            }
        }
        if ($titles.Count -eq 0) {
            Show-MessageDialog 'נא להזין לפחות משימה אחת עם כותרת' 'שגיאה'
            return
        }
        if ($repeatBox.SelectedIndex -eq 1) {
            $selected = @($dayChecks | Where-Object { $_.IsChecked -eq $true } | ForEach-Object { [int]$_.Tag })
            if ($selected.Count -eq 0) {
                Show-MessageDialog 'נא לבחור לפחות יום אחד לחזרה שבועית' 'שגיאה'
                return
            }
        }
        $repeat = $repeatKinds[$repeatBox.SelectedIndex]
        $every = 0
        if ($repeat -eq 'Interval' -and (-not [int]::TryParse($everyBox.Text.Trim(), [ref]$every) -or $every -lt 2)) {
            Show-MessageDialog 'נא להזין מספר ימים, 2 או יותר' 'שגיאה'
            return
        }
        $remind = $remindValues[$remindBox.SelectedIndex]
        for ($i = 0; $i -lt $titles.Count; $i++) {
            $t = $null
            if ($null -ne $existing -and $i -eq 0) {
                $t = $existing
            } else {
                $t = [pscustomobject]@{
                    Id = [guid]::NewGuid().ToString()
                    Title = ''
                    Description = ''
                    Time = ''
                    Repeat = 'Once'
                    Days = @()
                    Date = ''
                    Notify = $false
                    Sound = $true
                    RemindBefore = 0
                    Completed = @{}
                    Created = (Get-TodayStr)
                }
            }
            Add-MissingFields $t
            $t.Important = [bool]$importantCheck.IsChecked
            $t.Category = if ($catBox.SelectedIndex -le 0) { '' } elseif ($catBox.SelectedIndex -eq $catBox.Items.Count - 1) { $newCatBox.Text.Trim() } else { [string]$catBox.SelectedItem }
            if ($null -eq $existing -or $i -eq 0) {
                # A step whose text did not change keeps its tick.
                $oldSteps = @($t.Steps | Where-Object { $_ })
                $t.Steps = @(foreach ($line in ($stepsBox.Text -split "`r?`n")) {
                    $line = $line.Trim()
                    if (-not $line) { continue }
                    $was = @($oldSteps | Where-Object { $_.Text -eq $line }) | Select-Object -First 1
                    [pscustomobject]@{ Text = $line; Done = if ($null -ne $was) { [string]$was.Done } else { '' } }
                })
            }
            $t.Title = $titles[$i]
            # Capture the previous schedule before overwriting, so a real change can be detected.
            $prevTime = [string]$t.Time
            $prevRemind = [int]$t.RemindBefore
            $prevDate = [string]$t.Date
            $t.Time = $timeStr
            $prevRepeat = [string]$t.Repeat
            $prevRule = "$($t.HebrewAdar)/$($t.HebrewShort)"
            $t.HebrewAdar = $adarBox.SelectedIndex + 1
            $t.HebrewShort = @('last', 'next')[$shortBox.SelectedIndex]
            $t.Repeat = $repeat
            $t | Add-Member -NotePropertyName Every -NotePropertyValue $every -Force
            if (-not $noteBox.IsReadOnly -and ($null -eq $existing -or $i -eq 0)) { $t.Description = $noteBox.Text.Trim() -replace "`r`n", "`n" }
            if ($repeat -eq 'Weekly') { $t.Days = @($selected) }
            elseif ($repeat -ne 'Daily') {
                if ($null -ne $onceDate.SelectedDate) { $t.Date = $onceDate.SelectedDate.ToString('yyyy-MM-dd') }
                else { $t.Date = (Get-TodayStr) }
            }
            $t.Notify = [bool]$notifyCheck.IsChecked
            # If the schedule itself changed (time, reminder lead, or date), the old
            # "already notified today" memory is no longer valid: without this, an
            # edited task whose previous time already passed stays marked as notified
            # and its new time never fires an alert.
            $scheduleChanged = (
                ($prevTime -ne [string]$t.Time) -or
                ($prevRemind -ne [int]$remind) -or
                ($prevRepeat -ne $repeat) -or
                ($repeat -like 'Hebrew*' -and $prevRule -ne "$($t.HebrewAdar)/$($t.HebrewShort)") -or
                ($repeat -ne 'Daily' -and $repeat -ne 'Weekly' -and $prevDate -ne [string]$t.Date)
            )
            $t.RemindBefore = $remind
            if ($scheduleChanged) { Reset-TaskNotificationState $t.Id }
            if ($null -eq $existing -or $i -gt 0) {
                Skip-PastOccurrence $t
                $script:Tasks += $t
            }
        }
        Save-Tasks
        Refresh-List
        Close-DialogOverlay
    }
    $saveBtn.Add_Click($saveAction)
    $script:DlgSaveAction = $saveAction
    $btnBar.Children.Add($saveBtn) > $null
    $outer.Children.Add($btnBar) > $null

    $script:DlgContent.Children.Add($outer) > $null

    Add-DialogRow
    if ($null -ne $existing) {
        $r0 = $rowsPanel.Children[0]
        $r0.Children[0].Text = $existing.Title
        $r0.Children[1].Visibility = 'Collapsed'
    } elseif ($initialTitle) {
        $rowsPanel.Children[0].Children[0].Text = $initialTitle
    }

    $script:DlgOverlay.Visibility = 'Visible'
    try { $rowsPanel.Children[0].Children[0].Focus() } catch {}
    $frame = New-Object System.Windows.Threading.DispatcherFrame
    $script:DlgFrame = $frame
    [System.Windows.Threading.Dispatcher]::PushFrame($frame)
    if ($script:DlgFrame -eq $frame) { $script:DlgFrame = $null }
}

# Understands "call mom tomorrow 10:00", "every day", "Tuesday" and the like, in Hebrew.
# Whatever was understood is removed from the title.
function ConvertFrom-QuickText([string]$text) {
    $script:QuickRest = $text
    function Take([string]$pattern) {
        $m = [regex]::Match($script:QuickRest, $pattern)
        if ($m.Success) { $script:QuickRest = $script:QuickRest.Remove($m.Index, $m.Length).Insert($m.Index, ' ') }
        return $m
    }
    $names = @('ראשון', 'שני', 'שלישי', 'רביעי', 'חמישי', 'שישי', 'שבת')
    $dayPattern = '(' + ($names -join '|') + ')\b'
    $now = Get-Date
    $today = $now.Date

    $ts = $null
    $m = [regex]::Match($text, '\b(?:בשעה\s+|ב-?)?(\d{1,2}:\d{2})\b')
    if ($m.Success) { $ts = Get-TimeSpanSafe $m.Groups[1].Value }
    if ($null -ne $ts) { [void](Take '\b(?:בשעה\s+|ב-?)?\d{1,2}:\d{2}\b') }
    else {
        $m = [regex]::Match($text, '\bבשעה\s+(\d{1,2})\b(?!:)')
        if ($m.Success) { $ts = Get-TimeSpanSafe ($m.Groups[1].Value + ':00') }
        if ($null -ne $ts) { [void](Take '\bבשעה\s+\d{1,2}\b') }
    }

    $category = ''
    if (($m = Take '(?:^|\s)#([^\s#]+)').Success) { $category = $m.Groups[1].Value.Replace('_', ' ') }
    $important = (Take '(?:^|\s)!+(?=\s|$)').Success

    $hebrew = Find-HebrewDate $script:QuickRest
    $hebrewDay = $null
    $from = $today
    if (($null -ne $ts -and $now -ge $today.Add($ts)) -or ($null -eq $ts -and $now.Hour -ge 9)) { $from = $today.AddDays(1) }
    # "כל חודש בט״ו", "כל ט״ו בחודש": only with quotes, so ordinary words are not taken.
    $letters = '((?=\S*["''\u05F3\u05F4\u201D\u2019])(?:[א-ת]["''\u05F3\u05F4\u201D\u2019]?){1,3})'
    $monthDay = 0
    if ($null -eq $hebrew) {
        foreach ($pattern in ('(?<!\S)ב?כל\s+חודש(?:\s+עברי)?\s+ב-?' + $letters + '(?:\s+[בל]חודש)?(?!\S)'), ('(?<!\S)ב?כל\s+' + $letters + '\s+[בל]חודש(?:\s+ה?עברי)?(?!\S)')) {
            $m = [regex]::Match($script:QuickRest, $pattern)
            if ($m.Success) { $monthDay = ConvertFrom-HebrewDay $m.Groups[1].Value }
            if ($monthDay -gt 0) { [void](Take $pattern); break }
        }
    }

    $repeat = 'Once'; $days = @(); $every = 0; $date = $null
    if ($monthDay -gt 0) { $repeat = 'HebrewMonthly'; $hebrewDay = Resolve-HebrewMonthly $monthDay $from }
    elseif ((Take '\bמתישהו\b').Success) { $repeat = 'Someday' }
    elseif (($m = Take ('\bב?כל\s+יום\s+' + $dayPattern)).Success) { $repeat = 'Weekly'; $days = @([array]::IndexOf($names, $m.Groups[1].Value)) }
    elseif ((Take '\bב?כל\s+שבת\b').Success) { $repeat = 'Weekly'; $days = @(6) }
    elseif ((Take '\bב?כל\s+יומיים\b').Success) { $repeat = 'Interval'; $every = 2 }
    elseif (($m = Take '\bב?כל\s+([2-9]|[1-9]\d{1,2})\s+ימים\b').Success) { $repeat = 'Interval'; $every = [int]$m.Groups[1].Value }
    elseif ((Take '\bב?כל\s+יום\b').Success) { $repeat = 'Daily' }
    elseif ((Take '\bב?כל\s+שבוע\b').Success) { $repeat = 'Weekly' }
    elseif ((Take '\bב?כל\s+חודש\s+עברי\b').Success) { $repeat = 'HebrewMonthly' }
    elseif ((Take '\bב?כל\s+חודש\b').Success) { $repeat = 'Monthly' }
    elseif ((Take '\bב?כל\s+שנה\b').Success) { $repeat = 'Yearly' }

    if ($null -ne $hebrew -and @('Once', 'Monthly', 'Yearly', 'HebrewMonthly') -contains $repeat) {
        $hebrewDay = if ($repeat -eq 'Yearly') { Resolve-HebrewYearly $hebrew $from } else { Resolve-HebrewDate $hebrew $from }
        if ($null -ne $hebrewDay) {
            [void](Take ([regex]::Escape($hebrew.Text)))
            if ($repeat -eq 'Monthly') { $repeat = 'HebrewMonthly' } elseif ($repeat -eq 'Yearly') { $repeat = 'HebrewYearly' }
        }
    }
    if ($null -ne $hebrewDay) {
        $date = $hebrewDay
        # "יום שני כ״ה בכסלו": the weekday only repeats the date. One that does not fit stays visible.
        if ($repeat -eq 'Once') { [void](Take ('\b[בל]?יום\s+' + $names[[int]$date.DayOfWeek] + '\b,?')) }
    }
    elseif ($repeat -ne 'Daily' -and $repeat -ne 'Someday' -and $days.Count -eq 0) {
        $dow = -1
        if ((Take '\bל?מחרתיים\b').Success) { $date = $today.AddDays(2) }
        elseif ((Take '\bל?מחר\b').Success) { $date = $today.AddDays(1) }
        elseif (($m = Take ('\b[בל]?יום\s+' + $dayPattern)).Success) { $dow = [array]::IndexOf($names, $m.Groups[1].Value) }
        elseif ((Take '\bבשבת\b').Success) { $dow = 6 }
        elseif ((Take '\bהיום\b').Success -and $null -ne $ts) { $date = $today }
        if ($dow -ge 0) {
            $date = $today.AddDays(($dow - [int]$today.DayOfWeek + 7) % 7)
            $at = if ($null -ne $ts) { $ts } else { [TimeSpan]::FromHours(9) }
            if ($date.Add($at) -le $now) { $date = $date.AddDays(7) }
        }
    }
    if ($null -eq $ts) {
        if ($null -ne $date -or $repeat -ne 'Once') { $ts = [TimeSpan]::FromHours(9) }
        else {
            # Half an hour from now can already be tomorrow.
            $soon = $now.AddMinutes(30)
            $ts = New-Object TimeSpan($soon.Hour, $soon.Minute, 0)
            $date = $soon.Date
        }
    }
    if ($null -eq $date) { $date = $today }
    if ($repeat -eq 'Weekly' -and $days.Count -eq 0) { $days = @([int]$date.DayOfWeek) }
    $title = ($script:QuickRest -replace '\s+', ' ').Trim()
    if (-not $title) { $title = $text }
    return [pscustomobject]@{ Title = $title; Time = $ts.ToString('hh\:mm'); Repeat = $repeat; Days = $days; Every = $every; Date = $date.ToString('yyyy-MM-dd'); Category = $category; Important = $important }
}

function Add-TaskFromText([string]$text) {
    $q = ConvertFrom-QuickText $text
    $t = [pscustomobject]@{
        Id = [guid]::NewGuid().ToString()
        Title = $q.Title
        Description = ''
        Time = $q.Time
        Repeat = $q.Repeat
        Days = @($q.Days)
        Date = $q.Date
        Every = $q.Every
        Category = $q.Category
        Important = $q.Important
        Created = (Get-TodayStr)
        Notify = $true
        Sound = $true
        RemindBefore = 0
        Completed = @{}
    }
    Add-MissingFields $t
    if ($script:TourStep -ge 0 -and (Test-TourExample $text)) { $t | Add-Member -NotePropertyName Practice -NotePropertyValue $true }
    Skip-PastOccurrence $t
    $script:Tasks += $t
    Save-Tasks
    Refresh-List
}

function Add-QuickTask {
    $text = $script:QuickBox.Text.Trim()
    if (-not $text) { return }
    Add-TaskFromText $text
    $script:QuickBox.Clear()
}

# One line that shows how the typed text was understood.
function Get-QuickSummary([string]$text) {
    if (-not $text.Trim()) { return 'לדוגמה: שיחת טלפון מחר 09:30 #עבודה !' }
    $q = ConvertFrom-QuickText $text.Trim()
    $names = @('ראשון', 'שני', 'שלישי', 'רביעי', 'חמישי', 'שישי', 'שבת')
    $next = ''
    if ($q.Repeat -like 'Hebrew*') {
        $probe = [pscustomobject]@{ Repeat = $q.Repeat; Date = $q.Date; HebrewAdar = 2; HebrewShort = 'last' }
        $first = @(Get-HebrewDays $probe (Get-Date).Date 1)
        if ($first.Count -gt 0) { $next = ' (' + $first[0].ToString('d.M.yyyy') + ')' }
    }
    $when = switch ($q.Repeat) {
        'Someday' { 'בלי תאריך' }
        'Daily' { 'כל יום' }
        'Weekly' { 'כל יום ' + $names[$q.Days[0]] }
        'Monthly' { 'כל חודש' }
        'Yearly' { 'כל שנה' }
        'HebrewMonthly' { 'כל חודש עברי, ' + (Format-HebrewNumber (Get-HebrewDate (Get-TaskDate $q)).Day) + $next }
        'HebrewYearly' { 'כל שנה, ' + (Format-HebrewDate (Get-TaskDate $q)) + $next }
        'Interval' { "כל $($q.Every) ימים" }
        default {
            if ($q.Date -eq (Get-TodayStr)) { 'היום' }
            elseif ($q.Date -eq (Get-Date).AddDays(1).ToString('yyyy-MM-dd')) { 'מחר' }
            else { $d = Get-TaskDate $q; "יום $($names[[int]$d.DayOfWeek]) $($d.ToString('d.M'))" + $(if ($script:HebrewOn) { ', ' + (Format-HebrewDate $d) }) }
        }
    }
    if ($q.Repeat -ne 'Someday') { $when += ' ' + $q.Time }
    return (@($q.Title, $when, $q.Category, $(if ($q.Important) { 'חשוב' })) | Where-Object { $_ }) -join ' · '
}

# The small window of the system-wide shortcut.
function Show-QuickWindow {
    if ($null -ne $script:QuickWin) { [void]$script:QuickWin.Activate(); return }
    $w = [System.Windows.Markup.XamlReader]::Parse((Resolve-ThemeXaml @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="הוספה מהירה" SizeToContent="WidthAndHeight" WindowStyle="None" AllowsTransparency="True" Background="Transparent" ResizeMode="NoResize"
        ShowInTaskbar="False" Topmost="True" FlowDirection="RightToLeft" FontFamily="Segoe UI" WindowStartupLocation="CenterScreen">
  <Border Width="460" Background="@CARD@" BorderBrush="@BORDER@" BorderThickness="1" CornerRadius="14" Padding="16,12">
    <StackPanel>
      <TextBox x:Name="Box" FontSize="18" BorderThickness="0" Background="Transparent" Foreground="@TEXT@" CaretBrush="@TEXT@"/>
      <TextBlock x:Name="Hint" FontSize="12.5" Foreground="@MUT@" Margin="3,6,0,0" TextTrimming="CharacterEllipsis"/>
    </StackPanel>
  </Border>
</Window>
'@))
    $script:QuickWin = $w
    $script:QuickWinBox = $w.FindName('Box')
    $script:QuickWinHint = $w.FindName('Hint')
    $script:QuickWinHint.Text = Get-QuickSummary ''
    $w.Content.LayoutTransform = New-Object System.Windows.Media.ScaleTransform(($script:UiScale / 100), ($script:UiScale / 100))
    $script:QuickWinBox.Add_TextChanged({ $script:QuickWinHint.Text = Get-QuickSummary $script:QuickWinBox.Text })
    $script:QuickWinBox.Add_KeyDown({
        if ($_.Key -eq 'Escape') { $_.Handled = $true; Close-QuickWindow }
        elseif ($_.Key -eq 'Enter') {
            $_.Handled = $true
            $text = $script:QuickWinBox.Text.Trim()
            Close-QuickWindow
            if ($text) { Add-TaskFromText $text }
        }
    })
    $w.Add_Deactivated({ Close-QuickWindow })
    $w.Show()
    [void]$w.Activate()
    [void]$script:QuickWinBox.Focus()
}

# Closing also deactivates the window, so the reference is dropped first.
function Close-QuickWindow {
    $w = $script:QuickWin
    $script:QuickWin = $null
    if ($null -ne $w) { $w.Close() }
}

# Ctrl+Alt+Space. Returns whether the shortcut is in the requested state.
function Set-Hotkey([bool]$on) {
    try {
        if ($null -eq $script:Hotkey) {
            $script:Hotkey = New-Object DailyTasksHotkey
            $script:Hotkey.Add_Pressed({ Show-QuickWindow })
        }
        if (-not $on) { $script:Hotkey.Unregister(); return $true }
        if ($script:Hotkey.Register(3, 0x20)) { return $true }
        Write-Log 'Hotkey: Ctrl+Alt+Space is used by another program'
    } catch { Write-Log ('Hotkey: ' + $_.Exception.Message) }
    return $false
}

function Celebrate-Confetti([int]$count, [string]$text, [switch]$Dim) {
    try {
        $target = $script:Window
        if ($null -eq $target -or -not $target.IsLoaded) {
            $wa = Get-WorkArea ([System.Windows.Forms.Screen]::PrimaryScreen)
            $left = [double]$wa.Left; $top = [double]$wa.Top; $width = [double]$wa.Width; $height = [double]$wa.Height
        } else {
            $left = $target.Left; $top = $target.Top
            $width = $target.ActualWidth; $height = $target.ActualHeight
        }
        if ($width -le 0 -or $height -le 0) {
            $wa = Get-WorkArea ([System.Windows.Forms.Screen]::PrimaryScreen)
            $left = [double]$wa.Left; $top = [double]$wa.Top; $width = [double]$wa.Width; $height = [double]$wa.Height
        }

        $win = New-Object System.Windows.Window
        $win.WindowStyle = 'None'
        $win.AllowsTransparency = $true
        $win.Background = [System.Windows.Media.Brushes]::Transparent
        $win.Topmost = $true
        $win.ShowInTaskbar = $false
        $win.ResizeMode = 'NoResize'
        $win.IsHitTestVisible = $false
        $win.Left = $left
        $win.Top = $top
        $win.Width = $width
        $win.Height = $height

        $root = New-Object System.Windows.Controls.Grid
        $win.Content = $root

        if ($Dim) {
            $overlay = New-Object System.Windows.Shapes.Rectangle
            $overlay.Fill = Get-Brush '#000000'
            $overlay.Opacity = 0
            $root.Children.Add($overlay) > $null
            $dimAnim = New-Object System.Windows.Media.Animation.DoubleAnimation(0, 0.12, [TimeSpan]::FromMilliseconds(250))
            $overlay.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $dimAnim)
        }

        $canvas = New-Object System.Windows.Controls.Canvas
        $root.Children.Add($canvas) > $null

        $palette = @('#EF4444', '#F59E0B', '#10B981', '#3B82F6', '#8B5CF6', '#EC4899', '#FBBF24')
        $rnd = New-Object System.Random
        $parts = @()
        $n = [math]::Max(10, $count)
        for ($i = 0; $i -lt $n; $i++) {
            $rect = New-Object System.Windows.Shapes.Rectangle
            $wdt = 6 + $rnd.Next(6)
            $hgt = 8 + $rnd.Next(8)
            $rect.Width = $wdt
            $rect.Height = $hgt
            $rect.Fill = Get-Brush ($palette[$rnd.Next($palette.Count)])
            $rect.RadiusX = 2; $rect.RadiusY = 2
            $tr = New-Object System.Windows.Media.TranslateTransform
            $rt = New-Object System.Windows.Media.RotateTransform
            $grp = New-Object System.Windows.Media.TransformGroup
            $grp.Children.Add($rt) > $null
            $grp.Children.Add($tr) > $null
            $rect.RenderTransform = $grp
            $x = $rnd.NextDouble() * $width
            $y = -30 - $rnd.NextDouble() * 80
            [System.Windows.Controls.Canvas]::SetLeft($rect, $x)
            [System.Windows.Controls.Canvas]::SetTop($rect, $y)
            $canvas.Children.Add($rect) > $null
            $parts += [pscustomobject]@{
                Rect = $rect
                Tr = $tr
                Rt = $rt
                Vx = (($rnd.NextDouble() - 0.5) * 3)
                Vy = (2 + $rnd.NextDouble() * 3)
                Rot = (($rnd.NextDouble() - 0.5) * 12)
            }
        }

        $popText = $null
        if ($text) {
            $popText = New-Object System.Windows.Controls.TextBlock
            $popText.Text = $text
            $popText.FontSize = 34
            $popText.FontWeight = 'ExtraBold'
            $popText.Foreground = Get-Brush '#FFFFFF'
            $popText.HorizontalAlignment = 'Center'
            $popText.VerticalAlignment = 'Center'
            $popText.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe UI')
            $shad = New-Object System.Windows.Media.Effects.DropShadowEffect
            $shad.BlurRadius = 16
            $shad.ShadowDepth = 2
            $shad.Opacity = 0.7
            $shad.Color = [System.Windows.Media.Colors]::Black
            $popText.Effect = $shad
            $st = New-Object System.Windows.Media.ScaleTransform(0.6, 0.6, 0.5, 0.5)
            $popText.RenderTransform = $st
            $popText.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0.5)
            $root.Children.Add($popText) > $null
            $saX = New-Object System.Windows.Media.Animation.DoubleAnimation(0.6, 1.0, [TimeSpan]::FromMilliseconds(550))
            $saX.EasingFunction = New-Object System.Windows.Media.Animation.BackEase
            $saX.EasingFunction.EasingMode = 'EaseOut'
            $saX.EasingFunction.Amplitude = 1.5
            $saY = New-Object System.Windows.Media.Animation.DoubleAnimation(0.6, 1.0, [TimeSpan]::FromMilliseconds(550))
            $saY.EasingFunction = New-Object System.Windows.Media.Animation.BackEase
            $saY.EasingFunction.EasingMode = 'EaseOut'
            $saY.EasingFunction.Amplitude = 1.5
            $st.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $saX)
            $st.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $saY)
        }

        $win.Show()

        $timer = New-Object System.Windows.Threading.DispatcherTimer
        $timer.Interval = [TimeSpan]::FromMilliseconds(33)
        $timer.Tag = [pscustomobject]@{
            Parts = $parts
            Height = $height
            Win = $win
            Closed = $false
            Ticks = 0
        }
        $timer.Add_Tick({
            $t = $this
            $st2 = $t.Tag
            $st2.Ticks++
            foreach ($p in $st2.Parts) {
                $p.Tr.Y += $p.Vy
                $p.Tr.X += $p.Vx
                $p.Vy += 0.22
                if ($p.Vx -gt 0) { $p.Vx -= 0.02 } elseif ($p.Vx -lt 0) { $p.Vx += 0.02 }
                $p.Rt.Angle += $p.Rot
                if ($p.Tr.Y -gt $st2.Height + 40 -and $p.Rect.Opacity -gt 0) {
                    $p.Rect.Opacity = [math]::Max(0, $p.Rect.Opacity - 0.06)
                }
            }
            if ($st2.Ticks -ge 70) {
                $t.Stop()
                if (-not $st2.Closed) {
                    $st2.Closed = $true
                    try { $st2.Win.Close() } catch {}
                }
            }
        })
        $timer.Start()
        $win.Add_Closed({ try { $this.Tag.Stop() } catch {} })
    } catch {}
}

function Build-ToastWindow($data) {
    $win = New-Object System.Windows.Window
    # No owner on purpose: Windows hides owned windows when their owner is minimized,
    # and a reminder must not disappear together with the main window.
    $win.WindowStyle = 'None'
    $win.AllowsTransparency = $true
    $win.Background = [System.Windows.Media.Brushes]::Transparent
    $win.Topmost = $true
    $win.ShowInTaskbar = $false
    $win.ResizeMode = 'NoResize'
    $win.SizeToContent = 'WidthAndHeight'
    $win.FlowDirection = 'RightToLeft'

    $theme = $script:ThemeTokens
    $wrap = New-Object System.Windows.Controls.Border
    $wrap.CornerRadius = New-Object System.Windows.CornerRadius(16)
    $wrap.BorderThickness = New-Object System.Windows.Thickness(1)
    $wrap.BorderBrush = Get-Brush $theme['BORDER']
    $wrap.Background = Get-Brush $theme['CARD']
    $wrap.Width = 340
    $wrap.Padding = New-Object System.Windows.Thickness(16, 14, 16, 14)
    $shad = New-Object System.Windows.Media.Effects.DropShadowEffect
    # A soft, tight shadow: a large blur bleeds into the rounded corners and
    # looks like gray wedges outside the card.
    $shad.BlurRadius = 6
    $shad.ShadowDepth = 3
    $shad.Direction = 90
    $shad.Opacity = 0.14
    $shad.Color = [System.Windows.Media.Colors]::Black
    $wrap.Effect = $shad

    $main = New-Object System.Windows.Controls.StackPanel

    $top = New-Object System.Windows.Controls.DockPanel
    $badge = New-Object System.Windows.Controls.Border
    $badge.Width = 34
    $badge.Height = 34
    $badge.CornerRadius = New-Object System.Windows.CornerRadius(10)
    $badge.Background = Get-Brush $theme['TINT']
    $badge.VerticalAlignment = 'Top'
    $badge.Margin = New-Object System.Windows.Thickness(0, 0, 10, 0)
    $bell = New-Object System.Windows.Controls.TextBlock
    $bell.Text = [string][char]0xEA8F
    $bell.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe MDL2 Assets')
    $bell.FontSize = 16
    $bell.Foreground = Get-Brush $theme['ACCENT']
    $bell.HorizontalAlignment = 'Center'
    $bell.VerticalAlignment = 'Center'
    $badge.Child = $bell
    # In a right-to-left panel "Left" is the visual right side.
    [System.Windows.Controls.DockPanel]::SetDock($badge, 'Left')
    $top.Children.Add($badge) > $null

    $closeBtn = New-Object System.Windows.Controls.Button
    $closeBtn.Content = [string][char]0xE711
    $closeBtn.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe MDL2 Assets')
    $closeBtn.FontSize = 11
    $closeBtn.Width = 28
    $closeBtn.Height = 28
    $closeBtn.VerticalAlignment = 'Top'
    $closeBtn.Style = $script:IconBtnStyle
    $closeBtn.Tag = 'ToastClose'
    # Resolve the window from the sender at click time (via $this) instead of
    # capturing the function-local $win: PowerShell delegate closures over
    # function locals are unreliable and the close silently no-ops.
    $closeBtn.Add_Click({ $w = [System.Windows.Window]::GetWindow($this); if ($null -ne $w) { Close-Toast $w } })
    # The toast is closed ONLY by this button and the action buttons, so a stray
    # click on the card never throws away a reminder the user still needs.
    [System.Windows.Controls.DockPanel]::SetDock($closeBtn, 'Right')
    $top.Children.Add($closeBtn) > $null

    $titles = New-Object System.Windows.Controls.StackPanel
    $titles.VerticalAlignment = 'Center'
    $head = New-Object System.Windows.Controls.TextBlock
    $head.Text = $data.Header
    $head.FontSize = 16
    $head.FontWeight = 'Bold'
    $head.Foreground = Get-Brush $theme['TEXT']
    $head.TextWrapping = 'Wrap'
    $titles.Children.Add($head) > $null
    if ($data.Display) {
        $disp = New-Object System.Windows.Controls.TextBlock
        $disp.Text = $data.Display
        $disp.FontSize = 12.5
        $disp.Foreground = Get-Brush $theme['MUT']
        $disp.TextWrapping = 'Wrap'
        $titles.Children.Add($disp) > $null
    }
    if ($data.Link) {
        $linkBtn = New-Object System.Windows.Controls.Button
        $linkBtn.Content = $data.Link.Text
        $linkBtn.Tag = $data.Link.Url
        $linkBtn.ToolTip = $data.Link.Url
        $linkBtn.Style = $script:IconBtnStyle
        $linkBtn.Foreground = Get-Brush $theme['ACCENT']
        $linkBtn.Padding = New-Object System.Windows.Thickness(4, 2, 4, 2)
        $linkBtn.HorizontalAlignment = 'Left'
        $linkBtn.Add_Click({ Open-Link ([string]$this.Tag) })
        $titles.Children.Add($linkBtn) > $null
    }
    $top.Children.Add($titles) > $null
    $main.Children.Add($top) > $null
    foreach ($line in @($data.Lines | Where-Object { $_ })) {
        $lineText = New-Object System.Windows.Controls.TextBlock
        $lineText.Text = $line
        $lineText.FontSize = 13.5
        $lineText.Foreground = Get-Brush $theme['TEXT2']
        $lineText.TextTrimming = 'CharacterEllipsis'
        $lineText.Margin = New-Object System.Windows.Thickness(0, 8, 0, 0)
        $main.Children.Add($lineText) > $null
    }

    if ($data.Rows.Count -gt 0) {
        $rowsPanel = New-Object System.Windows.Controls.StackPanel
        $rowsPanel.Margin = New-Object System.Windows.Thickness(0, 10, 0, 0)
        foreach ($row in $data.Rows) {
            $rb = New-Object System.Windows.Controls.Button
            $rb.Tag = 'ToastRowDone'
            $rb.Style = $script:SecondaryBtnStyle
            $rb.HorizontalContentAlignment = 'Left'
            $rb.Padding = New-Object System.Windows.Thickness(10, 7, 10, 7)
            $rb.Margin = New-Object System.Windows.Thickness(0, 3, 0, 3)
            $rb.Cursor = 'Hand'
            $rb.ToolTip = 'סימון כבוצע'
            $rb.DataContext = [pscustomobject]@{ Id = $row.Id; Title = $row.Title }
            $rowPanel = New-Object System.Windows.Controls.StackPanel
            $rowPanel.Orientation = 'Horizontal'
            $rowPanel.Width = 280   # fills the button, so the row starts at the right edge
            $checkTxt = New-Object System.Windows.Controls.TextBlock
            $checkTxt.Text = [string][char]0xEA3A   # empty circle
            $checkTxt.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe MDL2 Assets')
            $checkTxt.FontSize = 15
            $checkTxt.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
            $checkTxt.VerticalAlignment = 'Center'
            $rowPanel.Children.Add($checkTxt) > $null
            $txt = New-Object System.Windows.Controls.TextBlock
            $txt.Text = $row.Title
            $txt.FontSize = 13.5
            $txt.FontWeight = 'SemiBold'
            $txt.MaxWidth = 250
            $txt.TextTrimming = 'CharacterEllipsis'
            $txt.VerticalAlignment = 'Center'
            $rowPanel.Children.Add($txt) > $null
            $rb.Content = $rowPanel
            $rb.Add_Click({ Handle-RowDone $this })
            $rowsPanel.Children.Add($rb) > $null
        }
        $main.Children.Add($rowsPanel) > $null
    }

    $foot = New-Object System.Windows.Controls.Grid
    $foot.Margin = New-Object System.Windows.Thickness(0, 12, 0, 0)
    foreach ($w in 3, 2, 2) {
        $col = New-Object System.Windows.Controls.ColumnDefinition
        $col.Width = New-Object System.Windows.GridLength($w, [System.Windows.GridUnitType]::Star)
        $foot.ColumnDefinitions.Add($col) > $null
    }

    $okBtn = New-Object System.Windows.Controls.Button
    $okBtn.Content = if ($data.Multi) { 'השלם הכל' } else { 'בוצע' }
    $okBtn.FontWeight = 'Bold'
    $okBtn.Style = $script:PrimaryBtnStyle
    $okBtn.Tag = if ($data.Multi) { 'ToastDoneAll' } else { 'ToastOk' }
    $okBtn.Add_Click({ $w = [System.Windows.Window]::GetWindow($this); Complete-AllFromToast $w })

    $sn5 = New-Object System.Windows.Controls.Button
    $sn5.Content = 'דחה 5 דק׳'
    $sn5.Style = $script:SecondaryBtnStyle
    $sn5.Add_Click({ $w = [System.Windows.Window]::GetWindow($this); Snooze-Toast $w 5 })

    $sn30 = New-Object System.Windows.Controls.Button
    $sn30.Content = 'דחה 30 דק׳'
    $sn30.Style = $script:SecondaryBtnStyle
    $sn30.Add_Click({ $w = [System.Windows.Window]::GetWindow($this); Snooze-Toast $w 30 })

    $i = 0
    foreach ($b in $okBtn, $sn5, $sn30) {
        $b.FontSize = 12.5
        $b.Height = 36
        $b.Padding = New-Object System.Windows.Thickness(6, 0, 6, 0)
        $b.Cursor = 'Hand'
        if ($i -gt 0) { $b.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0) }
        [System.Windows.Controls.Grid]::SetColumn($b, $i)
        $foot.Children.Add($b) > $null
        $i++
    }

    $main.Children.Add($foot) > $null
    $foot2 = New-Object System.Windows.Controls.Primitives.UniformGrid
    $foot2.Columns = 2
    $foot2.Margin = New-Object System.Windows.Thickness(-4, 8, -4, 0)
    foreach ($entry in @(@('דחה שעה', 60), @('דחה למחר בבוקר', 0))) {
        $b = New-Object System.Windows.Controls.Button
        $b.Content = $entry[0]
        $b.Tag = [int]$entry[1]
        $b.Style = $script:SecondaryBtnStyle
        $b.FontSize = 12.5
        $b.Height = 32
        $b.Padding = New-Object System.Windows.Thickness(6, 0, 6, 0)
        $b.Margin = New-Object System.Windows.Thickness(4, 0, 4, 0)
        if ($entry[1] -eq 0) { $b.ToolTip = 'מחר ב-08:00' }
        $b.Add_Click({ Snooze-Toast ([System.Windows.Window]::GetWindow($this)) ([int]$this.Tag) })
        $foot2.Children.Add($b) > $null
    }
    $main.Children.Add($foot2) > $null
    # The morning summary only informs: there is nothing to complete or postpone.
    if ($data.Info) { $foot.Visibility = 'Collapsed'; $foot2.Visibility = 'Collapsed' }
    $wrap.LayoutTransform = New-Object System.Windows.Media.ScaleTransform(($script:UiScale / 100), ($script:UiScale / 100))
    $wrap.Child = $main
    $win.Content = $wrap

    $anim = New-Object System.Windows.Media.TranslateTransform(0, 30)
    $wrap.RenderTransform = $anim
    $wrap.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0.5)
    $wrap.Opacity = 0
    $wrap.Tag = $anim
    $win.Add_Loaded({
        $content = $this.Content
        $trans = $content.Tag
        $op = New-Object System.Windows.Media.Animation.DoubleAnimation(0, 1, [TimeSpan]::FromMilliseconds(260))
        $op.EasingFunction = New-Object System.Windows.Media.Animation.QuadraticEase
        $op.EasingFunction.EasingMode = 'EaseOut'
        $content.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $op)
        $mv = New-Object System.Windows.Media.Animation.DoubleAnimation(30, 0, [TimeSpan]::FromMilliseconds(320))
        $mv.EasingFunction = New-Object System.Windows.Media.Animation.QuadraticEase
        $mv.EasingFunction.EasingMode = 'EaseOut'
        $trans.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, $mv)
        Reposition-Toasts
    })
    $win.Add_Closed({ Handle-ToastClosed $this })
    return $win
}

function Get-DpiScale {
    try {
        $g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
        try { return $g.DpiX / 96.0 } finally { $g.Dispose() }
    } catch { return 1.0 }
}

# Windows reports the work area in pixels while WPF positions windows in units of
# 1/96 inch, so at 125% or 150% display scaling the numbers must be converted.
function Get-WorkArea($screen) {
    $wa = $screen.WorkingArea
    $k = Get-DpiScale
    return New-Object System.Windows.Rect(($wa.Left / $k), ($wa.Top / $k), ($wa.Width / $k), ($wa.Height / $k))
}

function Reposition-Toasts {
    try {
        # Show toasts on the screen where the mouse currently is (multi-monitor support).
        $scr = [System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position)
        $wa = Get-WorkArea $scr
        $margin = 18.0
        $total = 0.0
        foreach ($w in @($script:OpenToasts)) {
            if ($null -eq $w -or -not $w.IsVisible) { continue }
            $w.UpdateLayout()
            $h = [math]::Max(60.0, $w.ActualHeight)
            $w.Left = $wa.Right - $w.ActualWidth - $margin
            $w.Top = $wa.Bottom - $h - $margin - $total
            $total += $h + 12
        }
    } catch {}
}

# A fullscreen window is defined as the foreground window covering the entire
# bounds of its screen (video players, games, presentations, etc.).
# True only for a window that really takes over its screen (video, game, slideshow).
function Test-FullscreenWindow([IntPtr]$h) {
    try {
        if ($h -eq [IntPtr]::Zero) { return $false }
        # The desktop and the taskbar cover the screen but hide nothing.
        $name = New-Object System.Text.StringBuilder 256
        [void][DailyTasksFullscreen]::GetClassName($h, $name, $name.Capacity)
        if (@('Progman', 'WorkerW', 'Shell_TrayWnd') -contains $name.ToString()) { return $false }
        # A window with a title bar is merely maximized (GWL_STYLE, WS_CAPTION).
        if (([DailyTasksFullscreen]::GetWindowLong($h, -16) -band 0x00C00000) -eq 0x00C00000) { return $false }
        $r = New-Object DailyTasksFullscreen+RECT
        [void][DailyTasksFullscreen]::GetWindowRect($h, [ref]$r)
        $b = [System.Windows.Forms.Screen]::FromHandle($h).Bounds
        return ($r.Left -le $b.Left -and $r.Top -le $b.Top -and $r.Right -ge $b.Right -and $r.Bottom -ge $b.Bottom)
    } catch {
        return $false
    }
}

function Test-FullscreenActive {
    try { return (Test-FullscreenWindow ([DailyTasksFullscreen]::GetForegroundWindow())) } catch { return $false }
}

function Show-Toast($win) {
    if (-not $script:ShowToastsFullscreen -and (Test-FullscreenActive)) {
        # Held back, not dropped: On-Tick shows it once the screen is free.
        Write-Log 'Show-Toast: fullscreen app active, notification postponed'
        $script:DeferredToasts += $win.Tag
        try { if ($win.IsVisible) { $win.Close() } } catch {}
        return
    }
    $script:OpenToasts += $win
    $null = $win.Show()
}

function Show-DeferredToasts {
    if ($script:DeferredToasts.Count -eq 0) { return }
    if (-not $script:ShowToastsFullscreen -and (Test-FullscreenActive)) { return }
    $held = @($script:DeferredToasts)
    $script:DeferredToasts = @()
    foreach ($data in $held) {
        $open = @($data.TaskIds | Where-Object { $t = Find-TaskById $_; $null -ne $t -and -not $t.Completed.ContainsKey($data.Day) })
        if ($open.Count -eq 0 -and -not $data.Info) { continue }
        $win = Build-ToastWindow $data
        $win.Tag = $data
        Show-Toast $win
        if ($script:SoundEnabled) { Play-TaskSound }
    }
}

function Close-Toast($win) {
    try { if ($win.IsVisible) { $win.Close() } } catch {}
}

function Handle-ToastClosed($win) {
    $script:OpenToasts = @($script:OpenToasts | Where-Object { $_ -ne $win })
    Reposition-Toasts
}

# Minutes = 0 means tomorrow at 08:00.
function Snooze-Toast($win, [int]$minutes) {
    $until = if ($minutes -gt 0) { (Get-Date).AddMinutes($minutes) } else { (Get-Date).Date.AddDays(1).AddHours(8) }
    $data = $win.Tag
    $ids = @($data.TaskIds)
    $today = Get-TodayStr
    foreach ($id in $ids) {
        $t = Find-TaskById $id
        if ($null -eq $t) { continue }
        if ($t.Completed.ContainsKey($data.Day)) { continue }
        Add-MissingFields $t
        $t.SnoozeDays = @($t.SnoozeDays | Select-Object -Last 49) + $today
        $script:Snoozed[$id] = [pscustomobject]@{ Until = $until; Day = $data.Day }
        if ($script:NotifiedIds.ContainsKey($today)) {
            $script:NotifiedIds[$today] = @($script:NotifiedIds[$today] | Where-Object { $_ -ne $id })
        }
    }
    Save-Tasks
    Save-Settings
    Close-Toast $win
}

function Complete-AllFromToast($win) {
    $data = $win.Tag
    $ids = @($data.TaskIds)
    $firstDone = $false
    foreach ($id in $ids) {
        $t = Find-TaskById $id
        if ($null -eq $t) { continue }
        if ($t.Completed.ContainsKey($data.Day)) { continue }
        Mark-TaskDone $id $true -Silent -day $data.Day
        if (-not $firstDone) { $firstDone = $true }
    }
    if ($firstDone -and $data.Day -eq (Get-TodayStr)) {
        $todayTasks = @($script:Tasks | Where-Object { Test-TodayTask $_ })
        $remaining = @($todayTasks | Where-Object { -not $_.Completed.ContainsKey((Get-TodayStr)) })
        if ($remaining.Count -eq 0) {
            Celebrate-Confetti 90 'כל המשימות הושלמו!' -Dim
            Play-SuccessSound
        } else {
            Celebrate-Confetti 25 ''
        }
    }
    Close-Toast $win
}

function Show-Notifications([object[]]$taskList, [string]$day = '') {
    if ($null -eq $taskList -or $taskList.Count -eq 0) { return }
    $today = Get-TodayStr
    if (-not $day) { $day = $today }
    $ids = @()
    $shouldSound = $false
    foreach ($t in $taskList) {
        $ids += $t.Id
        $shouldSound = $script:SoundEnabled
        # A carried-over reminder must not swallow today's own occurrence. An early
        # reminder for tomorrow is marked under tomorrow, so it will not repeat.
        if ([string]::CompareOrdinal($day, $today) -lt 0) { continue }
        Set-Notified $t.Id $day
    }
    Save-Settings
    $timePrefix = if ([string]::CompareOrdinal($day, $today) -gt 0) { 'מחר ' } else { '' }
    foreach ($t in $taskList) { $script:LastShown[[string]$t.Id] = Get-Date }
    if ($taskList.Count -eq 1) {
        $one = $taskList[0]
        $disp = $timePrefix + $one.Time
        if ($one.Description) { $disp += ' • ' + $one.Description }
        $data = [pscustomobject]@{
            Header = $one.Title
            Link = @(Get-Links ($one.Title + ' ' + $one.Description))[0]
            Display = $disp
            Rows = @()
            Multi = $false
            TaskIds = @($one.Id)
            Day = $day
            DoneCount = 0
        }
    } else {
        $sorted = @($taskList | Sort-Object -Property { Get-TimeSpanSafe $_.Time })
        $rows = @()
        foreach ($t in $sorted) {
            $rows += [pscustomobject]@{ Id = $t.Id; Title = $t.Title }
        }
        $data = [pscustomobject]@{
            Header = ($sorted.Count.ToString() + ' משימות מחכות')
            Display = if ($timePrefix) { $timePrefix + $sorted[0].Time } else { 'הגיע הזמן' + ' • ' + $sorted[0].Time }
            Rows = @($rows)
            Multi = $true
            TaskIds = @($sorted.Id)
            Day = $day
            DoneCount = 0
        }
    }
    $win = Build-ToastWindow $data
    $win.Tag = $data
    Show-Toast $win
    if ($shouldSound) { Play-TaskSound }
}

function Handle-RowDone($rb) {
    try {
        $row = $rb.DataContext
        if ($null -eq $row) { return }
        $t = Find-TaskById $row.Id
        if ($null -eq $t) { return }
        $win = [System.Windows.Window]::GetWindow($rb)
        $data = $win.Tag
        if ($t.Completed.ContainsKey($data.Day)) { return }
        Mark-TaskDone $t.Id $true -Silent -day $data.Day
        $rb.IsEnabled = $false
        $rb.Opacity = 0.55
        $rb.Content.Children[0].Text = [string][char]0xE930   # ticked circle
        foreach ($el in $rb.Content.Children) { $el.Foreground = Get-Brush '#10B981' }
        $data.DoneCount++
        $todayTasks = @($script:Tasks | Where-Object { Test-TodayTask $_ })
        $remaining = @($todayTasks | Where-Object { -not $_.Completed.ContainsKey((Get-TodayStr)) })
        if ($data.Day -eq (Get-TodayStr)) {
            if ($remaining.Count -eq 0) {
                Celebrate-Confetti 90 'כל המשימות הושלמו!' -Dim
                Play-SuccessSound
            } else {
                Celebrate-Confetti 14 ''
            }
        }
        if ($data.Multi -and $data.DoneCount -ge $data.TaskIds.Count) {
            $closeTimer = New-Object System.Windows.Threading.DispatcherTimer
            $closeTimer.Interval = [TimeSpan]::FromMilliseconds(700)
            $closeTimer.Tag = $win
            $closeTimer.Add_Tick({
                $ct = $this
                $ct.Stop()
                Close-Toast $ct.Tag
            })
            $closeTimer.Start()
        }
    } catch {}
}

# An important task comes back every 10 minutes from its hour until it is done.
function Test-RemindAgain($t, [datetime]$now) {
    if (-not $t.Important) { return $false }
    $ts = Get-TimeSpanSafe $t.Time
    if ($null -eq $ts -or $now -lt $now.Date.Add($ts)) { return $false }
    foreach ($data in @($script:OpenToasts | ForEach-Object { $_.Tag }) + @($script:DeferredToasts)) {
        if ($null -ne $data -and @($data.TaskIds) -contains $t.Id) { return $false }
    }
    $id = [string]$t.Id
    # Not shown since the app started: count from now.
    if (-not $script:LastShown.ContainsKey($id)) { $script:LastShown[$id] = $now; return $false }
    return ($now - $script:LastShown[$id]).TotalMinutes -ge 10
}

function Get-SortedDay([datetime]$day) {
    return @($script:Tasks | Where-Object { Test-TaskOnDate $_ $day } | Sort-Object -Property { Get-TimeSpanSafe $_.Time })
}

# Once a day, between 08:00 and noon.
function Show-MorningSummary([datetime]$now) {
    $today = Get-TodayStr
    if (-not $script:MorningOn -or $script:MorningDay -eq $today -or $now.Hour -lt 8 -or $now.Hour -ge 12) { return }
    $script:MorningDay = $today
    Save-Settings
    $open = @(Get-SortedDay $now | Where-Object { -not (Test-TaskDone $_) })
    $late = @($script:Tasks | Where-Object { (Test-Overdue $_) -and -not (Test-TaskDone $_) }).Count
    if ($open.Count -eq 0 -and $late -eq 0) { return }
    $lines = @($open | Select-Object -First 8 | ForEach-Object { "$($_.Time)  $($_.Title)" })
    if ($open.Count -gt 8) { $lines += "ועוד $($open.Count - 8)" }
    $data = [pscustomobject]@{
        Header = 'בוקר טוב'
        Display = "$($open.Count) משימות להיום" + $(if ($late) { ", $late באיחור" })
        Lines = $lines; Rows = @(); Multi = $false; TaskIds = @(); Day = $today; DoneCount = 0; Info = $true
    }
    $win = Build-ToastWindow $data
    $win.Tag = $data
    Show-Toast $win
    if ($script:SoundEnabled) { Play-TaskSound }
}

# ---------------------------------------------------------------------------
# Month view and weekly summary
# ---------------------------------------------------------------------------

function New-Text([string]$text, [double]$size = 13, [string]$token = 'TEXT', [string]$weight = 'Normal') {
    $b = New-Object System.Windows.Controls.TextBlock
    $b.Text = $text
    $b.FontSize = $size
    $b.FontWeight = $weight
    $b.TextWrapping = 'Wrap'
    $b.Foreground = Get-Brush $script:ThemeTokens[$token]
    return $b
}

function Show-MonthDialog {
    $today = (Get-Date).Date
    $script:MonthDay = $today
    $script:MonthFirst = $today.AddDays(1 - $today.Day)
    $script:MonthBox = New-Object System.Windows.Controls.StackPanel
    Update-MonthView
    [void](Show-MessageDialog $script:MonthBox 'לוח חודשי' -OkText 'סגירה')
}

function Update-MonthView {
    $box = $script:MonthBox
    $box.Children.Clear()
    $he = Get-HebrewCulture
    $nav = New-Object System.Windows.Controls.DockPanel
    # In a right-to-left panel "Left" is the visual right side; each arrow points outwards.
    foreach ($n in @(@('Left', -1, 0xE76C, 'החודש הקודם'), @('Right', 1, 0xE76B, 'החודש הבא'))) {
        $b = New-Object System.Windows.Controls.Button
        $arrow = New-Object System.Windows.Controls.TextBlock
        $arrow.Text = [string][char]$n[2]
        $arrow.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe MDL2 Assets')
        $b.Content = $arrow
        $b.Width = 32; $b.Height = 32
        $b.Style = $script:IconBtnStyle
        $b.ToolTip = $n[3]
        $b.Tag = $n[1]
        $b.Add_Click({ $script:MonthFirst = $script:MonthFirst.AddMonths([int]$this.Tag); $script:MonthDay = $script:MonthFirst; Update-MonthView })
        [System.Windows.Controls.DockPanel]::SetDock($b, $n[0])
        $nav.Children.Add($b) > $null
    }
    $title = $script:MonthFirst.ToString('MMMM yyyy', $he)
    if ($script:HebrewOn) {
        $a = Get-HebrewDate $script:MonthFirst; $b = Get-HebrewDate $script:MonthFirst.AddMonths(1).AddDays(-1)
        if ($null -ne $a -and $null -ne $b) {
            $names = @($a.Month, $b.Month | Select-Object -Unique | ForEach-Object { $script:HebMonths[$_] }) -join '-'
            $title += "`n$names " + (@($a.Year, $b.Year | Select-Object -Unique | ForEach-Object { Format-HebrewNumber $_ }) -join '-')
        }
    }
    $name = New-Text $title 15 'TEXT' 'SemiBold'
    $name.TextAlignment = 'Center'
    $name.HorizontalAlignment = 'Center'
    $name.VerticalAlignment = 'Center'
    $nav.Children.Add($name) > $null
    $box.Children.Add($nav) > $null

    $grid = New-Object System.Windows.Controls.Primitives.UniformGrid
    $grid.Columns = 7
    foreach ($l in 'א', 'ב', 'ג', 'ד', 'ה', 'ו', 'ש') {
        $h = New-Text $l 12 'MUT'
        $h.HorizontalAlignment = 'Center'
        $grid.Children.Add($h) > $null
    }
    for ($i = 0; $i -lt [int]$script:MonthFirst.DayOfWeek; $i++) { $grid.Children.Add((New-Object System.Windows.Controls.Border)) > $null }
    $count = [datetime]::DaysInMonth($script:MonthFirst.Year, $script:MonthFirst.Month)
    for ($i = 0; $i -lt $count; $i++) {
        $d = $script:MonthFirst.AddDays($i)
        $n = @($script:Tasks | Where-Object { Test-TaskOnDate $_ $d }).Count
        $picked = $d -eq $script:MonthDay
        $cell = New-Object System.Windows.Controls.StackPanel
        $num = New-Text ([string]$d.Day) 13 'TEXT' $(if ($d -eq (Get-Date).Date) { 'Bold' } else { 'Normal' })
        $dot = New-Text $(if ($n) { [string]$n } else { ' ' }) 10 'ACCENT' 'SemiBold'
        if ($d -eq (Get-Date).Date) { $num.Foreground = Get-Brush $script:ThemeTokens['ACCENT'] }
        if ($picked) { $num.Foreground = Get-Brush '#FFFFFF'; $dot.Foreground = Get-Brush '#FFFFFF' }
        if ($script:HebrewOn) {
            $h = Get-HebrewDate $d
            if ($null -ne $h) {
                $run = New-Object System.Windows.Documents.Run(' ' + (Format-HebrewNumber $h.Day))
                $run.FontSize = 10
                $run.FontWeight = 'Normal'
                if (-not $picked) { $run.Foreground = Get-Brush $script:ThemeTokens['MUT'] }
                $num.Inlines.Add($run)
            }
            $num.TextWrapping = 'NoWrap'
        }
        foreach ($x in $num, $dot) { $x.HorizontalAlignment = 'Center'; $cell.Children.Add($x) > $null }
        $b = New-Object System.Windows.Controls.Button
        $b.Content = $cell
        $b.Height = 40
        $b.Padding = New-Object System.Windows.Thickness(0)
        $b.Margin = New-Object System.Windows.Thickness(1)
        $b.Style = if ($picked) { $script:PrimaryBtnStyle } else { $script:IconBtnStyle }
        $b.Tag = $d
        $b.ToolTip = "$n משימות"
        $b.Add_Click({ $script:MonthDay = [datetime]$this.Tag; Update-MonthView })
        $grid.Children.Add($b) > $null
    }
    $box.Children.Add($grid) > $null

    $title = New-Text ($script:MonthDay.ToString('dddd, d בMMMM', $he) + $(if ($script:HebrewOn) { ' · ' + (Format-HebrewDate $script:MonthDay -Year) })) 13 'TEXT' 'SemiBold'
    $title.Margin = New-Object System.Windows.Thickness(0, 10, 0, 4)
    $box.Children.Add($title) > $null
    $list = New-Object System.Windows.Controls.StackPanel
    $key = $script:MonthDay.ToString('yyyy-MM-dd')
    foreach ($t in @(Get-SortedDay $script:MonthDay)) {
        $done = $t.Completed.ContainsKey($key) -or ($t.Repeat -eq 'Once' -and (Test-TaskDone $t))
        $line = New-Text "$($t.Time)  $($t.Title)" 13 $(if ($done) { 'MUT' } else { 'TEXT2' })
        if ($done) { $line.TextDecorations = [System.Windows.TextDecorations]::Strikethrough }
        $line.Margin = New-Object System.Windows.Thickness(0, 2, 0, 2)
        $list.Children.Add($line) > $null
    }
    if ($list.Children.Count -eq 0) { $list.Children.Add((New-Text 'אין משימות ביום הזה' 13 'MUT')) > $null }
    $scroll = New-Object System.Windows.Controls.ScrollViewer
    $scroll.VerticalScrollBarVisibility = 'Auto'
    $scroll.Height = 110
    $scroll.Content = $list
    $box.Children.Add($scroll) > $null
}

# The last seven days, today included. A day counts what was planned for it or done on it.
function Get-WeekStats {
    $days = @()
    foreach ($i in 6..0) {
        $d = (Get-Date).Date.AddDays(-$i)
        $key = $d.ToString('yyyy-MM-dd')
        $total = 0; $done = 0
        foreach ($t in $script:Tasks) {
            if ($t.Completed.ContainsKey($key)) { $total++; $done++; continue }
            if (-not (Test-TaskOnDate $t $d)) { continue }
            # A repeating task is not held against days before it existed.
            $since = [string]$t.Created
            if (-not $since) { $since = [string](@($t.Completed.Keys) + (Get-TodayStr) | Sort-Object | Select-Object -First 1) }
            if ($t.Repeat -ne 'Once' -and [string]::CompareOrdinal($key, $since) -lt 0) { continue }
            $total++
        }
        $days += [pscustomobject]@{ Day = $d; Done = $done; Total = $total }
    }
    $from = (Get-Date).Date.AddDays(-6).ToString('yyyy-MM-dd')
    $delayed = @(foreach ($t in $script:Tasks) {
        $n = @($t.SnoozeDays | Where-Object { $_ -and [string]::CompareOrdinal([string]$_, $from) -ge 0 }).Count
        if ($n -ge 2) { [pscustomobject]@{ Title = $t.Title; Count = $n } }
    })
    return [pscustomobject]@{ Days = $days; Delayed = @($delayed | Sort-Object Count -Descending | Select-Object -First 3) }
}

function Show-WeekDialog {
    $stats = Get-WeekStats
    $he = Get-HebrewCulture
    $box = New-Object System.Windows.Controls.StackPanel
    $done = [int]($stats.Days | Measure-Object Done -Sum).Sum
    $total = [int]($stats.Days | Measure-Object Total -Sum).Sum
    $box.Children.Add((New-Text $(if ($total) { "השלמתם $done מתוך $total משימות בשבעת הימים האחרונים" } else { 'עדיין אין משימות לסכם' }) 14 'TEXT2')) > $null
    foreach ($d in $stats.Days) {
        $row = New-Object System.Windows.Controls.DockPanel
        $row.Margin = New-Object System.Windows.Thickness(0, 9, 0, 0)
        $name = New-Text $d.Day.ToString('dddd', $he) 13 'TEXT2'
        $name.Width = 90
        [System.Windows.Controls.DockPanel]::SetDock($name, 'Left')
        $num = New-Text $(if ($d.Total) { "$($d.Done) מתוך $($d.Total)" } else { 'אין' }) 12.5 'MUT'
        $num.Width = 74
        $num.Margin = New-Object System.Windows.Thickness(10, 0, 0, 0)
        [System.Windows.Controls.DockPanel]::SetDock($num, 'Right')
        $track = New-Object System.Windows.Controls.Grid
        $track.Height = 8
        $track.Background = Get-Brush $script:ThemeTokens['TRACK']
        foreach ($part in $d.Done, ([math]::Max($(if ($d.Total) { 0 } else { 1 }), $d.Total - $d.Done))) {
            $col = New-Object System.Windows.Controls.ColumnDefinition
            $col.Width = New-Object System.Windows.GridLength($part, [System.Windows.GridUnitType]::Star)
            $track.ColumnDefinitions.Add($col) > $null
        }
        $fill = New-Object System.Windows.Controls.Border
        $fill.Background = Get-Brush $script:ThemeTokens['ACCENT']
        $track.Children.Add($fill) > $null
        foreach ($x in $name, $num, $track) { $row.Children.Add($x) > $null }
        $box.Children.Add($row) > $null
    }
    if ($stats.Delayed.Count) {
        $h = New-Text 'נדחו שוב ושוב' 13 'TEXT' 'SemiBold'
        $h.Margin = New-Object System.Windows.Thickness(0, 16, 0, 2)
        $box.Children.Add($h) > $null
        foreach ($x in $stats.Delayed) { $box.Children.Add((New-Text "$($x.Title): $($x.Count) פעמים" 13 'TEXT2')) > $null }
    }
    [void](Show-MessageDialog $box 'סיכום שבועי' -OkText 'סגירה')
}

function On-Tick {
    if ($script:Exiting) { return }
    try {
        Show-DeferredToasts
        Backup-Tasks
        if ((Test-DarkTheme) -ne $script:IsDark) { Refresh-Theme }
        $now = Get-Date
        $today = Get-TodayStr
        $cut = $now.AddMinutes(-0.5)
        $expired = @()
        foreach ($k in @($script:Snoozed.Keys)) {
            if ($script:Snoozed[$k].Until -le $cut) {
                $expired += $k
            }
        }
        # Snoozes that crossed midnight no longer match "today's" schedule, so
        # they are shown directly, grouped by the day they belong to.
        $carried = @{}
        foreach ($id in $expired) {
            $day = $script:Snoozed[$id].Day
            $script:Snoozed.Remove($id)
            if ($day -eq $today) {
                if ($script:NotifiedIds.ContainsKey($today)) {
                    $script:NotifiedIds[$today] = @($script:NotifiedIds[$today] | Where-Object { $_ -ne $id })
                }
                continue
            }
            $t = Find-TaskById $id
            if ($null -eq $t -or -not $t.Notify -or $t.Completed.ContainsKey($day) -or ($t.Repeat -eq 'Once' -and (Test-TaskDone $t))) { continue }
            if (-not $carried.ContainsKey($day)) { $carried[$day] = @() }
            $carried[$day] = @($carried[$day]) + $t
        }
        if ($expired.Count -gt 0) { Save-Settings }
        foreach ($day in @($carried.Keys)) { Show-Notifications $carried[$day] $day }
        $due = @()
        foreach ($t in $script:Tasks) {
            if (-not (Test-TaskOnDate $t $now)) { continue }
            if (-not $t.Notify) { continue }
            if ($t.Completed.ContainsKey($today)) { continue }
            if ($script:Snoozed.ContainsKey($t.Id)) { continue }
            if ($script:NotifiedIds.ContainsKey($today) -and $script:NotifiedIds[$today] -contains $t.Id -and -not (Test-RemindAgain $t $now)) { continue }
            $ts = Get-TimeSpanSafe $t.Time
            if ($null -eq $ts) { continue }
            $target = (Get-Date).Date.Add($ts)
            if ($t.RemindBefore -gt 0) { $target = $target.AddMinutes(-$t.RemindBefore) }
            if ($now -ge $target) {
                $due += $t
            }
        }
        if ($due.Count -gt 0) {
            Show-Notifications $due
        }
        Show-EarlyReminders $now
        Show-MorningSummary $now
        if (($now - $script:TodoistLastSync).TotalMinutes -ge 15) { Start-TodoistSync }
        # Keep the "בעוד X דקות" counters fresh without losing the scroll position.
        if ($script:Window.IsVisible) { Refresh-List }
    } catch { Write-Log ('On-Tick: ' + $_.Exception.ToString()) }
}

# "10 minutes before" a task at 00:05 falls on the previous day.
function Show-EarlyReminders([datetime]$now) {
    $next = $now.Date.AddDays(1)
    $day = $next.ToString('yyyy-MM-dd')
    $due = @()
    foreach ($t in $script:Tasks) {
        if (-not $t.Notify -or $t.RemindBefore -le 0) { continue }
        if (-not (Test-TaskOnDate $t $next)) { continue }
        if ($t.Completed.ContainsKey($day) -or $script:Snoozed.ContainsKey($t.Id)) { continue }
        if ($script:NotifiedIds.ContainsKey($day) -and $script:NotifiedIds[$day] -contains $t.Id) { continue }
        $ts = Get-TimeSpanSafe $t.Time
        if ($null -eq $ts) { continue }
        if ($now -ge $next.Add($ts).AddMinutes(-$t.RemindBefore)) { $due += $t }
    }
    if ($due.Count -gt 0) { Show-Notifications $due $day }
}

function Set-Notified([string]$id, [string]$day) {
    if (@($script:NotifiedIds[$day]) -notcontains $id) { $script:NotifiedIds[$day] = @($script:NotifiedIds[$day] | Where-Object { $_ }) + $id }
}

# A new repeating task whose hour already passed today starts reminding from the next time.
function Skip-PastOccurrence($t) {
    $ts = Get-TimeSpanSafe $t.Time
    if ($t.Repeat -ne 'Once' -and $null -ne $ts -and (Get-Date) -ge (Get-Date).Date.Add($ts)) { Set-Notified $t.Id (Get-TodayStr); Save-Settings }
}

function Initialize-Notified {
    $today = Get-TodayStr
    $now = Get-Date
    $already = @()
    foreach ($t in $script:Tasks) {
        if (-not (Test-TaskOnDate $t $now)) { continue }
        if (-not $t.Notify) { continue }
        if ($t.Completed.ContainsKey($today)) { continue }
        # Still snoozed from before the restart: On-Tick brings it back, not the missed toast.
        if ($script:Snoozed.ContainsKey($t.Id) -and $script:Snoozed[$t.Id].Day -eq $today) { continue }
        $ts = Get-TimeSpanSafe $t.Time
        if ($null -eq $ts) { continue }
        $target = (Get-Date).Date.Add($ts)
        if ($t.RemindBefore -gt 0) { $target = $target.AddMinutes(-$t.RemindBefore) }
        # Only the early reminder has passed: On-Tick shows it, unless it was shown before the restart.
        if ($now -lt (Get-Date).Date.Add($ts)) { continue }
        if ($now -ge $target) { $already += $t.Id }
    }
    foreach ($id in $already) { Set-Notified $id $today }
    # Return the missed ids so the caller can surface a "missed tasks" toast.
    return @($already)
}

# Clears the "already notified today" and snooze memory for one task so its
# notification can fire again when a new schedule (time/date/reminder) arrives.
# Called when a task's schedule is edited after its original time has passed.
function Reset-TaskNotificationState([string]$id) {
    if (-not $id) { return }
    try {
        $today = Get-TodayStr
        if ($script:NotifiedIds.ContainsKey($today)) {
            $script:NotifiedIds[$today] = @($script:NotifiedIds[$today] | Where-Object { $_ -ne $id })
        }
        if ($script:Snoozed.ContainsKey($id)) { $script:Snoozed.Remove($id) }
        $next = (Get-Date).AddDays(1).ToString('yyyy-MM-dd')
        if ($script:NotifiedIds.ContainsKey($next)) {
            $script:NotifiedIds[$next] = @($script:NotifiedIds[$next] | Where-Object { $_ -ne $id })
        }
        Save-Settings
    } catch { Write-Log ('Reset-TaskNotificationState: ' + $_.Exception.Message) }
}

function Find-ListBoxItemAt($list, [System.Windows.Point]$pos) {
    try {
        $hit = [System.Windows.Media.VisualTreeHelper]::HitTest($list, $pos)
        if ($null -eq $hit) { return $null }
        $d = $hit.VisualHit
        while ($null -ne $d -and -not ($d -is [System.Windows.Controls.ListBoxItem])) {
            $d = [System.Windows.Media.VisualTreeHelper]::GetParent($d)
        }
        return $d
    } catch { return $null }
}

# Drag & drop to reorder tasks (the manual order is kept by Refresh-List)
function Move-TaskTo([int]$srcIdx, [int]$dstIdx) {
    $list = [System.Collections.ArrayList]@($script:Tasks)
    $item = $list[$srcIdx]
    $list.RemoveAt($srcIdx)
    if ($dstIdx -gt $srcIdx) { $dstIdx-- }
    $list.Insert($dstIdx, $item)
    $script:Tasks = @($list.ToArray())
}

function Enable-ListDragReorder {
    $script:TaskList.AllowDrop = $true
    $script:DragStartPoint = $null
    $script:TaskList.Add_PreviewMouseLeftButtonDown({
        $script:DragStartPoint = $_.GetPosition($script:TaskList)
    })
    $script:TaskList.Add_PreviewMouseMove({
        if ($_.LeftButton -eq 'Pressed' -and $null -ne $script:DragStartPoint) {
            $pos = $_.GetPosition($script:TaskList)
            $diff = $pos - $script:DragStartPoint
            if ([math]::Abs($diff.X) -gt 6 -or [math]::Abs($diff.Y) -gt 6) {
                $item = Find-ListBoxItemAt $script:TaskList $pos
                if ($null -ne $item -and $null -ne $item.DataContext -and $null -ne $item.DataContext.Id) {
                    $script:DragStartPoint = $null
                    [void][System.Windows.DragDrop]::DoDragDrop($script:TaskList, [string]$item.DataContext.Id, [System.Windows.DragDropEffects]::Move)
                }
            }
        }
    })
    $script:TaskList.Add_DragOver({
        $_.Effects = [System.Windows.DragDropEffects]::Move
        $_.Handled = $true
    })
    $script:TaskList.Add_Drop({
        try {
            $id = $_.Data.GetData([string])
            if ($null -eq $id) { return }
            $pos = $_.GetPosition($script:TaskList)
            $target = Find-ListBoxItemAt $script:TaskList $pos
            if ($null -eq $target -or $null -eq $target.DataContext -or $null -eq $target.DataContext.Id) { return }
            if ([string]$target.DataContext.Id -eq [string]$id) { return }
            $srcIdx = -1; $dstIdx = -1
            for ($i = 0; $i -lt $script:Tasks.Count; $i++) {
                if ($script:Tasks[$i].Id -eq [string]$id) { $srcIdx = $i }
                if ($script:Tasks[$i].Id -eq [string]$target.DataContext.Id) { $dstIdx = $i }
            }
            if ($srcIdx -lt 0 -or $dstIdx -lt 0 -or $srcIdx -eq $dstIdx) { return }
            Move-TaskTo $srcIdx $dstIdx
            Save-Tasks
            Refresh-List
        } catch { Write-Log ('List drop: ' + $_.Exception.Message) }
    })
}

# Toast shown once when the app starts after tasks were missed while it was closed.
function Show-MissedToast([string[]]$ids) {
    if ($script:MissedShown) { return }
    $script:MissedShown = $true
    if ($null -eq $ids -or $ids.Count -eq 0) { return }
    try {
        $tasks = @()
        foreach ($id in $ids) {
            $t = Find-TaskById $id
            if ($null -ne $t) { $tasks += $t }
        }
        if ($tasks.Count -eq 0) { return }
        $rows = @()
        foreach ($t in $tasks) { $rows += [pscustomobject]@{ Id = $t.Id; Title = $t.Title } }
        $data = [pscustomobject]@{
            Header = ($tasks.Count.ToString() + ' משימות שהוחמצו')
            Display = 'הגיע הזמן בזמן שהתוכנה הייתה סגורה'
            Rows = @($rows)
            Multi = $true
            TaskIds = @($tasks.Id)
            Day = Get-TodayStr
            DoneCount = 0
        }
        $win = Build-ToastWindow $data
        $win.Tag = $data
        Show-Toast $win
    } catch { Write-Log ('Show-MissedToast: ' + $_.Exception.Message) }
}

function Get-StyleFromXaml([string]$xaml) {
    $pc = New-Object System.Windows.Markup.ParserContext
    $pc.XmlnsDictionary.Add('', 'http://schemas.microsoft.com/winfx/2006/xaml/presentation')
    $pc.XmlnsDictionary.Add('x', 'http://schemas.microsoft.com/winfx/2006/xaml')
    return [System.Windows.Markup.XamlReader]::Parse($xaml, $pc)
}

function New-SharedStyles {
    $script:PrimaryBtnStyle = Get-StyleFromXaml (Resolve-ThemeXaml @'
<Style xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="Button">
  <Setter Property="Foreground" Value="#FFFFFF"/>
  <Setter Property="FontWeight" Value="SemiBold"/>
  <Setter Property="Cursor" Value="Hand"/>
  <Setter Property="BorderThickness" Value="0"/>
  <Setter Property="Padding" Value="14,7"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="Button">
        <Border x:Name="bd" Background="#4F46E5" CornerRadius="8" Padding="{TemplateBinding Padding}">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="#4338CA"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Background" Value="#3730A3"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter TargetName="bd" Property="Opacity" Value="0.5"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>
'@)
    $script:SecondaryBtnStyle = Get-StyleFromXaml (Resolve-ThemeXaml @'
<Style xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="Button">
  <Setter Property="Foreground" Value="@TEXT2@"/>
  <Setter Property="Cursor" Value="Hand"/>
  <Setter Property="BorderThickness" Value="1"/>
  <Setter Property="Padding" Value="14,7"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="Button">
        <Border x:Name="bd" Background="@CARD@" BorderBrush="@BORDER@" CornerRadius="8" Padding="{TemplateBinding Padding}">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER@"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER2@"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>
'@)
    $script:IconBtnStyle = Get-StyleFromXaml (Resolve-ThemeXaml @'
<Style xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="Button">
  <Setter Property="Foreground" Value="@MUT@"/>
  <Setter Property="Cursor" Value="Hand"/>
  <Setter Property="Background" Value="Transparent"/>
  <Setter Property="BorderThickness" Value="0"/>
  <Setter Property="Padding" Value="6,4"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="Button">
        <Border x:Name="bd" Background="#00000000" CornerRadius="6" Padding="{TemplateBinding Padding}">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER2@"/></Trigger>
          <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER@"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>
'@)
}

function Test-NewerVersion([string]$tag) {
    $tag = $tag -replace '^[vV]', ''
    $cur = @($script:AppVersion -split '\.')
    $new = @($tag -split '\.')
    for ($i = 0; $i -lt [Math]::Max($cur.Count, $new.Count); $i++) {
        $a = 0; $b = 0
        if ($i -lt $cur.Count) { [void][int]::TryParse(($cur[$i] -replace '\D', ''), [ref]$a) }
        if ($i -lt $new.Count) { [void][int]::TryParse(($new[$i] -replace '\D', ''), [ref]$b) }
        if ($b -gt $a) { return $true }
        if ($b -lt $a) { return $false }
    }
    return $false
}

function Start-UpdateCheck([switch]$Manual) {
    if ($Manual) { $script:UpdateManual = $true }
    if ($script:UpdateChecking) { return }
    $script:UpdateChecking = $true
    try {
        $script:UpdateJob = Start-Job -ScriptBlock {
            param($url)
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                $r = Invoke-RestMethod -Uri $url -Headers @{ 'User-Agent' = 'DailyTasks-UpdateChecker' } -TimeoutSec 12
                $asset = $r.assets | Where-Object { $_.name -eq 'DailyTasks-Setup.exe' } | Select-Object -First 1
                if ($null -eq $asset) { $asset = $r.assets | Where-Object { $_.name -match 'Setup.*\.exe$' } | Select-Object -First 1 }
                if ($null -eq $asset) { return $null }
                return @{
                    Tag  = [string]$r.tag_name
                    Down = [string]$asset.browser_download_url
                    Digest = [string]$asset.digest
                }
            } catch { return $null }
        } -ArgumentList $script:UpdateUrl
    } catch {
        $script:UpdateChecking = $false
        $script:UpdateManual = $false
        if ($Manual) { [void](Show-MessageDialog 'לא ניתן היה לבדוק עדכונים. בדקו את חיבור האינטרנט ונסו שוב.' 'בדיקת עדכונים') }
        return
    }
    if ($null -eq $script:UpdateTimer) {
        $script:UpdateTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:UpdateTimer.Interval = [TimeSpan]::FromSeconds(1)
        $script:UpdateTimer.Add_Tick({ Complete-UpdateCheck })
    }
    $script:UpdateTimer.Start()
}

function Complete-UpdateCheck {
    if ($null -eq $script:UpdateJob) { return }
    if ($script:UpdateJob.State -ne 'Completed' -and $script:UpdateJob.State -ne 'Failed') { return }
    # Wait for a visible window without an open dialog: the update dialog would replace
    # a pending question, and in a hidden window it would block Todoist updates.
    if (-not $script:Window.IsVisible -or $script:DlgOverlay.Visibility -eq 'Visible') { return }
    $job = $script:UpdateJob
    $script:UpdateJob = $null
    try { $script:UpdateTimer.Stop() } catch {}
    $script:UpdateChecking = $false
    $info = $null
    try { $info = @(Receive-Job -Job $job) | Select-Object -First 1 } catch { $info = $null }
    try { Remove-Job -Job $job -Force } catch {}
    $manual = $script:UpdateManual
    $script:UpdateManual = $false
    if ($null -eq $info -or [string]::IsNullOrWhiteSpace([string]$info.Tag)) {
        if ($manual) { [void](Show-MessageDialog 'לא ניתן היה לבדוק עדכונים. בדקו את חיבור האינטרנט ונסו שוב.' 'בדיקת עדכונים') }
        return
    }
    if (Test-NewerVersion ([string]$info.Tag)) {
        Show-UpdateDialog $info
    } elseif ($manual) {
        [void](Show-MessageDialog "הגרסה שלכם מעודכנת ($($script:AppVersion))." 'בדיקת עדכונים')
    }
}

function Close-UpdateDialog([string]$result) {
    $script:DlgResult = $result
    try { $script:DlgMsgContent.Visibility = 'Collapsed' } catch {}
    if (-not $script:DlgMsgWasOpen) { try { $script:DlgOverlay.Visibility = 'Collapsed' } catch {} }
    if ($null -ne $script:DlgFrame) { $script:DlgFrame.Continue = $false; $script:DlgFrame = $null }
}

function Show-UpdateDialog($info) {
    if ($null -eq $script:DlgMsgContent) { return }
    $script:DlgMsgWasOpen = ($script:DlgOverlay.Visibility -eq 'Visible')
    $script:DlgMsgContent.Children.Clear()
    $script:DlgResult = 'no'
    $script:DlgSaveAction = $null
    $script:UpdatePhase = 'idle'
    $script:DlgMsgContent.Visibility = 'Visible'

    $frame = New-Object System.Windows.Threading.DispatcherFrame
    # The edit dialog may be waiting underneath; its frame is put back afterwards.
    $prevFrame = $script:DlgFrame
    $script:DlgFrame = $frame

    $stack = New-Object System.Windows.Controls.StackPanel

    $head = New-Object System.Windows.Controls.TextBlock
    $head.Text = '🔄 עדכון זמין'
    $head.FontSize = 17
    $head.FontWeight = 'Bold'
    $head.Foreground = Get-Brush '#111827'
    $head.Margin = New-Object System.Windows.Thickness(0, 0, 0, 10)
    $stack.Children.Add($head) > $null

    $msg = New-Object System.Windows.Controls.TextBlock
    $msg.Text = "קיימת גרסה חדשה: $($info.Tag)`nהגרסה הנוכחית שלך: $($script:AppVersion)`n`nרוצים להוריד ולהתקין אותה עכשיו?"
    $msg.FontSize = 14
    $msg.Foreground = Get-Brush '#374151'
    $msg.TextWrapping = 'Wrap'
    $msg.MaxWidth = 430
    $stack.Children.Add($msg) > $null
    $script:UpdateMsg = $msg

    $bar = New-Object System.Windows.Controls.StackPanel
    $bar.Orientation = 'Horizontal'
    $bar.HorizontalAlignment = 'Right'
    $bar.Margin = New-Object System.Windows.Thickness(0, 18, 0, 0)

    $laterBtn = New-Object System.Windows.Controls.Button
    $laterBtn.Content = 'לא עכשיו'
    $laterBtn.Width = 100
    $laterBtn.Height = 36
    $laterBtn.FontSize = 13
    $laterBtn.Margin = New-Object System.Windows.Thickness(0, 0, 10, 0)
    $laterBtn.Style = $script:SecondaryBtnStyle
    $laterBtn.Add_Click({
        if ($script:UpdatePhase -ne 'downloading') { Close-UpdateDialog 'no' }
    })
    $bar.Children.Add($laterBtn) > $null

    $dlBtn = New-Object System.Windows.Controls.Button
    $dlBtn.Content = 'הורד והתקן'
    $dlBtn.Width = 130
    $dlBtn.Height = 36
    $dlBtn.FontSize = 13
    $dlBtn.Style = $script:PrimaryBtnStyle
    $dlBtn.Add_Click({
        if ($script:UpdatePhase -eq 'idle') {
            $script:UpdatePhase = 'downloading'
            $script:UpdateDlBtn.IsEnabled = $false
            $script:UpdateLaterBtn.IsEnabled = $false
            $script:UpdateMsg.Text = 'מורידים את הגרסה החדשה... זה עלול לקחת כמה רגעים.'
            $script:DownloadDigest = [string]$info.Digest
            Start-UpdateDownload ([string]$info.Down)
        } elseif ($script:UpdatePhase -eq 'ready') {
            Close-UpdateDialog 'install'
        }
    })
    $bar.Children.Add($dlBtn) > $null

    $script:UpdateDlBtn = $dlBtn
    $script:UpdateLaterBtn = $laterBtn

    $stack.Children.Add($bar) > $null
    $script:DlgMsgContent.Children.Add($stack) > $null

    $script:DlgOverlay.Visibility = 'Visible'
    [System.Windows.Threading.Dispatcher]::PushFrame($frame)
    $script:DlgFrame = $prevFrame
    if ($script:DlgResult -eq 'install') { Launch-Installer }
}

# The installer runs only if it is byte for byte the file GitHub published.
function Test-InstallerDigest([string]$path, [string]$digest) {
    if ($digest -notmatch '^sha256:([0-9a-fA-F]{64})$') { return $false }
    $expected = $Matches[1]
    try {
        $sha = [System.Security.Cryptography.SHA256]::Create()
        $fs = [System.IO.File]::OpenRead($path)
        try { $actual = [BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-', '') } finally { $fs.Dispose(); $sha.Dispose() }
        return $actual -eq $expected
    } catch { return $false }
}

function Start-UpdateDownload([string]$url) {
    if ([string]::IsNullOrWhiteSpace($url)) {
        $script:UpdatePhase = 'failed'
        if ($null -ne $script:UpdateMsg) { $script:UpdateMsg.Text = 'קישור ההורדה לא נמצא. הורידו ידנית מדף המהדורות באתר.' }
        if ($null -ne $script:UpdateDlBtn) { $script:UpdateDlBtn.IsEnabled = $false }
        if ($null -ne $script:UpdateLaterBtn) { $script:UpdateLaterBtn.Content = 'סגירה'; $script:UpdateLaterBtn.IsEnabled = $true }
        return
    }
    $target = Join-Path ([System.IO.Path]::GetTempPath()) 'DailyTasks-Setup.exe'
    $script:DownloadTarget = $target
    try {
        $script:DownloadJob = Start-Job -ScriptBlock {
            param($u, $t)
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                Invoke-WebRequest -Uri $u -OutFile $t -UseBasicParsing -UserAgent 'DailyTasks-Update' -TimeoutSec 300
                return (Test-Path -LiteralPath $t)
            } catch { return $false }
        } -ArgumentList $url, $target
    } catch {
        $script:UpdatePhase = 'failed'
        if ($null -ne $script:UpdateMsg) { $script:UpdateMsg.Text = 'ההורדה נכשלה. נסו שוב מאוחר יותר או הורידו ידנית מדף המהדורות.' }
        if ($null -ne $script:UpdateDlBtn) { $script:UpdateDlBtn.IsEnabled = $false }
        if ($null -ne $script:UpdateLaterBtn) { $script:UpdateLaterBtn.Content = 'סגירה'; $script:UpdateLaterBtn.IsEnabled = $true }
        return
    }
    if ($null -eq $script:DownloadTimer) {
        $script:DownloadTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:DownloadTimer.Interval = [TimeSpan]::FromSeconds(1)
        $script:DownloadTimer.Add_Tick({ Complete-UpdateDownload })
    }
    $script:DownloadTimer.Start()
}

function Complete-UpdateDownload {
    if ($null -eq $script:DownloadJob) { return }
    if ($script:DownloadJob.State -ne 'Completed' -and $script:DownloadJob.State -ne 'Failed') { return }
    $job = $script:DownloadJob
    $script:DownloadJob = $null
    try { $script:DownloadTimer.Stop() } catch {}
    $ok = $false
    try { $ok = [bool](Receive-Job -Job $job) } catch { $ok = $false }
    try { Remove-Job -Job $job -Force } catch {}
    $verified = $ok -and (Test-InstallerDigest $script:DownloadTarget $script:DownloadDigest)
    if ($ok -and -not $verified) { Write-Log 'Update: the downloaded installer does not match the published checksum' }
    if ($verified) {
        $script:UpdatePhase = 'ready'
        if ($null -ne $script:UpdateMsg) { $script:UpdateMsg.Text = 'ההורדה הושלמה! לחצו "התקן עכשיו" כדי להתקין את הגרסה החדשה.' }
        if ($null -ne $script:UpdateDlBtn) { $script:UpdateDlBtn.Content = 'התקן עכשיו'; $script:UpdateDlBtn.IsEnabled = $true }
        if ($null -ne $script:UpdateLaterBtn) { $script:UpdateLaterBtn.IsEnabled = $true }
    } else {
        $script:UpdatePhase = 'failed'
        if ($null -ne $script:UpdateMsg) { $script:UpdateMsg.Text = if ($ok) { 'הקובץ שהורד לא עבר אימות, ולכן לא יותקן. נסו שוב מאוחר יותר.' } else { 'ההורדה נכשלה. נסו שוב מאוחר יותר, או הורידו ידנית מדף המהדורות באתר.' } }
        if ($null -ne $script:UpdateDlBtn) { $script:UpdateDlBtn.IsEnabled = $false }
        if ($null -ne $script:UpdateLaterBtn) { $script:UpdateLaterBtn.Content = 'סגירה'; $script:UpdateLaterBtn.IsEnabled = $true }
    }
}

function Launch-Installer {
    $exe = $script:DownloadTarget
    if (-not (Test-InstallerDigest $exe $script:DownloadDigest)) {
        Write-Log 'Update: the installer changed after it was verified'
        [void](Show-MessageDialog 'קובץ ההתקנה לא עבר אימות, ולכן לא הופעל.' 'עדכון')
        return
    }
    try { Start-Process -FilePath $exe } catch {}
    # Script-scoped on purpose: a local captured by the tick delegate is $null by the
    # time it fires, which left the app running instead of quitting for the installer.
    $script:InstallExitTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:InstallExitTimer.Interval = [TimeSpan]::FromSeconds(2)
    $script:InstallExitTimer.Add_Tick({
        try { $script:InstallExitTimer.Stop() } catch {}
        Exit-App
    })
    $script:InstallExitTimer.Start()
}

# $message: text, or an element to show in its place.
function Show-MessageDialog($message, [string]$title, [switch]$Confirm, [string]$OkText = 'אישור') {
    if ($null -eq $script:DlgMsgContent) { return 'no' }
    $script:DlgMsgWasOpen = ($script:DlgOverlay.Visibility -eq 'Visible')
    $script:DlgMsgContent.Children.Clear()
    $script:DlgResult = 'no'
    $script:DlgMsgContent.Visibility = 'Visible'

    $head = New-Object System.Windows.Controls.TextBlock
    $head.Text = $title
    $head.FontSize = 17
    $head.FontWeight = 'Bold'
    $head.Foreground = Get-Brush '#111827'
    $head.Margin = New-Object System.Windows.Thickness(0, 0, 0, 10)
    $script:DlgMsgContent.Children.Add($head) > $null

    if ($message -is [System.Windows.UIElement]) { $msg = $message }
    else {
        $msg = New-Object System.Windows.Controls.TextBlock
        $msg.Text = [string]$message
        $msg.FontSize = 14
        $msg.Foreground = Get-Brush '#374151'
        $msg.TextWrapping = 'Wrap'
        $msg.MaxWidth = 430
    }
    $script:DlgMsgContent.Children.Add($msg) > $null

    $bar = New-Object System.Windows.Controls.StackPanel
    $bar.Orientation = 'Horizontal'
    $bar.HorizontalAlignment = 'Right'
    $bar.Margin = New-Object System.Windows.Thickness(0, 18, 0, 0)

    $frame = New-Object System.Windows.Threading.DispatcherFrame
    # The edit dialog may be waiting underneath; its frame is put back afterwards.
    $prevFrame = $script:DlgFrame
    $script:DlgFrame = $frame

    if ($Confirm) {
        $cancelBtn = New-Object System.Windows.Controls.Button
        $cancelBtn.Content = 'ביטול'
        $cancelBtn.Width = 92
        $cancelBtn.Height = 36
        $cancelBtn.FontSize = 13
        $cancelBtn.Margin = New-Object System.Windows.Thickness(0, 0, 10, 0)
        $cancelBtn.Style = $script:SecondaryBtnStyle
        $cancelBtn.Add_Click({
            $script:DlgResult = 'no'
            $script:DlgMsgContent.Visibility = 'Collapsed'
            if (-not $script:DlgMsgWasOpen) { $script:DlgOverlay.Visibility = 'Collapsed' }
            $frame.Continue = $false
        })
        $bar.Children.Add($cancelBtn) > $null

        $okBtn = New-Object System.Windows.Controls.Button
        $okBtn.Content = $OkText
        $okBtn.Width = 92
        $okBtn.Height = 36
        $okBtn.FontSize = 13
        $okBtn.Style = $script:PrimaryBtnStyle
        $okBtn.Add_Click({
            $script:DlgResult = 'yes'
            $script:DlgMsgContent.Visibility = 'Collapsed'
            if (-not $script:DlgMsgWasOpen) { $script:DlgOverlay.Visibility = 'Collapsed' }
            $frame.Continue = $false
        })
        $bar.Children.Add($okBtn) > $null
    } else {
        $okBtn = New-Object System.Windows.Controls.Button
        $okBtn.Content = $OkText
        $okBtn.Width = 92
        $okBtn.Height = 36
        $okBtn.FontSize = 13
        $okBtn.Style = $script:PrimaryBtnStyle
        $okBtn.Add_Click({
            $script:DlgResult = 'ok'
            $script:DlgMsgContent.Visibility = 'Collapsed'
            if (-not $script:DlgMsgWasOpen) { $script:DlgOverlay.Visibility = 'Collapsed' }
            $frame.Continue = $false
        })
        $bar.Children.Add($okBtn) > $null
    }

    $script:DlgMsgContent.Children.Add($bar) > $null

    $script:DlgOverlay.Visibility = 'Visible'
    [System.Windows.Threading.Dispatcher]::PushFrame($frame)
    $script:DlgFrame = $prevFrame
    return $script:DlgResult
}

function Close-DialogOverlay {
    try { if ($null -ne $script:DlgOverlay) { $script:DlgOverlay.Visibility = 'Collapsed' } } catch {}
    try { if ($null -ne $script:DlgContent) { $script:DlgContent.Children.Clear() } } catch {}
    $script:DlgSaveAction = $null
    $script:DlgResult = $null
    if ($null -ne $script:DlgFrame) { $script:DlgFrame.Continue = $false; $script:DlgFrame = $null }
}

# ---------------------------------------------------------------------------
# Integrations: calendar files (ICS) and Todoist
# ---------------------------------------------------------------------------

function New-ImportedTask([string]$externalId, [string]$title, [string]$desc, [string]$time, [string]$repeat, $days, [string]$date, [bool]$notify, [int]$remind) {
    [pscustomobject]@{
        Id = [Guid]::NewGuid().ToString(); Title = $title; Description = $desc; Time = $time
        Repeat = $repeat; Days = @($days); Date = $date; Every = 0; Completed = @{}
        Notify = $notify; Sound = $true; RemindBefore = $remind; ExternalId = $externalId
    }
}

function ConvertFrom-IcsText([string]$s) {
    return [regex]::Replace($s, '\\(.)', { param($m) if ($m.Groups[1].Value -ieq 'n') { "`n" } else { $m.Groups[1].Value } })
}

function ConvertTo-IcsText([string]$s) {
    if ($null -eq $s) { return '' }
    return $s.Replace('\', '\\').Replace(';', '\;').Replace(',', '\,').Replace("`r`n", '\n').Replace("`n", '\n')
}

# Returns @{ When = local DateTime; HasTime = bool } or $null.
function ConvertFrom-IcsDate([string]$value, [string]$tzid) {
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $d = [datetime]::MinValue
    if ([datetime]::TryParseExact($value, 'yyyyMMdd', $inv, 'None', [ref]$d)) { return @{ When = $d; HasTime = $false } }
    $utc = $value.EndsWith('Z')
    if (-not [datetime]::TryParseExact($value.TrimEnd('Z'), 'yyyyMMddTHHmmss', $inv, 'None', [ref]$d)) { return $null }
    if ($utc) {
        $d = [datetime]::SpecifyKind($d, 'Utc').ToLocalTime()
    } elseif ($tzid) {
        if ($tzid -eq 'Asia/Jerusalem') { $tzid = 'Israel Standard Time' }
        # Unknown zone names (.NET Framework has no IANA table) are read as local time.
        try { $d = [TimeZoneInfo]::ConvertTime($d, [TimeZoneInfo]::FindSystemTimeZoneById($tzid), [TimeZoneInfo]::Local) } catch {}
    }
    return @{ When = $d; HasTime = $true }
}

# Adds the events / to-dos of a calendar file. Returns @{ Added; Skipped }.
function Import-IcsText([string]$text) {
    $added = 0; $skipped = 0
    $lines = ($text -replace "`r`n", "`n" -replace "`n[ `t]", '') -split "`n"
    $item = $null; $nested = 0; $trigger = 0
    $codes = @{ SU = 0; MO = 1; TU = 2; WE = 3; TH = 4; FR = 5; SA = 6 }
    foreach ($line in $lines) {
        if ($null -eq $item) {
            if ($line -eq 'BEGIN:VEVENT' -or $line -eq 'BEGIN:VTODO') { $item = @{}; $nested = 0; $trigger = 0 }
            continue
        }
        if ($line.StartsWith('BEGIN:')) { $nested++; continue }
        if ($nested -gt 0) {
            if ($line.StartsWith('END:')) { $nested-- }
            elseif ($line -match '^TRIGGER[^:]*:-P(?:T(\d+)M|T(\d+)H|(\d+)D)$') { $trigger = [int]$Matches[1] + 60 * [int]$Matches[2] + 1440 * [int]$Matches[3] }
            continue
        }
        if ($line -ne 'END:VEVENT' -and $line -ne 'END:VTODO') {
            if ($line -match '^([A-Za-z-]+)((?:;[^:;=]+=(?:"[^"]*"|[^:;]*))*):(.*)$') {
                $name = $Matches[1].ToUpper(); $params = $Matches[2]; $value = $Matches[3]
                $item[$name] = $value
                if ($params -match 'TZID="?([^";]+)') { $item["$name.TZID"] = $Matches[1] }
            }
            continue
        }

        $v = $item; $item = $null
        $title = (ConvertFrom-IcsText ([string]$v['SUMMARY'])).Trim()
        $startKey = if ($v['DTSTART']) { 'DTSTART' } else { 'DUE' }
        $when = ConvertFrom-IcsDate ([string]$v[$startKey]) ([string]$v["$startKey.TZID"])
        if (-not $title -or $null -eq $when -or $v['RECURRENCE-ID'] -or @('CANCELLED', 'COMPLETED') -contains $v['STATUS']) { $skipped++; continue }

        $repeat = 'Once'; $days = @(); $every = 0
        if ($v['RRULE']) {
            $r = @{}
            foreach ($part in ([string]$v['RRULE']) -split ';') { $kv = $part -split '=', 2; $r[$kv[0]] = $kv[1] }
            $dayOfMonth = $when.When.Day
            $extra = @($r.Keys | Where-Object { @('FREQ', 'INTERVAL', 'BYDAY', 'WKST') -notcontains $_ })
            $simple = ($extra.Count -eq 0) -and (-not $r['INTERVAL'] -or $r['INTERVAL'] -eq '1')
            $byDay = @()
            if ($r['BYDAY']) {
                foreach ($c in $r['BYDAY'] -split ',') { if ($codes.ContainsKey($c)) { $byDay += $codes[$c] } else { $simple = $false } }
            }
            # Anything the app cannot express exactly is skipped, never approximated.
            $lastDays = (28..31 | Where-Object { $_ -le $dayOfMonth }) -join ','
            $ownDay = (-not $r['BYSETPOS'] -and $dayOfMonth -le 28 -and (-not $r['BYMONTHDAY'] -or $r['BYMONTHDAY'] -eq "$dayOfMonth")) -or
                      ($dayOfMonth -gt 28 -and $r['BYSETPOS'] -eq '-1' -and $r['BYMONTHDAY'] -eq $lastDays) -or
                      ($r['FREQ'] -eq 'YEARLY' -and $when.When.ToString('MMdd') -ne '0229' -and -not $r['BYSETPOS'] -and (-not $r['BYMONTHDAY'] -or $r['BYMONTHDAY'] -eq "$dayOfMonth"))
            $ownMonth = -not $r['BYMONTH'] -or ($r['FREQ'] -eq 'YEARLY' -and $r['BYMONTH'] -eq "$($when.When.Month)")
            $dateRule = @($extra | Where-Object { @('BYMONTHDAY', 'BYMONTH', 'BYSETPOS') -notcontains $_ }).Count -eq 0 -and -not $r['BYDAY'] -and (-not $r['INTERVAL'] -or $r['INTERVAL'] -eq '1')
            if ($dateRule -and $ownDay -and $ownMonth -and $r['FREQ'] -eq 'MONTHLY') { $repeat = 'Monthly' }
            elseif ($dateRule -and $ownDay -and $ownMonth -and $r['FREQ'] -eq 'YEARLY') { $repeat = 'Yearly' }
            elseif ($r['FREQ'] -eq 'DAILY' -and $extra.Count -eq 0 -and -not $r['BYDAY'] -and $r['INTERVAL'] -match '^([2-9]|[1-9]\d{1,2})$') { $repeat = 'Interval'; $every = [int]$r['INTERVAL'] }
            elseif (-not $simple -or @('DAILY', 'WEEKLY') -notcontains $r['FREQ']) { $skipped++; continue }
            elseif ($r['FREQ'] -eq 'DAILY' -and $byDay.Count -eq 0) { $repeat = 'Daily' }
            else {
                $repeat = 'Weekly'
                $days = if ($byDay.Count) { $byDay } else { @([int]$when.When.DayOfWeek) }
            }
        } elseif ($when.When.Date -lt (Get-Date).Date) { $skipped++; continue }

        $uid = [string]$v['UID']
        if (-not $uid) { $uid = "$title|$($v[$startKey])" }
        $rule = [regex]::Match([string]$v['X-DAILYTASKS-HEBREW'], '^(HebrewMonthly|HebrewYearly)/(\d{4}-\d{2}-\d{2})/([123])/(last|next)$')
        if ($rule.Success) {
            $repeat = $rule.Groups[1].Value
            $uid = $uid -replace '-\d{8}$', ''
            # The other days of a task that was just added.
            if (@($script:Tasks | Where-Object { $_.ExternalId -eq "ics:$uid" }).Count -gt 0) { continue }
        }
        $known = @($script:Tasks | Where-Object { $_.ExternalId -eq "ics:$uid" -or "dailytasks-$($_.Id)" -eq $uid })
        if ($known.Count -gt 0) { $skipped++; continue }

        $time = if ($when.HasTime) { $when.When.ToString('HH:mm') } else { '09:00' }
        $remind = if (@(5, 10, 30, 60, 1440) -contains $trigger) { $trigger } else { 0 }
        $desc = (ConvertFrom-IcsText ([string]$v['DESCRIPTION'])).Trim()
        $task = New-ImportedTask "ics:$uid" $title $desc $time $repeat $days $when.When.ToString('yyyy-MM-dd') $when.HasTime $remind
        $task.Every = $every
        Add-MissingFields $task
        if ($rule.Success) { $task.Date = $rule.Groups[2].Value; $task.HebrewAdar = [int]$rule.Groups[3].Value; $task.HebrewShort = $rule.Groups[4].Value }
        $task.Category = (ConvertFrom-IcsText (([string]$v['CATEGORIES'] -split '(?<!\\),')[0])).Trim()
        $script:Tasks = @($script:Tasks) + $task
        $added++
    }
    return @{ Added = $added; Skipped = $skipped }
}

# Lines longer than 75 bytes are folded, never in the middle of a character.
function Format-IcsLine([string]$line) {
    $out = New-Object System.Text.StringBuilder
    $bytes = 0
    $e = [Globalization.StringInfo]::GetTextElementEnumerator($line)
    while ($e.MoveNext()) {
        $ch = $e.GetTextElement()
        $n = [Text.Encoding]::UTF8.GetByteCount($ch)
        if ($bytes + $n -gt 74) { [void]$out.Append("`r`n "); $bytes = 1 }
        [void]$out.Append($ch); $bytes += $n
    }
    return $out.ToString()
}

# Ten years of a yearly task, two of a monthly one. X-DAILYTASKS-HEBREW lets this app
# read them back as the one repeating task they came from.
function Get-HebrewIcs($t, [TimeSpan]$ts, [string]$stamp) {
    foreach ($day in @(Get-HebrewDays $t (Get-Date).Date $(if ($t.Repeat -eq 'HebrewYearly') { 10 } else { 24 }))) {
        $key = $day.ToString('yyyy-MM-dd')
        if (@($t.Skipped) -contains $key) { continue }
        'BEGIN:VEVENT'
        "UID:dailytasks-$($t.Id)-$($key -replace '-', '')"
        "DTSTAMP:$stamp"
        'DTSTART:' + $day.Add($ts).ToString("yyyyMMdd'T'HHmmss")
        'DURATION:PT15M'
        'SUMMARY:' + (ConvertTo-IcsText $t.Title)
        if ($t.Description) { 'DESCRIPTION:' + (ConvertTo-IcsText $t.Description) }
        if ($t.Category) { 'CATEGORIES:' + (ConvertTo-IcsText $t.Category) }
        "X-DAILYTASKS-HEBREW:$($t.Repeat)/$($t.Date)/$($t.HebrewAdar)/$($t.HebrewShort)"
        if ($t.Notify) { 'BEGIN:VALARM'; 'ACTION:DISPLAY'; 'DESCRIPTION:' + (ConvertTo-IcsText $t.Title); "TRIGGER:-PT$([int]$t.RemindBefore)M"; 'END:VALARM' }
        'END:VEVENT'
    }
}

function Export-IcsText {
    $codes = 'SU', 'MO', 'TU', 'WE', 'TH', 'FR', 'SA'
    $stamp = [datetime]::UtcNow.ToString('yyyyMMddTHHmmssZ')
    $lines = @('BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Lev-Good//DailyTasks//HE')
    foreach ($t in $script:Tasks) {
        $ts = Get-TimeSpanSafe $t.Time
        if ($null -eq $ts -or $t.Repeat -eq 'Someday') { continue }
        $day = (Get-Date).Date
        if (@('Once', 'Monthly', 'Yearly', 'Interval') -contains $t.Repeat) {
            if ($t.Repeat -eq 'Once' -and (Test-TaskDone $t)) { continue }
            $day = Get-TaskDate $t
            if ($null -eq $day) { continue }
        } elseif ($t.Repeat -like 'Hebrew*') {
            $lines += Get-HebrewIcs $t $ts $stamp
            continue
        } elseif ($t.Repeat -eq 'Weekly') {
            if (@($t.Days).Count -eq 0) { continue }
            while (@($t.Days) -notcontains [int]$day.DayOfWeek) { $day = $day.AddDays(1) }
        }
        $lines += 'BEGIN:VEVENT'
        $lines += "UID:dailytasks-$($t.Id)"
        $lines += "DTSTAMP:$stamp"
        $lines += 'DTSTART:' + $day.Add($ts).ToString("yyyyMMdd'T'HHmmss")
        $lines += 'DURATION:PT15M'
        $lines += 'SUMMARY:' + (ConvertTo-IcsText $t.Title)
        if ($t.Description) { $lines += 'DESCRIPTION:' + (ConvertTo-IcsText $t.Description) }
        if ($t.Repeat -eq 'Daily') { $lines += 'RRULE:FREQ=DAILY' }
        if ($t.Repeat -eq 'Interval') { $lines += "RRULE:FREQ=DAILY;INTERVAL=$($t.Every)" }
        # Calendars skip months without a 31st; "the last of 28-31" matches what the app does.
        $last = ';BYMONTHDAY=' + ((28..31 | Where-Object { $_ -le $day.Day }) -join ',') + ';BYSETPOS=-1'
        if ($t.Repeat -eq 'Monthly') { $lines += 'RRULE:FREQ=MONTHLY' + $(if ($day.Day -gt 28) { $last }) }
        if ($t.Repeat -eq 'Yearly') { $lines += 'RRULE:FREQ=YEARLY' + $(if ($day.ToString('MMdd') -eq '0229') { ';BYMONTH=2' + $last }) }
        if ($t.Repeat -eq 'Weekly') { $lines += 'RRULE:FREQ=WEEKLY;BYDAY=' + ((@($t.Days) | ForEach-Object { $codes[$_] }) -join ',') }
        foreach ($skip in @($t.Skipped | Where-Object { $_ })) { $lines += 'EXDATE:' + ([string]$skip -replace '-', '') + $ts.ToString("'T'hhmmss") }
        if ($t.Category) { $lines += 'CATEGORIES:' + (ConvertTo-IcsText $t.Category) }
        if ($t.Notify) {
            $lines += 'BEGIN:VALARM', 'ACTION:DISPLAY', ('DESCRIPTION:' + (ConvertTo-IcsText $t.Title)), "TRIGGER:-PT$([int]$t.RemindBefore)M", 'END:VALARM'
        }
        $lines += 'END:VEVENT'
    }
    $lines += 'END:VCALENDAR'
    return (@($lines | ForEach-Object { Format-IcsLine $_ }) -join "`r`n") + "`r`n"
}

# The token is encrypted with DPAPI: only this Windows user can read it back.
function Protect-Token([string]$plain) {
    return ConvertFrom-SecureString (ConvertTo-SecureString $plain -AsPlainText -Force)
}
function Unprotect-Token([string]$enc) {
    try {
        $sec = ConvertTo-SecureString $enc
        return (New-Object System.Management.Automation.PSCredential('t', $sec)).GetNetworkCredential().Password
    } catch { return '' }
}

# Records a local check / uncheck so that it reaches Todoist even if we are offline now.
function Add-TodoistChange($t, [bool]$done) {
    if ([string]$t.ExternalId -notlike 'todoist:*') { return }
    $id = ([string]$t.ExternalId).Substring(8)
    $wasPending = $script:TodoistPendingClose -contains $id
    $script:TodoistPendingClose = @($script:TodoistPendingClose | Where-Object { $_ -ne $id })
    $script:TodoistPendingReopen = @($script:TodoistPendingReopen | Where-Object { $_ -ne $id })
    if ($done) { $script:TodoistPendingClose += $id }
    elseif (-not $wasPending -and -not $t.IsRecurring) { $script:TodoistPendingReopen += $id }
    Save-Settings
    Start-TodoistSync
}

# Applies the list of active Todoist tasks to the local list.
function Merge-TodoistTasks($remote) {
    $today = Get-TodayStr
    $seen = @{}
    $pending = @($script:TodoistPendingClose) + @($script:TodoistPendingReopen)
    foreach ($r in @($remote)) {
        if ($null -eq $r -or $null -eq $r.due) { continue }
        $id = [string]$r.id
        $seen[$id] = $true
        if ($pending -contains $id -or $script:TodoistHidden -contains $id) { continue }
        $raw = if ($r.due.datetime) { [string]$r.due.datetime } else { [string]$r.due.date }
        $when = [datetime]::MinValue
        if (-not [datetime]::TryParse($raw, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$when)) { continue }
        if ($when.Kind -eq 'Utc') { $when = $when.ToLocalTime() }
        $hasTime = $raw.Length -gt 10
        $date = $when.ToString('yyyy-MM-dd')

        $t = @($script:Tasks | Where-Object { $_.ExternalId -eq "todoist:$id" }) | Select-Object -First 1
        if ($null -eq $t) {
            $time = if ($hasTime) { $when.ToString('HH:mm') } else { '09:00' }
            $t = New-ImportedTask "todoist:$id" ([string]$r.content) ([string]$r.description) $time 'Once' @() $date $hasTime 0
            $script:Tasks = @($script:Tasks) + $t
        } else {
            $moved = $t.Date -ne $date -or ($hasTime -and $t.Time -ne $when.ToString('HH:mm'))
            $t.Title = [string]$r.content
            $t.Description = [string]$r.description
            $t.Date = $date
            if ($hasTime) { $t.Time = $when.ToString('HH:mm') }
            # Still open in Todoist, with nothing of ours waiting to be sent: it was reopened there.
            if ($t.Repeat -eq 'Once') { if (Test-TaskDone $t) { $t.Completed = @{} } }
            elseif ($t.Completed.ContainsKey($today) -and $date -le $today) { $t.Completed.Remove($today) }
            if ($moved) { Reset-TaskNotificationState $t.Id }
        }
        $t | Add-Member -NotePropertyName IsRecurring -NotePropertyValue ([bool]$r.due.is_recurring) -Force
    }
    # Gone from Todoist (completed or deleted there). Ticked-today items stay for today's count.
    $script:Tasks = @($script:Tasks | Where-Object {
        if ([string]$_.ExternalId -notlike 'todoist:*') { return $true }
        $id = ([string]$_.ExternalId).Substring(8)
        return $seen.ContainsKey($id) -or $pending -contains $id -or @($_.Completed.Keys | Where-Object { [string]::CompareOrdinal([string]$_, $today) -ge 0 }).Count -gt 0
    })
}

# Runs in a background job: sends the pending checks, then downloads the active tasks.
$script:TodoistJobBody = {
    param($base, $token, $close, $reopen)
    $ErrorActionPreference = 'Stop'
    $result = @{ Ok = $false; Closed = @(); Reopened = @(); Json = '[]'; Error = ''; Status = 0 }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $headers = @{ Authorization = "Bearer $token" }
        foreach ($pair in @(@($close, 'close', 'Closed'), @($reopen, 'reopen', 'Reopened'))) {
            foreach ($id in @($pair[0])) {
                if (-not $id) { continue }
                try {
                    $null = Invoke-WebRequest -UseBasicParsing -Method Post -Uri "$base/tasks/$([Uri]::EscapeDataString($id))/$($pair[1])" -Headers $headers -TimeoutSec 20
                    $result[$pair[2]] += $id
                } catch {
                    # A task that no longer exists has nothing left to update.
                    if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 404) { $result[$pair[2]] += $id } else { throw }
                }
            }
        }
        $all = New-Object System.Collections.ArrayList
        $cursor = $null
        do {
            $url = "$base/tasks?limit=200"
            if ($cursor) { $url += '&cursor=' + [Uri]::EscapeDataString($cursor) }
            $resp = Invoke-WebRequest -UseBasicParsing -Uri $url -Headers $headers -TimeoutSec 20
            # PowerShell 5.1 guesses the wrong charset for Hebrew, so decode the bytes ourselves.
            $page = [Text.Encoding]::UTF8.GetString($resp.RawContentStream.ToArray()) | ConvertFrom-Json
            foreach ($item in @($page.results)) { [void]$all.Add($item) }
            $cursor = $page.next_cursor
        } while ($cursor)
        $result.Json = ConvertTo-Json -InputObject @($all) -Depth 6
        $result.Ok = $true
    } catch {
        $result.Error = $_.Exception.Message
        if ($_.Exception.Response) { $result.Status = [int]$_.Exception.Response.StatusCode }
    }
    return $result
}

function Start-TodoistSync([switch]$Manual) {
    if (-not $script:TodoistToken) { return }
    if ($Manual) { $script:TodoistManual = $true }
    if ($null -ne $script:TodoistJob) { return }
    $token = Unprotect-Token $script:TodoistToken
    if (-not $token) { Write-Log 'Todoist: the saved token cannot be read'; return }
    $script:TodoistLastSync = Get-Date
    try {
        $script:TodoistJob = Start-Job -ScriptBlock $script:TodoistJobBody -ArgumentList $script:TodoistBase, $token, $script:TodoistPendingClose, $script:TodoistPendingReopen
    } catch { Write-Log ('Todoist: ' + $_.Exception.Message); return }
    if ($null -eq $script:TodoistTimer) {
        $script:TodoistTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:TodoistTimer.Interval = [TimeSpan]::FromSeconds(1)
        $script:TodoistTimer.Add_Tick({ Complete-TodoistSync })
    }
    $script:TodoistTimer.Start()
}

function Complete-TodoistSync {
    if ($null -eq $script:TodoistJob) { return }
    if ($script:TodoistJob.State -ne 'Completed' -and $script:TodoistJob.State -ne 'Failed') { return }
    # Never change the list under an open edit dialog.
    if ($null -ne $script:DlgOverlay -and $script:DlgOverlay.Visibility -eq 'Visible') { return }
    $job = $script:TodoistJob
    $script:TodoistJob = $null
    $script:TodoistTimer.Stop()
    $res = $null
    try { $res = @(Receive-Job -Job $job) | Select-Object -Last 1 } catch {}
    try { Remove-Job -Job $job -Force } catch {}
    $manual = $script:TodoistManual
    $script:TodoistManual = $false
    if (-not $script:TodoistToken) { return }
    $message = 'הסנכרון עם Todoist הושלם.'
    if ($null -ne $res) {
        $script:TodoistPendingClose = @($script:TodoistPendingClose | Where-Object { @($res.Closed) -notcontains $_ })
        $script:TodoistPendingReopen = @($script:TodoistPendingReopen | Where-Object { @($res.Reopened) -notcontains $_ })
    }
    if ($null -ne $res -and $res.Ok) {
        try {
            Merge-TodoistTasks (ConvertFrom-Json $res.Json)
            Save-Tasks
            Refresh-List
        } catch { Write-Log ('Todoist merge: ' + $_.Exception.ToString()); $message = 'הסנכרון נכשל. הפרטים בקובץ error.log.' }
    } else {
        Write-Log ('Todoist: ' + $res.Error)
        $message = if ($res.Status -eq 401 -or $res.Status -eq 403) { 'Todoist דחה את המפתח. בדקו אותו והתחברו מחדש.' }
                   else { 'לא ניתן להתחבר ל-Todoist. בדקו את חיבור האינטרנט ואת הסינון.' }
    }
    Save-Settings
    if ($manual) { [void](Show-MessageDialog $message 'Todoist') }
}

function Connect-Todoist {
    $xaml = Resolve-ThemeXaml @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="חיבור ל-Todoist" Width="360" SizeToContent="Height" ResizeMode="NoResize" WindowStartupLocation="CenterScreen"
        FlowDirection="RightToLeft" Background="@CARD@" Topmost="True">
  <StackPanel Margin="18">
    <TextBlock TextWrapping="Wrap" Foreground="@TEXT@" Text="הדביקו את מפתח ה-API האישי שלכם. ב-Todoist: הגדרות, אינטגרציות, מפתחים."/>
    <PasswordBox x:Name="Token" Margin="0,12,0,0" Padding="6" FlowDirection="LeftToRight" Background="@INPUT@" Foreground="@TEXT@" BorderBrush="@BORDER@"/>
    <StackPanel Orientation="Horizontal" Margin="0,14,0,0">
      <Button x:Name="Ok" Content="חיבור" Padding="18,6" IsDefault="True"/>
      <Button Content="ביטול" Padding="18,6" Margin="8,0,0,0" IsCancel="True"/>
    </StackPanel>
  </StackPanel>
</Window>
'@
    $w = [System.Windows.Markup.XamlReader]::Parse($xaml)
    $script:TodoistDialog = $w
    $w.FindName('Ok').Add_Click({ $script:TodoistDialog.DialogResult = $true })
    if ($w.ShowDialog()) {
        $token = $w.FindName('Token').Password.Trim()
        if ($token) {
            $script:TodoistToken = Protect-Token $token
            $script:TodoistPendingClose = @(); $script:TodoistPendingReopen = @()
            Save-Settings
            Update-TodoistButtons
            Start-TodoistSync -Manual
        }
    }
}

function Disconnect-Todoist {
    $script:TodoistToken = ''
    $script:TodoistPendingClose = @(); $script:TodoistPendingReopen = @(); $script:TodoistHidden = @()
    # The tasks stay, as ordinary local tasks.
    foreach ($t in $script:Tasks) { if ([string]$t.ExternalId -like 'todoist:*') { $t.ExternalId = '' } }
    Save-Tasks
    Save-Settings
    Update-TodoistButtons
}

function Update-TodoistButtons {
    if ($null -eq $script:TodoistBtn) { return }
    $on = [bool]$script:TodoistToken
    $script:TodoistBtn.Content = if ($on) { 'סנכרון Todoist' } else { 'חיבור ל-Todoist' }
    $script:TodoistOffBtn.Visibility = if ($on) { 'Visible' } else { 'Collapsed' }
}

function Initialize-Integrations {
    $p = $script:SettingsPopup
    $script:TodoistBtn = $p.FindName('TodoistBtn')
    $script:TodoistOffBtn = $p.FindName('TodoistOffBtn')
    $p.FindName('IcsImportBtn').Add_Click({
        $script:SettingsPopup.IsOpen = $false
        $dlg = New-Object Microsoft.Win32.OpenFileDialog
        $dlg.Filter = 'קובצי יומן (*.ics)|*.ics'
        if (-not $dlg.ShowDialog()) { return }
        try {
            $r = Import-IcsText ([IO.File]::ReadAllText($dlg.FileName, [Text.Encoding]::UTF8))
            Save-Tasks
            Refresh-List
            [void](Show-MessageDialog "יובאו $($r.Added) משימות. דולגו $($r.Skipped) (כפולות, ישנות או חזרה שאינה נתמכת)." 'ייבוא מיומן')
        } catch {
            Write-Log ('ICS import: ' + $_.Exception.ToString())
            [void](Show-MessageDialog 'לא ניתן לקרוא את הקובץ.' 'ייבוא מיומן')
        }
    })
    $p.FindName('WeekBtn').Add_Click({ $script:SettingsPopup.IsOpen = $false; Show-WeekDialog })
    $p.FindName('DeleteAllBtn').Add_Click({ $script:SettingsPopup.IsOpen = $false; Show-DeleteAllDialog })
    $p.FindName('ResetBtn').Add_Click({ $script:SettingsPopup.IsOpen = $false; Show-ResetDialog })
    $p.FindName('RestoreBtn').Add_Click({ $script:SettingsPopup.IsOpen = $false; Show-BackupMenu })
    $p.FindName('IcsExportBtn').Add_Click({
        $script:SettingsPopup.IsOpen = $false
        $dlg = New-Object Microsoft.Win32.SaveFileDialog
        $dlg.Filter = 'קובץ יומן (*.ics)|*.ics'
        $dlg.FileName = 'DailyTasks.ics'
        if (-not $dlg.ShowDialog()) { return }
        try { [IO.File]::WriteAllText($dlg.FileName, (Export-IcsText), (New-Object System.Text.UTF8Encoding($false))) }
        catch { [void](Show-MessageDialog 'לא ניתן לשמור את הקובץ.' 'ייצוא ליומן') }
    })
    $script:TodoistBtn.Add_Click({
        $script:SettingsPopup.IsOpen = $false
        if ($script:TodoistToken) { Start-TodoistSync -Manual } else { Connect-Todoist }
    })
    $script:TodoistOffBtn.Add_Click({ $script:SettingsPopup.IsOpen = $false; Disconnect-Todoist })
    Update-TodoistButtons
    Start-TodoistSync
}

$script:MainXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        xmlns:shell="clr-namespace:System.Windows.Shell;assembly=PresentationFramework"
        Title="משימות יומיות"
        Width="368" Height="700" MinWidth="340" MinHeight="500"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        WindowStartupLocation="Manual" ResizeMode="CanResize"
        FlowDirection="RightToLeft"
        FontFamily="Segoe UI"
        shell:WindowChrome.WindowChrome="{shell:WindowChrome CaptionHeight=34, ResizeBorderThickness=6, CornerRadius=14, GlassFrameThickness=0, UseAeroCaptionButtons=False}">
  <Window.Resources>
    <Style TargetType="TextBox">
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Padding" Value="10,7"/>
      <Setter Property="BorderBrush" Value="@BORDER@"/>
      <Setter Property="Background" Value="@INPUT@"/>
      <Setter Property="Foreground" Value="@TEXT@"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8">
              <ScrollViewer x:Name="PART_ContentHost" Margin="2,1,2,1" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="BorderBrush" Value="@THUMBH@"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="bd" Property="BorderBrush" Value="#4F46E5"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <!-- The stock ComboBox and DatePicker templates ignore the theme and stay white in dark mode. -->
    <Style TargetType="ComboBox">
      <Setter Property="Foreground" Value="@TEXT@"/>
      <Setter Property="Background" Value="@INPUT@"/>
      <Setter Property="BorderBrush" Value="@BORDER@"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="MaxDropDownHeight" Value="240"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton Focusable="False" ClickMode="Press" IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border x:Name="bd" Background="@INPUT@" BorderBrush="@BORDER@" BorderThickness="1" CornerRadius="8">
                      <Path Data="M 0,0 L 4,4 L 8,0" Stroke="@MUT@" StrokeThickness="1.5" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,10,0"/>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="BorderBrush" Value="@THUMBH@"/></Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}" IsHitTestVisible="False" Margin="10,6,26,6" VerticalAlignment="Center"/>
              <Popup x:Name="PART_Popup" Placement="Bottom" AllowsTransparency="True" Focusable="False" IsOpen="{TemplateBinding IsDropDownOpen}">
                <Border Background="@CARD@" BorderBrush="@BORDER@" BorderThickness="1" CornerRadius="8" Padding="3" MinWidth="{TemplateBinding ActualWidth}" MaxHeight="{TemplateBinding MaxDropDownHeight}">
                  <ScrollViewer VerticalScrollBarVisibility="Auto">
                    <ItemsPresenter KeyboardNavigation.DirectionalNavigation="Contained"/>
                  </ScrollViewer>
                </Border>
              </Popup>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ComboBoxItem">
      <Setter Property="Foreground" Value="@TEXT@"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBoxItem">
            <Border x:Name="bd" Background="Transparent" CornerRadius="6" Padding="8,5">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER2@"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="DatePicker">
      <Setter Property="Foreground" Value="@TEXT@"/>
      <Setter Property="Background" Value="@INPUT@"/>
      <Setter Property="BorderBrush" Value="@BORDER@"/>
    </Style>
    <Style TargetType="DatePickerTextBox">
      <Setter Property="Foreground" Value="@TEXT@"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="DatePickerTextBox">
            <ScrollViewer x:Name="PART_ContentHost" Background="Transparent" VerticalAlignment="Center"/>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="CheckBox">
      <Setter Property="Foreground" Value="@TEXT2@"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <StackPanel Orientation="Horizontal">
              <Border x:Name="box" Width="20" Height="20" CornerRadius="6" Background="@CARD@" BorderBrush="@BORDER@" BorderThickness="1.5" VerticalAlignment="Center">
                <Path x:Name="check" Data="M 3,10.5 L 7,14.5 L 16,5.5" Stroke="#4F46E5" StrokeThickness="2.2"
                      StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"
                      Visibility="Collapsed" FlowDirection="LeftToRight"/>
              </Border>
              <ContentPresenter Margin="8,0,0,0" VerticalAlignment="Center" RecognizesAccessKey="True"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="box" Property="Background" Value="@TINT@"/>
                <Setter TargetName="box" Property="BorderBrush" Value="#4F46E5"/>
                <Setter TargetName="check" Property="Visibility" Value="Visible"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="box" Property="BorderBrush" Value="#4F46E5"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="TaskCheckStyle" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Grid Width="24" Height="24" Background="Transparent">
              <Ellipse x:Name="bg" Fill="Transparent" Stroke="{TemplateBinding BorderBrush}" StrokeThickness="2"/>
              <TextBlock x:Name="glyph" Text="&#xE73E;" FontFamily="Segoe MDL2 Assets" FontSize="13" Foreground="#FFFFFF" HorizontalAlignment="Center" VerticalAlignment="Center" Visibility="Hidden"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="bg" Property="Stroke" Value="@ACCENT@"/>
              </Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="bg" Property="Fill" Value="#4F46E5"/>
                <Setter TargetName="bg" Property="Stroke" Value="#4F46E5"/>
                <Setter TargetName="glyph" Property="Visibility" Value="Visible"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="SwitchStyle" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Border x:Name="track" Width="40" Height="22" CornerRadius="11" Background="@GHOST@" FlowDirection="LeftToRight">
              <Ellipse x:Name="knob" Width="16" Height="16" Fill="#FFFFFF" HorizontalAlignment="Right" Margin="3,0"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="track" Property="Background" Value="#4F46E5"/>
                <Setter TargetName="knob" Property="HorizontalAlignment" Value="Left"/>
              </Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Setter TargetName="track" Property="Opacity" Value="0.8"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="CardMenu" TargetType="ContextMenu">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ContextMenu">
            <Border Background="@CARD@" BorderBrush="@BORDER@" BorderThickness="1" CornerRadius="10" Padding="4" MinWidth="120">
              <ItemsPresenter/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="CardMenuItem" TargetType="MenuItem">
      <Setter Property="Foreground" Value="@TEXT@"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="MenuItem">
            <Border x:Name="bd" Background="Transparent" CornerRadius="7" Padding="12,7">
              <ContentPresenter ContentSource="Header"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER2@"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Width" Value="8"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Grid Background="Transparent">
              <Track x:Name="PART_Track" IsDirectionReversed="True">
                <Track.DecreaseRepeatButton>
                  <RepeatButton Command="ScrollBar.PageUpCommand" Focusable="False" Opacity="0"/>
                </Track.DecreaseRepeatButton>
                <Track.Thumb>
                  <Thumb Focusable="False">
                    <Thumb.Template>
                      <ControlTemplate TargetType="Thumb">
                        <Border x:Name="thumb" Background="@THUMB@" CornerRadius="5" Margin="2"/>
                        <ControlTemplate.Triggers>
                          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="thumb" Property="Background" Value="@THUMBH@"/></Trigger>
                          <Trigger Property="IsDragging" Value="True"><Setter TargetName="thumb" Property="Background" Value="@THUMBD@"/></Trigger>
                        </ControlTemplate.Triggers>
                      </ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
                <Track.IncreaseRepeatButton>
                  <RepeatButton Command="ScrollBar.PageDownCommand" Focusable="False" Opacity="0"/>
                </Track.IncreaseRepeatButton>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="FilterStyle" TargetType="Button">
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Background" Value="@CARD@"/>
      <Setter Property="Foreground" Value="@TEXT2@"/>
      <Setter Property="Padding" Value="14,6"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER@"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER2@"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="bd" Property="BorderBrush" Value="#4F46E5"/><Setter TargetName="bd" Property="BorderThickness" Value="1.5"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="PrimaryBtnStyle" TargetType="Button">
      <Setter Property="Foreground" Value="#FFFFFF"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Padding" Value="14,7"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="#4F46E5" CornerRadius="8" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="#4338CA"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Background" Value="#3730A3"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="bd" Property="BorderBrush" Value="#A5B4FC"/><Setter TargetName="bd" Property="BorderThickness" Value="1.5"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="bd" Property="Opacity" Value="0.5"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="IconBtnStyle" TargetType="Button">
      <Setter Property="Foreground" Value="@MUT@"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Padding" Value="6,4"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="#00000000" CornerRadius="6" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER2@"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER@"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="bd" Property="BorderBrush" Value="#4F46E5"/><Setter TargetName="bd" Property="BorderThickness" Value="1.5"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="ToggleBtnStyle" TargetType="ToggleButton">
      <Setter Property="Foreground" Value="@TEXT2@"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Background" Value="@CARD@"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Padding" Value="14,6"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ToggleButton">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER@"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER2@"/></Trigger>
              <Trigger Property="IsChecked" Value="True"><Setter TargetName="bd" Property="Background" Value="@TINT@"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="bd" Property="BorderBrush" Value="#4F46E5"/><Setter TargetName="bd" Property="BorderThickness" Value="1.5"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <!-- Settings: a whole row is the switch, with an optional small line under it (Tag). -->
    <Style x:Key="SettingSwitchStyle" TargetType="CheckBox">
      <Setter Property="Foreground" Value="@TEXT@"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Border x:Name="bd" Background="Transparent" CornerRadius="9" Padding="10,8" BorderThickness="1.5" BorderBrush="Transparent">
              <Grid MinHeight="24">
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel VerticalAlignment="Center">
                  <ContentPresenter/>
                  <TextBlock x:Name="sub" Text="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" FontSize="11" Foreground="@MUT@" TextWrapping="Wrap" Margin="0,1,0,0"/>
                </StackPanel>
                <Border x:Name="track" Grid.Column="1" Width="38" Height="22" CornerRadius="11" Margin="10,0,0,0" Background="@GHOST@" VerticalAlignment="Center" FlowDirection="LeftToRight">
                  <Ellipse x:Name="knob" Width="16" Height="16" Fill="#FFFFFF" HorizontalAlignment="Right" Margin="3,0"/>
                </Border>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="Tag" Value="{x:Null}"><Setter TargetName="sub" Property="Visibility" Value="Collapsed"/></Trigger>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER2@"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="bd" Property="BorderBrush" Value="@ACCENT@"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="track" Property="Background" Value="#4F46E5"/>
                <Setter TargetName="knob" Property="HorizontalAlignment" Value="Left"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <!-- Settings: a row that opens something. Tag = its icon. -->
    <Style x:Key="SettingRowStyle" TargetType="Button">
      <Setter Property="Foreground" Value="@TEXT@"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="Transparent" CornerRadius="9" Padding="10,7" BorderThickness="1.5" BorderBrush="Transparent">
              <Grid MinHeight="20">
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="26"/>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <TextBlock Text="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" FontFamily="Segoe MDL2 Assets" FontSize="14" HorizontalAlignment="Left" VerticalAlignment="Center" Opacity="0.75"/>
                <ContentPresenter Grid.Column="1" VerticalAlignment="Center"/>
                <TextBlock Grid.Column="2" Text="&#xE76B;" FontFamily="Segoe MDL2 Assets" FontSize="10" Foreground="@MUT@" VerticalAlignment="Center"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER2@"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="bd" Property="BorderBrush" Value="@ACCENT@"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <!-- Settings: a tab with an icon (Tag) above its name. -->
    <Style x:Key="SettingTabStyle" TargetType="RadioButton">
      <Setter Property="Foreground" Value="@MUT@"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="bd" Background="Transparent" CornerRadius="10" Padding="2,8,2,6" BorderThickness="1.5" BorderBrush="Transparent">
              <StackPanel>
                <TextBlock Text="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" FontFamily="Segoe MDL2 Assets" FontSize="17" FontWeight="Normal" HorizontalAlignment="Center"/>
                <ContentPresenter HorizontalAlignment="Center" Margin="0,4,0,0"/>
              </StackPanel>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="@HOVER@"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="bd" Property="BorderBrush" Value="@ACCENT@"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="bd" Property="Background" Value="@TINT@"/>
                <Setter Property="Foreground" Value="@ACCENT@"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="Slider">
      <Setter Property="IsMoveToPointEnabled" Value="True"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Slider">
            <Grid Height="24" Background="Transparent">
              <Border Height="4" CornerRadius="2" Background="@GHOST@" VerticalAlignment="Center"/>
              <Track x:Name="PART_Track">
                <Track.DecreaseRepeatButton>
                  <RepeatButton Command="Slider.DecreaseLarge" Focusable="False">
                    <RepeatButton.Template>
                      <ControlTemplate TargetType="RepeatButton">
                        <Grid Background="Transparent"><Border Height="4" CornerRadius="2" Background="#4F46E5" VerticalAlignment="Center"/></Grid>
                      </ControlTemplate>
                    </RepeatButton.Template>
                  </RepeatButton>
                </Track.DecreaseRepeatButton>
                <Track.Thumb>
                  <Thumb Width="16" Height="16">
                    <Thumb.Template>
                      <ControlTemplate TargetType="Thumb"><Ellipse Fill="#FFFFFF" Stroke="#4F46E5" StrokeThickness="4"/></ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
                <Track.IncreaseRepeatButton>
                  <RepeatButton Command="Slider.IncreaseLarge" Focusable="False" Opacity="0"/>
                </Track.IncreaseRepeatButton>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Border CornerRadius="16" Background="@BG@" BorderBrush="@BORDER@" BorderThickness="1" Padding="0">
    <Border.Effect>
      <DropShadowEffect BlurRadius="18" ShadowDepth="3" Opacity="0.10" Color="#3B3F5C"/>
    </Border.Effect>
    <Grid>
      <Grid.RowDefinitions>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="Auto"/>
      </Grid.RowDefinitions>

      <Grid Grid.Row="0" Margin="16,12,16,10">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="Auto"/>
        </Grid.ColumnDefinitions>
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
          <Border Width="32" Height="32" CornerRadius="9" Background="@TINT@" Margin="0,0,10,0">
            <Image x:Name="AppIconImg" Width="19" Height="19" Stretch="Uniform" RenderOptions.BitmapScalingMode="HighQuality"/>
          </Border>
          <TextBlock Text="משימות יומיות" FontSize="18" FontWeight="Bold" Foreground="@TEXT@" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
        </StackPanel>
        <StackPanel x:Name="HeaderBtns" Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center" shell:WindowChrome.IsHitTestVisibleInChrome="True">
          <Button x:Name="SearchToggleBtn" Content="&#xE721;" FontFamily="Segoe MDL2 Assets" Width="32" Height="32" FontSize="14" Style="{StaticResource IconBtnStyle}" ToolTip="חיפוש במשימות (Ctrl+F)"/>
          <Button x:Name="MonthBtn" Content="&#xE787;" FontFamily="Segoe MDL2 Assets" Width="32" Height="32" FontSize="13" Style="{StaticResource IconBtnStyle}" ToolTip="לוח חודשי"/>
          <Button x:Name="PinBtn" Content="&#xE718;" FontFamily="Segoe MDL2 Assets" Width="32" Height="32" FontSize="13" Style="{StaticResource IconBtnStyle}"/>
          <Button x:Name="MinBtn" Content="&#xE921;" FontFamily="Segoe MDL2 Assets" Width="32" Height="32" FontSize="12" Style="{StaticResource IconBtnStyle}" ToolTip="מזעור"/>
          <Button x:Name="CloseBtn" Content="&#xE711;" FontFamily="Segoe MDL2 Assets" Width="32" Height="32" FontSize="12" Style="{StaticResource IconBtnStyle}" ToolTip="סגירה למגש"/>
        </StackPanel>
      </Grid>

      <Border Grid.Row="1" Margin="16,0,16,10" CornerRadius="16" Padding="16,14" Background="@CARD@" BorderBrush="@BORDER@" BorderThickness="1">
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="*"/>
          </Grid.ColumnDefinitions>
          <Grid Width="62" Height="62" Margin="0,0,14,0" VerticalAlignment="Center">
            <Grid FlowDirection="LeftToRight">
              <Ellipse Stroke="@TINT@" StrokeThickness="7"/>
              <Path x:Name="HeroArc" Stroke="@ACCENT@" StrokeThickness="7"/>
            </Grid>
            <TextBlock x:Name="HeroPct" FlowDirection="LeftToRight" Text="0%" FontSize="14" FontWeight="Bold" Foreground="@TEXT@" HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Grid>
          <StackPanel Grid.Column="1" VerticalAlignment="Center">
            <TextBlock x:Name="TopDate" FontSize="12.5" Foreground="@MUT@" TextTrimming="CharacterEllipsis"/>
            <TextBlock x:Name="HeroText" Text="0 מתוך 0 הושלמו" FontSize="20" FontWeight="Bold" Foreground="@TEXT@" TextTrimming="CharacterEllipsis"/>
            <TextBlock x:Name="HeroHint" FontSize="12.5" Foreground="@MUT@" TextWrapping="Wrap"/>
            <TextBlock x:Name="HeroStreak" FontSize="12" Foreground="@MUT@"/>
          </StackPanel>
          <!-- Invisible: its animated value drives the ring. -->
          <ProgressBar x:Name="HeroBar" Minimum="0" Maximum="100" Value="0" Visibility="Collapsed"/>
        </Grid>
      </Border>

      <Border x:Name="QuickArea" Grid.Row="2" Margin="16,0,16,10" CornerRadius="13" Background="@CARD@" BorderBrush="@BORDER@" BorderThickness="1" Padding="6">
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="*"/>
            <ColumnDefinition Width="Auto"/>
          </Grid.ColumnDefinitions>
          <Grid>
            <TextBlock x:Name="QuickHint" Text="כתבו משימה ולחצו Enter" FontSize="13.5" Foreground="@MUT@" VerticalAlignment="Center" Margin="10,0,0,0" IsHitTestVisible="False"/>
            <TextBox x:Name="QuickBox" FontSize="13.5" HorizontalAlignment="Stretch" Background="Transparent">
              <TextBox.Style>
                <Style TargetType="TextBox" BasedOn="{StaticResource {x:Type TextBox}}">
                  <Setter Property="FontSize" Value="13.5"/>
                  <Setter Property="Padding" Value="8,6"/>
                  <Setter Property="BorderBrush" Value="Transparent"/>
                </Style>
              </TextBox.Style>
            </TextBox>
          </Grid>
          <Button x:Name="AddBtn" Grid.Column="1" Content="&#xE710;" FontFamily="Segoe MDL2 Assets" Width="36" Height="36" Margin="8,0,0,0" FontSize="15" Padding="0" IsTabStop="True" Style="{StaticResource PrimaryBtnStyle}" ToolTip="הוספת משימה מפורטת"/>
        </Grid>
      </Border>

      <StackPanel Grid.Row="3" Margin="16,0,16,8">
        <Border x:Name="FilterBar" Background="@CARD@" BorderBrush="@BORDER@" BorderThickness="1" CornerRadius="11" Padding="3">
          <UniformGrid Columns="5">
            <Button x:Name="FiltToday" Content="היום" Style="{StaticResource FilterStyle}" Padding="2,6"/>
            <Button x:Name="FiltTomorrow" Content="מחר" Style="{StaticResource FilterStyle}" Padding="2,6"/>
            <Button x:Name="FiltWeek" Content="השבוע" Style="{StaticResource FilterStyle}" Padding="2,6"/>
            <Button x:Name="FiltAll" Content="הכל" Style="{StaticResource FilterStyle}" Padding="2,6"/>
            <Button x:Name="FiltSomeday" Content="מתישהו" Style="{StaticResource FilterStyle}" Padding="2,6" ToolTip="משימות בלי תאריך"/>
          </UniformGrid>
        </Border>
        <Button x:Name="CatBtn" Visibility="Collapsed" HorizontalAlignment="Left" Margin="0,6,0,0" FontSize="12.5" Style="{StaticResource IconBtnStyle}" ToolTip="סינון לפי קטגוריה"/>
        <TextBlock x:Name="FilterSummary" Visibility="Collapsed"/>
        <Grid x:Name="SearchWrap" Margin="0,8,0,0" Visibility="Collapsed">
          <TextBox x:Name="SearchBox" Margin="34,0,0,0" FontSize="13" Padding="10,7" BorderBrush="@BORDER@" VerticalContentAlignment="Center" FlowDirection="RightToLeft"/>
          <Button x:Name="SearchClearBtn" Width="26" Height="26" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="4,0,0,0" Content="&#xE711;" FontFamily="Segoe MDL2 Assets" FontSize="12" Padding="0" Style="{StaticResource IconBtnStyle}" ToolTip="סגירת החיפוש (Esc)"/>
        </Grid>
      </StackPanel>

      <Grid Grid.Row="4" Margin="14,0,14,10">
        <ListBox x:Name="TaskList" Background="Transparent" BorderThickness="0"
                 ScrollViewer.HorizontalScrollBarVisibility="Disabled"
                 HorizontalContentAlignment="Stretch"
                 SelectionMode="Single"
                 VirtualizingPanel.ScrollUnit="Pixel">
          <ListBox.ItemContainerStyle>
            <Style TargetType="ListBoxItem">
              <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
              <Setter Property="Padding" Value="0"/>
              <Setter Property="Margin" Value="0,0,0,8"/>
              <Setter Property="BorderThickness" Value="0"/>
              <Setter Property="Background" Value="Transparent"/>
              <Setter Property="Focusable" Value="False"/>
              <Setter Property="Template">
                <Setter.Value>
                  <ControlTemplate TargetType="ListBoxItem">
                    <ContentPresenter/>
                  </ControlTemplate>
                </Setter.Value>
              </Setter>
            </Style>
          </ListBox.ItemContainerStyle>
          <ListBox.ItemTemplate>
            <DataTemplate>
              <StackPanel>
                <TextBlock Text="{Binding HeaderText}" Visibility="{Binding HeaderVisibility}" Foreground="{Binding HeaderBrush}" FontSize="12.5" FontWeight="Bold" Margin="4,2,4,6"/>
                <Border CornerRadius="13" BorderThickness="1" Padding="12,9" ToolTip="גרירה לסידור מחדש">
                  <Border.Style>
                    <Style TargetType="Border">
                      <Setter Property="Background" Value="@CARD@"/>
                      <Setter Property="BorderBrush" Value="@BORDER@"/>
                      <Style.Triggers>
                        <DataTrigger Binding="{Binding IsDone}" Value="True">
                          <Setter Property="Background" Value="@CARDDONE@"/>
                          <Setter Property="Opacity" Value="0.65"/>
                        </DataTrigger>
                        <DataTrigger Binding="{Binding IsLate}" Value="True">
                          <Setter Property="BorderBrush" Value="@LATE@"/>
                        </DataTrigger>
                      </Style.Triggers>
                    </Style>
                  </Border.Style>
                  <Grid>
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="Auto"/>
                      <ColumnDefinition Width="*"/>
                      <ColumnDefinition Width="Auto"/>
                      <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <CheckBox IsChecked="{Binding IsDone, Mode=OneWay}" BorderBrush="{Binding CheckBrush}" Style="{StaticResource TaskCheckStyle}" VerticalAlignment="Center" Margin="0,0,12,0" ToolTip="סימון משימה כהושלמה"/>
                    <StackPanel Grid.Column="1" VerticalAlignment="Center">
                      <TextBlock Text="{Binding Title}" FontSize="15" FontWeight="SemiBold" TextWrapping="Wrap" Foreground="@TEXT@">
                        <TextBlock.Style>
                          <Style TargetType="TextBlock">
                            <Style.Triggers>
                              <DataTrigger Binding="{Binding IsDone}" Value="True">
                                <Setter Property="TextDecorations" Value="Strikethrough"/>
                              </DataTrigger>
                            </Style.Triggers>
                          </Style>
                        </TextBlock.Style>
                      </TextBlock>
                      <StackPanel Orientation="Horizontal" Visibility="{Binding TagVisibility}">
                        <TextBlock Text="{Binding ImportantText}" FontSize="12" FontWeight="Bold" Foreground="@LATE@"/>
                        <TextBlock Text="{Binding CatText}" FontSize="12" FontWeight="SemiBold" Foreground="{Binding CatBrush}"/>
                      </StackPanel>
                      <TextBlock Text="{Binding SubText}" FontSize="12.5" Foreground="{Binding SubBrush}" TextWrapping="Wrap"/>
                      <ItemsControl ItemsSource="{Binding Links}" Focusable="False">
                        <ItemsControl.ItemTemplate>
                          <DataTemplate>
                            <Button Content="{Binding Text}" ToolTip="{Binding Url}" Style="{StaticResource IconBtnStyle}" Foreground="@ACCENT@" FontSize="12.5" Padding="4,2" Margin="-4,1,0,0" HorizontalAlignment="Left"/>
                          </DataTemplate>
                        </ItemsControl.ItemTemplate>
                      </ItemsControl>
                      <ItemsControl ItemsSource="{Binding Steps}" Focusable="False">
                        <ItemsControl.ItemTemplate>
                          <DataTemplate>
                            <CheckBox IsChecked="{Binding IsDone, Mode=OneWay}" Margin="0,5,0,0">
                              <TextBlock Text="{Binding Text}" FontSize="13" MaxWidth="150" TextWrapping="Wrap"/>
                            </CheckBox>
                          </DataTemplate>
                        </ItemsControl.ItemTemplate>
                      </ItemsControl>
                    </StackPanel>
                    <TextBlock Grid.Column="2" Text="{Binding TimeDisplay}" FlowDirection="LeftToRight" FontSize="14" FontWeight="Bold" Foreground="{Binding TimeBrush}" VerticalAlignment="Center" Margin="10,0,6,0"/>
                    <Button x:Name="MoreBtn" Grid.Column="3" Content="&#xE712;" FontFamily="Segoe MDL2 Assets" Width="28" Height="28" FontSize="14" Padding="0" Style="{StaticResource IconBtnStyle}" ToolTip="עריכה ומחיקה"/>
                  </Grid>
                </Border>
              </StackPanel>
            </DataTemplate>
          </ListBox.ItemTemplate>
        </ListBox>
        <Border x:Name="UndoBar" Visibility="Collapsed" Panel.ZIndex="5" VerticalAlignment="Bottom" CornerRadius="10" Background="@TEXT@" Padding="14,6,6,6">
          <DockPanel>
            <Button x:Name="UndoBtn" DockPanel.Dock="Right" Content="ביטול" FontSize="13" Padding="14,6" Style="{StaticResource PrimaryBtnStyle}"/>
            <TextBlock x:Name="UndoText" Foreground="@CARD@" FontSize="13" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
          </DockPanel>
        </Border>
        <StackPanel x:Name="EmptyMsg" Visibility="Collapsed" HorizontalAlignment="Center" VerticalAlignment="Center">
          <TextBlock Text="&#xE73E;" FontFamily="Segoe MDL2 Assets" FontSize="46" Foreground="@GHOST@" HorizontalAlignment="Center"/>
          <TextBlock Text="אין כאן משימות" FontSize="17" FontWeight="SemiBold" Foreground="@MUT@" HorizontalAlignment="Center" Margin="0,8,0,0"/>
          <TextBlock Text="הוסיפו משימה חדשה והתחילו לתכנן את היום" FontSize="12.5" Foreground="@MUT@" HorizontalAlignment="Center" Margin="0,4,0,0"/>
        </StackPanel>
      </Grid>

      <Border Grid.Row="5" Margin="14,0,14,10" Padding="4,8,4,4" BorderBrush="@BORDER@" BorderThickness="0,1,0,0">
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="*"/>
            <ColumnDefinition Width="Auto"/>
            <ColumnDefinition Width="Auto"/>
          </Grid.ColumnDefinitions>
          <TextBlock x:Name="TrayHint" Text="פועלת ברקע במגש המערכת" FontSize="11" Foreground="@MUT@" TextWrapping="Wrap" VerticalAlignment="Center"/>
          <Button x:Name="GuideBtn" Grid.Column="1" Content="מדריך" FontSize="12.5" FontWeight="SemiBold" Foreground="@ACCENT@" Padding="10,6" Margin="8,0,0,0" Style="{StaticResource IconBtnStyle}" ToolTip="הסבר ודוגמאות בתוך התוכנה"/>
          <ToggleButton x:Name="SettingsBtn" Grid.Column="2" Content="&#xE713;" FontFamily="Segoe MDL2 Assets" Width="34" Height="30" Margin="8,0,0,0" FontSize="15" Padding="0" Background="@CARD@" Foreground="@TEXT2@" BorderThickness="0" Cursor="Hand" Style="{StaticResource ToggleBtnStyle}" ToolTip="הגדרות"/>
          <Popup x:Name="SettingsPopup" Grid.ColumnSpan="3" Placement="Bottom" AllowsTransparency="True" StaysOpen="False" IsOpen="False">
            <Border Background="@CARD@" CornerRadius="16" BorderBrush="@BORDER@" BorderThickness="1" Padding="14,12,14,12" Width="324" Margin="0,6">
              <StackPanel>
                <DockPanel Margin="4,0,0,8">
                  <Button x:Name="SettingsCloseBtn" DockPanel.Dock="Right" Content="&#xE711;" FontFamily="Segoe MDL2 Assets" Width="30" Height="30" FontSize="12" Padding="0" Style="{StaticResource IconBtnStyle}" ToolTip="סגירה (Esc)"/>
                  <TextBlock Text="הגדרות" FontSize="17" FontWeight="Bold" Foreground="@TEXT@" VerticalAlignment="Center"/>
                </DockPanel>
                <UniformGrid Rows="1" Margin="0,0,0,10">
                  <RadioButton x:Name="TabGeneral" GroupName="SettingsTabs" Tag="&#xE713;" Content="כללי" Style="{StaticResource SettingTabStyle}"/>
                  <RadioButton x:Name="TabAlerts" GroupName="SettingsTabs" Tag="&#xEA8F;" Content="התראות" Style="{StaticResource SettingTabStyle}"/>
                  <RadioButton x:Name="TabView" GroupName="SettingsTabs" Tag="&#xE790;" Content="תצוגה" Style="{StaticResource SettingTabStyle}"/>
                  <RadioButton x:Name="TabTools" GroupName="SettingsTabs" Tag="&#xE90F;" Content="כלים" Style="{StaticResource SettingTabStyle}"/>
                </UniformGrid>
                <!-- Hidden pages keep their place, so the panel has one size for all tabs. -->
                <ScrollViewer x:Name="SettingsScroll" VerticalScrollBarVisibility="Auto">
                <Grid>
                  <StackPanel x:Name="SettingsGeneral" Visibility="Visible">
                    <Border Background="@BG@" CornerRadius="12" Padding="4" Margin="0,0,0,0">
                      <StackPanel>
                        <CheckBox x:Name="AutoStartCheck" Content="הפעלה עם Windows" Style="{StaticResource SettingSwitchStyle}"/>
                        <CheckBox x:Name="StartMinCheck" Content="פתיחה ממוזערת" Tag="התוכנה עולה ישר למגש המערכת" Style="{StaticResource SettingSwitchStyle}"/>
                        <CheckBox x:Name="HotkeyCheck" Content="הוספה מהירה מכל מקום" Tag="Ctrl+Alt+רווח פותח שורת הוספה" Style="{StaticResource SettingSwitchStyle}"/>
                      </StackPanel>
                    </Border>
                  </StackPanel>
                  <StackPanel x:Name="SettingsAlerts" Visibility="Hidden">
                    <Border Background="@BG@" CornerRadius="12" Padding="4" Margin="0,0,0,0">
                      <StackPanel>
                        <TextBlock Text="צליל ההתראה" FontSize="13" Foreground="@TEXT@" Margin="11,8,11,6"/>
                        <Grid Margin="7,0,7,0">
                          <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="Auto"/>
                          </Grid.ColumnDefinitions>
                          <ComboBox x:Name="SoundPickCombo" FontSize="13" Height="34" ToolTip="בחירת צליל ההתראה"/>
                          <Button x:Name="SoundPreviewBtn" Grid.Column="1" Content="&#xE768;" FontFamily="Segoe MDL2 Assets" Width="34" Height="34" FontSize="14" Padding="0" Margin="4,0,0,0" Foreground="@ACCENT@" Style="{StaticResource IconBtnStyle}" ToolTip="השמעת הצליל"/>
                        </Grid>
                        <Grid Margin="7,4,7,6">
                          <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="Auto"/>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="Auto"/>
                          </Grid.ColumnDefinitions>
                          <Button x:Name="SoundBtn" Content="&#xE767;" FontFamily="Segoe MDL2 Assets" Width="34" Height="34" FontSize="14" Padding="0" Style="{StaticResource IconBtnStyle}" ToolTip="צליל התראות: מופעל"/>
                          <Slider x:Name="SoundVolumeSlider" Grid.Column="1" Minimum="0" Maximum="100" Value="70" VerticalAlignment="Center" Margin="6,0" ToolTip="עוצמת צליל ההתראה"/>
                          <TextBlock x:Name="SoundVolumeLabel" FlowDirection="LeftToRight" Grid.Column="2" Text="70%" FontSize="12" Foreground="@MUT@" VerticalAlignment="Center" Width="36" TextAlignment="Center"/>
                        </Grid>
                      </StackPanel>
                    </Border>
                    <Border Background="@BG@" CornerRadius="12" Padding="4" Margin="0,8,0,0">
                      <StackPanel>
                        <CheckBox x:Name="FullscreenToastsCheck" Content="התראות גם במסך מלא" Tag="למשל בזמן סרט או מצגת" Style="{StaticResource SettingSwitchStyle}"/>
                        <CheckBox x:Name="MorningCheck" Content="סיכום בוקר" Tag="הודעה אחת ב-08:00 עם משימות היום" Style="{StaticResource SettingSwitchStyle}"/>
                      </StackPanel>
                    </Border>
                  </StackPanel>
                  <StackPanel x:Name="SettingsView" Visibility="Hidden">
                    <Border Background="@BG@" CornerRadius="12" Padding="4" Margin="0,0,0,0">
                      <StackPanel>
                        <TextBlock Text="ערכת צבעים" FontSize="13" Foreground="@TEXT@" Margin="11,8,11,6"/>
                        <Border Background="@CARD@" CornerRadius="10" Padding="3" Margin="7,0,7,8">
                          <UniformGrid Rows="1">
                            <Button x:Name="ThemeAutoBtn" Content="אוטומטי" FontSize="12.5" Padding="2,6" Style="{StaticResource FilterStyle}" ToolTip="לפי הערכה של Windows"/>
                            <Button x:Name="ThemeLightBtn" Content="בהיר" FontSize="12.5" Padding="2,6" Style="{StaticResource FilterStyle}"/>
                            <Button x:Name="ThemeDarkBtn" Content="כהה" FontSize="12.5" Padding="2,6" Style="{StaticResource FilterStyle}"/>
                          </UniformGrid>
                        </Border>
                        <TextBlock Text="גודל תצוגה" FontSize="13" Foreground="@TEXT@" Margin="11,8,11,6"/>
                        <Border Background="@CARD@" CornerRadius="10" Padding="3" Margin="7,0,7,8">
                          <UniformGrid Rows="1">
                            <Button x:Name="Scale100Btn" Content="רגיל" FontSize="12.5" Padding="2,6" Style="{StaticResource FilterStyle}"/>
                            <Button x:Name="Scale115Btn" Content="גדול" FontSize="12.5" Padding="2,6" Style="{StaticResource FilterStyle}"/>
                            <Button x:Name="Scale130Btn" Content="גדול מאוד" FontSize="12.5" Padding="2,6" Style="{StaticResource FilterStyle}"/>
                          </UniformGrid>
                        </Border>
                      </StackPanel>
                    </Border>
                    <Border Background="@BG@" CornerRadius="12" Padding="4" Margin="0,8,0,0">
                      <StackPanel>
                        <CheckBox x:Name="HebrewCheck" Content="תאריך עברי" Tag="בראש החלון, בלוח ובמשימות" Style="{StaticResource SettingSwitchStyle}"/>
                      </StackPanel>
                    </Border>
                  </StackPanel>
                  <StackPanel x:Name="SettingsTools" Visibility="Hidden">
                    <Border Background="@BG@" CornerRadius="12" Padding="4" Margin="0,0,0,0">
                      <StackPanel>
                        <Button x:Name="WeekBtn" Tag="&#xE9D2;" Content="סיכום שבועי" Style="{StaticResource SettingRowStyle}"/>
                        <Button x:Name="RestoreBtn" Tag="&#xE777;" Content="שחזור מגיבוי" ToolTip="גיבוי נשמר פעם ביום, לשבעת הימים האחרונים" Style="{StaticResource SettingRowStyle}"/>
                        <Button x:Name="IcsImportBtn" Tag="&#xE896;" Content="ייבוא מיומן" ToolTip="ייבוא קובץ ICS" Style="{StaticResource SettingRowStyle}"/>
                        <Button x:Name="IcsExportBtn" Tag="&#xE898;" Content="ייצוא ליומן" ToolTip="שמירה כקובץ ICS" Style="{StaticResource SettingRowStyle}"/>
                        <Grid>
                          <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="Auto"/>
                          </Grid.ColumnDefinitions>
                          <Button x:Name="TodoistBtn" Tag="&#xE895;" Content="חיבור ל-Todoist" Style="{StaticResource SettingRowStyle}"/>
                          <Button x:Name="TodoistOffBtn" Grid.Column="1" Content="ניתוק" FontSize="12.5" Padding="10,6" Style="{StaticResource IconBtnStyle}" Visibility="Collapsed"/>
                        </Grid>
                      </StackPanel>
                    </Border>
                    <Border Background="@BG@" CornerRadius="12" Padding="4" Margin="0,8,0,0">
                      <StackPanel>
                        <Button x:Name="DeleteAllBtn" Tag="&#xE74D;" Content="מחיקת כל המשימות" ToolTip="ההגדרות נשארות" Foreground="@LATE@" Style="{StaticResource SettingRowStyle}"/>
                        <Button x:Name="ResetBtn" Tag="&#xE72C;" Content="איפוס התוכנה" ToolTip="מחיקת כל הנתונים וההגדרות" Foreground="@LATE@" Style="{StaticResource SettingRowStyle}"/>
                      </StackPanel>
                    </Border>
                  </StackPanel>
                </Grid>
                </ScrollViewer>
                <TextBlock HorizontalAlignment="Center" FontSize="11" Foreground="@MUT@" Margin="0,10,0,0">
                  <Run Text="נוצר על ידי "/><Hyperlink x:Name="CreditSiteLink" Foreground="@ACCENT@" Cursor="Hand">לב טוב דיגיטל</Hyperlink>
                </TextBlock>
              </StackPanel>
            </Border>
          </Popup>
        </Grid>
      </Border>

      <!-- The guide. The shade has a real hole, so the control under it can be used. -->
      <Grid x:Name="TourLayer" Grid.RowSpan="6" Visibility="Collapsed">
        <Path x:Name="TourShade" Fill="#A6000000"/>
        <Border x:Name="TourRing" HorizontalAlignment="Left" VerticalAlignment="Top" BorderBrush="@ACCENT@" BorderThickness="2" CornerRadius="12" IsHitTestVisible="False"/>
        <Border x:Name="TourCard" Width="316" HorizontalAlignment="Center" VerticalAlignment="Top" Background="@CARD@" BorderBrush="@BORDER@" BorderThickness="1" CornerRadius="14" Padding="16,12,16,14" shell:WindowChrome.IsHitTestVisibleInChrome="True">
          <StackPanel>
            <DockPanel>
              <Button x:Name="TourCloseBtn" DockPanel.Dock="Right" Content="&#xE711;" FontFamily="Segoe MDL2 Assets" Width="28" Height="28" FontSize="11" Style="{StaticResource IconBtnStyle}" ToolTip="יציאה מהמדריך (Esc)"/>
              <TextBlock x:Name="TourTitle" FontSize="16" FontWeight="Bold" Foreground="@TEXT@" VerticalAlignment="Center" TextWrapping="Wrap"/>
            </DockPanel>
            <TextBlock x:Name="TourText" FontSize="13.5" LineHeight="20" Foreground="@TEXT2@" TextWrapping="Wrap" Margin="0,4,0,0"/>
            <StackPanel x:Name="TourTries" Margin="0,4,0,0"/>
            <TextBlock x:Name="TourDone" FontSize="13" FontWeight="SemiBold" Foreground="@ACCENT@" TextWrapping="Wrap" Margin="0,8,0,0" Visibility="Collapsed"/>
            <DockPanel Margin="0,12,0,0" LastChildFill="False">
              <TextBlock x:Name="TourCount" Foreground="@MUT@" FontSize="12" VerticalAlignment="Center"/>
              <Button x:Name="TourNextBtn" DockPanel.Dock="Right" Content="הבא" FontSize="13" Padding="20,7" Style="{StaticResource PrimaryBtnStyle}"/>
              <Button x:Name="TourPrevBtn" DockPanel.Dock="Right" Content="הקודם" FontSize="13" Padding="12,7" Margin="0,0,6,0" Style="{StaticResource IconBtnStyle}"/>
            </DockPanel>
          </StackPanel>
        </Border>
      </Grid>

      <Grid x:Name="DlgOverlay" Grid.RowSpan="6" Visibility="Collapsed" Background="Transparent">
        <Border Background="#66000000"/>
        <ScrollViewer HorizontalScrollBarVisibility="Disabled" VerticalScrollBarVisibility="Auto"
                      HorizontalContentAlignment="Center" VerticalContentAlignment="Center">
          <Border x:Name="DlgCard" Background="@CARD@" CornerRadius="14" BorderBrush="@BORDER@" BorderThickness="1"
                  MinWidth="320" MaxWidth="340" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="14">
            <Grid>
              <StackPanel x:Name="DlgContent" Margin="18,16,18,16"/>
              <StackPanel x:Name="DlgMsgContent" Margin="18,16,18,16" Visibility="Collapsed" Background="@CARD@"/>
            </Grid>
          </Border>
        </ScrollViewer>
      </Grid>
    </Grid>
  </Border>
</Window>
'@

function Create-AppIcon {
    $bmp = New-Object System.Drawing.Bitmap(64, 64)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $rect = New-Object System.Drawing.Rectangle(2, 2, 60, 60)
    $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, [System.Drawing.Color]::FromArgb(99, 102, 241), [System.Drawing.Color]::FromArgb(79, 70, 229), 45)
    $g.FillEllipse($brush, $rect)
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 8)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $p1 = New-Object System.Drawing.Point(16, 34)
    $p2 = New-Object System.Drawing.Point(28, 46)
    $p3 = New-Object System.Drawing.Point(48, 20)
    $g.DrawLines($pen, @($p1, $p2, $p3))
    $hIcon = $bmp.GetHicon()
    $icon = [System.Drawing.Icon]::FromHandle($hIcon)
    $pen.Dispose()
    $brush.Dispose()
    $g.Dispose()
    $bmp.Dispose()
    return $icon
}

function New-WpfIcon {
    $icoPath = Join-Path $PSScriptRoot 'DailyTasks.ico'
    if (Test-Path -LiteralPath $icoPath) {
        try {
            $fs = [System.IO.File]::OpenRead($icoPath)
            try {
                $decoder = [System.Windows.Media.Imaging.BitmapDecoder]::Create($fs, [System.Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
                $best = $null
                foreach ($f in $decoder.Frames) {
                    if ($null -eq $best -or $f.PixelWidth -gt $best.PixelWidth) { $best = $f }
                }
                if ($null -ne $best) { return $best }
            } finally { $fs.Dispose() }
        } catch {}
    }
    $icon = Create-AppIcon
    try {
        $ms = New-Object System.IO.MemoryStream
        $icon.Save($ms)
        $ms.Position = 0
        $bmp = [System.Windows.Media.Imaging.BitmapFrame]::Create($ms, [System.Windows.Media.Imaging.BitmapCreateOptions]::None, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
        $ms.Dispose()
        $icon.Dispose()
        return $bmp
    } catch { return $null }
}

function New-WinIcon {
    # Taskbar/window icon built from the .ico via an HICON - the reliable way
    # for WPF windows (a plain BitmapFrame often renders as a generic icon).
    $icoPath = Join-Path $PSScriptRoot 'DailyTasks.ico'
    if (-not (Test-Path -LiteralPath $icoPath)) { return $null }
    try {
        $icon = New-Object System.Drawing.Icon($icoPath)
        try {
            $src = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($icon.Handle, [System.Windows.Int32Rect]::Empty, $null)
            return $src
        } finally { $icon.Dispose() }
    } catch { return $null }
}

# ---------------------------------------------------------------------------
# The guide: a tour over the real window, in which every example can be tried
# ---------------------------------------------------------------------------

# Target: the control to light up. Examples: texts typed into the quick box on click.
# Try: a button, as label and action. Enter: runs when the step opens. Done: whether
# the user did it, and DoneText is then shown.
$script:TourSteps = @(
    @{
        Title = 'ברוכים הבאים'
        Text = "נעבור יחד על התוכנה בכמה צעדים קצרים.`nהאזור המואר פעיל באמת: אפשר ללחוץ עליו ולנסות תוך כדי. משימות הדוגמה יימחקו בסיום, ומשימות שתכתבו בעצמכם יישארו."
    }
    @{
        Title = 'הוספת משימה'
        Text = 'כותבים משימה במילים רגילות ולוחצים Enter. התוכנה מבינה לבד את היום ואת השעה. לחצו על הדוגמה ואז על Enter:'
        Target = { $script:QuickArea }
        Examples = @('לשתות מים כל יום 21:00')
        Done = { Test-TourAdded }
        DoneText = 'מצוין! המשימה נוספה לרשימה.'
    }
    @{
        Title = 'עוד דרכים לכתוב'
        Text = 'סולמית מוסיפה קטגוריה, סימן קריאה מסמן משימה חשובה, והמילה "מתישהו" שומרת בלי תאריך. בלי שעה, נקבע 09:00. נסו אחת מהן:'
        Target = { $script:QuickArea }
        Examples = @('להגיש דוח מחר 10:00 #עבודה !', 'שיעור כל יום שני 20:00', 'לסדר ארון מתישהו')
        Done = { Test-TourAdded }
        DoneText = 'נוספה. היא מופיעה בלשונית שמתאימה לתאריך שלה.'
    }
    @{
        Title = 'סימון שבוצע'
        Text = 'לחצו על העיגול שליד המשימה. לחיצה נוספת מבטלת את הסימון. משימה חוזרת תופיע שוב במועד הבא. כדי לשנות את הסדר, גוררים את המשימה.'
        Target = { Get-TourTaskCard }
        Enter = { Open-TourTask }
        Done = { @($script:Tasks | Where-Object { $_.Practice -and (Test-TaskDone $_) }).Count -gt 0 }
        DoneText = 'כל הכבוד! הטבעת למעלה מראה כמה הושלם היום.'
    }
    @{
        Title = 'עריכה, דילוג ומחיקה'
        Text = "לחצו על שלוש הנקודות שבצד המשימה:`n• עריכה: שינוי כל הפרטים`n• לא היום: דילוג על היום במשימה חוזרת, בלי לשבור את הרצף`n• מחיקה: אפשר לבטל אותה במשך 8 שניות"
        Target = { Get-TourTaskCard }
        Enter = { Open-TourTask }
    }
    @{
        Title = 'משימה עם כל הפרטים'
        Text = "כפתור הפלוס פותח חלון מלא: חזרה שבועית, חודשית או כל כמה ימים, תזכורת מראש, הערות וקישורים, קטגוריה ותתי-משימות.`nלדוגמה: משימה בשם ""קניות"", ובתתי-המשימות חלב, לחם וביצים, כל אחד בשורה."
        Target = { $script:AddBtn }
    }
    @{
        Title = 'מה רואים ברשימה'
        Text = 'הלשוניות בוחרות אילו ימים להציג. "מתישהו" מרכזת משימות בלי תאריך. משימה חד-פעמית שלא בוצעה נשארת ב"היום" תחת "באיחור". נסו לעבור ביניהן.'
        Target = { $script:FilterBar }
    }
    @{
        Title = 'לוח חודשי'
        Text = 'הכפתור הזה פותח לוח של כל החודש. המספר מתחת ליום אומר כמה משימות יש בו, ולחיצה על היום מציגה אותן.'
        Target = { $script:MonthBtn }
    }
    @{
        Title = 'תאריך עברי'
        Text = 'התאריך העברי מופיע למעלה, בלוח ובחלון המשימה. אפשר גם לכתוב אותו, חד-פעמי או בכל שנה, והתוכנה תחשב לבד את היום. נסו:'
        Target = { $script:QuickArea }
        Examples = @('סיום מסכת כ״ה בכסלו 20:00', 'יום הולדת לסבא כל שנה י״ב בניסן')
        Done = { Test-TourAdded }
        DoneText = 'נוספה. בחלון המשימה אפשר לבחור גם חזרה חודשית לפי התאריך העברי.'
    }
    @{
        Title = 'הכפתורים למעלה'
        Text = "מימין לשמאל: חיפוש (Ctrl+F), לוח חודשי, נעיצה שמשאירה את החלון מעל כל התוכנות, מזעור וסגירה.`nגם אחרי הסגירה התוכנה ממשיכה לפעול ולהזכיר. פותחים אותה מחדש מהסמל שליד השעון."
        Target = { $script:HeaderBtns }
    }
    @{
        Title = 'התראות'
        Text = 'בשעה של המשימה קופץ חלון קטן בפינת המסך. אפשר לסמן ממנו שבוצע, או לדחות: לכמה דקות, לשעה או למחר בבוקר. משימה חשובה תזכיר שוב כל 10 דקות.'
        Try = @('הראו לי התראה לדוגמה', { Show-TourToast })
    }
    @{
        Title = 'הוספה מכל מקום'
        Text = 'גם כשעובדים בתוכנה אחרת, לחיצה על מקש הרווח יחד עם Ctrl ו-Alt פותחת שורת הוספה. כותבים משימה, לוחצים Enter וממשיכים לעבוד. Esc סוגר. אפשר לכבות את הקיצור בהגדרות.'
        Try = @('פתחו לי את השורה', { Show-QuickWindow })
    }
    @{
        Title = 'הגדרות'
        Text = "כאן בוחרים צליל ועוצמה, ערכת צבעים, גודל תצוגה, סיכום בוקר והפעלה עם ווינדוס.`nכאן גם נמצאים הסיכום השבועי, שחזור מגיבוי, ייבוא וייצוא ליומן, החיבור ל-Todoist ומחיקת כל המשימות."
        Target = { $script:SettingsBtn }
    }
    @{
        Title = 'זהו, מוכנים!'
        Text = 'אפשר לחזור למדריך בכל רגע מהכפתור המואר, ולבחור רק את הנושא שמעניין אתכם. בהצלחה!'
        Target = { $script:GuideBtn }
    }
)

function Show-GuideMenu {
    $entries = @(, @('הסיור המלא', 0))
    for ($i = 1; $i -lt $script:TourSteps.Count - 1; $i++) { $entries += , @($script:TourSteps[$i].Title, $i) }
    Show-Menu $script:GuideBtn $entries { Start-Tour ([int]$this.Tag) }
}

function Start-Tour([int]$step) {
    $script:SettingsPopup.IsOpen = $false
    $script:SearchWrap.Visibility = 'Collapsed'
    $script:SearchBox.Text = ''
    $script:CatFilter = ''
    $script:TourLayer.Visibility = 'Visible'
    if ($null -eq $script:TourTimer) {
        # Follows the lit control when the list changes, scrolls or is resized.
        $script:TourTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:TourTimer.Interval = [TimeSpan]::FromMilliseconds(200)
        $script:TourTimer.Add_Tick({ try { Update-Tour } catch { Write-Log ('Tour: ' + $_.Exception.Message); Stop-Tour } })
    }
    $script:TourTimer.Start()
    Show-TourStep $step
}

function Stop-Tour {
    if ($script:TourStep -lt 0) { return }
    $script:TourStep = -1
    $script:TourTimer.Stop()
    $script:TourLayer.Visibility = 'Collapsed'
    if (Test-TourExample $script:QuickBox.Text) { $script:QuickBox.Clear() }
    Remove-PracticeTasks
    Refresh-List
}

function Show-TourStep([int]$index) {
    if ($index -ge $script:TourSteps.Count) { Stop-Tour; return }
    $script:TourStep = [math]::Max(0, $index)
    $step = $script:TourSteps[$script:TourStep]
    if (Test-TourExample $script:QuickBox.Text) { $script:QuickBox.Clear() }
    $script:TourKnown = @($script:Tasks | ForEach-Object { $_.Id })
    $script:TourTitle.Text = $step.Title
    $script:TourText.Text = $step.Text
    $script:TourDone.Visibility = 'Collapsed'
    $script:TourCount.Text = "$($script:TourStep + 1) מתוך $($script:TourSteps.Count)"
    $script:TourPrevBtn.Visibility = if ($script:TourStep -eq 0) { 'Collapsed' } else { 'Visible' }
    $script:TourNextBtn.Content = if ($script:TourStep -eq 0) { 'מתחילים' } elseif ($script:TourStep -eq $script:TourSteps.Count - 1) { 'סיום' } else { 'הבא' }
    $script:TourTries.Children.Clear()
    foreach ($text in @($step.Examples | Where-Object { $_ })) {
        Add-TourButton $text $text { $script:QuickBox.Text = [string]$this.Tag; $script:QuickBox.CaretIndex = $script:QuickBox.Text.Length; [void]$script:QuickBox.Focus() }
    }
    if ($step.Try) { Add-TourButton $step.Try[0] '' $step.Try[1] }
    if ($step.Enter) { & $step.Enter }
    $script:TourAt = $null
    $script:Window.UpdateLayout()
    Update-Tour
    [void]$script:TourNextBtn.Focus()
}

function Add-TourButton([string]$label, $tag, [scriptblock]$onClick) {
    $text = New-Object System.Windows.Controls.TextBlock
    $text.Text = $label
    $text.TextWrapping = 'Wrap'
    $b = New-Object System.Windows.Controls.Button
    $b.Content = $text
    $b.Tag = $tag
    $b.FontSize = 13
    $b.Padding = New-Object System.Windows.Thickness(12, 6, 12, 6)
    $b.Margin = New-Object System.Windows.Thickness(0, 6, 0, 0)
    $b.HorizontalAlignment = 'Left'
    $b.Style = $script:Window.FindResource('FilterStyle')
    $b.SetResourceReference([System.Windows.Controls.Control]::BackgroundProperty, 'T_TINT')
    $b.SetResourceReference([System.Windows.Controls.Control]::ForegroundProperty, 'T_ACCENT')
    $b.Add_Click($onClick)
    $script:TourTries.Children.Add($b) > $null
}

# Moves the hole and the card to the lit control. Does nothing when nothing moved.
function Update-Tour {
    if ($script:TourStep -lt 0) { return }
    $step = $script:TourSteps[$script:TourStep]
    if ($step.Done -and $script:TourDone.Visibility -ne 'Visible' -and (& $step.Done)) {
        $script:TourDone.Text = $step.DoneText
        $script:TourDone.Visibility = 'Visible'
        $script:TourAt = $null
    }
    $layer = $script:TourLayer
    $width = $layer.ActualWidth
    $height = $layer.ActualHeight
    if ($width -le 0) { return }
    $hole = [System.Windows.Rect]::Empty
    $el = if ($script:UndoBar.Visibility -eq 'Visible') { $script:UndoBar } elseif ($step.Target) { & $step.Target } else { $null }
    if ($null -ne $el -and $el.IsVisible) {
        $hole = $el.TransformToVisual($layer).TransformBounds((New-Object System.Windows.Rect($el.RenderSize)))
        $hole.Inflate(4, 4)
        if ($script:TaskList.IsAncestorOf($el)) {
            # A card that is partly scrolled away is lit only where it shows.
            $hole.Intersect($script:TaskList.TransformToVisual($layer).TransformBounds((New-Object System.Windows.Rect($script:TaskList.RenderSize))))
        }
    }
    $at = "$hole|$width|$height"
    if ($at -eq $script:TourAt) { return }
    $script:TourAt = $at

    $all = New-Object System.Windows.Media.RectangleGeometry((New-Object System.Windows.Rect(0, 0, $width, $height)))
    $card = $script:TourCard
    $card.Margin = New-Object System.Windows.Thickness(0)
    $card.Measure((New-Object System.Windows.Size($width, [double]::PositiveInfinity)))
    $cardHeight = $card.DesiredSize.Height
    if ($hole.IsEmpty) {
        $script:TourShade.Data = $all
        $script:TourRing.Visibility = 'Collapsed'
        $top = ($height - $cardHeight) / 2
    } else {
        $cut = New-Object System.Windows.Media.RectangleGeometry($hole, 12, 12)
        $script:TourShade.Data = New-Object System.Windows.Media.CombinedGeometry([System.Windows.Media.GeometryCombineMode]::Exclude, $all, $cut)
        $script:TourRing.Visibility = 'Visible'
        $script:TourRing.Width = $hole.Width
        $script:TourRing.Height = $hole.Height
        $script:TourRing.Margin = New-Object System.Windows.Thickness($hole.X, $hole.Y, 0, 0)
        $top = $hole.Bottom + 10
        if ($top + $cardHeight -gt $height - 8) { $top = $hole.Top - 10 - $cardHeight }
        # No room on either side: keep to the edge that hides less of the control.
        if ($top -lt 8) { $top = if ($hole.Top + $hole.Bottom -gt $height) { 8 } else { $height - $cardHeight - 8 } }
    }
    $card.Margin = New-Object System.Windows.Thickness(0, [math]::Max(0, $top), 0, 0)
}

function Test-TourExample([string]$text) {
    foreach ($step in $script:TourSteps) { if (@($step.Examples) -contains $text -and $text) { return $true } }
    return $false
}

function Test-TourAdded {
    return @($script:Tasks | Where-Object { $script:TourKnown -notcontains $_.Id }).Count -gt 0
}

function Get-TourTaskCard {
    $view = @($script:TaskList.ItemsSource | Where-Object { $_ -and $_.Practice }) | Select-Object -First 1
    if ($null -eq $view) { return $null }
    $item = $script:TaskList.ItemContainerGenerator.ContainerFromItem($view)
    if ($null -eq $item -or [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($item) -eq 0) { return $null }
    $presenter = [System.Windows.Media.VisualTreeHelper]::GetChild($item, 0)
    if ([System.Windows.Media.VisualTreeHelper]::GetChildrenCount($presenter) -eq 0) { return $null }
    return [System.Windows.Media.VisualTreeHelper]::GetChild($presenter, 0).Children[1]
}

# The steps about a task card work on a practice task, never on a real one.
function Open-TourTask {
    $script:FiltToday.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
    if ($null -eq (@($script:TaskList.ItemsSource | Where-Object { $_ -and $_.Practice }) | Select-Object -First 1)) {
        Add-TaskFromText $script:TourSteps[1].Examples[0]
    }
    $view = @($script:TaskList.ItemsSource | Where-Object { $_ -and $_.Practice }) | Select-Object -First 1
    if ($null -ne $view) { $script:TaskList.ScrollIntoView($view) }
}

function Show-TourToast {
    Open-TourTask
    $t = @($script:Tasks | Where-Object { $_.Practice -and (Test-TodayTask $_) }) | Select-Object -First 1
    if ($null -eq $t) { return }
    foreach ($win in @($script:OpenToasts)) { if ($null -ne $win.Tag -and @($win.Tag.TaskIds) -contains $t.Id) { return } }
    if (Test-TaskDone $t) { Mark-TaskDone $t.Id $false }
    Show-Notifications @($t)
}

function Remove-PracticeTasks {
    # A practice task that the user renamed has become a real one.
    $titles = @(foreach ($step in $script:TourSteps) { foreach ($text in @($step.Examples | Where-Object { $_ })) { (ConvertFrom-QuickText $text).Title } })
    $gone = @($script:Tasks | Where-Object { $_.Practice -and $titles -contains $_.Title } | ForEach-Object { [string]$_.Id })
    if ($null -ne $script:Undo -and $script:Undo.Task.Practice) { Hide-UndoBar }
    if ($gone.Count -eq 0) { return }
    foreach ($win in @($script:OpenToasts)) {
        if (@($win.Tag.TaskIds | Where-Object { $gone -contains $_ }).Count -gt 0) { Close-Toast $win }
    }
    foreach ($id in $gone) { if ($script:Snoozed.ContainsKey($id)) { $script:Snoozed.Remove($id) } }
    $script:Tasks = @($script:Tasks | Where-Object { $gone -notcontains [string]$_.Id })
    Save-Tasks
    Save-Settings
}

# Enlarges the whole window, not only the text, so nothing is cut off.
function Set-Scale([int]$percent) {
    $win = $script:Window
    $area = Get-WorkArea ([System.Windows.Forms.Screen]::PrimaryScreen)
    $k = $percent / 100.0
    $old = $win.Content.LayoutTransform.Value.M11
    $win.Content.LayoutTransform = New-Object System.Windows.Media.ScaleTransform($k, $k)
    $script:SettingsPopup.Child.LayoutTransform = New-Object System.Windows.Media.ScaleTransform($k, $k)
    $script:SettingsScroll.MaxHeight = [math]::Max(200, $area.Height / $k - 200)
    $bottom = $win.Top + $win.Height
    # Computed first: raising the minimum already resizes the window.
    $minW = 340 * $k
    $minH = [math]::Min(500 * $k, $area.Height)
    $w = [math]::Max($minW, $win.Width / $old * $k)
    $h = [math]::Max($minH, [math]::Min($win.Height / $old * $k, $area.Height))
    $win.MinWidth = $minW
    $win.MinHeight = $minH
    $win.Width = $w
    $win.Height = $h
    # It grows upwards, away from the taskbar.
    $win.Top = [math]::Max($area.Top, $bottom - $win.Height)
    $script:UiScale = $percent
}

function Show-MainWindow {
    if ($script:Window.WindowState -eq 'Minimized') { $script:Window.WindowState = 'Normal' }
    $script:Window.Show()
    Refresh-List
    $script:Window.Activate()
}

function New-TrayIcon {
    $icon = Create-AppIcon
    $ni = New-Object System.Windows.Forms.NotifyIcon
    $ni.Icon = $icon
    $ni.Text = 'משימות יומיות'
    $ni.Visible = $true
    $menu = New-Object System.Windows.Forms.ContextMenuStrip
    $openItem = New-Object System.Windows.Forms.ToolStripMenuItem('פתיחת התוכנה')
    $openItem.Add_Click({ Show-MainWindow })
    $updateItem = New-Object System.Windows.Forms.ToolStripMenuItem('בדיקת עדכונים')
    $updateItem.Add_Click({ Show-MainWindow; Start-UpdateCheck -Manual })
    $menu.Items.Add($updateItem) > $null
    $exitItem = New-Object System.Windows.Forms.ToolStripMenuItem('יציאה')
    $exitItem.Add_Click({ Exit-App })
    $menu.Items.Add($openItem) > $null
    $menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)) > $null
    $menu.Items.Add($exitItem) > $null
    $ni.ContextMenuStrip = $menu
    $ni.Add_DoubleClick({ Show-MainWindow })
    $script:Tray = $ni
}

function Exit-App {
    if ($script:Exiting) { return }
    $script:Exiting = $true
    try { Stop-Tour } catch {}
    try { Save-Tasks } catch {}
    try { Save-Settings } catch {}
    try { if ($null -ne $script:Hotkey) { $script:Hotkey.Unregister() } } catch {}
    try { $script:Tray.Visible = $false; $script:Tray.Dispose() } catch {}
    try {
        if ($null -ne $script:Window -and $script:Window.IsLoaded) {
            $script:Window.Close()
        }
    } catch {}
    try { $script:App.Shutdown() } catch {}
}

function Init-App {
    Load-Settings
    Write-Log ("boot v$($script:AppVersion) args=[$($script:BootArgs)] autostart=$($script:AutoStart) startmin=$($script:StartMinimized) ps=$($PSVersionTable.PSVersion)")
    # Leftover from an old failed atomic write - harmless, but keep the folder clean.
    try {
        $stale = $script:DataFile + '.tmp'
        if (Test-Path -LiteralPath $stale) { Remove-Item -LiteralPath $stale -Force -ErrorAction SilentlyContinue }
    } catch {}
    Ensure-AutoStartArgs
    $script:App = [System.Windows.Application]::New()
    Apply-Theme
    New-SharedStyles
    Ensure-AllSounds
    $script:App.ShutdownMode = 'OnExplicitShutdown'
    $script:App.Add_Exit({ Save-Tasks })
    # An error inside the UI must be logged, never swallowed - but a cosmetic glitch
    # should not nag the user on every launch, so the dialog shows once per session.
    $script:App.Add_DispatcherUnhandledException({
        param($s, $e)
        try {
            $d = [string]$e.Exception.Message + "`r`n" + [string]$e.Exception.StackTrace
            Write-Log ('Unhandled UI error: ' + $d)
            if (-not $script:UiErrorShown) {
                $script:UiErrorShown = $true
                Show-FatalError $d 'משימות יומיות נתקלה בשגיאה פנימית. התוכנה ממשיכה לרוץ, אבל אם משהו מתנהג מוזר - שלחו בבקשה את קובץ הלוג.'
            }
        } catch {}
        $e.Handled = $true
    })

    $xamlBytes = [System.Text.Encoding]::UTF8.GetBytes((Resolve-ThemeXaml $script:MainXaml))
    $xamlStream = New-Object System.IO.MemoryStream
    $xamlStream.Write($xamlBytes, 0, $xamlBytes.Length)
    $xamlStream.Position = 0
    $xamlReader = New-Object System.Xml.XmlTextReader($xamlStream)
    $win = [System.Windows.Markup.XamlReader]::Load($xamlReader)
    $script:Window = $win

    $script:QuickBox = $win.FindName('QuickBox')
    $script:SearchBox = $win.FindName('SearchBox')
    $script:SearchWrap = $win.FindName('SearchWrap')
    $script:SearchClearBtn = $win.FindName('SearchClearBtn')
    $script:AddBtn = $win.FindName('AddBtn')
    $script:FiltToday = $win.FindName('FiltToday')
    $script:FiltTomorrow = $win.FindName('FiltTomorrow')
    $script:FiltWeek = $win.FindName('FiltWeek')
    $script:FiltAll = $win.FindName('FiltAll')
    $script:FiltSomeday = $win.FindName('FiltSomeday')
    $script:CatBtn = $win.FindName('CatBtn')
    $script:CatBtn.Add_Click({
        $entries = @(, @('הכל', ''))
        foreach ($c in @(Get-Categories)) { $entries += , @($c, $c) }
        Show-Menu $script:CatBtn $entries { $script:CatFilter = [string]$this.Tag; Refresh-List }
    })
    $win.FindName('MonthBtn').Add_Click({ Show-MonthDialog })
    $script:TaskList = $win.FindName('TaskList')
    $script:EmptyMsg = $win.FindName('EmptyMsg')
    $script:UndoBar = $win.FindName('UndoBar')
    $script:UndoText = $win.FindName('UndoText')
    $win.FindName('UndoBtn').Add_Click({ Undo-Remove })
    $script:HeroText = $win.FindName('HeroText')
    $script:HeroBar = $win.FindName('HeroBar')
    $script:HeroPct = $win.FindName('HeroPct')
    $script:HeroStreak = $win.FindName('HeroStreak')
    $script:HeroHint = $win.FindName('HeroHint')
    $script:HeroArc = $win.FindName('HeroArc')
    $script:HeroBar.Add_ValueChanged({ Set-RingValue $this.Value })
    $script:FilterSummary = $win.FindName('FilterSummary')
    $script:TopDate = $win.FindName('TopDate')
    $script:SearchToggleBtn = $win.FindName('SearchToggleBtn')
    $script:DlgOverlay = $win.FindName('DlgOverlay')
    $script:DlgContent = $win.FindName('DlgContent')
    $script:DlgMsgContent = $win.FindName('DlgMsgContent')
        $script:SettingsBtn = $win.FindName('SettingsBtn')
    $script:SettingsPopup = $win.FindName('SettingsPopup')
    $script:SoundBtn = $script:SettingsPopup.FindName('SoundBtn')
    $minBtn = $win.FindName('MinBtn')
    $script:PinBtn = $win.FindName('PinBtn')
    foreach ($n in 'HeaderBtns', 'QuickArea', 'FilterBar', 'MonthBtn', 'GuideBtn', 'TourLayer', 'TourShade', 'TourRing', 'TourCard', 'TourTitle', 'TourText', 'TourTries', 'TourDone', 'TourCount', 'TourNextBtn', 'TourPrevBtn', 'TourCloseBtn') {
        Set-Variable -Name $n -Value $win.FindName($n) -Scope Script
    }
    $script:GuideBtn.Add_Click({ Show-GuideMenu })
    $script:TourNextBtn.Add_Click({ Show-TourStep ($script:TourStep + 1) })
    $script:TourPrevBtn.Add_Click({ Show-TourStep ($script:TourStep - 1) })
    $script:TourCloseBtn.Add_Click({ Stop-Tour })
    $closeBtn = $win.FindName('CloseBtn')
    $script:AppIconImg = $win.FindName('AppIconImg')

    # The settings checkboxes live inside the settings popup (its own namescope),
    # so they are resolved through the popup itself.
    $script:AutoStartCheck = $script:SettingsPopup.FindName('AutoStartCheck')
    $script:StartMinCheck = $script:SettingsPopup.FindName('StartMinCheck')
    $script:FullscreenToastsCheck = $script:SettingsPopup.FindName('FullscreenToastsCheck')
    $script:SettingsPopup.PlacementTarget = $script:SettingsBtn
    $script:SettingsBtn.Add_Click({
        if ($script:SettingsBtn.IsChecked) { $script:SettingsPopup.IsOpen = $true }
        else { $script:SettingsPopup.IsOpen = $false }
    })
    # While it is open the button ignores the mouse, or a click on it would close and reopen the panel.
    $script:SettingsPopup.Add_Opened({ $script:SettingsBtn.IsHitTestVisible = $false })
    $script:SettingsPopup.Add_Closed({
        $script:SettingsBtn.IsChecked = $false
        [void]$script:Window.Dispatcher.BeginInvoke([Action]{ $script:SettingsBtn.IsHitTestVisible = $true }, [System.Windows.Threading.DispatcherPriority]::Input)
    })
    $script:SettingsPopup.FindName('SettingsCloseBtn').Add_Click({ $script:SettingsPopup.IsOpen = $false })
    $script:SettingsPopup.Child.Add_PreviewKeyDown({
        param($s, $e)
        if ($e.Key -eq 'Escape' -and -not $script:SoundPickCombo.IsDropDownOpen) { $script:SettingsPopup.IsOpen = $false; $e.Handled = $true }
    })
    foreach ($n in 'General', 'Alerts', 'View', 'Tools') {
        $script:SettingsPopup.FindName("Tab$n").Add_Checked({
            foreach ($x in 'General', 'Alerts', 'View', 'Tools') {
                $script:SettingsPopup.FindName("Settings$x").Visibility = if ($this.Name -eq "Tab$x") { 'Visible' } else { 'Hidden' }
            }
            $script:SettingsScroll.ScrollToTop()
        })
    }

    $script:SearchBox.Text = ''
    $script:SearchBox.ToolTip = 'חיפוש בין המשימות לפי שם או תיאור'
    $script:SearchWrap.Visibility = 'Collapsed'
    $script:QuickBox.ToolTip = 'הוספה מהירה: כתבו משימה, אופציונלי עם שעה ויום (לדוגמה: שיחת טלפון מחר 09:30, או: לקחת ויטמין כל יום 08:00) ולחצו Enter. אפשר להוסיף #קטגוריה, סימן ! למשימה חשובה, או את המילה מתישהו'
    $script:QuickHint = $win.FindName('QuickHint')

    $addHandler = [System.Windows.RoutedEventHandler]{ param($s, $e) Handle-ListClick $s $e }
    $script:TaskList.AddHandler([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent, $addHandler)
    Enable-ListDragReorder

    function Update-SoundButton {
        if ($script:SoundEnabled) {
            $script:SoundBtn.Content = [string][char]0xE767
            $script:SoundBtn.ToolTip = 'צליל התראות: מופעל'
        } else {
            $script:SoundBtn.Content = [string][char]0xE74F
            $script:SoundBtn.ToolTip = 'צליל התראות: כבוי'
        }
    }
    Update-SoundButton
    $script:SoundBtn.Add_Click({
        $script:SoundEnabled = -not $script:SoundEnabled
        Update-SoundButton
        Save-Settings
    })
    $minBtn.Add_Click({ $script:Window.WindowState = 'Minimized' })
    Update-PinButton
    $script:PinBtn.Add_Click({
        $script:Pinned = -not $script:Pinned
        Update-PinButton
        Save-Settings
    })
    $closeBtn.Add_Click({ $script:Window.Hide() })
    function Open-DetailedDialog {
        $text = $script:QuickBox.Text.Trim()
        # The text moves into the detailed dialog - the quick box starts clean.
        $script:QuickBox.Clear()
        if ($text) { $q = ConvertFrom-QuickText $text; Show-TaskDialog $null $q.Title '' $q }
        else { Show-TaskDialog $null }
    }
    $script:AddBtn.Add_Click({ Open-DetailedDialog })
    $script:AddBtn.Add_KeyDown({
        if ($_.Key -eq 'Enter') { $_.Handled = $true; Open-DetailedDialog }
    })
    $script:QuickBox.Add_KeyDown({
        if ($_.Key -eq 'Enter') { $_.Handled = $true; Add-QuickTask }
    })
    $script:SearchBox.Add_TextChanged({
        Refresh-List
    })
    $script:SearchBox.Add_KeyDown({
        if ($_.Key -eq 'Escape') {
            $_.Handled = $true
            $script:SearchWrap.Visibility = 'Collapsed'
            $script:SearchBox.Text = ''
            Refresh-List
        }
    })
    $script:SearchClearBtn.Add_Click({
        $script:SearchWrap.Visibility = 'Collapsed'
        $script:SearchBox.Text = ''
        Refresh-List
    })
    $script:SearchToggleBtn.Add_Click({
        if ($script:SearchWrap.Visibility -eq 'Collapsed') {
            $script:SearchWrap.Visibility = 'Visible'
            $script:SearchBox.Focus()
        } else {
            $script:SearchWrap.Visibility = 'Collapsed'
            $script:SearchBox.Text = ''
            Refresh-List
        }
    })
    $win.Add_PreviewKeyDown({ Invoke-KeyScroll $_ })
    [System.Windows.EventManager]::RegisterClassHandler([System.Windows.Controls.ScrollViewer], [System.Windows.UIElement]::MouseWheelEvent,
        [System.Windows.Input.MouseWheelEventHandler]{ param($s, $e) Invoke-WheelScroll $s $e })
    $win.Add_KeyDown({
        if ($_.Key -eq 'F' -and ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control)) {
            $_.Handled = $true
            if ($script:SearchWrap.Visibility -eq 'Collapsed') { $script:SearchWrap.Visibility = 'Visible' }
            $script:SearchBox.Focus()
        }
        elseif ($_.Key -eq 'Escape' -and $script:TourStep -ge 0 -and $script:DlgOverlay.Visibility -ne 'Visible') { $_.Handled = $true; Stop-Tour }
        elseif ($script:DlgOverlay.Visibility -eq 'Visible') {
            if ($_.Key -eq 'Escape') {
                $_.Handled = $true
                if ($script:DlgMsgContent.Visibility -eq 'Visible') {
                    $script:DlgResult = 'no'
                    $script:DlgMsgContent.Visibility = 'Collapsed'
                    if (-not $script:DlgMsgWasOpen) { $script:DlgOverlay.Visibility = 'Collapsed' }
                    if ($null -ne $script:DlgFrame) { $script:DlgFrame.Continue = $false; $script:DlgFrame = $null }
                } else {
                    Close-DialogOverlay
                }
            }
            elseif ($_.Key -eq 'Enter' -and ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control)) {
                $_.Handled = $true
                if ($script:DlgMsgContent.Visibility -ne 'Visible' -and $null -ne $script:DlgSaveAction) {
                    & $script:DlgSaveAction
                }
            }
        }
    })
    $script:QuickBox.Add_TextChanged({
        $script:QuickHint.Visibility = if ($script:QuickBox.Text.Length -gt 0) { 'Collapsed' } else { 'Visible' }
    })

    function Update-FilterButtons {
        $map = @{
            'today' = $script:FiltToday
            'tomorrow' = $script:FiltTomorrow
            'week' = $script:FiltWeek
            'all' = $script:FiltAll
            'someday' = $script:FiltSomeday
        }
        foreach ($k in $map.Keys) {
            if ($k -eq $script:Filter) {
                $map[$k].Background = Get-Brush '#4F46E5'
                $map[$k].Foreground = Get-Brush '#FFFFFF'
            } else {
                $map[$k].Background = Get-Brush $script:SurfaceCard
                $map[$k].Foreground = Get-Brush '#374151'
            }
        }
    }

    function Update-ThemeButtons {
        $map = @{ 'auto' = $script:ThemeAutoBtn; 'light' = $script:ThemeLightBtn; 'dark' = $script:ThemeDarkBtn }
        foreach ($k in $map.Keys) {
            if ($k -eq $script:ThemeMode) {
                $map[$k].Background = Get-Brush '#4F46E5'
                $map[$k].Foreground = Get-Brush '#FFFFFF'
            } else {
                $map[$k].Background = [System.Windows.Media.Brushes]::Transparent
                $map[$k].Foreground = Get-Brush '#374151'
            }
        }
    }
    $script:SettingsScroll = $script:SettingsPopup.FindName('SettingsScroll')
    $script:SettingsPopup.FindName('TabGeneral').IsChecked = $true
    function Update-ScaleButtons {
        foreach ($n in 100, 115, 130) {
            $b = $script:SettingsPopup.FindName("Scale${n}Btn")
            $on = $n -eq $script:UiScale
            $b.Background = if ($on) { Get-Brush '#4F46E5' } else { [System.Windows.Media.Brushes]::Transparent }
            $b.Foreground = Get-Brush $(if ($on) { '#FFFFFF' } else { '#374151' })
        }
    }
    Update-ScaleButtons
    foreach ($n in 100, 115, 130) {
        $b = $script:SettingsPopup.FindName("Scale${n}Btn")
        $b.Tag = $n
        $b.Add_Click({ Set-Scale ([int]$this.Tag); Update-ScaleButtons; Save-Settings })
    }
    $script:HotkeyCheck = $script:SettingsPopup.FindName('HotkeyCheck')
    if ($script:HotkeyOn) { $script:HotkeyCheck.IsChecked = Set-Hotkey $true }
    $script:HotkeyCheck.Add_Click({
        $script:HotkeyOn = $script:HotkeyCheck.IsChecked -eq $true
        if (-not (Set-Hotkey $script:HotkeyOn)) {
            $script:HotkeyCheck.IsChecked = $false
            $script:SettingsPopup.IsOpen = $false
            [void](Show-MessageDialog 'הקיצור Ctrl+Alt+רווח כבר בשימוש של תוכנה אחרת.' 'הוספה מהירה')
        }
        Save-Settings
    })
    $script:HebrewCheck = $script:SettingsPopup.FindName('HebrewCheck')
    $script:HebrewCheck.IsChecked = $script:HebrewOn
    $script:HebrewCheck.Add_Click({ $script:HebrewOn = $script:HebrewCheck.IsChecked -eq $true; Save-Settings; Refresh-List })
    $script:MorningCheck = $script:SettingsPopup.FindName('MorningCheck')
    $script:MorningCheck.IsChecked = $script:MorningOn
    $script:MorningCheck.Add_Click({ $script:MorningOn = $script:MorningCheck.IsChecked -eq $true; Save-Settings })

    function Refresh-Theme {
        Apply-Theme
        Update-ScaleButtons
        Update-ThemeButtons
        Update-FilterButtons
        Update-PinButton
        Refresh-List
    }
    function Set-ThemeMode($mode) {
        $script:ThemeMode = $mode
        Save-Settings
        Refresh-Theme
    }

    $script:Filter = 'today'
    Update-FilterButtons
    $script:FiltToday.Add_Click({ $script:Filter = 'today'; Update-FilterButtons; Refresh-List })
    $script:FiltTomorrow.Add_Click({ $script:Filter = 'tomorrow'; Update-FilterButtons; Refresh-List })
    $script:FiltWeek.Add_Click({ $script:Filter = 'week'; Update-FilterButtons; Refresh-List })
    $script:FiltAll.Add_Click({ $script:Filter = 'all'; Update-FilterButtons; Refresh-List })
    $script:FiltSomeday.Add_Click({ $script:Filter = 'someday'; Update-FilterButtons; Refresh-List })

    $autoOn = Test-Path -LiteralPath (Get-StartupShortcut)
    $script:AutoStartCheck.IsChecked = $autoOn
    $script:AutoStartCheck.Add_Click({ Set-AutoStart ($script:AutoStartCheck.IsChecked -eq $true) })
    $script:StartMinCheck.IsChecked = $script:StartMinimized
    $script:StartMinCheck.Add_Click({
        $script:StartMinimized = ($script:StartMinCheck.IsChecked -eq $true)
        Save-Settings
    })
    $script:FullscreenToastsCheck.IsChecked = $script:ShowToastsFullscreen
    $script:FullscreenToastsCheck.Add_Click({
        $script:ShowToastsFullscreen = ($script:FullscreenToastsCheck.IsChecked -eq $true)
        Save-Settings
    })

    # Sound picker (inside the settings popup - its own namescope, like the checkboxes above).
    $script:SoundPickCombo = $script:SettingsPopup.FindName('SoundPickCombo')
    $script:SoundPreviewBtn = $script:SettingsPopup.FindName('SoundPreviewBtn')
    $script:SoundVolumeSlider = $script:SettingsPopup.FindName('SoundVolumeSlider')
    $script:SoundVolumeLabel = $script:SettingsPopup.FindName('SoundVolumeLabel')
    foreach ($p in Get-SoundProfiles) {
        $item = New-Object System.Windows.Controls.ComboBoxItem
        $item.Content = $p.Name
        $item.Tag = $p.Id
        $script:SoundPickCombo.Items.Add($item) > $null
    }
    $selIdx = 0
    for ($i = 0; $i -lt $script:SoundPickCombo.Items.Count; $i++) {
        if ([string]$script:SoundPickCombo.Items[$i].Tag -eq [string]$script:NotifySound) { $selIdx = $i; break }
    }
    $script:SoundPickCombo.SelectedIndex = $selIdx
    $script:SoundPickCombo.Add_SelectionChanged({
        try {
            $item = $script:SoundPickCombo.SelectedItem
            if ($null -eq $item) { return }
            $script:NotifySound = [string]$item.Tag
            Save-Settings
            Play-NotifySound $script:NotifySound
        } catch { Write-Log ('SoundPickCombo: ' + $_.Exception.Message) }
    })
    # Preview button: first click plays the selected sound, click again while it is
    # still playing stops it (a toggle, not a replay).
    $script:SoundPreviewBtn.Add_Click({
        try {
            if ($script:NotifyPlaying) {
                $p = Get-NotifyPlayer
                if ($null -ne $p) {
                    try { $p.Stop() } catch {}
                    try { $p.Close() } catch {}
                }
                $script:NotifyPlaying = $false
                return
            }
            Play-NotifySound $script:NotifySound
        } catch { Write-Log ('SoundPreviewBtn: ' + $_.Exception.Message) }
    })
    $script:SoundVolumeSlider.Value = [double]$script:NotifyVolume
    $script:SoundVolumeLabel.Text = ([string][int]$script:NotifyVolume + '%')
    $script:SoundVolumeSlider.Add_ValueChanged({
        try {
            $v = [int]$script:SoundVolumeSlider.Value
            $script:NotifyVolume = $v
            $script:SoundVolumeLabel.Text = ([string]$v + '%')
            $p = Get-NotifyPlayer
            if ($null -ne $p) { $p.Volume = [math]::Max(0.0, [math]::Min(1.0, $v / 100.0)) }
            Save-Settings
        } catch { Write-Log ('SoundVolumeSlider: ' + $_.Exception.Message) }
    })
    $script:ThemeAutoBtn = $win.FindName('ThemeAutoBtn')
    $script:ThemeLightBtn = $win.FindName('ThemeLightBtn')
    $script:ThemeDarkBtn = $win.FindName('ThemeDarkBtn')
    Update-ThemeButtons
    $script:ThemeAutoBtn.Add_Click({ Set-ThemeMode 'auto' })
    $script:ThemeLightBtn.Add_Click({ Set-ThemeMode 'light' })
    $script:ThemeDarkBtn.Add_Click({ Set-ThemeMode 'dark' })
    Initialize-Integrations

    # Credit footer: clicking the studio name opens the homepage.
    $creditLink = $script:SettingsPopup.FindName('CreditSiteLink')
    if ($null -ne $creditLink) {
        $creditLink.Add_Click({
            try { Start-Process 'https://digital.levtov.uk/' } catch { Write-Log ('CreditSiteLink: ' + $_.Exception.Message) }
        })
    }

    $win.Add_Closing({
        param($s, $e)
        if (-not $script:Exiting) {
            $e.Cancel = $true
            $script:Window.Hide()
        }
    })

    Load-Tasks
    # Left behind only if the app was stopped in the middle of the guide.
    Remove-PracticeTasks
    Backup-Tasks
    Ensure-FirstRunSample
    $missed = @(Initialize-Notified)
    Refresh-List

    $tickTimer = New-Object System.Windows.Threading.DispatcherTimer
    $tickTimer.Interval = [TimeSpan]::FromSeconds(20)
    $tickTimer.Add_Tick({ On-Tick })
    $tickTimer.Start()

    try { $script:ShowEvent = New-Object System.Threading.EventWaitHandle($false, 'AutoReset', 'Global\DailyTasksApp_Show') } catch { $script:ShowEvent = $null }
    if ($null -ne $script:ShowEvent) {
        $showTimer = New-Object System.Windows.Threading.DispatcherTimer
        $showTimer.Interval = [TimeSpan]::FromMilliseconds(400)
        $showTimer.Add_Tick({
            if ($null -ne $script:ShowEvent -and $script:ShowEvent.WaitOne(0)) {
                Show-MainWindow
                # Acknowledge the request so the launcher can tell a live instance
                # from a stale/hung one (and offer a restart instead of silence).
                try {
                    $ack = New-Object System.Threading.EventWaitHandle($false, 'AutoReset', 'Global\DailyTasksApp_ShowAck')
                    [void]$ack.Set()
                    $ack.Dispose()
                } catch {}
            }
        })
        $showTimer.Start()
    }
    Write-Log 'boot: window ready'

    $win.Icon = New-WinIcon
    if ($null -ne $script:AppIconImg) {
        $iconSrc = New-WpfIcon
        if ($null -ne $iconSrc) { $script:AppIconImg.Source = $iconSrc }
    }
    $wa = Get-WorkArea ([System.Windows.Forms.Screen]::PrimaryScreen)
    $win.Left = [double]$wa.Left
    $win.Top = $wa.Bottom - $win.Height
    Set-Scale $script:UiScale

    $hint = $win.FindName('TrayHint')
    if ($null -ne $hint) { $hint.Text = $hint.Text + " · גרסה $($script:AppVersion)" }
    Start-UpdateCheck

    $win.Add_Loaded({
        $root = $win.Content
        if ($null -eq $root -or $root.Tag -eq 'EntranceDone') { return }
        $root.Tag = 'EntranceDone'
        try {
            $t = New-Object System.Windows.Media.ScaleTransform(0.98, 0.98)
            $root.RenderTransform = $t
            $root.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0.5)
            $root.Opacity = 0
            $op = New-Object System.Windows.Media.Animation.DoubleAnimation(0, 1, [TimeSpan]::FromMilliseconds(180))
            $op.EasingFunction = New-Object System.Windows.Media.Animation.QuadraticEase
            $op.EasingFunction.EasingMode = 'EaseOut'
            $root.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $op)
            $ease = New-Object System.Windows.Media.Animation.QuadraticEase
            $ease.EasingMode = 'EaseOut'
            $scx = New-Object System.Windows.Media.Animation.DoubleAnimation(0.98, 1, [TimeSpan]::FromMilliseconds(220))
            $scy = New-Object System.Windows.Media.Animation.DoubleAnimation(0.98, 1, [TimeSpan]::FromMilliseconds(220))
            $scx.EasingFunction = $ease; $scy.EasingFunction = $ease
            $t.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $scx)
            $t.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleYProperty, $scy)
            # Failsafe: never let the window stay invisible if the fade somehow stalls.
            # The timer lives in the script scope on purpose - a local captured by the
            # tick delegate is $null once the enclosing scope is gone, which made this
            # timer throw "You cannot call a method on a null-valued expression" on
            # EVERY launch (silently, until v1.4.10 started reporting it).
            $script:EntranceTimer = New-Object System.Windows.Threading.DispatcherTimer
            $script:EntranceTimer.Interval = [TimeSpan]::FromMilliseconds(500)
            $script:EntranceTimer.Add_Tick({
                try { $script:Window.Content.Opacity = 1 } catch {}
                try { $script:EntranceTimer.Stop() } catch {}
            })
            $script:EntranceTimer.Start()
        } catch {}
        if ($script:TourPending) {
            $script:TourPending = $false
            [void]$script:Window.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::ApplicationIdle, [Action]{ Start-Tour 0 })
        }
    })

    # Manual launches (via the launcher's --show, or any start that is not the
    # Startup shortcut) always show the window; only an automatic boot start with
    # "start minimized" enabled keeps the window hidden in the tray.
    if (-not ($script:AutoStart -and $script:StartMinimized)) { $win.Show() }
    if ($missed.Count -gt 0) { Show-MissedToast $missed }
    if ($script:TasksBackup) { Show-FatalError "עותק של הקובץ נשמר כאן:`r`n$($script:TasksBackup)" 'לא ניתן היה לקרוא את קובץ המשימות, ולכן הרשימה ריקה.' }
    $script:App.Run()
}

try {
    New-TrayIcon
    Init-App
} catch {
    # Never exit silently: log the full failure and tell the user in plain Hebrew.
    $detail = [string]$_.Exception.Message
    try { if ($_.ScriptStackTrace) { $detail = $detail + "`r`n" + $_.ScriptStackTrace } } catch {}
    Write-Log ('FATAL startup: ' + $detail)
    Show-FatalError $detail
    exit 1
}

