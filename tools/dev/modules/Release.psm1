# Non-production release planning, evidence-bound gates and state integrity for TDAT.
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Evidence.psm1') -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot 'Orchestration.psm1') -DisableNameChecking

function Get-ReleaseRepositoryRoot {
    return (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
}

function Get-ReleaseStatePath {
    return Join-Path (Get-ReleaseRepositoryRoot) '.buildlog\tdat\releases'
}

function Get-ReleaseLatestPath {
    return Join-Path (Get-ReleaseStatePath) 'latest.json'
}

function Get-ReleaseLockPath {
    return Join-Path (Get-ReleaseRepositoryRoot) '.buildlog\tdat\state-locks'
}

function New-ReleaseDirectory([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) {
        [void](New-Item -ItemType Directory -Force -Path $Path)
    }
}

function Assert-ReleaseId([string]$ReleaseId) {
    if ($ReleaseId -notmatch '^release-[0-9]{8}-[0-9]{6}-[a-f0-9]{8}$') {
        throw 'Invalid release identifier.'
    }
}

function Enter-ReleaseLock([string]$ReleaseId) {
    $dir = Get-ReleaseLockPath
    New-ReleaseDirectory $dir
    # Hold the exclusive handle until the operation ends. The OS releases it on process exit.
    $path = Join-Path $dir "release-$ReleaseId.lock"
    $deadline = (Get-Date).AddSeconds(5)
    do {
        try { return [IO.File]::Open($path, 'OpenOrCreate', 'ReadWrite', 'None') }
        catch [IO.IOException] { Start-Sleep -Milliseconds 100 }
    } while ((Get-Date) -lt $deadline)
    throw "Release state '$ReleaseId' is locked by another process."
}

function Write-ReleaseJsonAtomic([string]$Path, $Value) {
    $dir = Split-Path -Parent $Path
    New-ReleaseDirectory $dir
    $json = $Value | ConvertTo-Json -Depth 12
    $tmp = "$Path.tmp.$([Guid]::NewGuid().ToString('N'))"
    [IO.File]::WriteAllText($tmp, $json, [Text.UTF8Encoding]::new($false))
    if ([IO.File]::Exists($Path)) { [IO.File]::Replace($tmp, $Path, [NullString]::Value) }
    else { [IO.File]::Move($tmp, $Path) }
}

function Read-ReleaseJson([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    try {
        return Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json
    } catch {
        return [pscustomobject]@{ Corrupted=$true; Path=$Path; Error=$_.Exception.Message }
    }
}

function Get-ReleaseFileHash([string]$Path) {
    $stream = [IO.File]::OpenRead($Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        return -join ($sha.ComputeHash($stream) | ForEach-Object { '{0:x2}' -f $_ })
    } finally {
        $sha.Dispose(); $stream.Dispose()
    }
}

function Get-ReleaseTextHash([string]$Value) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        return -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Value)) | ForEach-Object { '{0:x2}' -f $_ })
    } finally { $sha.Dispose() }
}

function Test-ReleaseCanonicalPath([string]$Path, [string]$Root) {
    $rootFull = [IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
    $pathFull = [IO.Path]::GetFullPath($Path)
    if (-not $pathFull.StartsWith($rootFull + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        return $false
    }
    for ($parent = $pathFull; $parent -and $parent.Length -ge $rootFull.Length; $parent = Split-Path -Parent $parent) {
        if (Test-Path -LiteralPath $parent) {
            $item = Get-Item -LiteralPath $parent -Force
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $false }
        }
        if ($parent -eq $rootFull) { break }
    }
    return $true
}

function Get-ReleasePolicy {
    $root = Get-ReleaseRepositoryRoot
    $path = Join-Path $root 'tools\dev\release_policy.json'
    $required = @('Governance','Changed verification','Package configuration','Signing prerequisites','Owner approval','Stable-promotion compatibility')
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw 'Required release policy is missing.' }
    try { $policy = Get-Content -LiteralPath $path -Raw -Encoding utf8 | ConvertFrom-Json }
    catch { throw 'Required release policy is malformed.' }
    if ($policy.SchemaVersion -ne 1 -or $policy.MandatoryGates -isnot [array] -or
        $policy.MandatoryGates.Count -ne $required.Count -or @(Compare-Object $required $policy.MandatoryGates).Count -ne 0) {
        throw 'Release policy must specify every mandatory gate exactly once.'
    }
    foreach ($flag in @('ProductionPublicationEnabled','PrivateSigningEnabled','StablePromotionEnabled')) {
        if ($policy.$flag -isnot [bool] -or $policy.$flag) { throw "Release policy must explicitly disable $flag." }
    }
    return $policy
}

function Get-ReleaseEvidenceContext {
    $root = Get-ReleaseRepositoryRoot
    $head = (& git -C $root rev-parse HEAD 2>$null).Trim()
    if ($LASTEXITCODE -ne 0 -or $head -notmatch '^[a-f0-9]{40,64}$') { throw 'Cannot establish current release source identity.' }
    $porcelain = @(& git -C $root status --porcelain --untracked-files=normal)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect current release worktree state.' }
    $policyPath = Join-Path $root 'tools\dev\release_policy.json'
    $policyHash = if (Test-Path -LiteralPath $policyPath) { Get-ReleaseFileHash $policyPath } else { 'missing' }
    $configHash = Get-VerificationConfigHash
    $dirty = [bool]$porcelain
    $fingerprint = Get-ReleaseTextHash "$root|$head|$dirty|$configHash|$policyHash"
    return [pscustomobject]@{
        Root=$root; Head=$head; Dirty=$dirty; ConfigHash=$configHash; PolicyHash=$policyHash; Fingerprint=$fingerprint
    }
}

function New-ReleaseBlockedEvidence([string]$Gate, [string]$Reason) {
    return [pscustomobject]@{
        Gate=$Gate; Status='Blocked'; Detail=$Reason; Reason=$Reason
        EvaluatedAt=(Get-Date -Format o); ReceiptId=$null; ReceiptHash=$null; EvidenceFingerprint=$null
    }
}

function Get-ReleaseGovernanceEvidence {
    $gate = 'Governance'
    try { $context = Get-ReleaseEvidenceContext } catch { return New-ReleaseBlockedEvidence $gate $_.Exception.Message }
    if ($context.Dirty) { return New-ReleaseBlockedEvidence $gate 'Current worktree is dirty; governance evidence is not current.' }
    $root = $context.Root
    $verifyRoot = Join-Path $root '.buildlog\verify'
    if (-not (Test-Path -LiteralPath $verifyRoot -PathType Container)) {
        return New-ReleaseBlockedEvidence $gate 'No canonical governance receipt directory exists.'
    }
    $reasons = [Collections.Generic.List[string]]::new()
    $directories = @(Get-ChildItem -LiteralPath $verifyRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
    foreach ($directory in $directories) {
        if ($directory.Name -notmatch '^[0-9]{8}-[0-9]{6}-[0-9]{4}$') { continue }
        $path = Join-Path $directory.FullName 'result.json'
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        if (-not (Test-ReleaseCanonicalPath $path $verifyRoot)) {
            $reasons.Add("$($directory.Name): receipt path is not canonical."); continue
        }
        $receipt = Read-ReleaseJson $path
        if (-not $receipt -or $receipt.Corrupted) { $reasons.Add("$($directory.Name): malformed receipt."); continue }
        if ($receipt.schemaVersion -ne 1 -or $receipt.mode -ne 'Governance') {
            $reasons.Add("$($directory.Name): receipt is not a Governance receipt."); continue
        }
        if ($receipt.status -ne 'passed' -or $receipt.dirty -ne $false) {
            $reasons.Add("$($directory.Name): receipt did not pass on a clean worktree."); continue
        }
        if ([string]$receipt.source -ne $context.Head) {
            $reasons.Add("$($directory.Name): receipt source does not match current HEAD."); continue
        }
        if ([int]$receipt.skipped -ne 0 -or @($receipt.reused).Count -ne 0) {
            $reasons.Add("$($directory.Name): receipt reused or skipped checks."); continue
        }
        $steps = @($receipt.steps)
        if ($steps.Count -eq 0 -or $steps.Count -ne [int]$receipt.plannedStepCount) {
            $reasons.Add("$($directory.Name): receipt step inventory is incomplete."); continue
        }
        $badStep = @($steps | Where-Object { $_.status -ne 'PASS' -or [int]$_.exitCode -ne 0 })
        if ($badStep.Count -ne 0) {
            $reasons.Add("$($directory.Name): receipt contains non-passing steps."); continue
        }
        return [pscustomobject]@{
            Gate=$gate; Status='Passed'; Detail='Current clean governance receipt verified.'
            Reason='Current clean governance receipt verified.'
            EvaluatedAt=(Get-Date -Format o); ReceiptId=$directory.Name
            ReceiptHash=(Get-ReleaseFileHash $path); EvidenceFingerprint=$context.Fingerprint
        }
    }
    $reason = if ($reasons.Count -gt 0) { ($reasons | Select-Object -First 5) -join ' ' } else { 'No applicable governance receipt found.' }
    return New-ReleaseBlockedEvidence $gate $reason
}

function Get-ReleaseChangedEvidence {
    $gate = 'Changed verification'
    try { $context = Get-ReleaseEvidenceContext } catch { return New-ReleaseBlockedEvidence $gate $_.Exception.Message }
    $root = $context.Root
    $receiptRoot = Join-Path $root '.buildlog\tdat\receipts'
    if (-not (Test-Path -LiteralPath $receiptRoot -PathType Container)) {
        return New-ReleaseBlockedEvidence $gate 'No canonical changed-verification receipt directory exists.'
    }
    $branch = (& git -C $root branch --show-current 2>$null).Trim()
    $reasons = [Collections.Generic.List[string]]::new()
    $files = @(Get-ChildItem -LiteralPath $receiptRoot -File -Filter 'receipt-*.json' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
    foreach ($file in $files) {
        if ($file.Name -notmatch '^receipt-[0-9]{8}-[0-9]{6}-[a-f0-9]{8}\.json$') { continue }
        if (-not (Test-ReleaseCanonicalPath $file.FullName $receiptRoot)) {
            $reasons.Add("$($file.Name): receipt path is not canonical."); continue
        }
        $detail = Read-ReleaseJson $file.FullName
        if (-not $detail -or $detail.Corrupted) { $reasons.Add("$($file.Name): malformed receipt."); continue }
        if ($detail.Gate -ne 'changed-verification' -or [string]$detail.TaskId -notmatch '^task-[0-9]{8}-[0-9]{6}-[a-f0-9]{8}$' -or
            [string]$detail.InputFingerprint -notmatch '^[a-fA-F0-9]{64}$' -or -not $detail.Verifier) {
            $reasons.Add("$($file.Name): receipt fields are incomplete or mismatched."); continue
        }
        if (-not (Test-ChangedReceipt $detail.Verifier)) {
            $reasons.Add("$($file.Name): verifier receipt is not an executed passing Changed receipt."); continue
        }
        $task = Get-DevelopmentTask -TaskId $detail.TaskId
        if (-not $task -or $task.Corrupted) { $reasons.Add("$($file.Name): task record is missing or corrupted."); continue }
        try {
            $taskRoot = [IO.Path]::GetFullPath($task.Worktree).TrimEnd('\', '/')
            if ($taskRoot -ne $root.TrimEnd('\', '/')) {
                $reasons.Add("$($file.Name): receipt belongs to another repository."); continue
            }
        } catch { $reasons.Add("$($file.Name): task worktree cannot be established."); continue }
        if ([string]$task.Branch -ne $branch) {
            $reasons.Add("$($file.Name): receipt belongs to another branch."); continue
        }
        if (-not $task.CurrentReceipt -or [string]$task.CurrentReceipt.ReceiptId -ne $file.BaseName) {
            $reasons.Add("$($file.Name): receipt is not the task's current receipt."); continue
        }
        $fileHash = Get-ReleaseFileHash $file.FullName
        if ([string]$task.CurrentReceipt.Hash -ne $fileHash) {
            $reasons.Add("$($file.Name): receipt integrity hash does not match the task record."); continue
        }
        try { $currentFingerprint = Get-TaskInputFingerprint $task }
        catch { $reasons.Add("$($file.Name): current input fingerprint cannot be established."); continue }
        if ([string]$detail.InputFingerprint -ne $currentFingerprint) {
            $reasons.Add("$($file.Name): receipt is stale for the current source, configuration or inputs."); continue
        }
        return [pscustomobject]@{
            Gate=$gate; Status='Passed'; Detail='Current changed-verification receipt verified.'
            Reason='Current changed-verification receipt verified.'
            EvaluatedAt=(Get-Date -Format o); ReceiptId=$file.BaseName
            ReceiptHash=$fileHash; EvidenceFingerprint=$currentFingerprint
        }
    }
    $reason = if ($reasons.Count -gt 0) { ($reasons | Select-Object -First 5) -join ' ' } else { 'No applicable changed-verification receipt found.' }
    return New-ReleaseBlockedEvidence $gate $reason
}

function Update-ReleaseGateResults($Plan) {
    $policy = Get-ReleasePolicy
    $attempt = [int]$Plan.LastAttempt + 1
    $results = [Collections.Generic.List[object]]::new()
    $attempts = [Collections.Generic.List[object]]::new()
    foreach ($gate in @($policy.MandatoryGates)) {
        $evaluation = switch ($gate) {
            'Governance' { Get-ReleaseGovernanceEvidence }
            'Changed verification' { Get-ReleaseChangedEvidence }
            Default {
                New-ReleaseBlockedEvidence $gate 'This mandatory gate has no implemented evidence-bound evaluator yet.'
            }
        }
        $result = [pscustomobject]@{
            Gate=$gate; Status=$evaluation.Status; Detail=$evaluation.Detail; Reason=$evaluation.Reason
            EvaluatedAt=$evaluation.EvaluatedAt; ReceiptId=$evaluation.ReceiptId
            ReceiptHash=$evaluation.ReceiptHash; EvidenceFingerprint=$evaluation.EvidenceFingerprint
        }
        $results.Add($result)
        $attempts.Add([pscustomobject]@{
            Attempt=$attempt; Timestamp=$evaluation.EvaluatedAt; Revision=[int]$Plan.Revision
            Gate=$gate; Status=$evaluation.Status; Reason=$evaluation.Reason
            ReceiptId=$evaluation.ReceiptId; ReceiptHash=$evaluation.ReceiptHash
            EvidenceFingerprint=$evaluation.EvidenceFingerprint
        })
    }
    $Plan.GateResults = @($results.ToArray())
    $Plan.Attempts = @($Plan.Attempts) + @($attempts.ToArray())
    $Plan.LastAttempt = $attempt
    $verified = @($results | Where-Object { $_.Status -eq 'Passed' }).Count
    $Plan.VerifiedGateCount = $verified
    $Plan.MandatoryGateCount = $results.Count
    $Plan.ReadinessStatus = if ($verified -eq $results.Count -and $results.Count -gt 0) { 'Ready' } else { 'Blocked' }
    $Plan.Journal = @($Plan.Journal) + [pscustomobject]@{
        Timestamp=(Get-Date -Format o); Event='preflight'; Attempt=$attempt
        ReadinessStatus=$Plan.ReadinessStatus; External=$false; Revision=[int]$Plan.Revision
    }
    $Plan.UpdatedAt = Get-Date -Format o
    return $Plan
}

function Save-ReleaseState($Plan) {
    $Plan.Revision = [int]$Plan.Revision + 1
    $Plan.UpdatedAt = Get-Date -Format o
    Write-ReleaseJsonAtomic (Join-Path (Get-ReleaseStatePath) "$($Plan.Id).json") $Plan
    try {
        $pointer = [pscustomobject]@{
            SchemaVersion=2; ReleaseId=$Plan.Id; Revision=[int]$Plan.Revision; UpdatedAt=$Plan.UpdatedAt
        }
        Write-ReleaseJsonAtomic (Get-ReleaseLatestPath) $pointer
    } catch {
        $Plan | Add-Member -Force -NotePropertyName PointerWarning -NotePropertyValue "Release committed as $($Plan.Id). Address it by ID until the latest pointer is repaired."
    }
    return $Plan
}

function Get-ReleasePlan {
    param([string]$ReleaseId)
    $stateDir = Get-ReleaseStatePath
    if (-not $ReleaseId) {
        $pointerPath = Get-ReleaseLatestPath
        $pointer = Read-ReleaseJson $pointerPath
        if (-not $pointer) { return $null }
        if ($pointer.Corrupted) { throw 'Release latest pointer is malformed.' }
        if ([int]$pointer.SchemaVersion -ne 2) { throw "Release latest pointer uses unsupported schema version '$($pointer.SchemaVersion)'." }
        $ReleaseId = [string]$pointer.ReleaseId
    }
    Assert-ReleaseId $ReleaseId
    $path = Join-Path $stateDir "$ReleaseId.json"
    $plan = Read-ReleaseJson $path
    if (-not $plan) { return $null }
    if ($plan.Corrupted) { throw "Release state '$ReleaseId' is malformed: $($plan.Error)" }
    if ([int]$plan.SchemaVersion -ne 2) { throw "Release state '$ReleaseId' uses unsupported schema version '$($plan.SchemaVersion)'." }
    if ([int]$plan.Revision -lt 1 -or [string]$plan.Id -ne $ReleaseId) {
        throw "Release state '$ReleaseId' has invalid identity or revision metadata."
    }
    return $plan
}

function New-ReleasePlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Track,
        [Parameter(Mandatory=$true)][string]$Version,
        [Parameter(Mandatory=$true)][int]$Build
    )
    $policy = Get-ReleasePolicy
    $root = Get-ReleaseRepositoryRoot
    $commit = (& git -C $root rev-parse HEAD 2>$null).Trim()
    if ($LASTEXITCODE -ne 0 -or $commit -notmatch '^[a-f0-9]{40,64}$') { throw 'Cannot establish release source commit.' }
    $branch = (& git -C $root branch --show-current 2>$null).Trim()
    $id = "release-$((Get-Date).ToString('yyyyMMdd-HHmmss'))-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
    $plan = [pscustomobject]@{
        SchemaVersion = 2
        Id = $id
        Revision = 0
        Track = $Track
        Version = $Version
        Build = $Build
        Branch = $branch
        SourceCommit = $commit
        Status = 'Pending'
        ReadinessStatus = 'Blocked'
        VerifiedGateCount = 0
        MandatoryGateCount = @($policy.MandatoryGates).Count
        ProductionPublicationEnabled = [bool]$policy.ProductionPublicationEnabled
        PrivateSigningEnabled = [bool]$policy.PrivateSigningEnabled
        StablePromotionEnabled = [bool]$policy.StablePromotionEnabled
        MandatoryGates = @($policy.MandatoryGates)
        GateResults = @()
        Attempts = @()
        LastAttempt = 0
        Journal = @([pscustomobject]@{ Timestamp=(Get-Date -Format 'o'); Event='plan-created'; External=$false })
        ArtifactInventory = @()
        CreatedAt = (Get-Date -Format 'o')
        UpdatedAt = (Get-Date -Format 'o')
    }
    return Save-ReleaseState $plan
}

function Invoke-ReleasePreflight {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$ReleaseId,
        [int]$ExpectedRevision = 0
    )
    Assert-ReleaseId $ReleaseId
    $lock = Enter-ReleaseLock $ReleaseId
    try {
        $plan = Get-ReleasePlan -ReleaseId $ReleaseId
        if (-not $plan) { throw "Release '$ReleaseId' not found." }
        if ($ExpectedRevision -gt 0 -and [int]$plan.Revision -ne $ExpectedRevision) {
            throw 'Release state revision conflict. Reload release status before retrying.'
        }
        $plan = Update-ReleaseGateResults $plan
        $plan.Status = if ($plan.ReadinessStatus -eq 'Ready') { 'Ready' } else { 'Blocked' }
        return Save-ReleaseState $plan
    } finally { $lock.Dispose() }
}

function Invoke-ReleaseSimulation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$ReleaseId,
        [int]$ExpectedRevision = 0
    )
    Assert-ReleaseId $ReleaseId
    $lock = Enter-ReleaseLock $ReleaseId
    try {
        $plan = Get-ReleasePlan -ReleaseId $ReleaseId
        if (-not $plan) { throw "Release '$ReleaseId' not found." }
        if ($ExpectedRevision -gt 0 -and [int]$plan.Revision -ne $ExpectedRevision) {
            throw 'Release state revision conflict. Reload release status before retrying.'
        }
        $plan = Update-ReleaseGateResults $plan
        $readiness = $plan.ReadinessStatus
        $plan.Status = 'Simulation complete'
        $plan.Journal = @($plan.Journal) + [pscustomobject]@{
            Timestamp=(Get-Date -Format 'o')
            Event='isolated-simulation'
            External=$false
            ReadinessStatus=$readiness
            Detail='No packaging, signing, feed deployment, website or publication operation executed.'
        }
        return Save-ReleaseState $plan
    } finally { $lock.Dispose() }
}

Export-ModuleMember -Function Get-ReleasePolicy,New-ReleasePlan,Get-ReleasePlan,Invoke-ReleasePreflight,Invoke-ReleaseSimulation
