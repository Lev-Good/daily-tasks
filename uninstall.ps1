$ErrorActionPreference = 'Continue'

$dest = Join-Path $env:LOCALAPPDATA 'DailyTasks'
$desktop = [Environment]::GetFolderPath('Desktop')
$startMenuDir = Join-Path ([Environment]::GetFolderPath('Programs')) 'משימות יומיות'
$startup = [Environment]::GetFolderPath('Startup')

Write-Host ''
Write-Host 'הסרת התקנה של "משימות יומיות"' -ForegroundColor Cyan
Write-Host ''
Write-Host 'שימו לב: אם התוכנה רצה כרגע, סגרו אותה לפני המשך ההסרה.'
Write-Host ''

# Shortcuts: desktop, start menu, autostart
foreach ($p in @((Join-Path $desktop 'משימות יומיות.lnk'), (Join-Path $startMenuDir 'משימות יומיות.lnk'), (Join-Path $startup 'DailyTasks.lnk'))) {
    if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue }
}
if (Test-Path -LiteralPath $startMenuDir) {
    Remove-Item -LiteralPath $startMenuDir -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host 'נמחקו קיצורי הדרך (שולחן העבודה, תפריט התחל, הפעלה אוטומטית).'

$ans = Read-Host 'למחוק גם את קבצי התוכנה (כולל המשימות שלך)? [N/y]'
if ($ans -match '^[yY]') {
    if (Test-Path -LiteralPath $dest) {
        # A running copy keeps its files locked and would write the tasks back on exit.
        $exe = Join-Path $dest 'DailyTasks.exe'
        Get-Process -Name DailyTasks -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | ForEach-Object {
            $_ | Stop-Process -Force -ErrorAction SilentlyContinue
            [void]$_.WaitForExit(3000)
        }
        Set-Location $env:TEMP
        Remove-Item -LiteralPath $dest -Recurse -Force -ErrorAction SilentlyContinue
        $left = @(Get-ChildItem -LiteralPath $dest -Recurse -Force -File -ErrorAction SilentlyContinue)
        if ($left.Count -eq 0) { Write-Host "נמחקו כל הקבצים מהתיקייה $dest" }
        else { Write-Host "חלק מהקבצים לא נמחקו. סגרו את התוכנה ומחקו ידנית את התיקייה $dest" -ForegroundColor Yellow }
    }
} else {
    Write-Host "הקבצים נשמרו ב- $dest (מומלץ לגבות את tasks.json)."
}

Write-Host ''
Write-Host 'הסרת ההתקנה הושלמה.'
Start-Sleep -Seconds 2
