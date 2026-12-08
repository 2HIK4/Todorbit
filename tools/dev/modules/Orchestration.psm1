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

function New-PersistentId {
    param([string]$Prefix = 'task')
    return "$Prefix-$((Get-Date).ToString('yyyyMMdd-HHmmss'))-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
}

function Test-ValidTaskStatus {
    param([Parameter(Mandatory=$true)][string]$Status)
    return $Status -in @('Pending','Running','Passed','Failed','Blocked','Waiting for approval','Cancelled','Skipped','Invalidated','Paused','Finished')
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
    $plan.Status = $Status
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
    Write-AtomicJson -Path (Join-Path (Get-TaskDirectory) 'latest.json') -Value $task
    return $task
}

function Get-DevelopmentTask {
    [CmdletBinding()]
    param([string]$TaskId)
    if (-not $TaskId) {
        $TaskId = 'latest'
    }
    $path = Join-Path (Get-TaskDirectory) $(if ($TaskId -eq 'latest') { 'latest.json' } else { "$TaskId.json" })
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
        [string]$Note = ''
    )
    if (-not (Test-ValidTaskStatus $Status)) { throw "Invalid task status: $Status" }
    $path = Join-Path (Get-TaskDirectory) "$TaskId.json"
    $task = Read-JsonFile $path
    if (-not $task -or $task.Corrupted) { throw "Task '$TaskId' is missing or corrupted." }
    $task.Status = $Status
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
    Write-AtomicJson -Path (Join-Path (Get-TaskDirectory) 'latest.json') -Value $task
    return $task
}

function Save-DevelopmentTaskCheckpoint {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$TaskId,
        [Parameter(Mandatory=$true)][string]$Note
    )
    $path = Join-Path (Get-TaskDirectory) "$TaskId.json"
    $task = Read-JsonFile $path
    if (-not $task -or $task.Corrupted) { throw "Task '$TaskId' is missing or corrupted." }
    $dirty = @(& git status --porcelain 2>$null)
    $task.ChangedFiles = @($dirty | ForEach-Object { if ($_.Length -ge 4) { $_.Substring(3).Trim() } })
    $task.UpdatedAt = (Get-Date -Format 'o')
    $task.Checkpoints = @($task.Checkpoints) + [pscustomobject]@{
        Timestamp = (Get-Date -Format 'o')
        Status = $task.Status
        Note = $Note
        Commit = (& git rev-parse HEAD 2>$null).Trim()
        ChangedFiles = @($task.ChangedFiles)
    }
    Write-AtomicJson -Path $path -Value $task
    Write-AtomicJson -Path (Join-Path (Get-TaskDirectory) 'latest.json') -Value $task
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
    if ($task.OutstandingFailures.Count -gt 0 -and -not $Force) {
        throw "Task has outstanding failures and cannot be finished."
    }
    if ($task.AcceptanceCriteria.Count -gt 0 -and $task.CompletedVerification.Count -eq 0 -and -not $Force) {
        throw "Task has acceptance criteria without completed verification evidence."
    }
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
    Write-AtomicJson -Path (Join-Path (Get-TaskDirectory) 'latest.json') -Value $task
    return $task
}

Export-ModuleMember -Function Get-OrchestrationRoot,Write-AtomicJson,New-ExecutionPlan,Get-ExecutionPlan,Set-ExecutionStepStatus,Set-ExecutionStepDependencies,New-DevelopmentTask,Get-DevelopmentTask,Set-DevelopmentTaskStatus,Save-DevelopmentTaskCheckpoint,Complete-DevelopmentTask
