# Dot-sourced inside Init-App in place of $script:App.Run(): renders the UI to PNG files.
$out = $env:SHOTS_OUT
$tag = $env:SHOTS_THEME
function Pump([int]$ms) {
    $f = New-Object System.Windows.Threading.DispatcherFrame
    $t = New-Object System.Windows.Threading.DispatcherTimer
    $t.Interval = [TimeSpan]::FromMilliseconds($ms)
    $script:pumpFrame = $f; $script:pumpTimer = $t
    $t.Add_Tick({ $script:pumpTimer.Stop(); $script:pumpFrame.Continue = $false })
    $t.Start()
    [System.Windows.Threading.Dispatcher]::PushFrame($f)
}
function Shot($el, [string]$name) {
    try {
        $el.UpdateLayout()
        $w = [int][Math]::Ceiling($el.ActualWidth * 2); $h = [int][Math]::Ceiling($el.ActualHeight * 2)
        $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap($w, $h, 192, 192, [System.Windows.Media.PixelFormats]::Pbgra32)
        $rtb.Render($el)
        $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
        $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))
        $fs = [System.IO.File]::Create((Join-Path $out "$tag-$name.png"))
        $enc.Save($fs); $fs.Close()
        Write-Host "shot $tag-$name ${w}x$h"
    } catch { Write-Host "shot $name failed: $($_.Exception.Message)" }
}
function Step([string]$name, [scriptblock]$body) {
    try { . $body } catch { Write-Host "$name failed: $($_.Exception.Message)" }
}

Pump 2500
Step 'main' { Shot $win 'main' }
Step 'settings' {
    $script:SettingsPopup.IsOpen = $true; Pump 700
    Shot $script:SettingsPopup.Child 'settings'
    $script:SettingsPopup.IsOpen = $false
}
Step 'dialog' {
    # Show-TaskDialog blocks in a nested frame, so the shot is taken from a timer.
    $script:dlgTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:dlgTimer.Interval = [TimeSpan]::FromMilliseconds(900)
    $script:dlgTimer.Add_Tick({
        $script:dlgTimer.Stop()
        Shot $script:Window 'dialog'
        Close-DialogOverlay
    })
    $script:dlgTimer.Start()
    Show-TaskDialog $null
    Pump 300
}
function ShotToasts([string]$name) {
    foreach ($w2 in @($script:OpenToasts)) { Shot $w2 $name; $w2.Close() }
}
Step 'toast' { Show-Notifications @($script:Tasks | Select-Object -First 3); Pump 1200; ShotToasts 'toast' }
Step 'toast1' { Show-Notifications @($script:Tasks | Select-Object -First 1); Pump 1200; ShotToasts 'toast-one' }
[Environment]::Exit(0)
