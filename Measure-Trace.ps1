param([Parameter(Mandatory)][string]$Path)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'

function Test-IntegerValue($Value) {
    ($Value -is [long] -or $Value -is [int]) -and $Value -ge 0
}

function Get-SpanReport($Pairs, $Marks, $Hz) {
    $spans=@{}
    foreach ($id in $Pairs.Keys) {
        $pair=$Pairs[$id]
        if (!$pair.ContainsKey('enter') -or !$pair.ContainsKey('leave')) { throw 'Unpaired span' }
        $a=$pair.enter
        $b=$pair.leave
        foreach ($key in 'pid','parent','module','mvid','method','offset') {
            if ($a.$key -cne $b.$key) { throw 'Span metadata changed' }
        }
        if ($a.ticks -lt $Marks.T0 -or $b.ticks -lt $a.ticks -or $b.ticks -gt $Marks.end) { throw 'Span out of range' }
        $spans[$id]=[pscustomobject]@{ id=$id; parent=$a.parent; start=$a.ticks; stop=$b.ticks; method=$a.method; module=$a.module }
    }
    $children=@{}
    foreach ($s in $spans.Values) {
        if ($s.parent -eq '-') { continue }
        if (!$spans.ContainsKey($s.parent)) { throw 'Missing span parent' }
        $p=$spans[$s.parent]
        if ($s.start -lt $p.start -or $s.stop -gt $p.stop) { throw 'Child outside parent' }
        if (!$children.ContainsKey($s.parent)) { $children[$s.parent]=[Collections.Generic.List[object]]::new() }
        $children[$s.parent].Add($s)
        for ($depth=0; $p.parent -ne '-'; $depth++) {
            if ($depth -ge $spans.Count -or !$spans.ContainsKey($p.parent)) { throw 'Invalid span tree' }
            $p=$spans[$p.parent]
        }
    }
    foreach ($s in $spans.Values) {
        $total=$s.stop-$s.start
        $exclusive=$total
        $last=$s.start
        if ($children.ContainsKey($s.id)) {
            # Subtract the union, including when parallel children overlap.
            foreach ($c in ($children[$s.id] | Sort-Object start)) {
                if ($c.stop -gt $last) {
                    $exclusive-=$c.stop-[Math]::Max([long]$last,[long]$c.start)
                    $last=$c.stop
                }
            }
        }
        [pscustomobject]@{ id=$s.id; module=$s.module; method=$s.method; inclusiveMs=1000.0*$total/$Hz; exclusiveMs=1000.0*$exclusive/$Hz }
    }
}

function Read-Run($Events) {
    $first=$Events[0]
    $hz=$first.hz
    $marks=@{}
    $pairs=@{}
    $state='ok'
    foreach ($e in $Events) {
        if ($first.group -cne $e.group -or $first.run -cne $e.run -or $hz -ne $e.hz) { throw 'Mixed clocks or groups' }
        if ($e.status -ceq 'timeout') { $state='timeout' }
        if ($e.status -ceq 'fail' -and $state -eq 'ok') { $state='fail' }
        if ($e.name -cin 'enter','leave','fail') {
            if ($e.name -ceq 'fail') { $state='fail' }
            if ($e.id -cnotmatch '^[a-zA-Z0-9_]{1,48}$' -or $e.parent -cnotmatch '^(-|[a-zA-Z0-9_]{1,48})$' -or
                $e.module -cnotmatch '^[A-Za-z0-9_.-]{1,96}$' -or $e.method -cnotmatch '^[A-Za-z0-9_.+<>]{1,160}$' -or
                $e.offset -notmatch '^[0-9a-f]{4,8}$' -or !([guid]::Parse($e.mvid))) { throw 'Invalid span metadata' }
            foreach ($field in 'cpuTicks','allocBytes','rows','connections') {
                if ($null -ne $e.$field -and !(Test-IntegerValue $e.$field)) { throw 'Invalid counter' }
            }
            if (!$pairs.ContainsKey($e.id)) { $pairs[$e.id]=@{} }
            if ($pairs[$e.id].ContainsKey($e.name)) { throw 'Repeated span endpoint' }
            $pairs[$e.id][$e.name]=$e
        } else {
            if ($e.name -cnotin 'T0','T1','T2','T3','T4','T5','Template','T6','Tready','end' -or $marks.ContainsKey($e.name)) { throw 'Invalid or repeated mark' }
            $marks[$e.name]=$e.ticks
        }
    }
    $r=[pscustomobject]@{
        run=$first.run; group=$first.group; status=$state; t6Ms=$null; centerToRoadMs=$null; tailMs=$null
        readyMs=$null; over5s=$null; spans=@()
    }
    if ($state -ne 'ok') { return $r }
    if (!$marks.ContainsKey('T0') -or !$marks.ContainsKey('end')) { $r.status='incomplete'; return $r }
    foreach ($name in 'T1','T2','T3','T4','T5','Template','T6') {
        if (!$marks.ContainsKey($name)) { $r.status='incomplete'; return $r }
    }
    $center=[Math]::Max([long]$marks.T1,[long]$marks.T2)
    if ($marks.T1 -lt $marks.T0 -or $marks.T2 -lt $marks.T0 -or $marks.T3 -lt $marks.T0 -or
        $marks.T4 -lt $center -or $marks.T5 -lt $marks.T3 -or $marks.T5 -lt $marks.T4 -or
        $marks.Template -lt $marks.T5 -or $marks.T6 -lt $marks.Template -or $marks.end -lt $marks.T6) { throw 'Invalid milestone order' }
    if ($marks.ContainsKey('Tready')) {
        if ($marks.Tready -lt $marks.T0 -or $marks.Tready -gt $marks.end) { throw 'Invalid Tready' }
        $r.readyMs=1000.0*($marks.Tready-$marks.T0)/$hz
    }
    $r.spans=@(Get-SpanReport $pairs $marks $hz | Sort-Object exclusiveMs -Descending)
    $r.t6Ms=1000.0*($marks.T6-$marks.T0)/$hz
    $r.centerToRoadMs=1000.0*($marks.T4-$center)/$hz
    $r.tailMs=1000.0*($marks.T6-$marks.T4)/$hz
    $r.over5s=($marks.T6-$marks.T0) -gt (5*[decimal]$hz)
    return $r
}

$runs=@{}
$n=0
foreach ($line in (Get-Content -LiteralPath $Path -Encoding UTF8)) {
    $n++
    try {
        $e=ConvertFrom-Json -InputObject $line
        if ($e -isnot [pscustomobject] -or $e.run -isnot [string] -or $e.run -cnotmatch '^[A-Za-z0-9_-]{1,48}$' -or
            $e.group -cnotin 'warm','cold','ensure','bot' -or $e.status -cnotin 'ok','timeout','fail' -or
            !(Test-IntegerValue $e.hz) -or $e.hz -eq 0 -or !(Test-IntegerValue $e.ticks) -or
            !(Test-IntegerValue $e.pid) -or !(Test-IntegerValue $e.tid)) { throw 'Invalid event' }
        if (!$runs.ContainsKey($e.run)) { $runs[$e.run]=[Collections.Generic.List[object]]::new() }
        $runs[$e.run].Add($e)
    } catch { throw "Invalid JSONL event at line $n" }
}
if (!$runs.Count) { throw 'Empty trace' }
$results=@(foreach ($key in ($runs.Keys | Sort-Object)) {
    try { Read-Run $runs[$key] } catch { throw "Invalid trace in run $key" }
})
$groups=foreach ($group in 'warm','cold','ensure','bot') {
    $all=@($results | Where-Object group -eq $group)
    $times=@($all | Where-Object status -eq 'ok' | Select-Object -ExpandProperty t6Ms | Sort-Object)
    $count=$times.Count
    $stats=$null
    if ($count) {
        $stats=[ordered]@{
            min=$times[0]; median=($times[[Math]::Floor(($count-1)/2)]+$times[[Math]::Floor($count/2)])/2
            p95=$times[[Math]::Ceiling(.95*$count)-1]; max=$times[-1]
        }
    }
    $required=@{ warm=20; cold=20; ensure=10; bot=$null }[$group]
    $over=@($all | Where-Object over5s -eq $true).Count
    $gate='separate'
    if ($group -in 'warm','cold') {
        $gate=if ($count -ne $all.Count -or $over) {'fail'} elseif ($count -lt $required) {'incomplete'} else {'pass'}
    }
    [pscustomobject]@{
        group=$group; required=$required; attempts=$all.Count; ok=$count
        failed=@($all | Where-Object status -eq 'fail').Count
        timeout=@($all | Where-Object status -eq 'timeout').Count
        incomplete=@($all | Where-Object status -eq 'incomplete').Count
        over5s=$over; t6Ms=$stats; gate5s=$gate
    }
}
[pscustomobject]@{ groups=$groups; runs=$results }
