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
# Real input through Windows, not raised events.
Add-Type -Name U -Namespace W -MemberDefinition '[DllImport("user32")] public static extern void mouse_event(uint f, int x, int y, int d, IntPtr e); [DllImport("user32")] public static extern bool SetCursorPos(int x, int y); [DllImport("user32")] public static extern void keybd_event(byte k, byte s, uint f, IntPtr e);'
$script:Tasks = @(); foreach ($i in 1..30) { Add-TaskFromText "task$i 23:00" }
$script:Filter = 'all'; Refresh-List; $script:Window.Topmost = $true; $script:Window.Activate(); Pump 800
$sv = Get-TaskScrollViewer
$c = $script:TaskList.PointToScreen((New-Object System.Windows.Point(($script:TaskList.ActualWidth / 2), 100)))
[void][W.U]::SetCursorPos([int]$c.X, [int]$c.Y); Pump 300
[W.U]::mouse_event(0x800, 0, 0, -120, [IntPtr]::Zero); Pump 300; "REAL wheel step: $($sv.VerticalOffset)" | Write-Host
$sv.ScrollToTop(); Pump 200
for ($i = 0; $i -lt 40; $i++) { [W.U]::mouse_event(0x800, 0, 0, -6, [IntPtr]::Zero); Pump 8 }; Pump 200; "REAL 40 touch moves of 6 (2 steps): $($sv.VerticalOffset)" | Write-Host
$ev = New-Object System.Windows.Input.KeyEventArgs([System.Windows.Input.Keyboard]::PrimaryDevice, [System.Windows.PresentationSource]::FromVisual($script:Window), 0, 'Down')
$ev.RoutedEvent = [System.Windows.UIElement]::PreviewKeyDownEvent
$ev.Source = $script:Window; $Error.Clear()
Write-Host "REAL dbg mod=$([System.Windows.Input.Keyboard]::Modifiers) dlg=$($script:DlgOverlay.Visibility) tour=$($script:TourStep) root=$($ev.InputSource.RootVisual) same=$($ev.InputSource.RootVisual -eq $script:Window) org=$($ev.OriginalSource)"
Set-PSDebug -Trace 1; Invoke-KeyScroll $ev; Set-PSDebug -Trace 0
Write-Host "REAL dbg handled=$($ev.Handled) err=$($Error -join ' | ')"
$sv.ScrollToTop(); Pump 200
$f = [System.Windows.Input.Keyboard]::FocusedElement; "REAL focus: $f active=$($script:Window.IsActive)" | Write-Host
$x = $script:FiltAll.PointToScreen((New-Object System.Windows.Point(20, 10))); [void][W.U]::SetCursorPos([int]$x.X, [int]$x.Y); [W.U]::mouse_event(2,0,0,0,[IntPtr]::Zero); [W.U]::mouse_event(4,0,0,0,[IntPtr]::Zero); Pump 300
foreach ($k in 0x28, 0x28, 0x28) { [W.U]::keybd_event($k, 0, 1, [IntPtr]::Zero); [W.U]::keybd_event($k, 0, 3, [IntPtr]::Zero); Pump 100 }; "REAL 3 x down: $($sv.VerticalOffset)" | Write-Host
$g = @(Find-ListBoxItemAt $script:TaskList (New-Object System.Windows.Point(100, 100))); 
[void][W.U]::SetCursorPos([int]$c.X, [int]$c.Y); [W.U]::mouse_event(2,0,0,0,[IntPtr]::Zero); [W.U]::mouse_event(4,0,0,0,[IntPtr]::Zero); Pump 300; Refresh-List; Pump 200
[W.U]::keybd_event(0x28, 0, 1, [IntPtr]::Zero); [W.U]::keybd_event(0x28, 0, 3, [IntPtr]::Zero); Pump 200; "REAL down after a click on a card: $($sv.VerticalOffset) focus $([System.Windows.Input.Keyboard]::FocusedElement)" | Write-Host
for ($i = 0; $i -lt 10; $i++) { [W.U]::keybd_event(0x28, 0, 1, [IntPtr]::Zero); Pump 30 }; [W.U]::keybd_event(0x28, 0, 3, [IntPtr]::Zero); "REAL held 10 repeats: $($sv.VerticalOffset)" | Write-Host
# The gear and Esc of 1.8.1
$b = $script:SettingsBtn.PointToScreen((New-Object System.Windows.Point(17, 15))); [void][W.U]::SetCursorPos([int]$b.X, [int]$b.Y)
foreach ($n in 1, 2, 3) { [W.U]::mouse_event(2,0,0,0,[IntPtr]::Zero); Pump 60; [W.U]::mouse_event(4,0,0,0,[IntPtr]::Zero); Pump 700; "REAL gear click ${n}: open=$($script:SettingsPopup.IsOpen)" | Write-Host }
$t = $script:SettingsPopup.FindName('TabView'); $q = $t.PointToScreen((New-Object System.Windows.Point(20, 20))); [void][W.U]::SetCursorPos([int]$q.X, [int]$q.Y); [W.U]::mouse_event(2,0,0,0,[IntPtr]::Zero); [W.U]::mouse_event(4,0,0,0,[IntPtr]::Zero); Pump 300; "REAL tab: $($t.IsChecked)" | Write-Host
[W.U]::keybd_event(0x1B, 0, 0, [IntPtr]::Zero); [W.U]::keybd_event(0x1B, 0, 2, [IntPtr]::Zero); Pump 400; "REAL esc: open=$($script:SettingsPopup.IsOpen)" | Write-Host
[Environment]::Exit(0)
