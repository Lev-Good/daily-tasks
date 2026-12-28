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
$script:Tasks = @(); $script:ThemeMode = 'light'; Refresh-Theme
foreach ($q in 'לשלם ארנונה 10:00', 'שיעור כל יום שלישי 20:00', 'ויטמין כל יום 18:00', 'שכירות כל חודש 19:00', 'למחוק אותי 21:00') { $script:QuickBox.Text = $q; Add-QuickTask }
$script:Tasks[0].Date = '2026-03-01'; $script:Tasks[1].Description = "להביא מחברת`nולהדפיס את הדפים"
Remove-Task $script:Tasks[4].Id
Pump 1500; Shot 'main' $script:Window
On-Tick; Show-Notifications @($script:Tasks[1]); Pump 1000
Shot 'toast' @($script:OpenToasts)[-1]
Set-ThemeMode 'dark'; Pump 1000; Shot 'dark' $script:Window
$script:tt = New-Object System.Windows.Threading.DispatcherTimer; $script:tt.Interval = [TimeSpan]::FromMilliseconds(1200)
$script:tt.Add_Tick({ $script:tt.Stop(); Shot 'dialog' $script:Window; Close-DialogOverlay })
$script:Tasks[1].Repeat = 'Interval'; $script:Tasks[1].Every = 3
$script:tt.Start(); Show-TaskDialog $script:Tasks[1]
Set-ThemeMode 'light'; $script:SettingsPopup.IsOpen = $true; Pump 800; Shot 'settings' $script:SettingsPopup.Child
[Environment]::Exit(0)
