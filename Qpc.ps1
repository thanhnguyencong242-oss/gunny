# Dot-source this file in a lab harness. No network, SQL or process launch.
function New-Gun11Clock {
    param(
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9_-]{1,48}$')][string]$Run,
        [Parameter(Mandatory)][ValidateSet('warm','cold','ensure','bot')][string]$Group
    )
    if (![Diagnostics.Stopwatch]::IsHighResolution) { throw 'QPC unavailable' }
    [pscustomobject]@{
        run=$Run; group=$Group; hz=[Diagnostics.Stopwatch]::Frequency
        events=[Collections.Generic.List[object]]::new()
    }
}

function Add-Gun11Mark {
    param(
        [Parameter(Mandatory)]$Clock,
        [Parameter(Mandatory)][ValidateSet('T0','T1','T2','T3','T4','T5','Template','T6','Tready','end')][string]$Name,
        [ValidateSet('ok','fail','timeout')][string]$Status='ok',
        [long]$Ticks=[Diagnostics.Stopwatch]::GetTimestamp()
    )
    $Clock.events.Add([ordered]@{
        run=$Clock.run; group=$Clock.group; hz=$Clock.hz; ticks=$Ticks
        name=$Name; status=$Status; pid=$PID; tid=[Environment]::CurrentManagedThreadId
    })
}

function ConvertTo-Gun11JsonLines {
    param([Parameter(Mandatory)]$Clock)
    foreach ($mark in $Clock.events) { $mark | ConvertTo-Json -Compress }
}
