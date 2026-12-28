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
foreach ($p in @(Get-SoundProfiles) + $script:SuccessProfile) {
    $z = New-Object IO.MemoryStream; $g = New-Object IO.Compression.GZipStream($z, [IO.Compression.CompressionMode]::Compress)
    $b = [IO.File]::ReadAllBytes((Get-SoundPath $p.Id)); $g.Write($b, 0, $b.Length); $g.Dispose()
    $s = [Convert]::ToBase64String($z.ToArray())
    for ($i = 0; $i -lt $s.Length; $i += 8000) { Write-Host "WAV $($p.Id) $($s.Substring($i, [math]::Min(8000, $s.Length - $i)))" }
}
$script:Tasks = @(); $script:ThemeMode = 'light'; Refresh-Theme
foreach ($q in 'קניות לשבת 18:00 #בית', 'שיעור כל יום 20:00', 'סיום מסכת כ״ה בכסלו 20:00', 'אזכרה כל שנה ז׳ באדר 10:00') { Add-TaskFromText $q }
$script:Filter = 'all'; Refresh-List; Pump 1000; Shot 'main' $script:Window
function In($name, [scriptblock]$open) {
    $script:nm = $name
    $script:tt = New-Object System.Windows.Threading.DispatcherTimer; $script:tt.Interval = [TimeSpan]::FromMilliseconds(900)
    $script:tt.Add_Tick({ $script:tt.Stop(); Shot $script:nm $script:Window; $sv = $script:DlgOverlay.Children[1]; if ($sv.ScrollableHeight -gt 0) { $sv.ScrollToEnd(); Shot "$($script:nm)2" $script:Window }
        if ($script:DlgMsgContent.Visibility -eq 'Visible') { @($script:DlgMsgContent.Children)[-1].Children[0].RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) } else { Close-DialogOverlay } })
    $script:tt.Start(); & $open
}
$y = $script:Tasks[3]; $y.Date = '2026-02-24'
In 'dialog' { Show-TaskDialog $y }
In 'month' { Show-MonthDialog }
In 'reset' { Show-ResetDialog }
In 'delall' { Show-DeleteAllDialog }
$script:SearchWrap.Visibility = 'Visible'; Pump 300; Shot 'search' $script:Window
$script:SettingsPopup.IsOpen = $true; Pump 700; Shot 'settings' $script:SettingsPopup.Child
[Environment]::Exit(0)
