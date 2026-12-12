# Non-production release planning, evidence-bound gates, resumable execution and state integrity for TDAT.
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Evidence.psm1') -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot 'Orchestration.psm1') -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot 'Session.psm1') -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot 'Worktree.psm1') -DisableNameChecking

. (Join-Path $PSScriptRoot 'ReleaseLive.ps1')

$script:ReleaseExecutionStatuses = @('Pending','Running','Passed','Failed','Blocked','Paused','Interrupted')
$script:ReleaseExecutionTransitions = @{
    Pending     = @('Running','Paused','Blocked','Failed')
    Running     = @('Passed','Failed','Blocked','Paused','Interrupted')
    Paused      = @('Running','Blocked','Failed','Interrupted')
    Interrupted = @('Running','Paused','Failed','Blocked')
    Failed      = @('Running','Paused','Blocked')
    Blocked     = @('Running','Paused','Failed')
    Passed      = @('Running')
}
$script:ReleaseStepTransitions = @{
    Pending     = @('Running','Passed','Failed','Blocked','Interrupted','Paused')
    Running     = @('Passed','Failed','Blocked','Interrupted','Paused','Pending')
    Paused      = @('Running','Pending','Blocked','Failed','Interrupted')
    Interrupted = @('Running','Pending','Paused','Failed','Blocked','Passed')
    Failed      = @('Running','Pending','Paused','Blocked')
    Blocked     = @('Running','Pending','Paused','Failed')
    Passed      = @('Pending')
}
$script:ReleaseStepFailureClassifications = @(
    'transient','permanent','verification','missing-approval','policy-violation','ambiguous','invalid-evidence','interrupted'
)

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
    if (-not (Test-ReleaseCanonicalPath $dir (Get-ReleaseRepositoryRoot))) { throw 'Noncanonical release lock directory.' }
    New-ReleaseDirectory $dir
    # Hold the exclusive handle until the operation ends. The OS releases it on process exit.
    $path = Join-Path $dir "release-$ReleaseId.lock"
    if (-not (Test-ReleaseCanonicalPath $path (Get-ReleaseRepositoryRoot))) { throw 'Noncanonical release lock path.' }
    $deadline = (Get-Date).AddSeconds(5)
    do {
        try { return [IO.File]::Open($path, 'OpenOrCreate', 'ReadWrite', 'None') }
        catch [IO.IOException] { Start-Sleep -Milliseconds 100 }
    } while ((Get-Date) -lt $deadline)
    throw "Release state '$ReleaseId' is locked by another process."
}

function Write-ReleaseJsonAtomic([string]$Path, $Value) {
    $dir = Split-Path -Parent $Path
    if (-not (Test-ReleaseCanonicalPath $Path (Get-ReleaseRepositoryRoot))) { throw 'Noncanonical release output path.' }
    New-ReleaseDirectory $dir
    $json = $Value | ConvertTo-Json -Depth 25
    $tmp = "$Path.tmp.$([Guid]::NewGuid().ToString('N'))"
    $bytes = [Text.Encoding]::UTF8.GetBytes($json)
    $stream = [IO.File]::Open($tmp, 'CreateNew', 'Write', 'None')
    try { $stream.Write($bytes, 0, $bytes.Length); $stream.Flush($true) }
    finally { $stream.Dispose() }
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

function Read-ReleaseReceipt([string]$Path) {
    try {
        $bytes = [IO.File]::ReadAllBytes($Path)
        $text = [Text.UTF8Encoding]::new($false, $true).GetString($bytes).TrimStart([char]0xfeff)
        $record = $text | ConvertFrom-Json
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $hash = -join ($sha.ComputeHash($bytes) | ForEach-Object { '{0:x2}' -f $_ }) }
        finally { $sha.Dispose() }
        [pscustomobject]@{ Record=$record; Sha256=$hash }
    } catch { $null }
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
    if (-not (Test-ReleaseCanonicalPath $path $root)) { throw 'Release policy path is noncanonical.' }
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
    $branch = (& git -C $root branch --show-current 2>$null | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'Cannot establish current release branch.' }
    $policyPath = Join-Path $root 'tools\dev\release_policy.json'
    $policyHash = if (Test-Path -LiteralPath $policyPath) { Get-ReleaseFileHash $policyPath } else { 'missing' }
    $configHash = Get-VerificationConfigHash
    $dirty = [bool]$porcelain
    $fingerprint = Get-ReleaseTextHash "$root|$head|$branch|$dirty|$configHash|$policyHash"
    return [pscustomobject]@{
        Root=$root; Head=$head; Branch=$branch; Dirty=$dirty; ConfigHash=$configHash; PolicyHash=$policyHash; Fingerprint=$fingerprint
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
    $expected = (& (Join-Path $root 'tools/dev/verify.ps1') -Mode Governance -Plan) | ConvertFrom-Json
    $reasons = [Collections.Generic.List[string]]::new()
    $directories = @(Get-ChildItem -LiteralPath $verifyRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
    foreach ($directory in $directories) {
        if ($directory.Name -notmatch '^[0-9]{8}-[0-9]{6}-[0-9]{4}$') { continue }
        $path = Join-Path $directory.FullName 'result.json'
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        if (-not (Test-ReleaseCanonicalPath $path $root)) {
            $reasons.Add("$($directory.Name): receipt path is not canonical."); continue
        }
        $snapshot = Read-ReleaseReceipt $path
        $receipt = $snapshot.Record
        if (-not $receipt) { $reasons.Add("$($directory.Name): malformed receipt."); continue }
        if ($receipt.schemaVersion -ne 1 -or $receipt.mode -ne 'Governance') {
            $reasons.Add("$($directory.Name): receipt is not a Governance receipt."); continue
        }
        if ($receipt.status -ne 'passed' -or $receipt.dirty -isnot [bool] -or $receipt.dirty) {
            $reasons.Add("$($directory.Name): receipt did not pass on a clean worktree."); continue
        }
        if ([string]$receipt.source -ne $context.Head) {
            $reasons.Add("$($directory.Name): receipt source does not match current HEAD."); continue
        }
        if ($null -eq $receipt.skipped -or $receipt.skipped -ne 0 -or $receipt.reused -isnot [array] -or $receipt.reused.Count -ne 0) {
            $reasons.Add("$($directory.Name): receipt reused or skipped checks."); continue
        }
        $steps = @($receipt.steps)
        if ($steps.Count -ne $expected.Count -or $steps.Count -ne $receipt.plannedStepCount) {
            $reasons.Add("$($directory.Name): receipt step inventory is incomplete."); continue
        }
        $valid = $true
        for ($i = 0; $i -lt $steps.Count; $i++) {
            $step = $steps[$i]
            if ($step.status -cne 'PASS' -or $null -eq $step.exitCode -or $step.exitCode -ne 0 -or
                $step.tool -cne $expected[$i].tool -or
                (ConvertTo-Json -InputObject @($step.arguments) -Compress) -cne
                (ConvertTo-Json -InputObject @($expected[$i].arguments) -Compress)) { $valid = $false; break }
        }
        if (-not $valid) {
            $reasons.Add("$($directory.Name): receipt check identity or result does not match Governance."); continue
        }
        return [pscustomobject]@{
            Gate=$gate; Status='Passed'; Detail='Current clean governance receipt verified.'
            Reason='Current clean governance receipt verified.'
            EvaluatedAt=(Get-Date -Format o); ReceiptId=$directory.Name
            ReceiptHash=$snapshot.Sha256; EvidenceFingerprint=$context.Fingerprint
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
        if (-not (Test-ReleaseCanonicalPath $file.FullName $root)) {
            $reasons.Add("$($file.Name): receipt path is not canonical."); continue
        }
        $snapshot = Read-ReleaseReceipt $file.FullName
        $detail = $snapshot.Record
        if (-not $detail) { $reasons.Add("$($file.Name): malformed receipt."); continue }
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
        $fileHash = $snapshot.Sha256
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

function Get-ReleasePackageEvidence($Plan, $Context) {
    $gate = 'Package configuration'
    if ($Plan.Build -le 0) { return New-ReleaseBlockedEvidence $gate 'Set an explicit release version and build for package configuration.' }
    try {
        $pubspec = Get-Content -LiteralPath (Join-Path $Context.Root 'pubspec.yaml') -Raw
        if ($pubspec -notmatch '(?m)^version:\s*([^\s+#]+)\+([0-9]+)\s*$' -or
            $Matches[1] -cne $Plan.Version -or $Matches[2] -cne [string]$Plan.Build) {
            return New-ReleaseBlockedEvidence $gate 'Plan version and build must match pubspec.yaml.'
        }
        if (($Plan.Track -eq 'Stable' -and $Plan.Version.Contains('-')) -or
            ($Plan.Track -eq 'Experimental' -and -not $Plan.Version.Contains('-'))) {
            return New-ReleaseBlockedEvidence $gate 'Version prerelease marker is incompatible with the selected track.'
        }
        $result = Invoke-ReleaseCheck 'package-configuration' 'python.exe' @('tools/verify-windows-artifact.py','--configuration')
        if ($result.Status -ne 'PASS') { return New-ReleaseBlockedEvidence $gate 'The package configuration check failed or timed out.' }
        $report = $result.Output | ConvertFrom-Json
        if ($report.passed -isnot [bool] -or -not $report.passed) {
            return New-ReleaseBlockedEvidence $gate 'Package configuration is incomplete.'
        }
        if ((Get-ReleaseEvidenceContext).Fingerprint -ne $Context.Fingerprint) {
            return New-ReleaseBlockedEvidence $gate 'Release inputs changed during package configuration verification.'
        }
        return [pscustomobject]@{
            Gate=$gate; Status='Passed'; Detail='Local Windows and Android source configuration checked.'
            Reason='Local Windows and Android source configuration checked.'
            EvaluatedAt=(Get-Date -Format o); ReceiptId=(Split-Path $result.LogFile -Leaf)
            ReceiptHash=(Get-ReleaseFileHash $result.LogFile); EvidenceFingerprint=$Context.Fingerprint
        }
    } catch { return New-ReleaseBlockedEvidence $gate 'Package configuration could not be established locally.' }
}

function Invoke-ReleaseCheck([string]$Name, [string]$Tool, [string[]]$Arguments) {
    $root = Get-ReleaseRepositoryRoot
    $exe = (Get-Command $Tool -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $log = Join-Path $root ".buildlog/tdat/release-checks/$Name-$([Guid]::NewGuid().ToString('N')).log"
    if (-not (Test-ReleaseCanonicalPath $log $root)) { throw 'Noncanonical release check path.' }
    $options = @{ FilePath=$exe; Arguments=$Arguments; WorkingDirectory=$root; RepoRoot=$root
        LogFile=$log; TimeoutSeconds=30; InactivityTimeoutSeconds=20
        Environment=@{ GH_PROMPT_DISABLED='1'; GIT_TERMINAL_PROMPT='0' } }
    Invoke-BoundedProcess @options
}

function Update-ReleaseGateResults($Plan) {
    $policy = Get-ReleasePolicy
    $context = Get-ReleaseEvidenceContext
    $bound = -not $context.Dirty -and $context.Head -eq $Plan.SourceCommit -and $context.Branch -eq $Plan.Branch
    $attempt = [int]$Plan.LastAttempt + 1
    $evaluations = foreach ($gate in @($policy.MandatoryGates)) {
        if (-not $bound) {
            New-ReleaseBlockedEvidence $gate 'Release evidence is stale or unavailable: the plan requires its original clean source and branch.'
        } else { switch ($gate) {
            'Governance' { Get-ReleaseGovernanceEvidence }
            'Changed verification' { Get-ReleaseChangedEvidence }
            'Package configuration' { Get-ReleasePackageEvidence $Plan $context }
            'Signing prerequisites' {
                New-ReleaseBlockedEvidence $gate 'Use the protected Android signing workflow and verify the exact package provenance and signer evidence with dev release verify-signing.'
            }
            'Owner approval' {
                New-ReleaseBlockedEvidence $gate 'The owner approves the exact operation in GitHub after reviewing the candidate evidence. TDAT does not grant production authorization.'
            }
            'Stable-promotion compatibility' {
                New-ReleaseBlockedEvidence $gate 'Review the Windows and Android upgrade and migration receipts against the current Stable baseline on the promotion PR.'
            }
        }
        }
    }
    $inputsChanged = $bound -and (Get-ReleaseEvidenceContext).Fingerprint -ne $context.Fingerprint
    $results = [Collections.Generic.List[object]]::new()
    $attempts = [Collections.Generic.List[object]]::new()
    foreach ($evaluation in $evaluations) {
        $gate = $evaluation.Gate
        if ($inputsChanged -and $evaluation.Status -eq 'Passed') {
            $evaluation = New-ReleaseBlockedEvidence $gate 'Release inputs changed during preflight. Run it again on the original clean source and branch.'
        }
        $result = [pscustomobject]@{
            Trust = $(if ($evaluation.Status -eq 'Passed') { 'Local' } else { 'Unverified' })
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
    $Plan.ReadinessStatus = 'Blocked'
    $Plan.Journal = @($Plan.Journal) + [pscustomobject]@{
        Timestamp=(Get-Date -Format o); Event='preflight'; Attempt=$attempt
        ReadinessStatus=$Plan.ReadinessStatus; External=$false; Revision=[int]$Plan.Revision
    }
    $Plan.UpdatedAt = Get-Date -Format o
    return $Plan
}

function Save-ReleaseState($Plan) {
    $Plan.SchemaVersion = 3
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
        if (-not (Test-ReleaseCanonicalPath $pointerPath (Get-ReleaseRepositoryRoot))) { throw 'Noncanonical release pointer path.' }
        $pointer = Read-ReleaseJson $pointerPath
        if (-not $pointer) { return $null }
        if ($pointer.Corrupted) { throw 'Release latest pointer is malformed.' }
        switch ($pointer.SchemaVersion) {
            1 { $ReleaseId = [string]$pointer.Id } # Schema 1 stored a copy of the plan.
            2 { $ReleaseId = [string]$pointer.ReleaseId }
            default { throw "Release latest pointer uses unsupported schema version '$($pointer.SchemaVersion)'." }
        }
    }
    Assert-ReleaseId $ReleaseId
    $path = Join-Path $stateDir "$ReleaseId.json"
    if (-not (Test-ReleaseCanonicalPath $path (Get-ReleaseRepositoryRoot))) { throw 'Noncanonical release state path.' }
    $plan = Read-ReleaseJson $path
    if (-not $plan) { return $null }
    if ($plan.Corrupted) { throw "Release state '$ReleaseId' is malformed: $($plan.Error)" }
    if ([int]$plan.SchemaVersion -notin @(1, 2, 3)) {
        throw "Release state '$ReleaseId' uses unsupported schema version '$($plan.SchemaVersion)'."
    }
    if ([string]$plan.Id -ne $ReleaseId -or ($plan.SchemaVersion -ne 1 -and [int]$plan.Revision -lt 1)) {
        throw "Release state '$ReleaseId' has invalid identity or revision metadata."
    }
    foreach ($flag in @('ProductionPublicationEnabled','PrivateSigningEnabled','StablePromotionEnabled')) {
        if ($plan.$flag -isnot [bool] -or $plan.$flag) { throw "Invalid release policy flag '$flag' in state." }
    }
    # Upgrade legacy fields in memory. Only a successful mutation saves the new schema.
    if ($plan.SchemaVersion -eq 1) {
        if (($plan.PSObject.Properties['ReadinessStatus'] -and $plan.ReadinessStatus -ne 'Blocked') -or
            $plan.GateResults -isnot [array] -or @($plan.GateResults | Where-Object Status -ne 'Blocked').Count -gt 0) {
            throw 'Legacy release state claims unsupported readiness.'
        }
        $plan | Add-Member -NotePropertyMembers @{
            Revision=1; ReadinessStatus='Blocked'; VerifiedGateCount=0
            MandatoryGateCount=@($plan.MandatoryGates).Count; Attempts=@(); LastAttempt=0
        } -Force
    }
    if ($plan.ReadinessStatus -ne 'Blocked' -or $plan.Status -notin @('Pending','Blocked','Simulation complete')) { throw 'Release state claims unsupported readiness.' }
    if ($plan.SchemaVersion -in @(1, 2)) {
        $plan | Add-Member -Force -NotePropertyName Execution -NotePropertyValue (New-ReleaseExecutionState)
    }
    Assert-ReleaseExecutionState $plan
    if ($plan.PSObject.Properties['Live'] -and ($plan.Live.SchemaVersion -ne 1 -or -not $plan.Live.Inputs)) {
        throw 'Live release checkpoint uses an unsupported schema.'
    }
    return $plan
}

function New-ReleasePlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Track,
        [Parameter(Mandatory=$true)][string]$Version,
        [Parameter(Mandatory=$true)][int]$Build,
        $Live
    )
    $policy = Get-ReleasePolicy
    if ($Track -notin @('Dev','Experimental','Stable') -or
        $Version -notmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9a-z]+(?:[.-][0-9a-z]+)*)?$' -or $Build -lt 0) {
        throw 'Release identity requires Dev, Experimental or Stable, a version without build metadata, and a nonnegative build.'
    }
    $root = Get-ReleaseRepositoryRoot
    $commit = (& git -C $root rev-parse HEAD 2>$null).Trim()
    if ($LASTEXITCODE -ne 0 -or $commit -notmatch '^[a-f0-9]{40,64}$') { throw 'Cannot establish release source commit.' }
    $branch = (& git -C $root branch --show-current 2>$null).Trim()
    $id = "release-$((Get-Date).ToString('yyyyMMdd-HHmmss'))-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
    $plan = [pscustomobject]@{
        SchemaVersion = 3
        Id = $id
        Revision = 0
        Track = $Track
        Version = $Version
        Build = $Build
        Branch = $branch
        SourceCommit = $commit
        Status = 'Pending'
        Execution = New-ReleaseExecutionState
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
    if ($Live) { $plan | Add-Member -NotePropertyName Live -NotePropertyValue $Live }
    $lock = Enter-ReleaseLock $id
    try { return Save-ReleaseState $plan }
    finally { $lock.Dispose() }
}

function Invoke-ReleasePreflight {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$ReleaseId,
        [int]$ExpectedRevision = 0
    )
    Assert-ReleaseId $ReleaseId
    [void](Get-ReleasePolicy)
    $lock = Enter-ReleaseLock $ReleaseId
    try {
        $plan = Get-ReleasePlan -ReleaseId $ReleaseId
        if (-not $plan) { throw "Release '$ReleaseId' not found." }
        if ($ExpectedRevision -gt 0 -and [int]$plan.Revision -ne $ExpectedRevision) {
            throw 'Release state revision conflict. Reload release status before retrying.'
        }
        $plan = Update-ReleaseGateResults $plan
        $plan.Status = 'Blocked'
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
    [void](Get-ReleasePolicy)
    $lock = Enter-ReleaseLock $ReleaseId
    try {
        $plan = Get-ReleasePlan -ReleaseId $ReleaseId
        if (-not $plan) { throw "Release '$ReleaseId' not found." }
        if ($ExpectedRevision -gt 0 -and [int]$plan.Revision -ne $ExpectedRevision) {
            throw 'Release state revision conflict. Reload release status before retrying.'
        }
        [void](Get-ReleasePolicy)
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

# --- Phase B: resumable simulated release execution ---------------------------

function New-ReleaseExecutionState {
    return [pscustomobject]@{
        SchemaVersion = 1
        Status = 'Pending'
        Mode = 'Simulation'
        Authoritative = $false
        Owner = $null
        LastOwner = $null
        InputFingerprint = $null
        PauseRequested = $false
        NeedsReconciliation = $false
        StartedAt = $null
        UpdatedAt = $null
        CompletedAt = $null
        LastCheckpoint = $null
        Steps = @()
        History = @()
    }
}

function Assert-ReleaseExecutionTransition([string]$From, [string]$To) {
    if ($From -eq $To) { return }
    $allowed = $script:ReleaseExecutionTransitions[$From]
    if (-not $allowed -or $To -notin $allowed) {
        throw "Illegal release execution transition from '$From' to '$To'."
    }
}

function Assert-ReleaseStepTransition([string]$From, [string]$To) {
    if ($From -eq $To) { return }
    $allowed = $script:ReleaseStepTransitions[$From]
    if (-not $allowed -or $To -notin $allowed) {
        throw "Illegal release step transition from '$From' to '$To'."
    }
}

function Test-ReleaseStepCycleVisit([string]$Id, $Steps, [hashtable]$State) {
    if ($State[$Id] -eq 'visiting') { return $true }
    if ($State[$Id] -eq 'done') { return $false }
    $State[$Id] = 'visiting'
    $step = @($Steps | Where-Object { $_.Id -eq $Id }) | Select-Object -First 1
    if (-not $step) { $State[$Id] = 'done'; return $false }
    foreach ($dependency in @($step.Dependencies)) {
        if (Test-ReleaseStepCycleVisit ([string]$dependency) $Steps $State) { return $true }
    }
    $State[$Id] = 'done'
    return $false
}

function Assert-ReleaseExecutionState($Plan) {
    $execution = $Plan.Execution
    if (-not $execution) { throw 'Release execution state is missing.' }
    if ([int]$execution.SchemaVersion -ne 1) { throw 'Release execution state uses an unsupported schema version.' }
    if ([string]$execution.Status -notin $script:ReleaseExecutionStatuses) {
        throw "Release execution state has invalid status '$($execution.Status)'."
    }
    if ([string]$execution.Mode -ne 'Simulation') { throw 'Release execution state must remain in simulation mode.' }
    if ($execution.Authoritative -isnot [bool] -or $execution.Authoritative) { throw 'Simulated release execution state cannot be authoritative.' }
    if ($execution.Steps -isnot [array] -or $execution.History -isnot [array] -or
        $execution.PauseRequested -isnot [bool] -or $execution.NeedsReconciliation -isnot [bool]) {
        throw 'Release execution is missing required checkpoint fields.'
    }
    $steps = @($execution.Steps)
    $running = @($steps | Where-Object Status -eq 'Running')
    if ($running.Count -gt 1 -or ($running.Count -and $execution.Status -ne 'Running') -or
        ($execution.Status -eq 'Running' -and (-not $execution.Owner.PID -or -not $execution.Owner.StartedTicks)) -or
        ($running.Count -and ($running[0].Owner.PID -ne $execution.Owner.PID -or $running[0].Owner.StartedTicks -ne $execution.Owner.StartedTicks))) {
        throw 'Release execution owner and active attempt disagree.'
    }
    $unresolved = @($steps | Where-Object { $_.Status -eq 'Interrupted' -and -not $_.SafeToRepeat })
    if ($execution.NeedsReconciliation -ne ($unresolved.Count -gt 0)) { throw 'Release reconciliation state disagrees with the interrupted step.' }
    $ids = @{}
    foreach ($step in $steps) {
        if ([string]$step.Id -notmatch '^step-[0-9]+$') { throw 'Release execution step has an invalid identifier.' }
        if ($ids.ContainsKey([string]$step.Id)) { throw 'Release execution step identifiers must be unique.' }
        $ids[[string]$step.Id] = $true
        if ([string]$step.Status -notin $script:ReleaseExecutionStatuses) {
            throw "Release execution step '$($step.Id)' has invalid status '$($step.Status)'."
        }
        if ($null -eq $step.Attempts -or $null -eq $step.CycleAttempts -or
            $step.Attempts -lt $step.CycleAttempts -or $step.CycleAttempts -lt 0 -or $step.CycleAttempts -gt $step.MaxAttempts) { throw "Release execution step '$($step.Id)' has an invalid attempt count." }
        if ($null -ne $step.Classification -and
            [string]$step.Classification -notin $script:ReleaseStepFailureClassifications) {
            throw "Release execution step '$($step.Id)' has an invalid failure classification."
        }
    }
    foreach ($step in $steps) {
        foreach ($dependency in @($step.Dependencies)) {
            if (-not $ids.ContainsKey([string]$dependency)) {
                throw "Release execution step '$($step.Id)' depends on unknown step '$dependency'."
            }
        }
        if (Test-ReleaseStepCycleVisit ([string]$step.Id) $steps @{}) {
            throw 'Release execution dependencies contain a cycle.'
        }
    }
    if ($steps.Count -gt 0) {
        $definitions = @(New-ReleaseExecutionStepDefinitions)
        if ($steps.Count -ne $definitions.Count) { throw 'Release execution has an incomplete step inventory.' }
        for ($i = 0; $i -lt $steps.Count; $i++) {
            $step = $steps[$i]
            $expected = $definitions[$i]
            if ($step.Id -cne $expected.Id -or $step.Name -cne $expected.Name -or $step.Gate -ne $expected.Gate -or
                $step.Sensitive -isnot [bool] -or $step.Sensitive -ne $expected.Sensitive -or
                $step.Simulated -isnot [bool] -or -not $step.Simulated -or
                $step.External -isnot [bool] -or $step.External -or $step.Destructive -isnot [bool] -or $step.Destructive -or
                $step.SafeToRepeat -isnot [bool] -or $step.SafeToRetry -isnot [bool] -or $step.MaxAttempts -ne $expected.MaxAttempts -or
                ($step.Dependencies -join ',') -cne ($expected.Dependencies -join ',')) {
                throw "Release execution step '$($step.Id)' differs from the simulation workflow."
            }
        }
    }
    if ([string]$execution.Status -eq 'Passed') {
        if ($steps.Count -eq 0 -or @($steps | Where-Object { $_.Status -ne 'Passed' }).Count -gt 0) {
            throw 'A passed release execution must have every step passed.'
        }
    }
}

function Get-ReleaseOwner {
    $process = Get-Process -Id $PID
    return [pscustomobject]@{
        PID = $PID
        StartedTicks = $process.StartTime.ToUniversalTime().Ticks.ToString()
        Worktree = Get-ReleaseRepositoryRoot
    }
}

function Test-ReleaseOwnerLive($Owner) {
    if (-not $Owner -or -not $Owner.PID) { return $false }
    $process = Get-Process -Id ([int]$Owner.PID) -ErrorAction SilentlyContinue
    if (-not $process) { return $false }
    if (-not $Owner.StartedTicks) { return $true }
    return ([string]$process.StartTime.ToUniversalTime().Ticks -eq [string]$Owner.StartedTicks)
}

function Get-ReleaseExecutionInputFingerprint($Plan) {
    $context = Get-ReleaseEvidenceContext
    $source = [ordered]@{
        Root = $context.Root
        Head = $context.Head
        WorkingSource = $(if ($context.Dirty) {
            Get-TaskInputFingerprint ([pscustomobject]@{ Worktree=$context.Root; StartingCommit=$Plan.SourceCommit })
        })
        Branch = $context.Branch
        Track = [string]$Plan.Track
        Version = [string]$Plan.Version
        Build = [int]$Plan.Build
        Policy = $context.PolicyHash
        Config = $context.ConfigHash
        Workflow = (Get-ReleaseFileHash (Join-Path $PSScriptRoot 'Release.psm1'))
    }
    return Get-ReleaseTextHash ($source | ConvertTo-Json -Compress)
}

function New-ReleaseExecutionStepDefinitions {
    $definitions = @(
        [pscustomobject]@{ Id = 'step-1'; Name = 'prepare-release-record'; Gate = 'Governance'; Sensitive = $false },
        [pscustomobject]@{ Id = 'step-2'; Name = 'simulate-package-manifest'; Gate = 'Package configuration'; Sensitive = $false },
        [pscustomobject]@{ Id = 'step-3'; Name = 'simulate-signing-precheck'; Gate = 'Signing prerequisites'; Sensitive = $true },
        [pscustomobject]@{ Id = 'step-4'; Name = 'simulate-approval-request'; Gate = 'Owner approval'; Sensitive = $false },
        [pscustomobject]@{ Id = 'step-5'; Name = 'simulate-stable-compatibility'; Gate = 'Stable-promotion compatibility'; Sensitive = $false },
        [pscustomobject]@{ Id = 'step-6'; Name = 'simulate-required-verification-and-ci'; Gate = 'Changed verification'; Sensitive = $false },
        [pscustomobject]@{ Id = 'step-7'; Name = 'simulate-packaging'; Gate = 'Package configuration'; Sensitive = $false },
        [pscustomobject]@{ Id = 'step-8'; Name = 'simulate-artifact-verification-and-release-preparation'; Gate = $null; Sensitive = $false },
        [pscustomobject]@{ Id = 'step-9'; Name = 'simulate-offline-signing-and-signed-artifact-verification'; Gate = 'Signing prerequisites'; Sensitive = $true },
        [pscustomobject]@{ Id = 'step-10'; Name = 'simulate-stable-promotion'; Gate = 'Stable-promotion compatibility'; Sensitive = $true },
        [pscustomobject]@{ Id = 'step-11'; Name = 'simulate-publication'; Gate = 'Owner approval'; Sensitive = $true },
        [pscustomobject]@{ Id = 'step-12'; Name = 'simulate-website-deployment'; Gate = 'Owner approval'; Sensitive = $true },
        [pscustomobject]@{ Id = 'step-13'; Name = 'simulate-update-feed-verification'; Gate = $null; Sensitive = $false }
    )
    $steps = [Collections.Generic.List[object]]::new()
    $index = 0
    foreach ($definition in $definitions) {
        $index++
        $dependencies = if ($index -eq 1) { @() } else { @("step-$($index - 1)") }
        $steps.Add([pscustomobject]@{
            Id = $definition.Id
            Name = $definition.Name
            Gate = $definition.Gate
            Dependencies = @($dependencies)
            Status = 'Pending'
            Attempts = 0
            MaxAttempts = 2
            CycleAttempts = 0
            SafeToRepeat = $true
            SafeToRetry = $true
            Simulated = $true
            Sensitive = [bool]$definition.Sensitive
            External = $false
            Destructive = $false
            Reconciled = $false
            InputFingerprint = $null
            Evidence = $null
            Classification = $null
            Error = $null
            StartedAt = $null
            FinishedAt = $null
            Owner = $null
        })
    }
    return @($steps.ToArray())
}

function Get-ReleaseStepEvidenceHash([string]$StepId, [string]$Fingerprint, [int]$Attempt, [string]$Outcome) {
    return Get-ReleaseTextHash "$StepId|$Fingerprint|$Attempt|$Outcome|simulation"
}

function Test-ReleaseStepEvidence($Step, [string]$Fingerprint) {
    $evidence = $Step.Evidence
    if (-not $evidence) { return $false }
    if ($evidence.Simulated -isnot [bool] -or -not $evidence.Simulated -or
        $evidence.Authoritative -isnot [bool] -or $evidence.Authoritative -or
        $evidence.StepId -cne $Step.Id -or $evidence.Attempt -ne $Step.Attempts -or
        $evidence.Outcome -notin @('passed','reconciled') -or $Step.InputFingerprint -ne $Fingerprint) { return $false }
    if ([string]$evidence.InputFingerprint -ne $Fingerprint) { return $false }
    $expected = Get-ReleaseStepEvidenceHash ([string]$evidence.StepId) ([string]$evidence.InputFingerprint) ([int]$evidence.Attempt) ([string]$evidence.Outcome)
    return ([string]$evidence.Hash -eq $expected)
}

function Add-ReleaseExecutionEvent($Plan, [string]$Event, [string]$Status, [string]$StepId = $null,
    [string]$Classification = $null, [int]$Attempt = 0, [string]$Detail = $null) {
    $entry = [pscustomobject]@{
        Timestamp = (Get-Date -Format o)
        Event = $Event
        Status = $Status
        StepId = $StepId
        Classification = $Classification
        Attempt = $Attempt
        Detail = $Detail
        Revision = [int]$Plan.Revision
    }
    $Plan.Execution.History = @($Plan.Execution.History) + $entry
    $Plan.Execution.LastCheckpoint = $entry
    $Plan.Execution.UpdatedAt = $entry.Timestamp
}

function Set-ReleaseExecutionStatus($Plan, [string]$Status) {
    $current = [string]$Plan.Execution.Status
    Assert-ReleaseExecutionTransition $current $Status
    $Plan.Execution.Status = $Status
    if ($Status -eq 'Running' -and -not $Plan.Execution.StartedAt) {
        $Plan.Execution.StartedAt = Get-Date -Format o
    }
    if ($Status -eq 'Running') {
        $Plan.Execution.CompletedAt = $null
    }
    if ($Status -in @('Passed', 'Failed', 'Blocked')) {
        $Plan.Execution.CompletedAt = Get-Date -Format o
    }
    if ($Status -ne 'Running') {
        $Plan.Execution.LastOwner = $Plan.Execution.Owner
        $Plan.Execution.Owner = $null
    }
    $Plan.Execution.UpdatedAt = Get-Date -Format o
}

function Get-ReleaseDependentStepIds($Plan, [string]$StepId) {
    $result = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $queue = [Collections.Generic.Queue[string]]::new()
    $queue.Enqueue($StepId)
    while ($queue.Count -gt 0) {
        $id = $queue.Dequeue()
        foreach ($step in @($Plan.Execution.Steps)) {
            if (@($step.Dependencies) -contains $id -and $result.Add([string]$step.Id)) {
                $queue.Enqueue([string]$step.Id)
            }
        }
    }
    return @($result)
}

function Invalidate-ReleaseExecutionStep($Plan, [string]$StepId, [string]$Reason) {
    $targets = @($StepId) + @(Get-ReleaseDependentStepIds $Plan $StepId)
    foreach ($id in ($targets | Select-Object -Unique)) {
        $step = @($Plan.Execution.Steps | Where-Object { $_.Id -eq $id }) | Select-Object -First 1
        if (-not $step -or ($step.Status -eq 'Interrupted' -and -not $step.SafeToRepeat)) { continue }
        if ($step.Status -ne 'Pending') {
            Assert-ReleaseStepTransition ([string]$step.Status) 'Pending'
            $step.Status = 'Pending'
        }
        $step.CycleAttempts = 0
        $step.Evidence = $null
        $step.InputFingerprint = $null
        $step.Classification = $null
        $step.Error = $null
        $step.StartedAt = $null
        $step.FinishedAt = $null
        $step.Owner = $null
        Add-ReleaseExecutionEvent $Plan 'step-invalidated' 'Pending' $id $null ([int]$step.Attempts) $Reason
    }
}

function Update-ReleaseExecutionAggregate($Plan) {
    $steps = @($Plan.Execution.Steps)
    $target = 'Pending'
    if ($steps.Count -eq 0) {
        $target = 'Pending'
    } elseif (@($steps | Where-Object { $_.Status -eq 'Running' }).Count -gt 0) {
        $target = 'Running'
    } elseif (@($steps | Where-Object { $_.Status -eq 'Interrupted' }).Count -gt 0) {
        $target = 'Interrupted'
    } elseif (@($steps | Where-Object { $_.Status -eq 'Blocked' }).Count -gt 0) {
        $target = 'Blocked'
    } elseif (@($steps | Where-Object { $_.Status -eq 'Failed' }).Count -gt 0) {
        $target = 'Failed'
    } elseif (@($steps | Where-Object { $_.Status -eq 'Paused' }).Count -gt 0) {
        $target = 'Paused'
    } elseif (@($steps | Where-Object { $_.Status -ne 'Passed' }).Count -eq 0) {
        $target = 'Passed'
    } else {
        $target = if ([string]$Plan.Execution.Status -eq 'Running') { 'Running' } else { 'Pending' }
    }
    if ([string]$Plan.Execution.Status -ne $target) {
        $previous = [string]$Plan.Execution.Status
        Set-ReleaseExecutionStatus $Plan $target
        if ($target -eq 'Passed' -and $previous -ne 'Passed') {
            Add-ReleaseExecutionEvent $Plan 'execution-passed' 'Passed' $null $null 0 'All simulated steps completed; readiness remains separately evaluated.'
        }
    }
    if ($target -eq 'Interrupted') {
        $Plan.Execution.NeedsReconciliation = @($steps | Where-Object { $_.Status -eq 'Interrupted' -and -not $_.SafeToRepeat }).Count -gt 0
    } elseif ($target -ne 'Running') {
        $Plan.Execution.NeedsReconciliation = $false
    }
}

function Get-ReleaseSimulationScenario([string]$StepId) {
    $path = Join-Path (Get-ReleaseRepositoryRoot) '.buildlog\tdat\release-simulation.json'
    $fallback = [pscustomobject]@{ Mode = 'pass'; Failures = 0; DelayMilliseconds = 0 }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $fallback }
    try { $document = Get-Content -LiteralPath $path -Raw -Encoding utf8 | ConvertFrom-Json }
    catch { return [pscustomobject]@{ Mode = 'malformed'; Failures = 0; DelayMilliseconds = 0 } }
    if ([int]$document.SchemaVersion -ne 1 -or -not $document.Steps) {
        return [pscustomobject]@{ Mode = 'malformed'; Failures = 0; DelayMilliseconds = 0 }
    }
    $entry = $null
    if ($document.Steps.PSObject.Properties[$StepId]) { $entry = $document.Steps.$StepId }
    if (-not $entry) { return $fallback }
    $mode = if ([string]$entry.Mode) { [string]$entry.Mode } else { 'pass' }
    if ($mode -notin @('pass', 'fail-transient', 'fail-permanent', 'fail-verification',
            'missing-approval', 'policy-violation', 'ambiguous', 'interrupt')) {
        $mode = 'malformed'
    }
    return [pscustomobject]@{
        Mode = $mode
        Failures = [Math]::Max(0, [int]$entry.Failures)
        DelayMilliseconds = [Math]::Max(0, [Math]::Min(5000, [int]$entry.DelayMilliseconds))
    }
}

function Get-ReleaseStepOutcome($Scenario, [int]$Attempt) {
    $mode = [string]$Scenario.Mode
    if ($mode -eq 'pass') {
        return [pscustomobject]@{ Status = 'Passed'; Classification = $null; Error = $null; SafeToRetry = $true; SafeToRepeat = $true }
    }
    if ($mode -eq 'fail-transient' -and $Attempt -gt [int]$Scenario.Failures) {
        return [pscustomobject]@{ Status = 'Passed'; Classification = $null; Error = $null; SafeToRetry = $true; SafeToRepeat = $true }
    }
    switch ($mode) {
        'fail-transient' {
            return [pscustomobject]@{ Status = 'Failed'; Classification = 'transient'; Error = "Simulated transient failure on attempt $Attempt."; SafeToRetry = $true; SafeToRepeat = $true }
        }
        'fail-permanent' {
            return [pscustomobject]@{ Status = 'Failed'; Classification = 'permanent'; Error = 'Simulated permanent failure.'; SafeToRetry = $false; SafeToRepeat = $false }
        }
        'fail-verification' {
            return [pscustomobject]@{ Status = 'Failed'; Classification = 'verification'; Error = 'Simulated verification failure.'; SafeToRetry = $false; SafeToRepeat = $false }
        }
        'missing-approval' {
            return [pscustomobject]@{ Status = 'Blocked'; Classification = 'missing-approval'; Error = 'Simulated missing owner approval.'; SafeToRetry = $false; SafeToRepeat = $false }
        }
        'policy-violation' {
            return [pscustomobject]@{ Status = 'Blocked'; Classification = 'policy-violation'; Error = 'Simulated policy violation.'; SafeToRetry = $false; SafeToRepeat = $false }
        }
        'ambiguous' {
            return [pscustomobject]@{ Status = 'Interrupted'; Classification = 'ambiguous'; Error = 'Simulated ambiguous outcome; reconciliation is required.'; SafeToRetry = $false; SafeToRepeat = $false }
        }
        'interrupt' {
            return [pscustomobject]@{ Status = 'Interrupted'; Classification = 'interrupted'; Error = 'Simulated interrupted execution.'; SafeToRetry = $false; SafeToRepeat = $true }
        }
        default {
            return [pscustomobject]@{ Status = 'Blocked'; Classification = 'policy-violation'; Error = 'Simulation scenario is malformed.'; SafeToRetry = $false; SafeToRepeat = $false }
        }
    }
}

function Test-ReleaseStepDependencies($Plan, $Step, [string]$Fingerprint) {
    foreach ($dependencyId in @($Step.Dependencies)) {
        $dependency = @($Plan.Execution.Steps | Where-Object { $_.Id -eq $dependencyId }) | Select-Object -First 1
        if (-not $dependency -or $dependency.Status -ne 'Passed' -or -not (Test-ReleaseStepEvidence $dependency $Fingerprint)) {
            return $false
        }
    }
    return $true
}

function Invoke-ReleaseExecutionRun([string]$ReleaseId) {
    while ($true) {
        $work = $null
        $lock = Enter-ReleaseLock $ReleaseId
        try {
            $plan = Get-ReleasePlan -ReleaseId $ReleaseId
            if (-not $plan) { throw "Release '$ReleaseId' not found." }
            $fingerprint = Get-ReleaseExecutionInputFingerprint $plan
            if ($plan.Execution.InputFingerprint -and [string]$plan.Execution.InputFingerprint -ne $fingerprint) {
                foreach ($step in @($plan.Execution.Steps | Where-Object { $_.Status -eq 'Passed' })) {
                    Invalidate-ReleaseExecutionStep $plan ([string]$step.Id) 'Release inputs changed.'
                }
                $plan.Execution.InputFingerprint = $fingerprint
                Add-ReleaseExecutionEvent $plan 'inputs-invalidated' ([string]$plan.Execution.Status) $null $null 0 'Source, configuration or release inputs changed.'
            } elseif (-not $plan.Execution.InputFingerprint) {
                $plan.Execution.InputFingerprint = $fingerprint
            }

            if ([bool]$plan.Execution.PauseRequested) {
                $plan.Execution.PauseRequested = $false
                Set-ReleaseExecutionStatus $plan 'Paused'
                Add-ReleaseExecutionEvent $plan 'execution-paused' 'Paused' $null $null 0 'Pause request honored at a safe boundary.'
                return Save-ReleaseState $plan
            }

            $next = $null
            foreach ($step in @($plan.Execution.Steps)) {
                if ($step.Status -eq 'Passed') {
                    if (Test-ReleaseStepEvidence $step $fingerprint) { continue }
                    Invalidate-ReleaseExecutionStep $plan ([string]$step.Id) 'Completed step evidence is invalid.'
                }
                if ($step.Status -eq 'Interrupted' -and -not [bool]$step.SafeToRepeat) {
                    $plan.Execution.NeedsReconciliation = $true
                    Update-ReleaseExecutionAggregate $plan
                    Add-ReleaseExecutionEvent $plan 'reconciliation-required' 'Interrupted' ([string]$step.Id) ([string]$step.Classification) ([int]$step.Attempts) ([string]$step.Error)
                    return Save-ReleaseState $plan
                }
                if ($step.Status -eq 'Interrupted' -or $step.Status -eq 'Paused') {
                    Assert-ReleaseStepTransition ([string]$step.Status) 'Pending'
                    $step.Status = 'Pending'
                    Add-ReleaseExecutionEvent $plan 'step-ready' 'Pending' ([string]$step.Id) $null ([int]$step.Attempts) 'Interrupted or paused step is safe to repeat.'
                }
                if (-not (Test-ReleaseStepDependencies $plan $step $fingerprint)) {
                    Update-ReleaseExecutionAggregate $plan
                    Add-ReleaseExecutionEvent $plan 'dependency-blocked' ([string]$plan.Execution.Status) ([string]$step.Id) 'invalid-evidence' ([int]$step.Attempts) 'A prerequisite has no valid completed attempt.'
                    return Save-ReleaseState $plan
                }
                $next = $step
                break
            }

            if (-not $next) {
                Update-ReleaseExecutionAggregate $plan
                return Save-ReleaseState $plan
            }

            if ($next.Status -in @('Failed','Blocked') -and
                ($next.Classification -ne 'transient' -or -not $next.SafeToRetry -or $next.Sensitive)) {
                Update-ReleaseExecutionAggregate $plan
                return Save-ReleaseState $plan
            }
            if ([int]$next.CycleAttempts -ge [int]$next.MaxAttempts) {
                Set-ReleaseExecutionStatus $plan 'Blocked'
                Add-ReleaseExecutionEvent $plan 'attempt-limit-reached' ([string]$plan.Execution.Status) ([string]$next.Id) ([string]$next.Classification) ([int]$next.Attempts) 'The step exhausted its bounded attempt budget.'
                return Save-ReleaseState $plan
            }

            $scenario = Get-ReleaseSimulationScenario ([string]$next.Id)
            Assert-ReleaseStepTransition ([string]$next.Status) 'Running'
            $next.Status = 'Running'
            $next.Attempts = [int]$next.Attempts + 1
            $next.CycleAttempts = [int]$next.CycleAttempts + 1
            $next.SafeToRepeat = $next.Id -notin @('step-9','step-10','step-11','step-12')
            $next.StartedAt = Get-Date -Format o
            $next.FinishedAt = $null
            $next.Owner = Get-ReleaseOwner
            $next.Classification = $null
            $next.Error = $null
            $plan.Execution.NeedsReconciliation = $false
            Add-ReleaseExecutionEvent $plan 'step-started' 'Running' ([string]$next.Id) $null ([int]$next.Attempts) 'Simulated step attempt started.'
            $plan = Save-ReleaseState $plan
            $work = [pscustomobject]@{ StepId = [string]$next.Id; Attempt = [int]$next.Attempts; CycleAttempt = $next.CycleAttempts; Scenario = $scenario; Fingerprint = $fingerprint }
        } finally { $lock.Dispose() }

        if (-not $work) { return (Get-ReleasePlan -ReleaseId $ReleaseId) }

        if ([int]$work.Scenario.DelayMilliseconds -gt 0) {
            Start-Sleep -Milliseconds ([int]$work.Scenario.DelayMilliseconds)
        }
        $outcome = Get-ReleaseStepOutcome $work.Scenario $work.CycleAttempt
        $retry = $false
        $lock = Enter-ReleaseLock $ReleaseId
        try {
            $plan = Get-ReleasePlan -ReleaseId $ReleaseId
            $step = @($plan.Execution.Steps | Where-Object { $_.Id -eq $work.StepId }) | Select-Object -First 1
            if (-not $step -or $step.Status -ne 'Running' -or $step.Attempts -ne $work.Attempt -or $step.Owner.PID -ne $PID) {
                throw 'Release step state changed while the simulated step was running.'
            }
            $fingerprint = $work.Fingerprint
            if ($outcome.Status -eq 'Passed' -and (Get-ReleaseExecutionInputFingerprint $plan) -ne $fingerprint) {
                $outcome = [pscustomobject]@{ Status='Interrupted'; Classification='interrupted'; Error='Inputs changed during this attempt.'; SafeToRepeat=$true; SafeToRetry=$false }
            }
            $step.FinishedAt = Get-Date -Format o
            $step.Owner = $null
            switch ([string]$outcome.Status) {
                'Passed' {
                    $step.Status = 'Passed'
                    $step.Classification = $null
                    $step.Error = $null
                    $step.InputFingerprint = $fingerprint
                    $step.Evidence = [pscustomobject]@{
                        StepId = [string]$step.Id
                        InputFingerprint = $fingerprint
                        Attempt = [int]$step.Attempts
                        Outcome = 'passed'
                        Simulated = $true
                        Authoritative = $false
                        Reference = "execution/$ReleaseId/$($step.Id)@$($step.Attempts)"
                        Hash = (Get-ReleaseStepEvidenceHash ([string]$step.Id) $fingerprint ([int]$step.Attempts) 'passed')
                    }
                    Add-ReleaseExecutionEvent $plan 'step-passed' 'Passed' ([string]$step.Id) $null ([int]$step.Attempts) 'Simulated step passed.'
                }
                'Failed' {
                    $step.Status = 'Failed'
                    $step.Classification = [string]$outcome.Classification
                    $step.Error = [string]$outcome.Error
                    $step.SafeToRetry = [bool]$outcome.SafeToRetry
                    Add-ReleaseExecutionEvent $plan 'step-failed' 'Failed' ([string]$step.Id) ([string]$outcome.Classification) ([int]$step.Attempts) ([string]$outcome.Error)
                }
                'Blocked' {
                    $step.Status = 'Blocked'
                    $step.Classification = [string]$outcome.Classification
                    $step.Error = [string]$outcome.Error
                    $step.SafeToRetry = [bool]$outcome.SafeToRetry
                    Add-ReleaseExecutionEvent $plan 'step-blocked' 'Blocked' ([string]$step.Id) ([string]$outcome.Classification) ([int]$step.Attempts) ([string]$outcome.Error)
                }
                'Interrupted' {
                    $step.Status = 'Interrupted'
                    $step.Classification = [string]$outcome.Classification
                    $step.Error = [string]$outcome.Error
                    $step.SafeToRepeat = [bool]$outcome.SafeToRepeat
                    $step.SafeToRetry = [bool]$outcome.SafeToRetry
                    Add-ReleaseExecutionEvent $plan 'step-interrupted' 'Interrupted' ([string]$step.Id) ([string]$outcome.Classification) ([int]$step.Attempts) ([string]$outcome.Error)
                }
                default { throw 'Unsupported simulated step outcome.' }
            }
            if ([string]$outcome.Status -eq 'Failed' -and [string]$outcome.Classification -eq 'transient' -and
                [bool]$outcome.SafeToRetry -and -not [bool]$step.Sensitive -and -not [bool]$step.External -and
                -not [bool]$step.Destructive -and [int]$step.CycleAttempts -lt [int]$step.MaxAttempts) {
                $retry = $true
            }
            if ($plan.Execution.PauseRequested) {
                $plan.Execution.PauseRequested = $false
                Set-ReleaseExecutionStatus $plan 'Paused'
                $plan.Execution.NeedsReconciliation = $step.Status -eq 'Interrupted' -and -not $step.SafeToRepeat
                Add-ReleaseExecutionEvent $plan 'execution-paused' 'Paused'
                $retry = $false
            } elseif (-not $retry) { Update-ReleaseExecutionAggregate $plan }
            $plan = Save-ReleaseState $plan
        } finally { $lock.Dispose() }

        if ($retry) {
            $delay = [Math]::Min(500, [int](100 * [Math]::Pow(2, [Math]::Max(0, $work.Attempt - 1))))
            Start-Sleep -Milliseconds $delay
            continue
        }
        if ([string]$plan.Execution.Status -eq 'Running') { continue }
        return $plan
    }
}

function Invoke-ReleaseExecutionStart([string]$ReleaseId, [int]$ExpectedRevision, [switch]$ResumeMode) {
    Assert-ReleaseId $ReleaseId
    [void](Get-ReleasePolicy)
    $lock = Enter-ReleaseLock $ReleaseId
    try {
        $plan = Get-ReleasePlan -ReleaseId $ReleaseId
        if (-not $plan) { throw "Release '$ReleaseId' not found." }
        if ($ExpectedRevision -gt 0 -and [int]$plan.Revision -ne $ExpectedRevision) {
            throw 'Release state revision conflict. Reload release status before retrying.'
        }
        if (@($plan.Execution.Steps).Count -eq 0) {
            $plan.Execution.Steps = @(New-ReleaseExecutionStepDefinitions)
        }
        $fingerprint = Get-ReleaseExecutionInputFingerprint $plan
        $status = [string]$plan.Execution.Status
        $event = if ($ResumeMode) { 'execution-resumed' } else { 'execution-started' }
        if ($plan.Execution.InputFingerprint -and [string]$plan.Execution.InputFingerprint -ne $fingerprint) {
            Add-ReleaseExecutionEvent $plan 'inputs-invalidated' $status $null $null 0 'Source, configuration or release inputs changed.'
        }

        if ($status -eq 'Running') {
            if (Test-ReleaseOwnerLive $plan.Execution.Owner) {
                throw "Release '$ReleaseId' is already running in another process."
            }
            foreach ($step in @($plan.Execution.Steps | Where-Object { $_.Status -eq 'Running' })) {
                Assert-ReleaseStepTransition 'Running' 'Interrupted'
                $step.Status = 'Interrupted'
                $step.Owner = $null
                $step.FinishedAt = Get-Date -Format o
                $step.Classification = if ([bool]$step.SafeToRepeat) { 'interrupted' } else { 'ambiguous' }
                $step.Error = 'Execution owner is no longer running.'
                Add-ReleaseExecutionEvent $plan 'step-abandoned' 'Interrupted' ([string]$step.Id) ([string]$step.Classification) ([int]$step.Attempts) ([string]$step.Error)
            }
            $plan.Execution.NeedsReconciliation = @($plan.Execution.Steps | Where-Object { $_.Status -eq 'Interrupted' -and -not $_.SafeToRepeat }).Count -gt 0
            Set-ReleaseExecutionStatus $plan 'Interrupted'
            Add-ReleaseExecutionEvent $plan 'abandoned-execution-recovered' 'Interrupted' $null 'interrupted' 0 'Recovered an abandoned running state without repeating unsafe steps.'
            $status = 'Interrupted'
            $plan = Save-ReleaseState $plan
        }

        if ([bool]$plan.Execution.NeedsReconciliation) {
            throw 'Release execution has an ambiguous step outcome. Run dev release reconcile before resuming.'
        }
        if ($plan.Execution.InputFingerprint -and $plan.Execution.InputFingerprint -ne $fingerprint) {
            foreach ($step in @($plan.Execution.Steps | Where-Object Status -eq 'Passed')) {
                if ($step.Status -eq 'Passed') { Invalidate-ReleaseExecutionStep $plan $step.Id 'Release inputs changed.' }
            }
            if ($status -eq 'Passed') { Set-ReleaseExecutionStatus $plan 'Running' }
        }
        if ($status -in @('Interrupted','Paused')) {
            foreach ($step in @($plan.Execution.Steps | Where-Object { $_.Status -eq 'Interrupted' })) {
                Assert-ReleaseStepTransition 'Interrupted' 'Pending'
                $step.Status = 'Pending'
                Add-ReleaseExecutionEvent $plan 'step-ready' 'Pending' ([string]$step.Id) $null ([int]$step.Attempts) 'Interrupted step is safe to repeat.'
            }
        }

        if ($status -eq 'Passed') {
            $invalid = @($plan.Execution.Steps | Where-Object { $_.Status -ne 'Passed' -or -not (Test-ReleaseStepEvidence $_ $fingerprint) })
            if ([string]$plan.Execution.InputFingerprint -eq $fingerprint -and $invalid.Count -eq 0) {
                return $plan
            }
            foreach ($step in @($plan.Execution.Steps | Where-Object { $_.Status -eq 'Passed' })) {
                if (-not (Test-ReleaseStepEvidence $step $fingerprint)) {
                    Invalidate-ReleaseExecutionStep $plan ([string]$step.Id) 'Completed step evidence is invalid.'
                }
            }
            Set-ReleaseExecutionStatus $plan 'Running'
        } elseif ($status -ne 'Running') {
            Set-ReleaseExecutionStatus $plan 'Running'
        }

        $plan.Execution.Owner = Get-ReleaseOwner
        $plan.Execution.InputFingerprint = $fingerprint
        $plan.Execution.PauseRequested = $false
        $plan.Execution.NeedsReconciliation = $false
        Add-ReleaseExecutionEvent $plan $event 'Running' $null $null 0 'Resumable release execution is running in simulation mode.'
        $plan = Save-ReleaseState $plan
    } finally { $lock.Dispose() }
    return Invoke-ReleaseExecutionRun $ReleaseId
}

function Start-ReleaseExecution {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$ReleaseId, [int]$ExpectedRevision = 0)
    return Invoke-ReleaseExecutionStart -ReleaseId $ReleaseId -ExpectedRevision $ExpectedRevision
}

function Resume-ReleaseExecution {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$ReleaseId, [int]$ExpectedRevision = 0)
    return Invoke-ReleaseExecutionStart -ReleaseId $ReleaseId -ExpectedRevision $ExpectedRevision -ResumeMode
}

function Suspend-ReleaseExecution {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$ReleaseId, [int]$ExpectedRevision = 0)
    Assert-ReleaseId $ReleaseId
    [void](Get-ReleasePolicy)
    $lock = Enter-ReleaseLock $ReleaseId
    try {
        $plan = Get-ReleasePlan -ReleaseId $ReleaseId
        if (-not $plan) { throw "Release '$ReleaseId' not found." }
        if ($ExpectedRevision -gt 0 -and [int]$plan.Revision -ne $ExpectedRevision) {
            throw 'Release state revision conflict. Reload release status before retrying.'
        }
        if (@($plan.Execution.Steps).Count -eq 0) {
            $plan.Execution.Steps = @(New-ReleaseExecutionStepDefinitions)
        }
        $status = [string]$plan.Execution.Status
        if ($status -eq 'Paused') { return $plan }
        if ($status -eq 'Passed') { return $plan }
        if ($status -eq 'Running' -and (Test-ReleaseOwnerLive $plan.Execution.Owner)) {
            $plan.Execution.PauseRequested = $true
            Add-ReleaseExecutionEvent $plan 'pause-requested' 'Running' $null $null 0 'Pause will be honored at the next safe boundary.'
            return Save-ReleaseState $plan
        }
        if ($status -eq 'Running') {
            foreach ($step in @($plan.Execution.Steps | Where-Object { $_.Status -eq 'Running' })) {
                Assert-ReleaseStepTransition 'Running' 'Interrupted'
                $step.Status = 'Interrupted'
                $step.Owner = $null
                $step.FinishedAt = Get-Date -Format o
                $step.Classification = if ([bool]$step.SafeToRepeat) { 'interrupted' } else { 'ambiguous' }
                $step.Error = 'Execution owner is no longer running.'
                Add-ReleaseExecutionEvent $plan 'step-abandoned' 'Interrupted' ([string]$step.Id) ([string]$step.Classification) ([int]$step.Attempts) ([string]$step.Error)
            }
            $plan.Execution.NeedsReconciliation = @($plan.Execution.Steps | Where-Object { $_.Status -eq 'Interrupted' -and -not $_.SafeToRepeat }).Count -gt 0
            Set-ReleaseExecutionStatus $plan 'Interrupted'
        }
        Set-ReleaseExecutionStatus $plan 'Paused'
        $plan.Execution.PauseRequested = $false
        Add-ReleaseExecutionEvent $plan 'execution-paused' 'Paused' $null $null 0 'Release execution paused by request.'
        return Save-ReleaseState $plan
    } finally { $lock.Dispose() }
}

function Resolve-ReleaseReconciliation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ReleaseId,
        [Parameter(Mandatory = $true)][string]$StepId,
        [Parameter(Mandatory = $true)][ValidateSet('Passed', 'Failed')][string]$Outcome,
        [int]$ExpectedRevision = 0
    )
    Assert-ReleaseId $ReleaseId
    [void](Get-ReleasePolicy)
    $lock = Enter-ReleaseLock $ReleaseId
    try {
        $plan = Get-ReleasePlan -ReleaseId $ReleaseId
        if (-not $plan) { throw "Release '$ReleaseId' not found." }
        if ($ExpectedRevision -gt 0 -and [int]$plan.Revision -ne $ExpectedRevision) {
            throw 'Release state revision conflict. Reload release status before retrying.'
        }
        $step = @($plan.Execution.Steps | Where-Object { $_.Id -eq $StepId }) | Select-Object -First 1
        if (-not $step) { throw "Release step '$StepId' does not exist." }
        if ($step.Status -ne 'Interrupted' -or [bool]$step.SafeToRepeat) {
            throw "Release step '$StepId' does not require reconciliation."
        }
        $fingerprint = Get-ReleaseExecutionInputFingerprint $plan
        if ($Outcome -eq 'Passed' -and $fingerprint -ne $plan.Execution.InputFingerprint) {
            throw 'The ambiguous attempt belongs to different inputs; create a new simulation plan after recording its outcome.'
        }
        $step.FinishedAt = Get-Date -Format o
        $step.Reconciled = $true
        if ($Outcome -eq 'Passed') {
            if (-not [bool]$step.Simulated) { throw 'Only simulated steps can be reconciled without external evidence.' }
            Assert-ReleaseStepTransition 'Interrupted' 'Passed'
            $step.Status = 'Passed'
            $step.Classification = $null
            $step.Error = $null
            $step.InputFingerprint = $fingerprint
            $step.Evidence = [pscustomobject]@{
                StepId = [string]$step.Id
                InputFingerprint = $fingerprint
                Attempt = [int]$step.Attempts
                Outcome = 'reconciled'
                Simulated = $true
                Authoritative = $false
                Reference = "reconciliation/$ReleaseId/$($step.Id)@$($step.Attempts)"
                Hash = (Get-ReleaseStepEvidenceHash ([string]$step.Id) $fingerprint ([int]$step.Attempts) 'reconciled')
            }
            Add-ReleaseExecutionEvent $plan 'step-reconciled' 'Passed' ([string]$step.Id) $null ([int]$step.Attempts) 'Owner reconciled the ambiguous simulated outcome as passed.'
        } else {
            Assert-ReleaseStepTransition 'Interrupted' 'Failed'
            $step.Status = 'Failed'
            $step.Classification = 'permanent'
            $step.Error = 'Owner reconciled the ambiguous simulated outcome as failed.'
            Add-ReleaseExecutionEvent $plan 'step-reconciled' 'Failed' ([string]$step.Id) 'permanent' ([int]$step.Attempts) ([string]$step.Error)
        }
        $plan.Execution.NeedsReconciliation = @($plan.Execution.Steps | Where-Object { $_.Status -eq 'Interrupted' -and -not $_.SafeToRepeat }).Count -gt 0
        if (-not $plan.Execution.NeedsReconciliation) {
            if ([string]$plan.Execution.Status -ne 'Interrupted') {
                Assert-ReleaseExecutionTransition ([string]$plan.Execution.Status) 'Interrupted'
                $plan.Execution.Status = 'Interrupted'
            }
        }
        if ($Outcome -eq 'Failed') { Update-ReleaseExecutionAggregate $plan }
        return Save-ReleaseState $plan
    } finally { $lock.Dispose() }
}

function Get-ReleaseArtifactInventory($Plan, [string]$Platform) {
    $root = Get-ReleaseRepositoryRoot
    $scope = Join-Path (Get-ReleaseStatePath) "$($Plan.Id)/packages"
    $packageRoot = Join-Path $scope $Platform
    if (-not (Test-ReleaseCanonicalPath $packageRoot $root)) { throw 'Noncanonical artifact directory.' }
    $expected = [ordered]@{}
    if ($Platform -eq 'Windows') {
        $expected["Todorbit-$($Plan.Version)+$($Plan.Build)-win-x64-setup.exe"] = 'setup'
        $expected["Todorbit-$($Plan.Version)+$($Plan.Build)-win-x64-portable.zip"] = 'portable'
    } else {
        foreach ($arch in @('universal','arm64','x64')) { $expected["Todorbit-$($Plan.Version)-android-$arch.apk"] = $arch }
    }
    $files = @(if (Test-Path -LiteralPath $packageRoot -PathType Container) {
        Get-ChildItem -LiteralPath $packageRoot -Force | Sort-Object Name
    })
    $problems = [Collections.Generic.List[string]]::new()
    $inventory = [Collections.Generic.List[object]]::new()
    foreach ($name in $expected.Keys) {
        if ($name -cnotin $files.Name) { $problems.Add("Missing: $name") }
    }
    foreach ($file in $files) {
        if ($file.Name -cnotin @($expected.Keys)) { $problems.Add("Unexpected: $($file.Name)"); continue }
        if ($file.PSIsContainer -or -not (Test-ReleaseCanonicalPath $file.FullName $root) -or $file.Length -le 0) {
            $problems.Add("Invalid or noncanonical: $($file.Name)"); continue
        }
        try { $hash = Get-ReleaseFileHash $file.FullName }
        catch [IO.IOException], [UnauthorizedAccessException] {
            $reason = Get-ReleaseArtifactReadFailure $_.Exception
            $problems.Add("Could not read $($file.Name) for SHA-256 verification ($reason).")
            continue
        }
        if ($hash -in @($inventory | ForEach-Object Sha256)) { $problems.Add("Duplicate payload: $($file.Name)") }
        $inventory.Add([pscustomobject]@{
            Name=$file.Name; Kind=$expected[$file.Name]; Platform=$Platform
            Version=$Plan.Version; Build=$Plan.Build; Bytes=$file.Length; Sha256=$hash
        })
    }
    [pscustomobject]@{ Directory=$packageRoot; Artifacts=$inventory.ToArray(); Problems=$problems }
}

function Get-ReleaseArtifactReadFailure([Exception]$Exception) {
    $cause = $Exception.GetBaseException()
    if ($cause -is [UnauthorizedAccessException]) { return 'access denied' }
    if ($cause -is [IO.FileNotFoundException] -or $cause -is [IO.DirectoryNotFoundException]) {
        return 'file is missing'
    }
    if ($cause -is [IO.IOException] -and ($cause.HResult -band 0xffff) -in @(32,33)) {
        return 'file is in use'
    }
    return 'read failed'
}

function Invoke-ReleaseArtifactInventory {
    [CmdletBinding()]
    param([string]$ReleaseId, [ValidateSet('Windows','Android')][string]$Platform, [switch]$Verify)
    if (-not $Platform) { throw 'Specify -Platform Windows or Android.' }
    $plan = Get-ReleasePlan -ReleaseId $ReleaseId
    if (-not $plan) { throw 'No release plan found.' }
    $lock = Enter-ReleaseLock $plan.Id
    try {
        $plan = Get-ReleasePlan -ReleaseId $plan.Id
        [void](Get-ReleasePolicy)
        $root = Get-ReleaseRepositoryRoot
        $context = Get-ReleaseEvidenceContext
        $recordPath = Join-Path (Get-ReleaseStatePath) "$($plan.Id)/$Platform-inventory.json"
        if (-not (Test-ReleaseCanonicalPath $recordPath $root)) { throw 'Noncanonical inventory path.' }
        $snapshot = Get-ReleaseArtifactInventory $plan $Platform
        $problems = $snapshot.Problems
        if ($plan.Build -le 0 -or $context.Dirty -or $context.Head -ne $plan.SourceCommit -or $context.Branch -ne $plan.Branch) {
            $problems.Add('Inventory requires an explicit build and the original clean plan source.')
        }
        $evidence = Get-ReleasePackageEvidence $plan $context
        if ($evidence.Status -ne 'Passed') { $problems.Add($evidence.Reason) }
        $snapshotHash = Get-ReleaseTextHash (ConvertTo-Json -InputObject @($snapshot.Artifacts) -Depth 5 -Compress)
        if ($Verify -or (Test-Path -LiteralPath $recordPath)) {
            $record = Read-ReleaseJson $recordPath
            if (-not $record -or $record.SchemaVersion -ne 1 -or $record.ReleaseId -ne $plan.Id -or
                $record.SourceCommit -ne $plan.SourceCommit -or $record.InputFingerprint -ne $context.Fingerprint -or
                $record.Platform -ne $Platform -or $record.Trust -ne 'LocalAssociation' -or
                $record.Status -ne 'Passed' -or $record.ExternallyAuthenticated -isnot [bool] -or
                $record.ExternallyAuthenticated -or $record.Artifacts -isnot [array] -or
                $record.InventoryHash -ne $snapshotHash -or
                (Get-ReleaseTextHash (ConvertTo-Json -InputObject $record.Artifacts -Depth 5 -Compress)) -ne $snapshotHash) {
                $problems.Add('Missing, stale or modified inventory. Preserve the original and use a new release ID for a different candidate.')
            }
        }
        if ($problems.Count -eq 0) {
            foreach ($artifact in $snapshot.Artifacts) {
                $path = Join-Path $snapshot.Directory $artifact.Name
                $readLock = $null
                try {
                    $readLock = [IO.File]::OpenRead($path)
                    if ((Get-ReleaseFileHash $path) -cne $artifact.Sha256) {
                        $problems.Add("Package changed before metadata verification: $($artifact.Name)")
                        continue
                    }
                    if ($artifact.Kind -eq 'setup') {
                        $version = (Get-Item -LiteralPath $path).VersionInfo
                        if ("$($version.FileMajorPart).$($version.FileMinorPart).$($version.FileBuildPart)" -ne ($plan.Version -split '-')[0] -or
                            $version.FilePrivatePart -ne $plan.Build) {
                            $problems.Add("Installer file version differs from the release: $($artifact.Name)")
                        }
                        continue
                    }
                    $arguments = if ($Platform -eq 'Windows') { @('tools/verify-windows-artifact.py','--portable',$path) }
                        else { @('tools/prepare-android-release.py','metadata',$path,$plan.Version,[string]$plan.Build,$artifact.Kind) }
                    $check = Invoke-ReleaseCheck 'artifact-metadata' 'python.exe' $arguments
                    if ($check.Status -ne 'PASS') { $problems.Add("Package metadata check $($check.Status): $($artifact.Name)") }
                } catch [IO.IOException], [UnauthorizedAccessException] {
                    $reason = Get-ReleaseArtifactReadFailure $_.Exception
                    $problems.Add("Could not read $($artifact.Name) for metadata verification ($reason).")
                } finally {
                    if ($readLock) { $readLock.Dispose() }
                }
            }
            $after = Get-ReleaseArtifactInventory $plan $Platform
            if ($after.Problems.Count -gt 0 -or $snapshotHash -ne (Get-ReleaseTextHash (ConvertTo-Json -InputObject @($after.Artifacts) -Depth 5 -Compress)) -or
                $context.Fingerprint -ne (Get-ReleaseEvidenceContext).Fingerprint) {
                $problems.Add('Artifact inventory or source changed while checking it.')
            }
        }
        $report = [pscustomobject]@{
            SchemaVersion=1; ReleaseId=$plan.Id; SourceCommit=$plan.SourceCommit; InputFingerprint=$context.Fingerprint
            Platform=$Platform; Directory=$snapshot.Directory; InventoryHash=$snapshotHash; Artifacts=$snapshot.Artifacts
            PackageEvidence=$evidence; Trust='LocalAssociation'; ExternallyAuthenticated=$false
            VerificationHistory=@($plan.GateResults | Where-Object ReceiptId | ForEach-Object {
                [pscustomobject]@{ Gate=$_.Gate; Id=$_.ReceiptId; Sha256=$_.ReceiptHash; Trust='HistoricalLocal' }
            })
            Status=$(if ($problems.Count -gt 0) { 'Blocked' } else { 'Passed' })
            Problems=$problems.ToArray()
        }
        if ($report.Status -eq 'Passed' -and -not $Verify -and -not $record) {
            Write-ReleaseJsonAtomic $recordPath $report
        }
        return $report
    } finally { $lock.Dispose() }
}

function Test-ReleaseArtifactSnapshot($Plan, $Inventory) {
    try {
        $fresh = Get-ReleaseArtifactInventory $Plan $Inventory.Platform
        if ($fresh.Problems.Count -gt 0) { return $false }
        $freshHash = Get-ReleaseTextHash (ConvertTo-Json -InputObject @($fresh.Artifacts) -Depth 5 -Compress)
        return $freshHash -ceq $Inventory.InventoryHash
    } catch { return $false }
}

function Lock-ReleaseArtifactInputs($Context, $Inventories, $Locks) {
    foreach ($inventory in $Inventories) {
        foreach ($artifact in $inventory.Artifacts) {
            $path = Join-Path $inventory.Directory $artifact.Name
            try {
                if (-not (Test-ReleaseCanonicalPath $path $Context.Root)) {
                    return "Artifact path is noncanonical: $($artifact.Name)."
                }
                $Locks.Add([IO.File]::OpenRead($path))
            } catch {
                $reason = Get-ReleaseArtifactReadFailure $_.Exception
                return "Could not open $($artifact.Name) for verification ($reason)."
            }
        }
    }
}

function Invoke-ReleaseSigningVerification {
    [CmdletBinding()]
    param([string]$ReleaseId)

    $plan = Get-ReleasePlan -ReleaseId $ReleaseId
    if (-not $plan) { throw 'No release plan found.' }
    $result = [pscustomobject]@{
        ReleaseId=$plan.Id; SourceCommit=$plan.SourceCommit; Build=$plan.Build; Status='Blocked'
        Policy='WindowsBuildProvenanceAndAndroidProductionSigner'; ProductionAuthorized=$false
        InputFingerprint=$null; WindowsInventory=$null; AndroidInventory=$null; AndroidSignerSha256=$null
        StableBaselineFingerprint=$null; StableBaselineTag=$null; Stage='Inventory'; Problems=@()
        Checks=[Collections.Generic.List[object]]::new(); Detail=$null
    }
    $repository = '2HIK4/Todorbit'
    $sourceRef = 'refs/heads/feature/todorbit-beta27-refinement'
    $locks = [Collections.Generic.List[IO.FileStream]]::new()
    try {
        $windows = Invoke-ReleaseArtifactInventory $plan.Id Windows -Verify
        $android = Invoke-ReleaseArtifactInventory $plan.Id Android -Verify
        $current = Get-ReleaseEvidenceContext
        if ($windows.Status -ne 'Passed' -or $android.Status -ne 'Passed' -or
            $windows.InputFingerprint -ne $current.Fingerprint -or $android.InputFingerprint -ne $current.Fingerprint) {
            $result.Problems = @($windows.Problems | ForEach-Object { "Windows: $_" }) +
                @($android.Problems | ForEach-Object { "Android: $_" })
            $result.Detail = 'Both inventories must verify against the original clean plan source.'
            return $result
        }
        $result.InputFingerprint = $current.Fingerprint
        $result.WindowsInventory = $windows.InventoryHash
        $result.AndroidInventory = $android.InventoryHash

        $result.Stage = 'AndroidSigner'
        $approved = (Get-ReleasePolicy).ApprovedAndroidSignerSha256
        if ($approved -isnot [string] -or $approved -cnotmatch '\A[a-f0-9]{64}\z') {
            $result.Detail = 'The reviewed release policy has no approved Android signer fingerprint.'
            return $result
        }
        # Check the environment's public pin against the exact prior published APK.
        $pin = Invoke-ReleaseCheck 'android-certificate-fingerprint' 'gh.exe' @(
            'api','--hostname','github.com',
            "repos/$repository/environments/android-signing/variables/ANDROID_SIGNING_CERT_SHA256",
            '--jq','.value'
        )
        $certificate = ([string]$pin.Output).Trim().Replace(':','').ToLowerInvariant()
        if ($pin.Status -ne 'PASS' -or $certificate -cne $approved) {
            $result.Detail = 'The protected Android environment fingerprint is unavailable or differs from the reviewed policy.'
            return $result
        }
        $stable = Get-ReleaseStableBaseline
        if (-not $stable) {
            $result.Detail = 'The current published Android signer baseline is unavailable.'
            return $result
        }
        $result.StableBaselineFingerprint = $stable.Fingerprint
        $result.StableBaselineTag = $stable.Tag
        $publishedName = "Todorbit-$($stable.Tag.Substring(1))-android-universal.apk"
        $publishedPackage = $stable.Packages | Where-Object Name -ceq $publishedName
        $publishedPath = Join-Path (Get-ReleaseStatePath) "$($plan.Id)/baseline/$publishedName"
        if (-not (Test-ReleaseCanonicalPath $publishedPath $current.Root) -or
            -not (Test-Path -LiteralPath $publishedPath -PathType Leaf)) {
            $result.Detail = "Stage the published $publishedName in the release's baseline directory to verify its signer."
            return $result
        }
        try { $readLock = [IO.File]::OpenRead($publishedPath) }
        catch {
            $reason = Get-ReleaseArtifactReadFailure $_.Exception
            $result.Detail = "Could not open staged baseline APK $publishedName for signer verification ($reason)."
            return $result
        }
        try {
            if ("sha256:$(Get-ReleaseFileHash $publishedPath)" -cne $publishedPackage.Digest) {
                $result.Detail = 'The staged baseline APK digest differs from the published package.'
                return $result
            }
            $priorSigner = Invoke-ReleaseCheck 'published-android-signer' 'python.exe' @(
                'tools/prepare-android-release.py','signer-fingerprint',$publishedPath
            )
            if ($priorSigner.Status -ne 'PASS' -or ([string]$priorSigner.Output).Trim() -cne $certificate) {
                $result.Detail = 'The published APK signer and protected environment pin could not be matched.'
                return $result
            }
        } finally { $readLock.Dispose() }
        $result.AndroidSignerSha256 = $certificate
        $result.Stage = 'ArtifactRead'
        $lockFailure = Lock-ReleaseArtifactInputs $current @($windows,$android) $locks
        if ($lockFailure) {
            $result.Detail = $lockFailure
            return $result
        }
        foreach ($inventory in @($windows,$android)) {
            $result.Stage = "$($inventory.Platform)ArtifactEvidence"
            $workflow = if ($inventory.Platform -eq 'Windows') { 'windows-ci.yml' } else { 'android-release.yml' }
            foreach ($artifact in $inventory.Artifacts) {
                $path = Join-Path $inventory.Directory $artifact.Name
                if ((Get-ReleaseFileHash $path) -cne $artifact.Sha256) {
                    $result.Detail = "Artifact changed after inventory: $($artifact.Name)."
                    return $result
                }
                $arguments = @(
                    'attestation','verify',$path,'--hostname','github.com','--repo',$repository,
                    '--signer-workflow',"$repository/.github/workflows/$workflow",
                    '--signer-digest',$plan.SourceCommit,'--source-digest',$plan.SourceCommit,
                    '--source-ref',$sourceRef,'--deny-self-hosted-runners'
                )
                $run = if ($plan.Live) { $plan.Live.KnownRuns.($inventory.Platform) }
                if ($plan.Live -and (-not $run -or $run.Status -ne 'Passed')) {
                    $result.Detail = "Observe the exact passing $($inventory.Platform) candidate through release resume first."
                    return $result
                }
                if ($run) {
                    $arguments += @('--format','json','--jq','.[].verificationResult.statement.predicate.runDetails.metadata.invocationId')
                }
                $attestation = Invoke-ReleaseCheck 'artifact-provenance' 'gh.exe' $arguments
                $invocation = if ($run) { "https://github.com/$repository/actions/runs/$($run.RunId)/attempts/$($run.Attempt)" }
                if ($run -and $attestation.Status -eq 'PASS') {
                    $attested = @(([string]$attestation.Output -split '\r?\n') | ForEach-Object { $_.Trim() })
                    if ($invocation -cnotin $attested) {
                        $result.Detail = "Attestation for $($artifact.Name) does not identify the adopted run and attempt."
                        return $result
                    }
                }
                $result.Checks.Add([pscustomobject]@{
                    Artifact=$artifact.Name; Sha256=$artifact.Sha256; Kind='Provenance'
                    Status=$attestation.Status; Log=$attestation.LogFile; Invocation=$invocation
                    LogSha256=$(if ($run -and $attestation.Status -eq 'PASS') { Get-ReleaseFileHash $attestation.LogFile })
                })
                if ($attestation.Status -ne 'PASS') {
                    $result.Detail = "Build provenance could not be verified for $($artifact.Name)."
                    return $result
                }
                if ($inventory.Platform -eq 'Android') {
                    $signed = Invoke-ReleaseCheck 'android-apk-signature' 'python.exe' @(
                        'tools/prepare-android-release.py','signed-metadata',$path,
                        $plan.Version,[string]$plan.Build,$artifact.Kind,'--certificate-sha256',$certificate
                    )
                    $result.Checks.Add([pscustomobject]@{
                        Artifact=$artifact.Name; Sha256=$artifact.Sha256; Kind='ApkSignature'
                        Status=$signed.Status; Log=$signed.LogFile
                        LogSha256=$(if ($plan.Live -and $signed.Status -eq 'PASS') { Get-ReleaseFileHash $signed.LogFile })
                    })
                    if ($signed.Status -ne 'PASS') {
                        $result.Detail = "The production APK signature or package checks failed for $($artifact.Name)."
                        return $result
                    }
                }
            }
        }
        $result.Stage = 'InputRecheck'
        $latestStable = Get-ReleaseStableBaseline
        if (-not $latestStable -or $latestStable.Fingerprint -cne $stable.Fingerprint) {
            $result.Detail = 'Published Stable baseline changed or became unavailable during signing verification.'
            return $result
        }
        foreach ($inventory in @($windows,$android)) {
            if (-not (Test-ReleaseArtifactSnapshot $plan $inventory)) {
                $result.Detail = "$($inventory.Platform) inventory changed during signing verification."
                return $result
            }
        }
        if ((Get-ReleaseEvidenceContext).Fingerprint -cne $current.Fingerprint) {
            $result.Detail = 'Candidate source changed during signing verification.'
            return $result
        }
        $result.Status = 'Passed'
        $result.Stage = 'Complete'
        $result.Detail = 'Windows provenance and Android provenance and production APK signatures verified.'
    } catch {
        $result.Detail = "Signing verification could not complete the $($result.Stage) stage. Inspect the available release-check logs."
    } finally {
        foreach ($lock in $locks) { $lock.Dispose() }
    }
    return $result
}

function Get-ReleaseStableBaseline {
    # Consult the upstream service, independent of local refs or release state.
    $repository = '2HIK4/Todorbit'
    $api = @('api','--hostname','github.com','-H','Accept: application/vnd.github+json')
    try {
        $branch = Invoke-ReleaseCheck 'stable-branch' 'gh.exe' ($api + "repos/$repository/branches/main")
        $release = Invoke-ReleaseCheck 'stable-release' 'gh.exe' ($api + "repos/$repository/releases/latest")
        if ($branch.Status -ne 'PASS' -or $release.Status -ne 'PASS') { return }
        $branch = ConvertFrom-Json -InputObject $branch.Output
        $release = ConvertFrom-Json -InputObject $release.Output
        if ($branch.name -isnot [string] -or $branch.name -cne 'main' -or
            $branch.protected -isnot [bool] -or -not $branch.protected -or $branch.commit.sha -isnot [string] -or
            $branch.commit.sha -cnotmatch '\A[a-f0-9]{40}\z' -or
            $release.tag_name -isnot [string] -or
            $release.tag_name -cnotmatch '\Av(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z' -or
            $release.draft -isnot [bool] -or $release.draft -or $release.prerelease -isnot [bool] -or
            $release.prerelease -or
            ($release.id -isnot [int] -and $release.id -isnot [long]) -or $release.id -le 0) { return }

        $version = $release.tag_name.Substring(1)
        $names = @(
            "Todorbit-$version-win-x64-setup.exe"
            "Todorbit-$version-win-x64-portable.zip"
            "Todorbit-$version-android-universal.apk"
            "Todorbit-$version-android-arm64.apk"
            "Todorbit-$version-android-x64.apk"
        )
        $assets = @(foreach ($name in $names) {
            $matchesForName = @($release.assets | Where-Object name -ceq $name)
            if ($matchesForName.Count -ne 1 -or $matchesForName[0].name -isnot [string] -or
                $matchesForName[0].state -isnot [string] -or $matchesForName[0].state -cne 'uploaded' -or
                $matchesForName[0].digest -isnot [string] -or
                $matchesForName[0].digest -cnotmatch '\Asha256:[a-f0-9]{64}\z') { return }
            [pscustomobject]@{ Name=$name; Digest=$matchesForName[0].digest }
        })
        $identity = [ordered]@{
            Repository=$repository; Branch='main'; Commit=$branch.commit.sha
            ReleaseId=[string]$release.id; Tag=$release.tag_name; Packages=$assets
        }
        $identity.Fingerprint = Get-ReleaseTextHash (ConvertTo-Json -InputObject $identity -Depth 5 -Compress)
        return [pscustomobject]$identity
    } catch {
        # Unavailable or malformed hosted data cannot establish a baseline.
        return
    }
}

function Get-ReleaseRepositoryAudit {
    [CmdletBinding()]
    param([switch]$Detailed)
    $root = Get-ReleaseRepositoryRoot
    $worktrees = Get-ConservativeWorktreePlan
    $localBranches = @(& git -C $root for-each-ref '--format=%(refname:short)|%(objectname)|%(upstream:short)|%(upstream:track)' refs/heads)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot inventory repository branches.' }
    $baseline = 'refs/remotes/origin/feature/todorbit-beta27-refinement'
    & git -C $root show-ref --verify --quiet $baseline
    $baselineExists = $LASTEXITCODE -eq 0
    $branches = foreach ($line in $localBranches) {
        $name, $head, $upstream, $tracking = $line -split '\|',4
        $comparison = if ($baselineExists) {
            & git -C $root merge-base --is-ancestor $head $baseline 2>$null
            $LASTEXITCODE
        } else { 2 }
        [pscustomobject]@{
            Branch=$name; Head=$head; Upstream=$upstream; Tracking=$tracking
            Integration=$(switch ($comparison) { 0 {'Integrated'} 1 {'OutsideExperimental'} default {'Unknown'} })
            CheckedOut=($name -in $worktrees.Worktrees.Branch)
        }
    }
    $prCheck = if ($Detailed) { try {
        Invoke-ReleaseCheck 'open-pull-requests' 'gh.exe' @('pr','list','--repo','2HIK4/Todorbit','--base','feature/todorbit-beta27-refinement','--limit','100','--state','open','--json','number,headRefName,isDraft,url')
    } catch { $null } }
    $prs = if ($prCheck -and $prCheck.Status -eq 'PASS') { $prCheck.Output | ConvertFrom-Json }
    [pscustomobject]@{
        Repository=$root; Baseline=$baseline; Worktrees=$worktrees.Worktrees; Branches=@($branches)
        StableBaseline=$(if ($Detailed) { Get-ReleaseStableBaseline })
        OpenPullRequests=@($prs | Where-Object { $_ })
        StaleRegistrations=@($worktrees.Worktrees | Where-Object { $_.PreservationReasons -contains 'Git registration requires recovery review' })
        IntegratedBranchCandidates=@($branches | Where-Object {
            $_.Integration -eq 'Integrated' -and -not $_.CheckedOut -and $_.Branch -like 'codex/*' -and -not $_.Tracking
        })
        RecoveryRefs=@($branches | Where-Object { $_.Branch -like 'recovery/*' })
        StorageRecoveredBytes=0
        PullRequestStatus=$(if ($prCheck -and $prCheck.Status -eq 'PASS') { 'Observed (limit 100)' } elseif (-not $Detailed) { 'Not requested' } else { 'Unknown' })
        PotentialUnpublished=@($branches | Where-Object { $_.Integration -ne 'Integrated' -and (-not $_.Upstream -or $_.Tracking) })
        CleanupAllowed=$false
    }
}

function Get-ReleaseCiObservation {
    [CmdletBinding()]
    param([string]$ReleaseId, [int]$PullRequest)
    if ($PullRequest -le 0) { throw 'Specify a positive Experimental pull request number.' }
    $plan = Get-ReleasePlan -ReleaseId $ReleaseId
    if (-not $plan) { throw 'No release plan found.' }
    $result = Invoke-ReleaseCheck 'pull-request-ci' 'gh.exe' @(
        'pr','view',[string]$PullRequest,'--repo','2HIK4/Todorbit','--json',
        'baseRefName,headRefOid,headRefName,mergeStateStatus,reviewDecision,state,statusCheckRollup,url'
    )
    $observation = if ($result.Status -eq 'PASS') { $result.Output | ConvertFrom-Json }
    $eligible = $observation -and $observation.state -eq 'OPEN' -and
        $observation.headRefOid -eq $plan.SourceCommit -and $observation.headRefName -eq $plan.Branch -and
        $observation.baseRefName -eq 'feature/todorbit-beta27-refinement'
    $gate = @($observation.statusCheckRollup | Where-Object name -eq 'CI Gate')
    [pscustomobject]@{
        ReleaseId=$plan.Id; PullRequest=$PullRequest; SourceCommit=$plan.SourceCommit
        Status=$(if ($eligible -and $gate.Count -eq 1 -and $gate[0].status -eq 'COMPLETED' -and
            $gate[0].conclusion -eq 'SUCCESS') { 'Passed' } else { 'Blocked' })
        ObservedAt=(Get-Date -Format o); ExactHead=[bool]$eligible; PullRequestUrl=$observation.url
        ReviewDecision=$observation.reviewDecision; MergeState=$observation.mergeStateStatus
        Trust='GitHubObservation'; MergeAuthorized=$false
    }
}

function Get-ReleaseCleanupPlan {
    $audit = Get-ReleaseRepositoryAudit
    $root = Get-ReleaseRepositoryRoot
    $state = Get-ReleaseStatePath
    $staged = @(if ((Test-ReleaseCanonicalPath $state $root) -and (Test-Path -LiteralPath $state -PathType Container)) {
        foreach ($directory in Get-ChildItem -LiteralPath $state -Directory) {
            if ($directory.Name -notmatch '^release-[0-9]{8}-[0-9]{6}-[a-f0-9]{8}$') { continue }
            foreach ($platform in @('Windows','Android')) {
                $path = Join-Path $directory.FullName "packages/$platform"
                if (-not (Test-ReleaseCanonicalPath $path $root) -or -not (Test-Path -LiteralPath $path -PathType Container)) { continue }
                $files = @(Get-ChildItem -LiteralPath $path -File -Force | Where-Object { Test-ReleaseCanonicalPath $_.FullName $root })
                [pscustomobject]@{
                    ReleaseId=$directory.Name; Platform=$platform; Path=$path; FileCount=$files.Count
                    LogicalBytes=[long](($files | Measure-Object -Property Length -Sum).Sum)
                    Action='Preserve'; Reason='Confirm package ownership, current publication, offline archival and reproducibility before retiring.'
                }
            }
        }
    })
    $audit | Add-Member -NotePropertyName DryRun -NotePropertyValue $true
    $audit | Add-Member -NotePropertyName StagedPackages -NotePropertyValue $staged
    return $audit
}

function Get-ReleaseApprovalRequest {
    [CmdletBinding()]
    param([string]$ReleaseId, [ValidateSet('Publish','StablePromotion','WebsiteDeployment','UpdateFeedDeployment','SigningHandoff')][string]$Operation)
    if (-not $Operation) { throw 'Specify one explicit production operation with -Operation.' }
    $plan = Get-ReleasePlan -ReleaseId $ReleaseId
    if (-not $plan) { throw 'No release plan found.' }
    $windows = Invoke-ReleaseArtifactInventory $plan.Id Windows -Verify
    $android = Invoke-ReleaseArtifactInventory $plan.Id Android -Verify
    $stable = if ($Operation -eq 'StablePromotion') { Get-ReleaseStableBaseline }
    $current = Get-ReleaseEvidenceContext
    $result = [pscustomobject]@{
        ReleaseId=$plan.Id; SourceCommit=$plan.SourceCommit; Operation=$Operation; RequestFingerprint=$null
        WindowsInventory=$windows.InventoryHash; AndroidInventory=$android.InventoryHash
        StableBaseline=$stable
        StableCompatibilitySnapshot=$null
        Authorized=$false; Trust='LocalRequest'
        Blocker=$null
    }
    if ($windows.Status -ne 'Passed' -or $android.Status -ne 'Passed' -or
        $windows.InputFingerprint -ne $current.Fingerprint -or $android.InputFingerprint -ne $current.Fingerprint) {
        $result.Blocker = 'Both local inventories must validate against this release source before an approval request can be identified.'
        return $result
    }
    if ($Operation -eq 'StablePromotion' -and -not $stable) {
        $result.Blocker = 'A current protected Stable head and published package digests are required to identify this promotion request.'
        return $result
    }
    $locks = [Collections.Generic.List[IO.FileStream]]::new()
    try {
        $lockFailure = Lock-ReleaseArtifactInputs $current @($windows,$android) $locks
        if ($lockFailure) {
            $result.Blocker = $lockFailure
        } elseif (-not (Test-ReleaseArtifactSnapshot $plan $windows) -or
            -not (Test-ReleaseArtifactSnapshot $plan $android) -or
            (Get-ReleaseEvidenceContext).Fingerprint -cne $current.Fingerprint) {
            $result.Blocker = 'Candidate packages or source changed while preparing the approval request.'
        } else {
            $inputs = "$($plan.Id)|$($plan.Track)|$($plan.Version)|$($plan.Build)|$($plan.SourceCommit)|$($current.Fingerprint)|$Operation|$($windows.InventoryHash)|$($android.InventoryHash)"
            if ($stable) { $inputs += "|$($stable.Fingerprint)" }
            $result.RequestFingerprint = Get-ReleaseTextHash $inputs
            if ($stable) {
                $result.StableCompatibilitySnapshot = [ordered]@{
                    source=$plan.SourceCommit; stable=$stable.Fingerprint
                    windows=$windows.InventoryHash; android=$android.InventoryHash
                }
            }
            $result.Blocker = switch ($Operation) {
                'StablePromotion' { 'Owner action: review the candidate and compatibility evidence, then merge the exact protected Stable PR in GitHub.' }
                'Publish' { 'Owner action: approve the exact public release and asset digests in GitHub separately from any Stable merge.' }
                'SigningHandoff' { 'Owner action: approve the exact protected Android signing job in GitHub and verify the resulting package evidence.' }
                default { 'Owner action: explicitly approve this separate deployment through its documented GitHub release procedure.' }
            }
        }
        return $result
    } finally {
        foreach ($lock in $locks) { $lock.Dispose() }
    }
}

function Get-ReleaseRecoveryPlan([string]$ReleaseId) {
    $report = Get-ReleaseExecutionReport -ReleaseId $ReleaseId
    [pscustomobject]@{
        ReleaseId=$report.ReleaseId; SourceCommit=$report.SourceCommit
        RecoveryCommand=$(if ($report.Mode -eq 'LiveObservation') { $report.ResumeCommand } else { $report.NextCommand }); StateRevision=$report.Revision; ApplyAllowed=$false
        Steps=@(
            'Preserve the release record, CI receipts, package digests and last known good published identities.'
            'Reconcile release/tag existence, commit and asset digests, signed feed sequence, and Pages deployment from their authoritative services.'
            'If published state changed, arrange a separately approved corrective release or forward signed-feed update from verified known-good inputs.'
            'Retire the worktree only after checking integration, activity and recovery evidence under the worktree lifecycle.'
        )
    }
}

function Get-ReleaseExecutionReport {
    [CmdletBinding()]
    param([string]$ReleaseId, [switch]$Detailed)
    $plan = Get-ReleasePlan -ReleaseId $ReleaseId
    if (-not $plan) { throw "Release '$ReleaseId' not found." }
    if ($plan.Live) { return Get-ReleaseLiveReport $plan -Detailed:$Detailed }
    $execution = $plan.Execution
    $steps = @($execution.Steps)
    $currentInput = if ($steps.Count -gt 0) { Get-ReleaseExecutionInputFingerprint $plan }
    foreach ($gate in @($plan.GateResults | Where-Object Status -eq 'Passed')) {
        $gate.Status = 'Historical'
        $gate.Reason = 'Recorded preflight result. Run preflight to verify current evidence.'
    }
    # The validated workflow orders prerequisites before their dependents.
    $completedIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $completed = @(foreach ($step in $steps) {
        if ($step.Status -ne 'Passed' -or -not (Test-ReleaseStepEvidence $step $currentInput)) { continue }
        if (@($step.Dependencies | Where-Object { -not $completedIds.Contains($_) }).Count) { continue }
        [void]$completedIds.Add($step.Id)
        $step
    })
    $remaining = @($steps | Where-Object { -not $completedIds.Contains($_.Id) })
    $effectiveStatus = if ($execution.Status -eq 'Passed' -and $remaining.Count) { 'Interrupted' }
        elseif ($execution.Status -eq 'Running' -and -not (Test-ReleaseOwnerLive $execution.Owner)) { 'Interrupted' }
        else { $execution.Status }
    $blockers = [Collections.Generic.List[object]]::new()
    if (@($plan.GateResults).Count -eq 0) {
        $blockers.Add([pscustomobject]@{ Kind='gate'; Name='Preflight'; Status='Blocked'; Reason='Mandatory gates have not been evaluated.' })
    }
    foreach ($gate in @($plan.GateResults)) {
        if ($gate.Status -ne 'Passed') {
            $blockers.Add([pscustomobject]@{
                Kind = 'gate'; Name = [string]$gate.Gate; Status = [string]$gate.Status; Reason = [string]$gate.Reason
            })
        }
    }
    foreach ($step in @($steps | Where-Object { $_.Status -in @('Blocked', 'Failed', 'Interrupted') })) {
        $blockers.Add([pscustomobject]@{
            Kind = 'step'; Name = [string]$step.Name; Status = [string]$step.Status; Reason = [string]$step.Error
        })
    }
    $reconciliation = @($steps | Where-Object { $_.Status -eq 'Interrupted' -and -not $_.SafeToRepeat }) | Select-Object -First 1
    $next = ".\dev.cmd release status $($plan.Id)"
    if ($execution.NeedsReconciliation -and $reconciliation) {
        $next = ".\dev.cmd release reconcile $($plan.Id) -Step $($reconciliation.Id) -Outcome <Passed|Failed>"
    } elseif ($execution.Status -eq 'Pending') {
        $next = ".\dev.cmd release start $($plan.Id)"
    } elseif ($effectiveStatus -in @('Paused', 'Interrupted', 'Failed', 'Blocked')) {
        $next = ".\dev.cmd release resume $($plan.Id)"
    } elseif ($execution.Status -eq 'Running') {
        $next = if (Test-ReleaseOwnerLive $execution.Owner) { 'Wait for the active release execution or inspect status.' } else { ".\dev.cmd release resume $($plan.Id)" }
    } elseif ($execution.Status -eq 'Passed') {
        $next = ".\dev.cmd release preflight $($plan.Id)"
    }
    $ai = $false
    $owner = $false
    if ($execution.Status -in @('Failed', 'Blocked') -or $execution.NeedsReconciliation) { $ai = $true }
    foreach ($blocker in $blockers) {
        if ($blocker.Kind -eq 'gate' -and $blocker.Status -eq 'Blocked' -and $blocker.Name -ne 'Preflight') { $ai = $true }
        if ($blocker.Name -in @('Owner approval', 'Signing prerequisites')) { $owner = $true }
        if ([string]$blocker.Reason -match 'owner approval|signing') { $owner = $true }
    }
    $receipts = @($plan.GateResults | Where-Object { $_.ReceiptId } | ForEach-Object {
        [pscustomobject]@{ Gate = $_.Gate; ReceiptId = $_.ReceiptId; ReceiptHash = $_.ReceiptHash }
    })
    $stepEvidence = @($completed | Where-Object { $_.Evidence } | ForEach-Object {
        [pscustomobject]@{ Gate = $_.Gate; ReceiptId = $_.Evidence.Reference; ReceiptHash = $_.Evidence.Hash }
    })
    $report = [pscustomobject]@{
        SchemaVersion = 1
        ReleaseId = [string]$plan.Id
        Revision = [int]$plan.Revision
        PlanStatus = [string]$plan.Status
        ExecutionStatus = [string]$effectiveStatus
        ReadinessStatus = [string]$plan.ReadinessStatus
        Track = [string]$plan.Track
        Version = [string]$plan.Version
        Build = [int]$plan.Build
        Branch = [string]$plan.Branch
        SourceCommit = [string]$plan.SourceCommit
        Simulated = $true
        Authoritative = $false
        StepCount = $steps.Count
        CompletedStepCount = $completed.Count
        RemainingStepCount = $remaining.Count
        CompletedSteps = @($completed | ForEach-Object { [pscustomobject]@{ Id = $_.Id; Name = $_.Name; Attempts = [int]$_.Attempts } })
        RemainingSteps = @($remaining | ForEach-Object { [pscustomobject]@{ Id = $_.Id; Name = $_.Name; Status = $_.Status; Attempts = [int]$_.Attempts } })
        Blockers = @($blockers.ToArray())
        LastCheckpoint = $execution.LastCheckpoint
        Receipts = @($receipts) + @($stepEvidence)
        NextCommand = $next
        AIInterventionRequired = $ai
        OwnerInterventionRequired = $owner
        NeedsReconciliation = [bool]$execution.NeedsReconciliation
    }
    if ($Detailed) {
        $report | Add-Member -NotePropertyName Steps -NotePropertyValue @($steps)
        $report | Add-Member -NotePropertyName History -NotePropertyValue @($execution.History)
        $report | Add-Member -NotePropertyName GateResults -NotePropertyValue @($plan.GateResults)
    }
    return $report
}

Export-ModuleMember -Function Initialize-ReleaseLive,Resume-ReleaseLive,Set-ReleaseLiveSigning,Get-ReleasePolicy,New-ReleasePlan,Get-ReleasePlan,Invoke-ReleasePreflight,Invoke-ReleaseSimulation,Start-ReleaseExecution,Resume-ReleaseExecution,Suspend-ReleaseExecution,Resolve-ReleaseReconciliation,Get-ReleaseExecutionReport,Invoke-ReleaseArtifactInventory,Invoke-ReleaseSigningVerification,Get-ReleaseRepositoryAudit,Get-ReleaseRecoveryPlan,Get-ReleaseCleanupPlan,Get-ReleaseApprovalRequest,Get-ReleaseCiObservation
