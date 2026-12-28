function Shot($name, $el) {
    $el.UpdateLayout()
    $b = New-Object System.Windows.Media.Imaging.RenderTargetBitmap([int]($el.ActualWidth*1.5), [int]($el.ActualHeight*1.5), 144, 144, [System.Windows.Media.PixelFormats]::Pbgra32)
    $b.Render($el)
    $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($b))
    $ms = New-Object IO.MemoryStream; $enc.Save($ms)
    $s = [Convert]::ToBase64String($ms.ToArray())
    for ($i = 0; $i -lt $s.Length; $i += 4000) { Write-Host "IMG $name $($s.Substring($i, [math]::Min(4000, $s.Length - $i)))" }
}
function Pump($ms) { $script:pf = New-Object System.Windows.Threading.DispatcherFrame; $script:pt = New-Object System.Windows.Threading.DispatcherTimer; $script:pt.Interval = [TimeSpan]::FromMilliseconds($ms); $script:pt.Add_Tick({ $script:pt.Stop(); $script:pf.Continue = $false }); $script:pt.Start(); [System.Windows.Threading.Dispatcher]::PushFrame($script:pf) }
$global:FakeNow = [datetime]'2026-03-03T12:00:00'
function global:Get-Date { $global:FakeNow }
function ShotIn($name, [scriptblock]$open) {
    $script:nm = $name
    $script:tt = New-Object System.Windows.Threading.DispatcherTimer; $script:tt.Interval = [TimeSpan]::FromMilliseconds(1200)
    $script:tt.Add_Tick({ $script:tt.Stop(); Shot $script:nm $script:Window
        if ($script:DlgMsgContent.Visibility -eq 'Visible') { @($script:DlgMsgContent.Children)[-1].Children[0].RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) } else { Close-DialogOverlay } })
    $script:tt.Start(); & $open
}
$script:Tasks = @(); $script:ThemeMode = 'light'; Refresh-Theme
foreach ($q in 'קניות לשבת 18:00 #בית', 'להגיש דוח 16:00 #עבודה !', 'שיעור כל יום שלישי 20:00 #לימודים', 'שכירות כל חודש 19:00', 'לסדר ארון מתישהו') { Add-TaskFromText $q }
$script:Tasks[0].Steps = @([pscustomobject]@{ Text = 'חלב'; Done = '2026-03-03' }, [pscustomobject]@{ Text = 'לחם'; Done = '' })
$script:Tasks[2].Description = 'חומר הלימוד: https://www.example.com/lesson'
$script:Tasks[2].Created = '2026-01-01'; $script:Tasks[0].SnoozeDays = @('2026-03-02', '2026-03-03')
Refresh-List; Pump 1500; Shot 'main' $script:Window
ShotIn 'dialog' { Show-TaskDialog $script:Tasks[0] }
Set-ThemeMode 'dark'; Pump 500
ShotIn 'month' { Show-MonthDialog }
$script:Tasks[3].Completed = @{ '2026-03-01' = $true; '2026-02-27' = $true }
ShotIn 'week' { Show-WeekDialog }
$script:MorningOn = $true; $global:FakeNow = [datetime]'2026-03-03T08:01:00'; Show-MorningSummary (Get-Date); Pump 800
Shot 'morning' @($script:OpenToasts)[-1]
Show-QuickWindow; $script:QuickWinBox.Text = 'דוח מחר 10:00 #עבודה !'; Pump 300; if ($script:QuickWin) { Shot 'quick' $script:QuickWin }; Close-QuickWindow
Set-ThemeMode 'light'; Set-Scale 130; Pump 500; Shot 'big' $script:Window; Set-Scale 100
$script:SettingsPopup.IsOpen = $true; Pump 800; Shot 'settings' $script:SettingsPopup.Child
[Environment]::Exit(0)
