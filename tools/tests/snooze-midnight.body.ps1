# Dot-sourced inside Init-App in place of $script:App.Run(). The clock is faked
# through a Get-Date function, so no real waiting for midnight is needed.
$script:fails = 0
function Check([string]$what, [bool]$ok) {
    if ($ok) { Write-Host "PASS  $what" } else { Write-Host "FAIL  $what"; $script:fails++ }
}
function global:Get-Date { $global:FakeNow }
function At([datetime]$when) { $global:FakeNow = $when; On-Tick }
function LastToastIds { if ($script:OpenToasts.Count) { @(@($script:OpenToasts)[-1].Tag.TaskIds | Sort-Object) -join ',' } else { '' } }
function CloseAll { foreach ($w in @($script:OpenToasts)) { Close-Toast $w } }

try {
    $d1 = [datetime]'2026-03-03'; $d2 = $d1.AddDays(1)
    $k1 = $d1.ToString('yyyy-MM-dd'); $k2 = $d2.ToString('yyyy-MM-dd')
    function T($id, $repeat) {
        [pscustomobject]@{ Id = $id; Title = $id; Description = ''; Time = '23:50'; Repeat = $repeat; Days = @([int]$d1.DayOfWeek); Date = $k1; Completed = @{}; Notify = $true; Sound = $false; RemindBefore = 0 }
    }
    $script:Tasks = @((T 'daily' 'Daily'), (T 'once' 'Once'), (T 'weekly' 'Weekly'))
    $script:SoundEnabled = $false
    $script:NotifiedIds = @{}; $script:Snoozed = @{}
    CloseAll

    At ($d1.AddHours(23).AddMinutes(50).AddSeconds(30))
    Check 'reminder at 23:50' ((LastToastIds) -eq 'daily,once,weekly')
    Snooze-Toast @($script:OpenToasts)[-1] 30

    At ($d2.AddMinutes(10))
    Check 'silent while still snoozed (00:10)' ($script:OpenToasts.Count -eq 0)
    At ($d2.AddMinutes(22))
    Check 'snoozed reminder returns after midnight (00:22)' ((LastToastIds) -eq 'daily,once,weekly')

    if ($script:OpenToasts.Count) { Complete-AllFromToast @($script:OpenToasts)[-1] }
    foreach ($t in $script:Tasks) {
        Check "$($t.Id): done is recorded on the day it was due" ($t.Completed.ContainsKey($k1) -and -not $t.Completed.ContainsKey($k2))
    }
    CloseAll
    At ($d2.AddHours(23).AddMinutes(51))
    Check 'the next day daily task still reminds' ((LastToastIds) -eq 'daily')
    CloseAll
} catch {
    Write-Host "FAIL  test crashed: $($_.Exception.Message) $($_.ScriptStackTrace)"; $script:fails++
}
[Environment]::Exit($script:fails)
