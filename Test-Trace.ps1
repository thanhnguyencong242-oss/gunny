$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/Qpc.ps1"
$reader=Join-Path $PSScriptRoot 'Measure-Trace.ps1'
$file=Join-Path $PSScriptRoot ('test-'+[guid]::NewGuid()+'.jsonl')
$checks=0
function Assert-Trace([bool]$ok,$label) {
    if (!$ok) { throw "Failed $label" }
    $script:checks++
}
function New-Sample($run,$group,$duration) {
    $c=New-Gun11Clock $run $group
    $c.hz=10000L
    $marks=[ordered]@{T0=0;T2=1000;T1=2000;T3=3000;T4=37000;T5=38000;Template=39000;T6=$duration;Tready=($duration+500);end=($duration+1000)}
    foreach ($name in $marks.Keys) { Add-Gun11Mark $c $name -Ticks (9007199254740993L+$marks[$name]) }
    $c
}
function New-Span($id,$parent,$enter,$leave) {
    foreach ($kind in 'enter','leave') {
        $stamp=if ($kind -eq 'enter') { $enter } else { $leave }
        [ordered]@{
            run='sample'; group='warm'; ticks=9007199254740993L+$stamp; hz=10000; name=$kind; status='ok'
            id=$id; parent=$parent; pid=123; tid=77; module='Demo.dll'; method="Test.$id"
            mvid='12345678-abcd-4321-9876-000000000000'; offset='01F8'; cpuTicks=$null; allocBytes=$null; rows=$null; connections=$null
        } | ConvertTo-Json -Compress
    }
}
function Assert-Rejected($events,$why) {
    $events | Set-Content -LiteralPath $file -Encoding utf8
    $caught=$false
    try { $null=& $reader $file } catch { $caught=$_.Exception.Message -like 'Invalid*' }
    Assert-Trace $caught $why
}
try {
    $clock=New-Gun11Clock 'live_clock_test' 'bot'
    Add-Gun11Mark $clock 'T0'
    Add-Gun11Mark $clock 'end' 'timeout'
    Assert-Trace ($clock.events[1].ticks -ge $clock.events[0].ticks) 'monotonic clock'
    $sample=New-Sample 'sample' 'warm' 50000
    $demo=@(ConvertTo-Gun11JsonLines $sample; New-Span A '-' 0 30000; New-Span B A 1000 20000; New-Span C A 15000 25000)
    $demo | Set-Content -LiteralPath $file -Encoding utf8
    $result=& $reader $file
    $run=$result.runs[0]
    Assert-Trace ($run.t6Ms -eq 5000 -and !$run.over5s -and $run.readyMs -eq 5050) 'exact boundary'
    Assert-Trace ($run.centerToRoadMs -eq 3500 -and $run.tailMs -eq 1300) 'per-run deltas'
    Assert-Trace (($run.spans | Where-Object id -eq 'A').exclusiveMs -eq 600) 'overlap union'
    Assert-Trace ($result.groups[0].gate5s -eq 'incomplete') 'minimum sample size'
    $series=@(
        for ($i=1;$i -le 20;$i++) {
            ConvertTo-Gun11JsonLines (New-Sample "w$i" warm (40000+500*$i))
            ConvertTo-Gun11JsonLines (New-Sample "c$i" cold (40001+500*$i))
        }
        ConvertTo-Gun11JsonLines $clock
        $failed=New-Sample 'f' bot 50000
        $failed.events[-1].status='fail'
        ConvertTo-Gun11JsonLines $failed
        $partial=New-Sample 'short' ensure 40000
        $partial.events.RemoveAt(6)
        ConvertTo-Gun11JsonLines $partial
    )
    $series | Set-Content -LiteralPath $file -Encoding utf8
    $g=(& $reader $file).groups
    Assert-Trace ($g[0].gate5s -eq 'pass' -and $g[0].t6Ms.median -eq 4525 -and $g[0].t6Ms.p95 -eq 4950) 'nearest rank and median'
    Assert-Trace ($g[1].gate5s -eq 'fail' -and $g[1].over5s -eq 1 -and $g[1].t6Ms.p95 -lt 5000) 'one tick over'
    Assert-Trace ($g[3].timeout -eq 1 -and $g[3].failed -eq 1 -and $g[2].incomplete -eq 1) 'preserve failures'
    Assert-Rejected ($demo+$demo[0]) 'duplicate mark'
    Assert-Rejected $demo[0..14] 'unpaired span'
    Assert-Rejected @($demo; New-Span D A 100 31000) 'child out of bounds'
    Assert-Rejected @($demo; New-Span D E 100 150; New-Span E D 100 150) 'cycle'
    $sample.events[1].hz=1
    Assert-Rejected (ConvertTo-Gun11JsonLines $sample) 'clock change'
    $sample.events[1].hz=10000
    $sample.events[5].ticks=$sample.events[3].ticks
    Assert-Rejected (ConvertTo-Gun11JsonLines $sample) 'T5 before Road'
    "PASS $checks checks (synthetic, no game)"
} finally {
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
}
