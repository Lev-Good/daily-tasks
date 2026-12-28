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
$script:TodoistToken = ''
$script:Tasks = @(); $script:ThemeMode = 'light'; Refresh-Theme; Pump 500
$script:SettingsPopup.IsOpen = $true; Pump 500
try {
    Add-Type -AssemblyName System.Drawing
    $c = $script:SettingsPopup.Child; $a = $c.PointToScreen((New-Object System.Windows.Point(0, 0))); $z = $c.PointToScreen((New-Object System.Windows.Point($c.ActualWidth, $c.ActualHeight)))
    $x = [int][math]::Min($a.X, $z.X) - 60; $w = [int][math]::Abs($z.X - $a.X) + 120; $hh = [int]($z.Y - $a.Y) + 80
    $bmp = New-Object System.Drawing.Bitmap($w, $hh); $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($x, [int]$a.Y - 20, 0, 0, $bmp.Size)
    $m = New-Object IO.MemoryStream; $bmp.Save($m, [System.Drawing.Imaging.ImageFormat]::Png); $b = [Convert]::ToBase64String($m.ToArray())
    for ($i = 0; $i -lt $b.Length; $i += 8000) { Write-Host "IMG real $($b.Substring($i, [math]::Min(8000, $b.Length - $i)))" }
} catch { Write-Host "real: $_" }
foreach ($n in 'General', 'Alerts', 'View', 'Tools') { $script:SettingsPopup.FindName("Tab$n").IsChecked = $true; Pump 300; Shot "s$n" $script:SettingsPopup.Child }
$script:ThemeMode = 'dark'; Refresh-Theme; $script:TodoistToken = 'x'; Update-TodoistButtons; $script:SettingsPopup.IsOpen = $true; Pump 400
foreach ($n in 'Alerts', 'View', 'Tools') { $script:SettingsPopup.FindName("Tab$n").IsChecked = $true; Pump 300; Shot "d$n" $script:SettingsPopup.Child }
[Environment]::Exit(0)
