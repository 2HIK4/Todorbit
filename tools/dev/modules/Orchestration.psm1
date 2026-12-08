# Shared persistent execution and development task state for TDAT.
$ErrorActionPreference = 'Stop'

function Get-OrchestrationRoot {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $root = Join-Path $repoRoot '.buildlog\tdat'
    if (-not (Test-Path -LiteralPath $root)) {
        [void](New-Item -ItemType Directory -Force -Path $root)
    }
    return $root
}

function Get-TaskDirectory {
    $dir = Join-Path (Get-OrchestrationRoot) 'tasks'
    if (-not (Test-Path -LiteralPath $dir)) {
        [void](New-Item -ItemType Directory -Force -Path $dir)
    }
    return $dir
}

function Get-ExecutionDirectory {
    $dir = Join-Path (Get-OrchestrationRoot) 'executions'
    if (-not (Test-Path -LiteralPath $dir)) {
        [void](New-Item -ItemType Directory -Force -Path $dir)
    }
    return $dir
}

function Write-AtomicJson {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][object]$Value
    )
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) {
        [void](New-Item -ItemType Directory -Force -Path $dir)
    }
    $json = $Value | ConvertTo-Json -Depth 12
    $tmp = "$Path.tmp.$([Guid]::NewGuid().ToString('N'))"
    [IO.File]::WriteAllText($tmp, $json, [Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $tmp -Destination $Path -Force
}

function Read-JsonFile {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    try {
        return Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json
    } catch {
        return [pscustomobject]@{
            Corrupted = $true
            Path = $Path
            Error = $_.Exception.Message
        }
    }
}

function Write-LatestTaskPointer {
    param([Parameter(Mandatory=$true)]$Task)
    $pointer=[pscustomobject]@{SchemaVersion=1;TaskId=$Task.Id;Revision=[int]$Task.Revision;UpdatedAt=(Get-Date -Format 'o')}
    Write-AtomicJson -Path (Join-Path (Get-TaskDirectory) 'latest.json') -Value $pointer
}

function Acquire-TaskMutationLock {
    param([Parameter(Mandatory=$true)][string]$TaskId,[int]$TimeoutSeconds=5)
    $dir=Join-Path (Get-OrchestrationRoot) 'locks'
    if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Force -Path $dir) }
    $path=Join-Path $dir "$TaskId.lock"
    $deadline=(Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        if (Test-Path -LiteralPath $path) {
            try {
                $owner=Get-Content -LiteralPath $path -Raw -ErrorAction Stop|ConvertFrom-Json
                $ownerPid=[int]$owner.PID
                $ownerProcess=Get-Process -Id $ownerPid -ErrorAction SilentlyContinue
                $age=((Get-Date)-([datetime]$owner.StartedAt)).TotalSeconds
                if (-not $ownerProcess -or $age -gt 1800) { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
            } catch { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
        }
        try {
            $stream=[IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
            $writer=[IO.StreamWriter]::new($stream,[Text.Encoding]::UTF8)
            $writer.Write(([pscustomobject]@{TaskId=$TaskId;PID=$PID;StartedAt=(Get-Date -Format 'o')}|ConvertTo-Json))
            $writer.Flush(); $writer.Close(); $stream.Close()
            return $path
        } catch { Start-Sleep -Milliseconds 100 }
    }
    throw "Task '$TaskId' is locked by another owner."
}

function Release-TaskMutationLock {
    param([Parameter(Mandatory=$true)][string]$Path)
    if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue }
}

function New-PersistentId {
    param([string]$Prefix = 'task')
    return "$Prefix-$((Get-Date).ToString('yyyyMMdd-HHmmss'))-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
}

function Test-ValidTaskStatus {
    param([Parameter(Mandatory=$true)][string]$Status)
    return $Status -in @('Pending','Running','Passed','Failed','Blocked','Waiting for approval','Cancelled','Skipped','Invalidated','Paused','Finished')
}

function Test-ExecutionTransition {
    param([string]$From,[string]$To,[string]$Attempts,[string]$EvidenceState)
    if ($To -eq 'Running') { return $From -in @('Pending','Blocked','Failed') }
    if ($To -eq 'Passed') {
        if ([int]$Attempts -le 0) { throw 'A step cannot pass without having started and produced execution evidence.' }
        if ($EvidenceState -ne 'Passed') { throw 'A step cannot pass without passed execution evidence.' }
        return $true
    }
    if ($To -in @('Failed','Blocked','Cancelled','Skipped')) { return $true }
    if ($To -eq 'Pending') { return $From -eq 'Cancelled' }
    throw "Illegal execution transition from '$From' to '$To'."
}

function Sync-ExecutionPlanStatus {
    param([Parameter(Mandatory=$true)]$Plan)
    $steps=@($Plan.Steps)
    if ($steps.Count -eq 0) { $Plan.Status='Invalidated'; return $Plan }
    if (@($steps | Where-Object { $_.Status -eq 'Failed' }).Count -gt 0) { $Plan.Status='Failed' }
    elseif (@($steps | Where-Object { $_.Status -eq 'Blocked' }).Count -gt 0) { $Plan.Status='Blocked' }
    elseif (@($steps | Where-Object { $_.Status -in @('Pending','Running','Waiting for approval') }).Count -gt 0) { $Plan.Status='Running' }
    elseif (@($steps | Where-Object { $_.Status -eq 'Passed' }).Count -eq $steps.Count) { $Plan.Status='Passed' }
    else { $Plan.Status='Invalidated' }
    return $Plan
}

function New-ExecutionPlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Objective,
        [string[]]$Steps = @(),
        [string]$TaskId = '',
        [int]$MaxAttempts = 1
    )
    $id = New-PersistentId -Prefix 'execution'
    $stepObjects = [Collections.Generic.List[object]]::new()
    $index = 0
    foreach ($step in $Steps) {
        $index++
        $stepObjects.Add([pscustomobject]@{
            Id = "step-$index"
            Name = $step
            Status = 'Pending'
            Attempts = 0
            MaxAttempts = [Math]::Max(1,[Math]::Min(3,$MaxAttempts))
            Dependencies = @()
            StartedAt = $null
            FinishedAt = $null
            Result = $null
            Error = $null
        })
    }
    $plan = [pscustomobject]@{
        SchemaVersion = 1
        Id = $id
        TaskId = $TaskId
        Objective = $Objective
        Status = 'Pending'
        CreatedAt = (Get-Date -Format 'o')
        UpdatedAt = (Get-Date -Format 'o')
        Steps = @($stepObjects)
        History = @([pscustomobject]@{
            Timestamp = (Get-Date -Format 'o')
            Status = 'Pending'
            Message = 'Execution plan created'
        })
    }
    Write-AtomicJson -Path (Join-Path (Get-ExecutionDirectory) "$id.json") -Value $plan
    return $plan
}

function Get-ExecutionPlan {
    param([Parameter(Mandatory=$true)][string]$ExecutionId)
    return Read-JsonFile (Join-Path (Get-ExecutionDirectory) "$ExecutionId.json")
}

function Set-ExecutionStepStatus {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$ExecutionId,
        [Parameter(Mandatory=$true)][string]$StepId,
        [Parameter(Mandatory=$true)][ValidateSet('Pending','Running','Passed','Failed','Blocked','Cancelled','Skipped')][string]$Status,
        [object]$Result = $null,
        [string]$Error = ''
    )
    $path = Join-Path (Get-ExecutionDirectory) "$ExecutionId.json"
    $plan = Read-JsonFile $path
    if (-not $plan -or $plan.Corrupted) { throw "Execution plan '$ExecutionId' is missing or corrupted." }
    $found = $false
    $allSteps = @($plan.Steps)
    $updatedSteps = foreach ($step in @($plan.Steps)) {
        if ($step.Id -eq $StepId) {
            $found = $true
            $evidenceState = if ($null -ne $Result) { 'Passed' } elseif ($Status -eq 'Passed') { 'Missing' } else { $Status }
            Test-ExecutionTransition -From ([string]$step.Status) -To $Status -Attempts ([string]$step.Attempts) -EvidenceState $evidenceState | Out-Null
            if ($Status -eq 'Passed') {
                foreach ($dependencyId in @($step.Dependencies)) {
                    $dependency = $allSteps | Where-Object { $_.Id -eq $dependencyId } | Select-Object -First 1
                    if (-not $dependency -or $dependency.Status -ne 'Passed') {
                        throw "Step '$StepId' cannot pass because dependency '$dependencyId' is not passed."
                    }
                }
            }
            if ($Status -eq 'Running') {
                foreach ($dependencyId in @($step.Dependencies)) {
                    $dependency = $allSteps | Where-Object { $_.Id -eq $dependencyId } | Select-Object -First 1
                    if (-not $dependency -or $dependency.Status -ne 'Passed') {
                        throw "Step '$StepId' is blocked by dependency '$dependencyId'."
                    }
                }
                $attemptLimit = [int]$(if ($step.PSObject.Properties['MaxAttempts']) { $step.MaxAttempts } else { 1 })
                if ([int]$step.Attempts -ge $attemptLimit) {
                    throw "Step '$StepId' exceeded its retry limit ($attemptLimit)."
                }
                $step.Attempts = [int]$step.Attempts + 1
                $step.StartedAt = (Get-Date -Format 'o')
            }
            if ($Status -in @('Passed','Failed','Blocked','Cancelled','Skipped')) { $step.FinishedAt = (Get-Date -Format 'o') }
            $step.Status = $Status
            if ($null -ne $Result) { $step.Result = $Result }
            if ($Error) { $step.Error = $Error }
        }
        $step
    }
    if (-not $found) { throw "Step '$StepId' not found in execution '$ExecutionId'." }
    $plan.Steps = @($updatedSteps)
    $plan = Sync-ExecutionPlanStatus -Plan $plan
    $plan.UpdatedAt = (Get-Date -Format 'o')
    $plan.History = @($plan.History) + [pscustomobject]@{
        Timestamp = (Get-Date -Format 'o')
        Status = $Status
        StepId = $StepId
        Message = if ($Error) { $Error } else { "Step $StepId changed to $Status" }
    }
    Write-AtomicJson -Path $path -Value $plan
    return $plan
}

function New-DevelopmentTask {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Objective,
        [string[]]$Requirements = @(),
        [string[]]$AcceptanceCriteria = @(),
        [string[]]$Verification = @()
    )
    $branch = (& git branch --show-current 2>$null).Trim()
    $commit = (& git rev-parse HEAD 2>$null).Trim()
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $id = New-PersistentId -Prefix 'task'
    $plan = New-ExecutionPlan -Objective $Objective -TaskId $id
    $task = [pscustomobject]@{
        SchemaVersion = 1
        Id = $id
        Revision = 1
        Owner = [pscustomobject]@{ SessionId=$PID; PID=$PID; Worktree=$repoRoot }
        Objective = $Objective
        Requirements = @($Requirements)
        AcceptanceCriteria = @($AcceptanceCriteria)
        Branch = $branch
        Worktree = $repoRoot
        StartingCommit = $commit
        Status = 'Pending'
        ImplementationState = 'Prepared'
        ExecutionId = $plan.Id
        ChangedFiles = @()
        RequiredVerification = @($Verification)
        CompletedVerification = @()
        VerificationRecords = @()
        ZeroCheckPolicyDecision = $null
        OutstandingFailures = @()
        Checkpoints = @()
        ApprovalRequirements = @()
        IntegrationState = 'Not integrated'
        CleanupState = 'Preserved'
        FinalReport = $null
        CreatedAt = (Get-Date -Format 'o')
        UpdatedAt = (Get-Date -Format 'o')
    }
    Write-AtomicJson -Path (Join-Path (Get-TaskDirectory) "$id.json") -Value $task
    Write-LatestTaskPointer -Task $task
    return $task
}

function Get-DevelopmentTask {
    [CmdletBinding()]
    param([string]$TaskId)
    if (-not $TaskId) {
        $TaskId = 'latest'
    }
    if ($TaskId -eq 'latest') {
        $pointerPath=Join-Path (Get-TaskDirectory) 'latest.json'
        $pointer=Read-JsonFile $pointerPath
        if (-not $pointer -or $pointer.Corrupted) { return $null }
        if ($pointer.PSObject.Properties['TaskId']) { $TaskId=$pointer.TaskId } else { return $pointer }
    }
    $path = Join-Path (Get-TaskDirectory) "$TaskId.json"
    return Read-JsonFile $path
}

function Set-ExecutionStepDependencies {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$ExecutionId,
        [Parameter(Mandatory=$true)][string]$StepId,
        [string[]]$Dependencies = @()
    )
    $path = Join-Path (Get-ExecutionDirectory) "$ExecutionId.json"
    $plan = Read-JsonFile $path
    if (-not $plan -or $plan.Corrupted) { throw "Execution plan '$ExecutionId' is missing or corrupted." }
    $found = $false
    $plan.Steps = @($plan.Steps | ForEach-Object {
        if ($_.Id -eq $StepId) {
            $found = $true
            $_.Dependencies = @($Dependencies)
        }
        $_
    })
    if (-not $found) { throw "Step '$StepId' not found in execution '$ExecutionId'." }
    $plan.UpdatedAt = (Get-Date -Format 'o')
    Write-AtomicJson -Path $path -Value $plan
    return $plan
}

function Set-DevelopmentTaskStatus {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$TaskId,
        [Parameter(Mandatory=$true)][string]$Status,
        [string]$Note = '',
        [int]$ExpectedRevision=0
    )
    if (-not (Test-ValidTaskStatus $Status)) { throw "Invalid task status: $Status" }
    $path = Join-Path (Get-TaskDirectory) "$TaskId.json"
    $lock=Acquire-TaskMutationLock -TaskId $TaskId
    try {
    $task = Read-JsonFile $path
    if (-not $task -or $task.Corrupted) { throw "Task '$TaskId' is missing or corrupted." }
    if ($ExpectedRevision -gt 0 -and [int]$task.Revision -ne $ExpectedRevision) { throw "Revision conflict: task '$TaskId' is at revision $($task.Revision), not $ExpectedRevision." }
    $task.Status = $Status
    $task.Revision=[int]$task.Revision+1
    $task.UpdatedAt = (Get-Date -Format 'o')
    if ($Note) {
        $task.Checkpoints = @($task.Checkpoints) + [pscustomobject]@{
            Timestamp = (Get-Date -Format 'o')
            Status = $Status
            Note = $Note
            Commit = (& git rev-parse HEAD 2>$null).Trim()
        }
    }
    Write-AtomicJson -Path $path -Value $task
    Write-LatestTaskPointer -Task $task
    return $task
    } finally { Release-TaskMutationLock -Path $lock }
}

function Save-DevelopmentTaskCheckpoint {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$TaskId,
        [Parameter(Mandatory=$true)][string]$Note,
        [int]$ExpectedRevision=0
    )
    $path = Join-Path (Get-TaskDirectory) "$TaskId.json"
    $lock=Acquire-TaskMutationLock -TaskId $TaskId
    try {
    $task = Read-JsonFile $path
    if (-not $task -or $task.Corrupted) { throw "Task '$TaskId' is missing or corrupted." }
    if ($ExpectedRevision -gt 0 -and [int]$task.Revision -ne $ExpectedRevision) { throw "Revision conflict: task '$TaskId' is at revision $($task.Revision), not $ExpectedRevision." }
    $dirty = @(& git status --porcelain 2>$null)
    $task.ChangedFiles = @($dirty | ForEach-Object { if ($_.Length -ge 4) { $_.Substring(3).Trim() } })
    $task.UpdatedAt = (Get-Date -Format 'o')
    $task.Revision=[int]$task.Revision+1
    $task.Checkpoints = @($task.Checkpoints) + [pscustomobject]@{
        Timestamp = (Get-Date -Format 'o')
        Status = $task.Status
        Note = $Note
        Commit = (& git rev-parse HEAD 2>$null).Trim()
        ChangedFiles = @($task.ChangedFiles)
    }
    Write-AtomicJson -Path $path -Value $task
    Write-LatestTaskPointer -Task $task
    return $task
    } finally { Release-TaskMutationLock -Path $lock }
}

function Add-DevelopmentTaskVerification {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$TaskId,
        [Parameter(Mandatory=$true)][ValidateSet('PASS','FAIL','BLOCKED','INVALIDATED','SKIPPED')][string]$Outcome,
        [string]$Gate='changed-verification',
        [string]$ReceiptId='',
        [string]$SourceFingerprint='',
        [string[]]$InputFingerprints=@(),
        [string]$Reason=''
    )
    $lock=Acquire-TaskMutationLock -TaskId $TaskId
    try {
        $task=Get-DevelopmentTask -TaskId $TaskId
        if (-not $task -or $task.Corrupted) { throw "Task '$TaskId' is missing or corrupted." }
        $canonical="$TaskId|$Gate|$Outcome|$SourceFingerprint|$([string]::Join(',',@($InputFingerprints)))|$ReceiptId"
        $bytes=[Text.Encoding]::UTF8.GetBytes($canonical)
        $sha=[Security.Cryptography.SHA256]::Create()
        try { $receiptHash=-join ($sha.ComputeHash($bytes)|ForEach-Object {'{0:x2}' -f $_}) } finally {$sha.Dispose()}
        $record=[pscustomobject]@{
            ReceiptId=if ($ReceiptId) {$ReceiptId}else{$receiptHash}
            Gate=$Gate
            Outcome=$Outcome
            Timestamp=(Get-Date -Format 'o')
            SourceFingerprint=if ($SourceFingerprint){$SourceFingerprint}else{(& git rev-parse HEAD 2>$null).Trim()}
            InputFingerprints=@($InputFingerprints)
            Reason=$Reason
        }
        $task.VerificationRecords=@($task.VerificationRecords)+$record
        $task.CompletedVerification=@($task.VerificationRecords|Where-Object {$_.Outcome -eq 'PASS'})
        if ($Outcome -eq 'PASS') {
            $task.OutstandingFailures=@($task.OutstandingFailures|Where-Object { $_.Gate -ne $Gate })
        } elseif ($Outcome -in @('FAIL','BLOCKED','INVALIDATED')) {
            $task.OutstandingFailures=@($task.OutstandingFailures)+[pscustomobject]@{Gate=$Gate;Outcome=$Outcome;ReceiptId=$record.ReceiptId;Reason=$Reason}
        }
        $task.Revision=[int]$task.Revision+1
        $task.UpdatedAt=(Get-Date -Format 'o')
        $path=Join-Path (Get-TaskDirectory) "$TaskId.json"
        Write-AtomicJson -Path $path -Value $task
        Write-LatestTaskPointer -Task $task
        return $task
    } finally { Release-TaskMutationLock -Path $lock }
}

function Set-TaskZeroCheckPolicy {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$TaskId,
        [Parameter(Mandatory=$true)][string]$Decision,
        [Parameter(Mandatory=$true)][string]$Reason
    )
    $task=Get-DevelopmentTask -TaskId $TaskId
    if (-not $task -or $task.Corrupted) { throw "Task '$TaskId' is missing or corrupted." }
    $task.ZeroCheckPolicyDecision=[pscustomobject]@{Decision=$Decision;Reason=$Reason;Timestamp=(Get-Date -Format 'o')}
    $path=Join-Path (Get-TaskDirectory) "$TaskId.json"
    Write-AtomicJson -Path $path -Value $task
    Write-LatestTaskPointer -Task $task
    return $task
}

function Complete-DevelopmentTask {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$TaskId,
        [switch]$Force,
        [string]$Note = ''
    )
    $task = Get-DevelopmentTask -TaskId $TaskId
    if (-not $task -or $task.Corrupted) { throw "Task '$TaskId' is missing or corrupted." }
    $currentCommit=(& git rev-parse HEAD 2>$null).Trim()
    $lock=Acquire-TaskMutationLock -TaskId $TaskId
    try {
    $task=Get-DevelopmentTask -TaskId $TaskId
    if ($task.OutstandingFailures.Count -gt 0 -and -not $Force) {
        throw "Task has outstanding failures and cannot be finished."
    }
    foreach ($required in @($task.RequiredVerification)) {
        $pass=@($task.VerificationRecords|Where-Object {$_.Gate -eq $required -and $_.Outcome -eq 'PASS' -and $_.SourceFingerprint -eq $currentCommit})
        if ($pass.Count -eq 0 -and -not $Force) { throw "Required verification '$required' has no valid passing current evidence." }
    }
    if ($task.AcceptanceCriteria.Count -gt 0 -and $task.CompletedVerification.Count -eq 0 -and -not $Force) {
        throw "Task has acceptance criteria without completed verification evidence."
    }
    if ($task.CompletedVerification.Count -eq 0 -and -not $Force) {
        if (-not $task.ZeroCheckPolicyDecision -or $task.ZeroCheckPolicyDecision.Decision -ne 'Accepted') {
            throw "Task has zero passing verification and no explicit justified zero-check policy decision."
        }
    }
    $stale=@($task.VerificationRecords|Where-Object {$_.Outcome -eq 'PASS' -and $_.SourceFingerprint -ne $currentCommit})
    if ($stale.Count -gt 0 -and -not $Force) { throw "Task contains stale verification evidence from a different source commit." }
    $task.Status = 'Finished'
    $task.IntegrationState = 'Ready for independent review'
    $task.UpdatedAt = (Get-Date -Format 'o')
    $task.FinalReport = [pscustomobject]@{
        Timestamp = (Get-Date -Format 'o')
        Note = $Note
        StartingCommit = $task.StartingCommit
        FinalCommit = (& git rev-parse HEAD 2>$null).Trim()
        CompletedVerification = @($task.CompletedVerification)
        OutstandingFailures = @($task.OutstandingFailures)
    }
    $path = Join-Path (Get-TaskDirectory) "$TaskId.json"
    Write-AtomicJson -Path $path -Value $task
    Write-LatestTaskPointer -Task $task
    return $task
    } finally { Release-TaskMutationLock -Path $lock }
}

Export-ModuleMember -Function Get-OrchestrationRoot,Write-AtomicJson,New-ExecutionPlan,Get-ExecutionPlan,Sync-ExecutionPlanStatus,Set-ExecutionStepStatus,Set-ExecutionStepDependencies,New-DevelopmentTask,Get-DevelopmentTask,Set-DevelopmentTaskStatus,Save-DevelopmentTaskCheckpoint,Add-DevelopmentTaskVerification,Set-TaskZeroCheckPolicy,Complete-DevelopmentTask
