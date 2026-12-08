# Non-production release planning and simulation foundation for TDAT.
$ErrorActionPreference = 'Stop'

function Get-ReleaseDirectory {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $dir = Join-Path $repoRoot '.buildlog\tdat\releases'
    if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Force -Path $dir) }
    return $dir
}

function Get-ReleasePolicy {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $path = Join-Path $repoRoot 'tools\dev\release_policy.json'
    if (Test-Path -LiteralPath $path) {
        try { return Get-Content -LiteralPath $path -Raw -Encoding utf8 | ConvertFrom-Json } catch {}
    }
    return [pscustomobject]@{
        SchemaVersion = 1
        ProductionPublicationEnabled = $false
        PrivateSigningEnabled = $false
        StablePromotionEnabled = $false
        MandatoryGates = @('Governance','Changed verification','Package configuration','Signing prerequisites','Owner approval')
    }
}

function New-ReleasePlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Track,
        [Parameter(Mandatory=$true)][string]$Version,
        [Parameter(Mandatory=$true)][int]$Build
    )
    $policy = Get-ReleasePolicy
    $commit = (& git rev-parse HEAD 2>$null).Trim()
    $branch = (& git branch --show-current 2>$null).Trim()
    $id = "release-$((Get-Date).ToString('yyyyMMdd-HHmmss'))-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
    $plan = [pscustomobject]@{
        SchemaVersion = 1
        Id = $id
        Track = $Track
        Version = $Version
        Build = $Build
        Branch = $branch
        SourceCommit = $commit
        Status = 'Pending'
        ProductionPublicationEnabled = [bool]$policy.ProductionPublicationEnabled
        PrivateSigningEnabled = [bool]$policy.PrivateSigningEnabled
        StablePromotionEnabled = [bool]$policy.StablePromotionEnabled
        MandatoryGates = @($policy.MandatoryGates)
        GateResults = @()
        Journal = @([pscustomobject]@{ Timestamp=(Get-Date -Format 'o'); Event='plan-created'; External=$false })
        ArtifactInventory = @()
        CreatedAt = (Get-Date -Format 'o')
        UpdatedAt = (Get-Date -Format 'o')
    }
    $path = Join-Path (Get-ReleaseDirectory) "$id.json"
    $tmp = "$path.tmp.$([Guid]::NewGuid().ToString('N'))"
    [IO.File]::WriteAllText($tmp, ($plan | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $tmp -Destination $path -Force
    [IO.File]::WriteAllText((Join-Path (Get-ReleaseDirectory) 'latest.json'), ($plan | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
    return $plan
}

function Get-ReleasePlan {
    param([string]$ReleaseId)
    $path = if ($ReleaseId) { Join-Path (Get-ReleaseDirectory) "$ReleaseId.json" } else { Join-Path (Get-ReleaseDirectory) 'latest.json' }
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try { return Get-Content -LiteralPath $path -Raw -Encoding utf8 | ConvertFrom-Json } catch { return $null }
}

function Invoke-ReleasePreflight {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ReleaseId)
    $path = Join-Path (Get-ReleaseDirectory) "$ReleaseId.json"
    $plan = Get-ReleasePlan -ReleaseId $ReleaseId
    if (-not $plan) { throw "Release '$ReleaseId' not found." }
    $policy = Get-ReleasePolicy
    $required=@($policy.MandatoryGates)
    $gateResults = [Collections.Generic.List[object]]::new()
    foreach ($gate in $required) {
        switch ($gate) {
            'Governance' {
                $status='Blocked'; $detail='Fresh governance receipt required; git diff validation is not governance verification.'
                $verifyDir=Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) '.buildlog\verify'
                if (Test-Path -LiteralPath $verifyDir) { $status='Blocked'; $detail='Fresh governance execution result must be independently bound to source commit.' }
            }
            'Changed verification' { $status='Blocked'; $detail='Matching current task verification receipt required.' }
            'Package configuration' { $status='Blocked'; $detail='Package configuration result required.' }
            'Signing prerequisites' { $status='Blocked'; $detail='Private signing keys and production approvals remain disabled.' }
            'Owner approval' { $status='Blocked'; $detail='Owner approval is unresolved.' }
            'Stable-promotion compatibility' { $status='Blocked'; $detail='Stable promotion compatibility is unresolved.' }
            'Stable-promotion compatibility' { $status='Blocked'; $detail='Stable promotion compatibility is unresolved.' }
            Default { $status='Blocked'; $detail='No deterministic status is defined for this mandatory gate.' }
        }
        $gateResults.Add([pscustomobject]@{Gate=$gate;Status=$status;Detail=$detail})
    }
    $plan.GateResults = @($gateResults)
    $failed = @($gateResults | Where-Object { $_.Status -eq 'Failed' })
    $blocked = @($gateResults | Where-Object { $_.Status -eq 'Blocked' })
    $plan.Status = if ($failed.Count -gt 0) { 'Failed' } elseif ($blocked.Count -gt 0) { 'Blocked' } else { 'Ready' }
    $plan.UpdatedAt = (Get-Date -Format 'o')
    $plan.Journal = @($plan.Journal) + [pscustomobject]@{ Timestamp=(Get-Date -Format 'o'); Event='preflight'; External=$false }
    $json = $plan | ConvertTo-Json -Depth 10
    [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path (Get-ReleaseDirectory) 'latest.json'), $json, [Text.UTF8Encoding]::new($false))
    return $plan
}

function Invoke-ReleaseSimulation {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ReleaseId)
    $plan = Invoke-ReleasePreflight -ReleaseId $ReleaseId
    $readiness=$plan.Status
    $plan.Status = 'Simulation complete'
    $plan | Add-Member -NotePropertyName ReadinessStatus -NotePropertyValue $readiness -Force
    $plan.Journal = @($plan.Journal) + [pscustomobject]@{
        Timestamp=(Get-Date -Format 'o')
        Event='isolated-simulation'
        External=$false
        Detail='No packaging, signing, feed deployment or website operation executed.'
    }
    $plan.UpdatedAt = (Get-Date -Format 'o')
    $path = Join-Path (Get-ReleaseDirectory) "$ReleaseId.json"
    $json = $plan | ConvertTo-Json -Depth 10
    [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path (Get-ReleaseDirectory) 'latest.json'), $json, [Text.UTF8Encoding]::new($false))
    return $plan
}

Export-ModuleMember -Function Get-ReleasePolicy,New-ReleasePlan,Get-ReleasePlan,Invoke-ReleasePreflight,Invoke-ReleaseSimulation
