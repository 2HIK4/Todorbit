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
    if ([IO.File]::Exists($Path)) { [IO.File]::Replace($tmp, $Path, [NullString]::Value) }
    else { [IO.File]::Move($tmp, $Path) }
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


function Assert-StateId([string]$Id, [string]$Prefix) {
    if ($Id -notmatch "^$Prefix-[0-9]{8}-[0-9]{6}-[a-f0-9]{8}$") { throw "Invalid $Prefix identifier." }
}

function Enter-StateLock([string]$Id) {
    $dir = Join-Path (Get-OrchestrationRoot) 'state-locks'
    [void][IO.Directory]::CreateDirectory($dir)
    # Keep the exclusive handle until the operation ends. The OS recovers it on process exit.
    $path = Join-Path $dir "$Id.lock"
    $deadline = (Get-Date).AddSeconds(5)
    do {
        try { return [IO.File]::Open($path, 'OpenOrCreate', 'ReadWrite', 'None') }
        catch [IO.IOException] { Start-Sleep -Milliseconds 100 }
    } while ((Get-Date) -lt $deadline)
    throw "TDAT state '$Id' is locked by another process."
}

function Get-CurrentTaskOwner([string]$Worktree) {
    $process = Get-Process -Id $PID
    return [pscustomobject]@{ PID=$PID; StartedTicks=$process.StartTime.ToUniversalTime().Ticks.ToString(); Worktree=$Worktree }
}

function Assert-StateOwner($RecordedOwner) {
    if ($RecordedOwner.PID -and $RecordedOwner.PID -ne $PID) {
        $owner = Get-Process -Id $RecordedOwner.PID -ErrorAction SilentlyContinue
        if ($owner -and (-not $RecordedOwner.StartedTicks -or
            $owner.StartTime.ToUniversalTime().Ticks.ToString() -eq $RecordedOwner.StartedTicks)) {
            throw 'TDAT state is owned by a live process.'
        }
    }
}

function Assert-TaskMutation($Task, [int]$ExpectedRevision) {
    if (-not $Task -or $Task.Corrupted -or -not $Task.Id) { throw 'Task is missing or corrupted.' }
    if ($ExpectedRevision -lt 1 -or $Task.Revision -ne $ExpectedRevision) { throw 'Task revision conflict. Reload task status before retrying.' }
    Assert-StateOwner $Task.Owner
    if ($Task.Status -eq 'Finished') { throw 'Finished task state is immutable.' }
    $Task | Add-Member -Force -NotePropertyName Owner -NotePropertyValue (Get-CurrentTaskOwner $Task.Worktree)
}

function Save-TaskState($Task) {
    $Task.Revision = [int]$Task.Revision + 1
    $Task.UpdatedAt = Get-Date -Format o
    Write-AtomicJson -Path (Join-Path (Get-TaskDirectory) "$($Task.Id).json") -Value $Task
    return $Task
}

function New-PersistentId {
    param([string]$Prefix = 'task')
    return "$Prefix-$((Get-Date).ToString('yyyyMMdd-HHmmss'))-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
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
        Revision = 1
        TaskId = $TaskId
        Owner = Get-CurrentTaskOwner ((Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path)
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
    Assert-StateId $ExecutionId execution
    $plan = Read-JsonFile (Join-Path (Get-ExecutionDirectory) "$ExecutionId.json")
    if ($plan -and -not $plan.Corrupted -and -not $plan.Revision) { $plan | Add-Member -Force -NotePropertyName Revision -NotePropertyValue 1 }
    return $plan
}


function Save-ExecutionState($Plan) {
    $states = @($Plan.Steps.Status)
    $Plan.Status = if ($states -contains 'Failed') { 'Failed' }
    elseif ($states -contains 'Invalidated') { 'Invalidated' }
    elseif ($states -contains 'Running') { 'Running' }
    elseif ($states -contains 'Pending') { 'Pending' }
    elseif ($states.Count -gt 0 -and @($states | Where-Object { $_ -ne 'Passed' }).Count -eq 0) { 'Passed' }
    else { 'Invalidated' }
    $Plan.Revision++
    $Plan.UpdatedAt = Get-Date -Format o
    Write-AtomicJson (Join-Path (Get-ExecutionDirectory) "$($Plan.Id).json") $Plan
}

function Get-MutableExecution([string]$ExecutionId, [int]$ExpectedRevision) {
    $plan = Get-ExecutionPlan $ExecutionId
    if (-not $plan -or $plan.Corrupted -or $plan.Revision -ne $ExpectedRevision -or $ExpectedRevision -lt 1) {
        throw 'Execution is missing, corrupted, or has a revision conflict.'
    }
    Assert-StateOwner $plan.Owner
    $root = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $plan | Add-Member -Force -NotePropertyName Owner -NotePropertyValue (Get-CurrentTaskOwner $root)
    return $plan
}

function Set-ExecutionStepDependencies {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ExecutionId,
          [Parameter(Mandatory=$true)][string]$StepId,
          [string[]]$Dependencies=@(), [int]$ExpectedRevision)
    Assert-StateId $ExecutionId execution
    $lock = Enter-StateLock $ExecutionId
    try {
        $plan = Get-MutableExecution $ExecutionId $ExpectedRevision
        if (@($plan.Steps | Where-Object { $_.Status -ne 'Pending' }).Count) { throw 'Dependencies cannot change after execution starts.' }
        $step = $plan.Steps | Where-Object Id -eq $StepId
        if (-not $step) { throw 'Execution step does not exist.' }
        $queue = [Collections.Generic.Queue[string]]::new()
        $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($id in $Dependencies) { $queue.Enqueue($id) }
        while ($queue.Count -gt 0) {
            $id = $queue.Dequeue()
            if ($id -eq $StepId) { throw 'Execution dependencies would create a cycle.' }
            if (-not $seen.Add($id)) { continue }
            $dependency = $plan.Steps | Where-Object Id -eq $id
            if (-not $dependency) { throw "Dependency '$id' does not exist." }
            foreach ($parent in $dependency.Dependencies) { $queue.Enqueue($parent) }
        }
        $step.Dependencies = @($Dependencies | Sort-Object -Unique)
        Save-ExecutionState $plan
        return $plan
    } finally { $lock.Dispose() }
}

function Invoke-ExecutionStep {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$ExecutionId,
          [Parameter(Mandatory=$true)][string]$StepId,
          [Parameter(Mandatory=$true)][string]$FilePath,
          [string[]]$Arguments=@(), [int]$ExpectedRevision,
          [ValidateRange(1,600)][int]$TimeoutSeconds=60)
    Assert-StateId $ExecutionId execution
    $file = Get-Item -LiteralPath $FilePath
    if ($file.PSIsContainer -or $file.Extension -ne '.exe') { throw 'Execution requires an explicit executable file.' }
    $lock = Enter-StateLock $ExecutionId
    try {
        $plan = Get-MutableExecution $ExecutionId $ExpectedRevision
        $step = $plan.Steps | Where-Object Id -eq $StepId
        if (-not $step) { throw 'Execution step does not exist.' }
        if ($step.Status -eq 'Running') {
            $owner = if ($step.AttemptOwner.PID) { Get-Process -Id $step.AttemptOwner.PID -ErrorAction SilentlyContinue }
            if (-not $step.AttemptOwner -or ($owner -and $owner.StartTime.ToUniversalTime().Ticks.ToString() -eq $step.AttemptOwner.StartedTicks)) {
                throw 'Execution attempt is still running or its owner cannot be established.'
            }
            $step.Status = 'Invalidated'
            $step.Error = 'Previous attempt was interrupted. Reconcile its effects before starting a new plan.'
            $step.FinishedAt = Get-Date -Format o
            Save-ExecutionState $plan
            return $plan
        }
        if ($step.Status -notin @('Pending','Failed') -or $step.Attempts -ge $step.MaxAttempts) { throw 'Illegal transition or execution retry limit reached.' }
        foreach ($id in $step.Dependencies) {
            if (-not ($plan.Steps | Where-Object { $_.Id -eq $id -and $_.Status -eq 'Passed' -and $_.Result.Attempt -eq $_.Attempts -and $_.Result.ExitCode -eq 0 })) {
                throw "Execution prerequisite '$id' has no successful attempt."
            }
        }
        $command = [ordered]@{ Path=$file.FullName; ExecutableHash=(Get-StateFileHash $file.FullName); Arguments=$Arguments }
        $commandHash = Get-StateTextHash ($command | ConvertTo-Json -Compress)
        if ($step.Attempts -gt 0 -and $step.CommandFingerprint -ne $commandHash) { throw 'Retry must use the original executable and arguments.' }
        $step | Add-Member -Force -NotePropertyName CommandFingerprint -NotePropertyValue $commandHash
        Import-Module (Join-Path $PSScriptRoot 'Session.psm1') -DisableNameChecking
        $root = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
        $step.Status = 'Running'
        $step.Attempts++
        $step.StartedAt = Get-Date -Format o
        $step.FinishedAt = $null
        $step.Error = $null
        $step.Result = $null
        $step | Add-Member -Force -NotePropertyName AttemptOwner -NotePropertyValue (Get-CurrentTaskOwner $root)
        Save-ExecutionState $plan
        try {
            $run = Invoke-BoundedProcess -FilePath $file.FullName -Arguments $Arguments -WorkingDirectory $root -RepoRoot $root -TimeoutSeconds $TimeoutSeconds -InactivityTimeoutSeconds $TimeoutSeconds
            $step.Result = [pscustomobject]@{ Attempt=$step.Attempts; ExitCode=$run.ExitCode; LogFile=$run.LogFile }
            $step.Status = if ($run.Status -eq 'PASS' -and $run.ExitCode -eq 0) { 'Passed' } else { 'Failed' }
        } catch {
            $step.Status = 'Failed'
            $step.Error = $_.Exception.Message
        }
        $step.FinishedAt = Get-Date -Format o
        Save-ExecutionState $plan
        return $plan
    } finally { $lock.Dispose() }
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
        Owner = Get-CurrentTaskOwner $repoRoot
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
        VerificationStatus = 'Pending'
        CurrentReceipt = $null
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
    try { Write-LatestTaskPointer -Task $task }
    catch { $task | Add-Member -NotePropertyName PointerWarning -NotePropertyValue "Task committed as $id. Address it by ID until the latest pointer is repaired." }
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
        if ($pointer.TaskId) { $TaskId=$pointer.TaskId } else { $TaskId=$pointer.Id }
    }
    if ($TaskId -notmatch "^task-[0-9]{8}-[0-9]{6}-[a-f0-9]{8}$") { return $null }
    $path = Join-Path (Get-TaskDirectory) "$TaskId.json"
    $task = Read-JsonFile $path
    if ($task -and -not $task.Corrupted -and -not $task.Revision) { $task | Add-Member -Force -NotePropertyName Revision -NotePropertyValue 1 }
    return $task
}

function Set-DevelopmentTaskStatus {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$TaskId,
          [Parameter(Mandatory=$true)][ValidateSet('Running','Paused')][string]$Status,
          [string]$Note, [int]$ExpectedRevision)
    Assert-StateId $TaskId task
    $lock = Enter-StateLock $TaskId
    try {
        $task = Get-DevelopmentTask $TaskId
        Assert-TaskMutation $task $ExpectedRevision
        $allowed = if ($Status -eq 'Running') { @('Pending','Paused') } else { @('Running') }
        if ($task.Status -notin $allowed) { throw "Illegal task transition from '$($task.Status)' to '$Status'." }
        $task.Status = $Status
        if ($Note) { $task.Checkpoints = @($task.Checkpoints) + [pscustomobject]@{ Timestamp=(Get-Date -Format o); Status=$Status; Note=$Note } }
        return Save-TaskState $task
    } finally { $lock.Dispose() }
}

function Save-DevelopmentTaskCheckpoint {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$TaskId,
          [Parameter(Mandatory=$true)][string]$Note, [int]$ExpectedRevision)
    Assert-StateId $TaskId task
    $lock = Enter-StateLock $TaskId
    try {
        $task = Get-DevelopmentTask $TaskId
        $last = @($task.Checkpoints) | Select-Object -Last 1
        if ($last.BaseRevision -eq $ExpectedRevision -and $last.Note -ceq $Note -and $task.Revision -eq ($ExpectedRevision + 1)) {
            Assert-TaskMutation $task $task.Revision
            return $task
        }
        Assert-TaskMutation $task $ExpectedRevision
        $dirty = @(& git -C $task.Worktree status --porcelain)
        if ($LASTEXITCODE -ne 0) { throw 'Unable to inspect checkpoint changes.' }
        $task.ChangedFiles = @($dirty | ForEach-Object { $_.Substring(3) })
        $task.Checkpoints = @($task.Checkpoints) + [pscustomobject]@{
            Timestamp=(Get-Date -Format o); Status=$task.Status; Note=$Note
            ChangedFiles=@($task.ChangedFiles); BaseRevision=$ExpectedRevision
        }
        return Save-TaskState $task
    } finally { $lock.Dispose() }
}

function Get-StateFileHash([string]$Path) {
    $stream = [IO.File]::OpenRead($Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','') }
    finally { $sha.Dispose(); $stream.Dispose() }
}

function Get-StateTextHash([string]$Value) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Value))).Replace('-','') }
    finally { $sha.Dispose() }
}

function Get-TaskInputFingerprint($Task) {
    $root = $Task.Worktree
    $commit = & git -C $root rev-parse HEAD
    if ($LASTEXITCODE -ne 0 -or $commit -notmatch '^[a-f0-9]{40,64}$') { throw 'Cannot establish current source identity.' }
    $changes = @(& git -C $root -c core.quotePath=false diff --no-ext-diff --no-renames --name-only HEAD --)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot hash tracked changes.' }
    $staged = @(& git -C $root -c core.quotePath=false diff --cached --no-ext-diff --no-textconv --binary HEAD --)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot hash staged changes.' }
    $untracked = @(& git -C $root -c core.quotePath=false ls-files --others --exclude-standard)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect untracked inputs.' }
    $files = foreach ($relative in @(($changes + $untracked) | Sort-Object -Unique)) {
        $path = Join-Path $root $relative
        if (-not (Test-Path -LiteralPath $path) -and $relative -in $changes -and $relative -notin $untracked) {
            [pscustomobject]@{ Path=$relative; Hash='deleted' }
            continue
        }
        $item = Get-Item -LiteralPath $path -Force
        if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Cannot fingerprint input '$relative'." }
        [pscustomobject]@{ Path=$relative; Hash=(Get-StateFileHash $path) }
    }
    Import-Module (Join-Path $PSScriptRoot 'Evidence.psm1') -DisableNameChecking
    $source = [ordered]@{
        Head=$commit; Baseline=$Task.StartingCommit; Staged=$staged; ChangedFiles=@($files)
        Config=(Get-VerificationConfigHash); Toolchain=(Get-ToolchainHash); Environment=(Get-EnvironmentFingerprint)
        Python=(Get-StateFileHash (Get-Command python.exe -CommandType Application | Select-Object -First 1).Source)
        PowerShell=$PSVersionTable.PSVersion.ToString()
        PackageConfig=if (Test-Path -LiteralPath (Join-Path $root '.dart_tool/package_config.json')) {
            Get-StateFileHash (Join-Path $root '.dart_tool/package_config.json')
        }
    }
    return Get-StateTextHash ($source | ConvertTo-Json -Compress -Depth 5)
}

function Test-ChangedReceipt($Receipt) {
    if ($Receipt.SchemaVersion -ne 1 -or $Receipt.Scope -ne 'Changed' -or $Receipt.OverallOutcome -ne 'PASS' -or
        @($Receipt.RequiredChecks).Count -eq 0 -or @($Receipt.FailedChecks).Count -ne 0 -or
        @($Receipt.SkippedChecks).Count -ne 0 -or @($Receipt.ReusedChecks).Count -ne 0) { return $false }
    $required = @($Receipt.RequiredChecks | Sort-Object -Unique)
    $executed = @($Receipt.ExecutedChecks | Sort-Object -Unique)
    return ($required.Count -gt 0 -and $required.Count -eq $executed.Count -and
        @(Compare-Object $required $executed).Count -eq 0)
}

function Invoke-DevelopmentTaskVerification {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$TaskId, [int]$ExpectedRevision,
          [ValidateRange(1,1800)][int]$CheckTimeoutSeconds)
    Assert-StateId $TaskId task
    $lock = Enter-StateLock $TaskId
    try {
        $task = Get-DevelopmentTask $TaskId
        Assert-TaskMutation $task $ExpectedRevision
        if ($task.Status -ne 'Running') { throw 'Task verification requires a running task.' }
        # Invalidate before launching a verifier that may be interrupted.
        $task | Add-Member -Force -NotePropertyName CurrentReceipt -NotePropertyValue $null
        $task | Add-Member -Force -NotePropertyName VerificationStatus -NotePropertyValue 'Running'
        $task.CompletedVerification = @()
        $task = Save-TaskState $task
        try {
            $before = Get-TaskInputFingerprint $task
            Import-Module (Join-Path $PSScriptRoot 'Session.psm1') -DisableNameChecking
            $dev = Join-Path (Split-Path -Parent $PSScriptRoot) 'dev.ps1'
            $invocationId = [Guid]::NewGuid().ToString('N')
            $verifyArgs = @(
                '-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$dev,
                'verify','changed','-BaselineRef',$task.StartingCommit,'-Force','-Json',
                '-InvocationId',$invocationId
            )
            $options = @{
                FilePath=(Get-Command powershell.exe -CommandType Application | Select-Object -First 1).Source
                WorkingDirectory=$task.Worktree; RepoRoot=$task.Worktree
                TimeoutSeconds=600; InactivityTimeoutSeconds=150
            }
            if ($PSBoundParameters.ContainsKey('CheckTimeoutSeconds')) {
                $verifyArgs += @('-TimeoutSeconds',[string]$CheckTimeoutSeconds,'-InactivityTimeoutSeconds','180')
                $options.TimeoutSeconds = [Math]::Max(600, 4 * $CheckTimeoutSeconds)
                # A Python suite can produce no complete output line until it finishes.
                $options.InactivityTimeoutSeconds = [Math]::Max(240, $CheckTimeoutSeconds + 30)
            }
            $run = Invoke-BoundedProcess @options -Arguments $verifyArgs
            $outputLines = $run.Output -split '\r?\n'
            $summaryLine = $outputLines | Where-Object { $_ -match '^\{"schemaVersion":1,' } | Select-Object -Last 1
            $summary = if ($summaryLine) { $summaryLine | ConvertFrom-Json }
            if ($run.ExitCode -ne 0 -or $run.Status -ne 'PASS') {
                $errorJson = $outputLines | Where-Object { $_.StartsWith('{"Error":"TDAT_ERROR"') } | Select-Object -Last 1
                $reason = if ($summary -and $summary.failure -and $summary.failure.action) { $summary.failure.action }
                    elseif ($errorJson) { ($errorJson | ConvertFrom-Json).Message }
                throw "Verifier failed with exit $($run.ExitCode). $reason See $($run.LogFile)."
            }
            $json = ($outputLines | Where-Object { $_.StartsWith('{"SchemaVersion":') } | Select-Object -Last 1)
            $receipt = if ($summary) {
                if ($summary.status -eq 'BLOCKED' -or -not $summary.receipt) { $null }
                else {
                    $worktreeRoot = [IO.Path]::GetFullPath($task.Worktree).TrimEnd('\','/')
                    $receiptPath = if ([IO.Path]::IsPathRooted($summary.receipt)) { [IO.Path]::GetFullPath($summary.receipt) }
                        else { [IO.Path]::GetFullPath((Join-Path $task.Worktree $summary.receipt)) }
                    $expectedRoot = [IO.Path]::GetFullPath((Join-Path $task.Worktree '.buildlog/verify')) + [IO.Path]::DirectorySeparatorChar
                    if (-not $receiptPath.StartsWith($expectedRoot, [StringComparison]::OrdinalIgnoreCase) -or
                        -not (Test-Path -LiteralPath $receiptPath -PathType Leaf)) {
                        throw 'Verifier receipt path is invalid or missing.'
                    }
                    for ($component = $receiptPath; $component -and $component.Length -gt $worktreeRoot.Length;
                         $component = Split-Path -Parent $component) {
                        $item = Get-Item -LiteralPath $component -Force
                        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                            throw 'Verifier receipt path traverses a reparse point.'
                        }
                    }
                    $loadedReceipt = Get-Content -LiteralPath $receiptPath -Raw | ConvertFrom-Json
                    if ([string]$loadedReceipt.invocationId -ne $invocationId) {
                        throw 'Verifier receipt does not belong to this verification invocation.'
                    }
                    $loadedReceipt
                }
            } elseif ($json) { $json | ConvertFrom-Json }
            $after = Get-TaskInputFingerprint $task
            if ($before -ne $after) { throw 'Inputs changed during task verification.' }
            if ($summary -and $summary.status -eq 'BLOCKED') {
                $task.VerificationStatus = 'Blocked'
                $task.OutstandingFailures = @($task.OutstandingFailures | Where-Object Gate -ne 'changed-verification') +
                    [pscustomobject]@{ Gate='changed-verification'; Reason='No applicable checks were selected.' }
            } elseif ($receipt -and $receipt.SchemaVersion -eq 1 -and $receipt.Scope -eq 'Changed' -and
                $receipt.OverallOutcome -eq 'BLOCKED' -and @($receipt.RequiredChecks).Count -eq 0) {
                $task.VerificationStatus = 'Blocked'
                $task.OutstandingFailures = @($task.OutstandingFailures | Where-Object Gate -ne 'changed-verification') +
                    [pscustomobject]@{ Gate='changed-verification'; Reason='No applicable checks were selected.' }
            } elseif (Test-ChangedReceipt $receipt) {
                $receiptId = New-PersistentId receipt
                $path = Join-Path (Get-OrchestrationRoot) "receipts/$receiptId.json"
                Write-AtomicJson $path ([pscustomobject]@{
                    TaskId=$TaskId; Gate='changed-verification'; InputFingerprint=$after; Verifier=$receipt
                })
                $record = [pscustomobject]@{ ReceiptId=$receiptId; Hash=(Get-StateFileHash $path) }
                $task.CurrentReceipt = $record
                $task.CompletedVerification = @($record)
                $task.OutstandingFailures = @($task.OutstandingFailures | Where-Object Gate -ne 'changed-verification')
                $task.VerificationStatus = 'Passed'
            } else { throw 'Verifier returned no applicable passing receipt.' }
        } catch {
            $task.VerificationStatus = 'Failed'
            $task.OutstandingFailures = @($task.OutstandingFailures | Where-Object Gate -ne 'changed-verification') +
                [pscustomobject]@{ Gate='changed-verification'; Reason=$_.Exception.Message }
        }
        return Save-TaskState $task
    } finally { $lock.Dispose() }
}

function Complete-DevelopmentTask {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$TaskId, [string]$Note, [int]$ExpectedRevision)
    Assert-StateId $TaskId task
    $lock = Enter-StateLock $TaskId
    try {
        $task = Get-DevelopmentTask $TaskId
        Assert-TaskMutation $task $ExpectedRevision
        if ($task.Status -ne 'Running' -or $task.OutstandingFailures.Count -gt 0 -or $task.VerificationStatus -ne 'Passed' -or
            @($task.RequiredVerification | Where-Object { $_ -ne 'changed-verification' }).Count -gt 0 -or -not $task.CurrentReceipt) {
            throw 'Task has no current passing receipt for every required gate.'
        }
        Assert-StateId $task.CurrentReceipt.ReceiptId receipt
        $path = Join-Path (Get-OrchestrationRoot) "receipts/$($task.CurrentReceipt.ReceiptId).json"
        $item = Get-Item -LiteralPath $path -Force -ErrorAction Stop
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            (Get-StateFileHash $path) -ne $task.CurrentReceipt.Hash) {
            throw 'Task verification receipt integrity check failed.'
        }
        $receipt = Read-JsonFile $path
        if ($receipt.TaskId -ne $TaskId -or $receipt.Gate -ne 'changed-verification' -or
            -not (Test-ChangedReceipt $receipt.Verifier) -or $receipt.InputFingerprint -ne (Get-TaskInputFingerprint $task)) {
            throw 'Task verification receipt is stale or inapplicable.'
        }
        $task.Status = 'Finished'
        $task.IntegrationState = 'Ready for independent review'
        $task.FinalReport = [pscustomobject]@{ Timestamp=(Get-Date -Format o); Note=$Note; ReceiptId=$task.CurrentReceipt.ReceiptId }
        return Save-TaskState $task
    } finally { $lock.Dispose() }
}

Export-ModuleMember -Function Get-OrchestrationRoot,New-ExecutionPlan,Get-ExecutionPlan,Invoke-ExecutionStep,Set-ExecutionStepDependencies,New-DevelopmentTask,Get-DevelopmentTask,Set-DevelopmentTaskStatus,Save-DevelopmentTaskCheckpoint,Invoke-DevelopmentTaskVerification,Complete-DevelopmentTask,Get-TaskInputFingerprint,Test-ChangedReceipt
