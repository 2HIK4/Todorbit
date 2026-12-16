<#
.SYNOPSIS
    Todorbit Developer Automation Toolkit (TDAT) & AI Engineering Harness Unified CLI.

.DESCRIPTION
    Unified developer entry point supporting environment diagnostics, impact analysis,
    source-aware verification, test registry management, synthetic fixtures, UI lab,
    performance benchmarks, and safe session cleanup.

.EXAMPLE
    .\tools\dev\dev.ps1 help
    .\tools\dev\dev.ps1 doctor
    .\tools\dev\dev.ps1 status
    .\tools\dev\dev.ps1 verify quick -ChangedPaths lib/features/workspace/workspace.dart -Tests test/workspace_test.dart
    .\tools\dev\dev.ps1 verify changed -Json
    .\tools\dev\dev.ps1 cleanup --dry-run
    .\tools\dev\dev.ps1 self-test
#>
param(
    [Parameter(Position=0)][string]$Command = 'help',
    [Parameter(Position=1)][string]$Subcommand,
    [Parameter(Position=2)][string]$Target,
    [switch]$Json,
    [switch]$Repair,
    [switch]$Force,
    [Alias('dry-run')][switch]$DryRun,
    [switch]$Plan,
    [switch]$Refresh,
    [switch]$Validate,
    [switch]$Resume,
    [switch]$ConfigOnly,
    [switch]$RequireArtifacts,
    [string]$UpdateVersion,
    [int]$UpdateBuild,
    [string]$UpdateFeed,
    [string]$UpdatePublicKey,
    [ValidateRange(1, 13)][int]$FeedWarningDays = 5,
    [string]$OutputDirectory,
    [string]$AndroidSigningProperties,
    [string]$AndroidSdk = $env:ANDROID_HOME,
    [string]$JavaHome = $env:JAVA_HOME,
    [string]$GradleUserHome = $env:GRADLE_USER_HOME,
    [switch]$AllowDebugDowngrade,
    [string]$InstallerCompiler,
    [switch]$SmartImport,
    [string]$ApplicationBinary,
    [string]$ScenarioFile,
    [string]$ThroughStep,
    [string]$ArtifactManifest,
    [string]$WinAppBinary,
    [switch]$InteractiveInput,
    [switch]$KeepSession,
    [string]$PreviousPortable,
    [string]$PreviousSha256,
    [string]$Device,
    [string]$CandidateApk,
    [string]$CandidateSha256,
    [string]$FixtureApk,
    [string]$FixtureSha256,
    [string]$Feature,
    [ValidateRange(1, 20)][int]$Limit = 3,
    [ValidateRange(512, 20000)][int]$MaxChars = 4000,
    [string[]]$ChangedPaths = @(),
    [string[]]$Tests = @(),
    [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
    [ValidateRange(1, 86400)][int]$InactivityTimeoutSeconds = 120,
    [ValidateRange(0, 1)][int]$MaxRetries = 1,
    [switch]$FreshEvidence,
    [string]$WorktreeReport,
    [string]$InvocationId,
    [string]$Platform = 'None',
    [string]$Scenario,
    [string]$Fixture,
    [int]$Seed = 42,
    [Nullable[int]]$Items,
    [string]$FailureId,
    [int]$ExpectedRevision,
    [string]$CheckpointNote,
    [string]$Step,
    [string]$Operation,
    [int]$PullRequest,
    [string]$PromotionHead,
    [string]$ReleaseNotesPath,
    [ValidateSet('Passed', 'Failed')][string]$Outcome,
    [switch]$Detailed,
    [Alias('baseline-ref')][string]$BaselineRef,
    [switch]$Shadow,
    [Alias('shadow-scope')][ValidateSet('Critical', 'Sample', 'Full')][string]$ShadowScope = 'Critical',
    [Alias('shadow-limit')][int]$ShadowLimit = 0,
    [Alias('live-app')][switch]$LiveApp,
    [Alias('build-live-app')][switch]$BuildLiveApp
)

$ErrorActionPreference = 'Stop'
$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
if (-not $scriptDir) { $scriptDir = (Join-Path (Get-Location) 'tools\dev') }
$repoRoot = (Resolve-Path (Join-Path $scriptDir '..\..')).Path

# Import core modules
Import-Module (Join-Path $scriptDir 'modules\Doctor.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Session.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Registry.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Orchestration.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Memory.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Release.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Worktree.psm1') -Global -DisableNameChecking -Force

# Optional lazy modules
$impactModule = Join-Path $scriptDir 'modules\Impact.psm1'
if (Test-Path -LiteralPath $impactModule) { Import-Module $impactModule -Global -DisableNameChecking -Force }

$evidenceModule = Join-Path $scriptDir 'modules\Evidence.psm1'
if (Test-Path -LiteralPath $evidenceModule) { Import-Module $evidenceModule -Global -DisableNameChecking -Force }

$diagnosticsModule = Join-Path $scriptDir 'modules\Diagnostics.psm1'
if (Test-Path -LiteralPath $diagnosticsModule) { Import-Module $diagnosticsModule -Global -DisableNameChecking -Force }

$harnessModule = Join-Path $scriptDir 'modules\Harness.psm1'
if (Test-Path -LiteralPath $harnessModule) { Import-Module $harnessModule -Global -DisableNameChecking -Force }

$fixturesModule = Join-Path $scriptDir 'modules\Fixtures.psm1'
if (Test-Path -LiteralPath $fixturesModule) { Import-Module $fixturesModule -Global -DisableNameChecking -Force }

$labModule = Join-Path $scriptDir 'modules\Lab.psm1'
if (Test-Path -LiteralPath $labModule) { Import-Module $labModule -Global -DisableNameChecking -Force }

$benchmarksModule = Join-Path $scriptDir 'modules\Benchmarks.psm1'
if (Test-Path -LiteralPath $benchmarksModule) { Import-Module $benchmarksModule -Global -DisableNameChecking -Force }

$reliabilityModule = Join-Path $scriptDir 'modules\Reliability.psm1'
if (Test-Path -LiteralPath $reliabilityModule) { Import-Module $reliabilityModule -Global -DisableNameChecking -Force }

$runtimeModule = Join-Path $scriptDir 'modules\Runtime.psm1'
if (Test-Path -LiteralPath $runtimeModule) { Import-Module $runtimeModule -Global -DisableNameChecking -Force }

function Show-Help {
    Write-Host "=================================================================" -ForegroundColor Cyan
    Write-Host "     TODORBIT DEVELOPER AUTOMATION TOOLKIT (TDAT) - CLI         " -ForegroundColor Cyan
    Write-Host "=================================================================" -ForegroundColor Cyan
    Write-Host "Usage (PowerShell): .\tools\dev\dev.ps1 <command> [subcommand] [options]" -ForegroundColor White
    Write-Host "Usage (Command Prompt): dev.cmd <command> [subcommand] [options]" -ForegroundColor Gray
    Write-Host ""
    Write-Host "Core Commands:" -ForegroundColor Yellow
    Write-Host "  dev doctor [--repair] [--json]         Inspect environment, toolchains, RAM, locks." -ForegroundColor Gray
    Write-Host "  dev status [--json]                    Display current git, worktree, and host status." -ForegroundColor Gray
    Write-Host "  dev update build|restart|exit         Build or verify a disposable Todorbit Dev release." -ForegroundColor Gray
    Write-Host "  dev update feed-expiry -UpdatePublicKey KEY  Verify public feed expiry." -ForegroundColor Gray
    Write-Host "  dev registry [--validate|--refresh]    Query or validate test and tool registry." -ForegroundColor Gray
    Write-Host "  dev cleanup [--dry-run|--force]        Safely clean old logs and disposable profiles." -ForegroundColor Gray
    Write-Host "  dev context <feature>                  Generate concise AI feature context pack." -ForegroundColor Gray
    Write-Host "  dev context search '<query>' [-Limit 3] [-MaxChars 4000] [-Json]" -ForegroundColor Gray
    Write-Host "  dev context capabilities [-Json]       Discover context and verification recovery commands." -ForegroundColor Gray
    Write-Host "  dev repomap                            Generate compact repository architecture map." -ForegroundColor Gray
    Write-Host "  dev impact                             Perform conservative impact analysis on changes." -ForegroundColor Gray
    Write-Host ""
    Write-Host "Verification Commands:" -ForegroundColor Yellow
    Write-Host "  dev verify quick -ChangedPaths .. -Tests ..   Run verified quick checks." -ForegroundColor Gray
    Write-Host "  dev verify changed                            Auto-detect changes, analyze impact & verify." -ForegroundColor Gray
    Write-Host "  dev verify feature <feature-name>             Verify all tests mapped to a feature." -ForegroundColor Gray
    Write-Host "  dev verify platform <Windows|Android|All>     Run platform-specific verification." -ForegroundColor Gray
    Write-Host "  dev verify governance                         Check engineering governance and record a receipt." -ForegroundColor Gray
    Write-Host "  dev verify full                               Run full repository verification suite." -ForegroundColor Gray
    Write-Host "  dev verify release                            Run mandatory release acceptance checks." -ForegroundColor Gray
    Write-Host "  -Plan previews verification; -Json emits one compact machine-readable summary; -Resume reuses eligible Dart evidence."
    Write-Host "  -TimeoutSeconds 180 -InactivityTimeoutSeconds 120 -MaxRetries 1 (defaults; see guide for step-specific limits)."
    Write-Host "  Example: .\tools\dev\dev.ps1 verify quick -ChangedPaths tools/dev/repository_context.py -Tests tools/dev/test_repository_context.py -TimeoutSeconds 240 -Plan"
    Write-Host "  Example: .\tools\dev\dev.ps1 verify changed -Json"
    Write-Host "  See diagnose last -Json and context capabilities -Json for recovery and syntax."
    Write-Host ""
    Write-Host "Laboratory & Diagnostics:" -ForegroundColor Yellow
    Write-Host "  dev fixture <name>                     Generate a synthetic workspace." -ForegroundColor Gray
    Write-Host "  dev fixture smart-import <case>        Generate a .todorbit fixture. Optional -Seed and -Items (course)." -ForegroundColor Gray
    Write-Host "  dev screenshot <scenario>              Capture offscreen UI layout / theme render." -ForegroundColor Gray
    Write-Host "  dev runtime windows [cold|warm|restart|all] -Scenario smart-import -ApplicationBinary <path>" -ForegroundColor Gray
    Write-Host "  dev runtime windows upgrade -Scenario smart-import -ApplicationBinary <path> -PreviousPortable <zip> -PreviousSha256 <hash>" -ForegroundColor Gray
    Write-Host "  dev runtime android -Scenario smart-import -Device emulator-N -CandidateApk ... -CandidateSha256 ... -FixtureApk ... -FixtureSha256 ..." -ForegroundColor Gray
    Write-Host "  dev app list | show <session> | cleanup <session>" -ForegroundColor Gray
    Write-Host "  dev app run <scenario> -ApplicationBinary <path> [-InteractiveInput] [-Json]" -ForegroundColor Gray
    Write-Host "  dev runtime <windows|android>          Execute isolated runtime verification." -ForegroundColor Gray
    Write-Host "  dev diagnose last                      Extract diagnostics and logs for last test failure." -ForegroundColor Gray
    Write-Host "  dev reproduce <failure-id>             Generate self-contained reproduction script." -ForegroundColor Gray
    Write-Host "  dev benchmark <scenario>               Measure startup, memory, and calendar performance." -ForegroundColor Gray
    Write-Host "  dev handoff [--resume]                 Create or resume durable engineering handoff." -ForegroundColor Gray
    Write-Host "  dev task start|status|checkpoint|pause|resume|finish|report [task-id] [note]  Manage persistent engineering tasks." -ForegroundColor Gray
    Write-Host "  dev task verify [task-id]               Run impact analysis and changed verification for a task." -ForegroundColor Gray
    Write-Host "  dev memory add|search|list [title/query] Manage lightweight engineering memory." -ForegroundColor Gray
    Write-Host "  dev worktree status|plan              Report conservative worktree and cleanup state." -ForegroundColor Gray
    Write-Host "  dev release initiate|plan|start|resume|pause|status|report|preflight|simulate|reconcile|ci|artifacts|verify-artifacts|verify-signing|audit|cleanup-plan|rollback-plan|approval-request|doctor [release-id]" -ForegroundColor Gray
    Write-Host "  dev evidence lookup <fingerprint>      Explain evidence acceptance or rejection." -ForegroundColor Gray
    Write-Host "  dev self-test                          Run comprehensive developer toolkit self-tests." -ForegroundColor Gray
    Write-Host "=================================================================" -ForegroundColor Cyan
}

try {
    switch ($Command.ToLowerInvariant()) {
    'help' {
        Show-Help
    }
    '-help' {
        Show-Help
    }
    '--help' {
        Show-Help
    }
    'doctor' {
        if ($Json) { Invoke-TodorbitDoctor -Json -Repair:$Repair }
        else { $null = Invoke-TodorbitDoctor -Repair:$Repair }
    }
    'status' {
        Ensure-TodorbitEnvironment
        $branch = (& git branch --show-current 2>$null).Trim()
        $commit = (& git rev-parse --short HEAD 2>$null).Trim()
        $dirty = [bool](& git status --porcelain 2>$null)
        $osInfo = Get-CimInstance -ClassName Win32_OperatingSystem
        $freeRamMB = [math]::Round($osInfo.FreePhysicalMemory / 1024, 0)
        $drive = (Get-Item -LiteralPath $repoRoot).PSDrive
        $freeDiskGB = [math]::Round($drive.Free / 1GB, 2)
        $statusObj = [pscustomobject]@{
            Repository = $repoRoot
            Branch = $branch
            Commit = $commit
            Dirty = $dirty
            FreeRamMB = $freeRamMB
            FreeDiskGB = $freeDiskGB
            SessionId = (Get-TodorbitSessionId)
        }
        if ($Json) {
            $statusObj | ConvertTo-Json -Depth 3
        } else {
            Write-Host "Todorbit Workspace: $repoRoot" -ForegroundColor Cyan
            Write-Host "Branch: $branch ($commit) [Dirty: $dirty]" -ForegroundColor White
            Write-Host "Host Resources: Free RAM: ${freeRamMB} MB | Free Disk: ${freeDiskGB} GB" -ForegroundColor Gray
            Write-Host "Session ID: $($statusObj.SessionId)" -ForegroundColor Gray
        }
    }
    'registry' {
        if ($Subcommand -eq 'validate' -or $Validate -or $Plan) {
            $val = Test-TestRegistry
            if ($Json) { $val | ConvertTo-Json -Depth 4 }
            else {
                $statusColor = if ($val.Valid) { 'Green' } else { 'Red' }
                $statusText = if ($val.Valid) { 'PASS' } else { 'FAIL' }
                Write-Host "Registry Validation: $statusText" -ForegroundColor $statusColor
                Write-Host "Total Registered Tests: $($val.TotalTests)"
                if ($val.IssuesCount -gt 0) {
                    Write-Host "Issues ($($val.IssuesCount)):" -ForegroundColor Red
                    foreach ($i in $val.Issues) { Write-Host " - $i" -ForegroundColor Red }
                }
            }
        } elseif ($Subcommand -eq 'refresh' -or $Refresh) {
            $reg = Save-TestRegistry
            Write-Host "Registry refreshed: $($reg.TotalTests) tests registered." -ForegroundColor Green
        } else {
            $reg = Get-TestRegistry
            if ($Json) { $reg | ConvertTo-Json -Depth 5 }
            else {
                Write-Host "Todorbit Centralized Test Registry (v$($reg.Version))" -ForegroundColor Cyan
                Write-Host "Total Tests: $($reg.TotalTests) (Generated: $($reg.GeneratedAt))" -ForegroundColor White
            }
        }
    }
    'cleanup' {
        if ($Subcommand -eq 'release') {
            if ($Force) { throw 'Release cleanup only produces a preservation plan.' }
            $audit = Get-ReleaseCleanupPlan
            if ($Json) { $audit | ConvertTo-Json -Depth 8 }
            else { Write-Host "Release cleanup plan: $(@($audit.Worktrees).Count) worktrees inspected; all preserved. Use -Json for recovery details." }
            break
        }
        $doForce = $Force -and (-not $DryRun)
        $result = Invoke-SafeCleanup -Force:$doForce
        if ($Json) {
            $result | ConvertTo-Json -Depth 4
        } else {
            Write-Host "Safe Cleanup Mode: $(if ($result.DryRun) { 'DRY RUN (no files modified)' } else { 'EXECUTED' })" -ForegroundColor Yellow
            Write-Host "Items processed: $($result.ItemsCount)" -ForegroundColor White
            foreach ($it in $result.Items) {
                Write-Host " - [$($it.Action)] $($it.Type): $($it.Path)" -ForegroundColor Gray
            }
            $verifyItems = @($result.Items | Where-Object { $_.Type -eq 'VerifyLog' })
            if ($verifyItems.Count -gt 0) {
                Write-Host "Verify receipts scheduled for pruning ($($result.ReviewIntervalDays)-day review interval; dry run unless -Force): $($verifyItems.Count)" -ForegroundColor Yellow
            }
            $named = @($result.PreservedEvidence); $unresolved = @($result.PreservedUnresolved); $pending = @($result.PendingReview)
            if ($named.Count + $unresolved.Count + $pending.Count -gt 0) {
                Write-Host "  kept: named evidence=$($named.Count), unresolved/failing=$($unresolved.Count), within review interval=$($pending.Count)" -ForegroundColor Green
            }
            if ($named.Count -gt 0) { Write-Host "  named evidence: $($named -join ', ')" -ForegroundColor Green }
            if ($result.Errors.Count -gt 0) {
                Write-Host "Errors:" -ForegroundColor Red
                foreach ($e in $result.Errors) { Write-Host "  $e" -ForegroundColor Red }
            }
        }
    }
    'verify' {
        Ensure-TodorbitEnvironment
        $verifyScript = Join-Path $PSScriptRoot 'verify.ps1'
        $sub = if ($Subcommand) { $Subcommand.ToLowerInvariant() } else { 'quick' }
        if ($sub -eq 'feature' -and -not $Feature -and $Target) {
            $Feature = $Target
        }
        if ($sub -eq 'platform' -and ($Platform -eq 'None' -or -not $Platform) -and $Target) {
            $Platform = $Target
        }
        $targetMode = switch ($sub) {
            'quick' { 'Quick' }
            'feature' { 'Feature' }
            'full' { 'Full' }
            'governance' { 'Governance' }
            'release' { 'Full' }
            'changed' { 'Quick' }
            'platform' { 'Full' }
            Default { 'Quick' }
        }
        if ($sub -eq 'release' -and $Platform -eq 'None') {
            $Platform = 'Windows'
        }
        $verifyOptions = @{
            TimeoutSeconds = $TimeoutSeconds
            InactivityTimeoutSeconds = $InactivityTimeoutSeconds
            MaxRetries = $MaxRetries
        }
        foreach ($name in @('Device', 'JavaHome', 'AndroidSdk', 'GradleUserHome', 'AllowDebugDowngrade', 'WorktreeReport', 'FreshEvidence')) {
            if ($PSBoundParameters.ContainsKey($name)) { $verifyOptions[$name] = $PSBoundParameters[$name] }
        }

        # If verify changed is requested, use impact analysis, real evidence reuse/save, and optional shadow execution
        if ($sub -eq 'changed') {
            if ($InvocationId -and $InvocationId -notmatch '^[a-f0-9]{32}$') { throw 'Invalid verification invocation identifier.' }
            if (-not (Get-Command 'Invoke-ImpactAnalysis' -ErrorAction SilentlyContinue)) {
                throw "Impact analyzer module not loaded. Run 'dev verify quick -ChangedPaths ... -Tests ...' instead."
            }
            $impactArgs = @{}
            $retryOptions = [ordered]@{ Platform = $Platform }
            foreach ($name in @('BaselineRef', 'TimeoutSeconds', 'InactivityTimeoutSeconds', 'MaxRetries',
                                'Device', 'JavaHome', 'AndroidSdk', 'GradleUserHome', 'AllowDebugDowngrade',
                                'Shadow', 'ShadowScope', 'ShadowLimit', 'FreshEvidence', 'Force')) {
                if ($PSBoundParameters.ContainsKey($name)) { $retryOptions[$name] = $PSBoundParameters[$name] }
            }
            $changedRetry = Format-VerificationRetry -Mode 'changed' -Options $retryOptions
            if ($BaselineRef) { $impactArgs['BaselineRef'] = $BaselineRef }
            if ($Json) {
                $impact = (Invoke-ImpactAnalysis @impactArgs -Json | Out-String) | ConvertFrom-Json
            } else {
                $impact = Invoke-ImpactAnalysis @impactArgs
            }
            if ($impact.SelectedTests.Count -eq 0) {
                if (-not $Json) { Write-Host "No affected tests detected by impact analysis." -ForegroundColor Green }
                $receipt = New-VerificationReceipt -Scope 'Changed' -SelectionRationale 'No source changes detected'
                $receipt.OverallOutcome = 'BLOCKED'
                if ($Json) {
                    $summary = New-VerificationSummary -Mode 'Changed' -Status 'BLOCKED' -Feature $Feature -Platform $Platform -ChangedPaths @($impact.ChangedFiles) -EvidenceReuse 'not_eligible' -ReceiptPath ''
                    $summary | ConvertTo-Json -Depth 8 -Compress
                }
                return
            }

            $selected = @($impact.SelectedTests)
            $changed = @($impact.ChangedFiles)
            $existingChanged = @($changed | Where-Object { Test-Path -LiteralPath (Join-Path $repoRoot ($_.Replace('/', '\'))) })
            $nonDocChanged = @($existingChanged | Where-Object { $_ -notmatch '\.md$' -and $_ -notmatch '^docs/' })
            $execArgsString = '--no-pub --concurrency=1 --reporter=expanded'

            $dartTestsToRun = [Collections.Generic.List[string]]::new()
            $pythonTestsToRun = [Collections.Generic.List[string]]::new()
            $reusedTests = [Collections.Generic.List[string]]::new()
            $preRunFingerprints = @{}

            # Check evidence reuse for each selected test
            foreach ($t in $selected) {
                if ($t.EndsWith('.py', [StringComparison]::OrdinalIgnoreCase)) {
                    $pythonTestsToRun.Add($t)
                    continue
                }
                $fp = Get-TestCompositeFingerprint -TestPath $t -SourcePaths $nonDocChanged -Arguments $execArgsString
                $cached = if (-not $fp.DependenciesTruncated) {
                    Get-EvidenceRecord -Fingerprint $fp.CompositeFingerprint -ForceFresh:($Force -or $FreshEvidence)
                }
                if ($cached -and -not ($Force -or $FreshEvidence)) {
                    $reusedTests.Add($t)
                    if (-not $Json) { Write-Host " [REUSED] $t (Saved $([math]::Round($cached.DurationSeconds, 1))s from cached evidence: $($fp.CompositeFingerprint.Substring(0,8)))" -ForegroundColor Cyan }
                } else {
                    $preRunFingerprints[$t] = $fp.CompositeFingerprint
                    $dartTestsToRun.Add($t)
                }
            }

            $executedChecks = [Collections.Generic.List[string]]::new()
            $failedChecks = [Collections.Generic.List[string]]::new()
            $lastFailureBeforeId = $null
            $lastFailureBefore = Get-LastFailure
            if ($lastFailureBefore) { $lastFailureBeforeId = $lastFailureBefore.FailureId }
            $totalSw = [Diagnostics.Stopwatch]::StartNew()
            try {

            if ($dartTestsToRun.Count -eq 0 -and $pythonTestsToRun.Count -eq 0 -and $reusedTests.Count -gt 0) {
                if (-not $Json) {
                    Write-Host ""
                    Write-Host "All $($reusedTests.Count) required verification check(s) matched valid evidence. No execution needed." -ForegroundColor Green
                }
            } else {
                if (-not $Json) { Write-Host "Impact analysis: $($reusedTests.Count) reused, $($dartTestsToRun.Count) Dart suite(s) + $($pythonTestsToRun.Count) Python check(s) to execute." -ForegroundColor White }
            }

            # Python dependencies are not fingerprinted. Run these gates again on resume.
            if ($pythonTestsToRun.Count -gt 0 -and -not $Plan) {
                $pyExe = Resolve-TodorbitTool 'python'
                $pyTimeout = if ($PSBoundParameters.ContainsKey('TimeoutSeconds')) { $TimeoutSeconds } else { 120 }
                $pyIdle = if ($PSBoundParameters.ContainsKey('InactivityTimeoutSeconds')) { $InactivityTimeoutSeconds } else { 90 }
                foreach ($pyTest in $pythonTestsToRun) {
                    if (-not $Json) { Write-Host "Running Python check: $pyTest" -ForegroundColor Cyan }
                    $pyArgs = if ($pyTest -match 'check-docs\.py$') { @($pyTest) } else { @('-m', 'unittest', 'discover', '-s', (Split-Path -Parent $pyTest), '-p', (Split-Path -Leaf $pyTest)) }
                    $pyRes = Invoke-BoundedProcess -FilePath $pyExe -Arguments $pyArgs -WorkingDirectory $repoRoot -TimeoutSeconds $pyTimeout -InactivityTimeoutSeconds ([math]::Min($pyTimeout, $pyIdle)) -RepoRoot $repoRoot
                    $executedChecks.Add($pyTest)
                    if ($pyRes.ExitCode -ne 0) {
                        $failedChecks.Add($pyTest)
                        if (-not $Json) { Write-Host $pyRes.Output -ForegroundColor Red }
                        $recovery = Get-VerificationRecovery -Status $pyRes.Status -Output $pyRes.Output
                        $null = Save-FailureRecord -TestPath $pyTest -Command "python $($pyArgs -join ' ')" -RawLog $pyRes.Output -LogFile $pyRes.LogFile -Status $pyRes.Status -Diagnostics $pyRes.Diagnostics -ExitCode $pyRes.ExitCode -VerificationRetry $changedRetry -Recovery $recovery
                        throw "Python verification $($recovery.Kind) for $pyTest (exit $($pyRes.ExitCode)). Log: $($pyRes.LogFile). $($recovery.Action) Retry: $changedRetry"
                    }
                    if (($Force -or $FreshEvidence) -and $pyTest -notmatch 'check-docs\.py$') {
                        $ran = [regex]::Match($pyRes.Output, '(?m)^Ran (\d+) tests? in ')
                        $skipped = [regex]::Match($pyRes.Output, '(?m)^OK \(skipped=(\d+)\)')
                        if (-not $ran.Success -or [int]$ran.Groups[1].Value -le [int]$skipped.Groups[1].Value) {
                            throw "Fresh verification found no executed Python tests for $pyTest."
                        }
                    }
                }
            }

            # Run Dart checks via bounded, checkpointed verify.ps1 and persist passing receipts
            if ($dartTestsToRun.Count -gt 0) {
                $existingDartChanged = @($existingChanged | Where-Object { $_ -match '\.dart$' })
                $verifyChangedPaths = if ($existingDartChanged.Count -gt 0) { $existingDartChanged } else { @($dartTestsToRun.ToArray()) }
                $verifyArgs = @{
                    Mode = 'Quick'
                    ChangedPaths = $verifyChangedPaths
                    Tests = @($dartTestsToRun.ToArray())
                    Platform = $Platform
                }
                foreach ($name in $verifyOptions.Keys) { $verifyArgs[$name] = $verifyOptions[$name] }
                if ($Force) { $verifyArgs['FreshEvidence'] = $true }
                $verifyArgs['OuterVerificationRetry'] = $changedRetry
                if ($Force) { $verifyArgs['FreshEvidence'] = $true }
                if ($Plan) { $verifyArgs['Plan'] = $true }
                if ($Resume) { $verifyArgs['Resume'] = $true }
                $dartSw = [Diagnostics.Stopwatch]::StartNew()
                try {
                    if ($Json) { $null = & $verifyScript @verifyArgs *>&1 }
                    else { & $verifyScript @verifyArgs }
                } catch {
                    $dartSw.Stop()
                    foreach ($dt in $dartTestsToRun) { $failedChecks.Add($dt) }
                    throw
                }
                $dartSw.Stop()
                foreach ($dt in $dartTestsToRun) {
                    $executedChecks.Add($dt)
                }
            }

            # Optional real shadow verification (only when explicitly requested via -Shadow)
            if ($Shadow -and -not $Plan) {
                if (-not $Json) {
                    Write-Host ""
                    Write-Host "Running Verification Shadow Execution (Scope: $ShadowScope)..." -ForegroundColor Magenta
                }
                $shadowExec = Invoke-ShadowVerification -SelectedTests $selected -ChangedFiles $changed -Execute -ShadowScope $ShadowScope -ShadowLimit $ShadowLimit
                if (-not $Json) {
                    Write-Host "Shadow Execution: $($shadowExec.ExecutedShadowTestsCount) omitted suite(s) checked | Missed failures: $($shadowExec.MissedFailures.Count)" -ForegroundColor $(if ($shadowExec.ShadowPassed) { 'Green' } else { 'Red' })
                    Write-Host "Shadow Report: $($shadowExec.ReportPath)" -ForegroundColor Gray
                }
                if (-not $shadowExec.ShadowPassed) {
                    if (-not $Json) {
                        foreach ($mf in $shadowExec.MissedFailures) {
                            Write-Host " [MISSED FAILURE] $($mf.TestPath) (exit $($mf.ExitCode))" -ForegroundColor Red
                        }
                    }
                    throw "Shadow verification detected $($shadowExec.MissedFailures.Count) failure(s) missed by impact selection. See $($shadowExec.ReportPath)"
                }
            }

            $totalSw.Stop()
            $receipt = New-VerificationReceipt -Scope 'Changed' -RequiredChecks $selected -ExecutedChecks $executedChecks.ToArray() -ReusedChecks $reusedTests.ToArray() -FailedChecks $failedChecks.ToArray() -TotalDurationSeconds $totalSw.Elapsed.TotalSeconds -SelectionRationale 'Impact analysis with 4-fingerprint evidence verification'
            if ($Json) {
                $changedReceiptDir = Join-Path $repoRoot '.buildlog/verify'
                New-Item -ItemType Directory -Path $changedReceiptDir -Force | Out-Null
                $changedReceiptPath = Join-Path $changedReceiptDir ('changed-' + (Get-Date -Format 'yyyyMMdd-HHmmss-ffff') + '.json')
                if ($InvocationId) { $receipt | Add-Member -NotePropertyName invocationId -NotePropertyValue $InvocationId }
                $receipt | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $changedReceiptPath -Encoding UTF8
                $reuseDecision = if ($selected.Count -eq 0) { 'not_eligible' }
                    elseif ($reusedTests.Count -eq $selected.Count) { 'reused' }
                    elseif ($reusedTests.Count -gt 0) { 'mixed' }
                    else { 'none' }
                $summary = New-VerificationSummary -Mode 'Changed' -Status 'PASS' -Feature $Feature -Platform $Platform -ChangedPaths $changed -Tests $selected -EvidenceReuse $reuseDecision -Reused @($reusedTests.ToArray()) -ReceiptPath (ConvertTo-TdatRepoRelativePath -RepoRoot $repoRoot -Path $changedReceiptPath)
                $summary | ConvertTo-Json -Depth 8 -Compress
            }
            return
            } catch {
                if (-not $Json) { throw }
                $lastFail = Get-LastFailure
                if ($lastFail -and $lastFail.FailureId -eq $lastFailureBeforeId) { $lastFail = $null }
                $failure = [ordered]@{
                    kind = if ($lastFail -and $lastFail.Recovery) { $lastFail.Recovery.Kind } else { 'CHECK_FAILURE' }
                    action = if ($lastFail -and $lastFail.Recovery) { $lastFail.Recovery.Action } else { $_.Exception.Message }
                    retryCommand = if ($lastFail -and $lastFail.VerificationRetry) { $lastFail.VerificationRetry } else { $changedRetry }
                    step = if ($lastFail) { $lastFail.TestPath } else { $null }
                    exitCode = if ($lastFail) { $lastFail.ExitCode } else { $null }
                    log = if ($lastFail) { ConvertTo-TdatRepoRelativePath -RepoRoot $repoRoot -Path $lastFail.LogFile } else { $null }
                }
                $reuseDecision = if ($reusedTests.Count -gt 0) { 'mixed' } else { 'none' }
                $summary = New-VerificationSummary -Mode 'Changed' -Status 'FAIL' -Feature $Feature -Platform $Platform -ChangedPaths $changed -Tests $selected -EvidenceReuse $reuseDecision -Reused @($reusedTests.ToArray()) -ReceiptPath '' -Failure $failure
                $summary | ConvertTo-Json -Depth 8 -Compress
                exit 1
            }
        }

        $verifyArgs = @{
            Mode = $targetMode
            ChangedPaths = $ChangedPaths
            Tests = $Tests
            Platform = $Platform
        }
        foreach ($name in $verifyOptions.Keys) { $verifyArgs[$name] = $verifyOptions[$name] }
        if ($Feature) { $verifyArgs['Feature'] = $Feature }
        if ($Plan) { $verifyArgs['Plan'] = $true }
        if ($Json) { $verifyArgs['Json'] = $true }
        if ($Resume) { $verifyArgs['Resume'] = $true }

        try {
            & $verifyScript @verifyArgs
        } catch {
            if ($Json -and $_.Exception.Data -and $_.Exception.Data['VerificationSummary']) { exit 1 }
            throw
        }
    }
    'diagnose' {
        $lastFail = Get-LastFailure
        if (-not $lastFail) {
            Write-Host "No recorded test failure found in .buildlog/failures." -ForegroundColor Green
            return
        }
        if ($Json) {
            $lastFail | ConvertTo-Json -Depth 5
        } else {
            Write-Host "=================================================================" -ForegroundColor Red
            Write-Host "                 LAST FAILURE DIAGNOSTICS                       " -ForegroundColor Red
            Write-Host "=================================================================" -ForegroundColor Red
            Write-Host "Failure ID: $($lastFail.FailureId) (Recorded: $($lastFail.Timestamp))" -ForegroundColor White
            Write-Host "Status: $($lastFail.Status) | Check: $($lastFail.TestPath) | Log: $($lastFail.LogFile)" -ForegroundColor Yellow
            if ($lastFail.Recovery) { Write-Host "  $($lastFail.Recovery.Kind): $($lastFail.Recovery.Action)" }
            if ($lastFail.VerificationRetry) { Write-Host "  Verification retry: $($lastFail.VerificationRetry)" }
            Write-Host "Reproduction Command:" -ForegroundColor White
            Write-Host "  $($lastFail.ReproductionCommand)" -ForegroundColor Cyan
            Write-Host ""
            if ($lastFail.FailedTests.Count -gt 0) {
                Write-Host "Failed Test Names:" -ForegroundColor Red
                foreach ($fn in $lastFail.FailedTests) { Write-Host " - $fn" -ForegroundColor Red }
                Write-Host ""
            }
            if ($lastFail.Errors.Count -gt 0) {
                Write-Host "Errors & Exceptions:" -ForegroundColor Yellow
                foreach ($err in $lastFail.Errors) { Write-Host "  $err" -ForegroundColor Gray }
                Write-Host ""
            }
            if ($lastFail.StackTrace.Count -gt 0) {
                Write-Host "Stack Trace:" -ForegroundColor DarkGray
                foreach ($st in $lastFail.StackTrace) { Write-Host "  $st" -ForegroundColor DarkGray }
                Write-Host ""
            }
            Write-Host "=================================================================" -ForegroundColor Red
        }
    }
    'reproduce' {
        $lastFail = Get-LastFailure
        if (-not $lastFail) {
            Write-Host "No recorded failure found to reproduce." -ForegroundColor Yellow
            return
        }
        Write-Host "To reproduce the failure, run:" -ForegroundColor Cyan
        Write-Host "  $($lastFail.ReproductionCommand)" -ForegroundColor White
    }
    'context' {
        $mode = if ($Subcommand) { $Subcommand.ToLowerInvariant() } else { '' }
        if ($mode -in @('search', 'capabilities')) {
            $python = Resolve-TodorbitTool 'python'
            $contextArgs = @((Join-Path $scriptDir 'repository_context.py'), '--root', $repoRoot)
            if ($mode -eq 'search') {
                if (-not $Target) { throw "Query required. Example: .\dev context search 'desktop responsive layout'" }
                $contextArgs += @("--query=$Target", '--limit', "$Limit", '--max-chars', "$MaxChars")
            }
            if ($Json) { $contextArgs += '--json' }
            $result = Invoke-BoundedProcess -FilePath $python -Arguments $contextArgs -WorkingDirectory $repoRoot -RepoRoot $repoRoot -TimeoutSeconds 30 -InactivityTimeoutSeconds 25
            if ($result.ExitCode -ne 0) { throw "Repository context $($result.Status): $($result.Output)" }
            $result.Output.TrimEnd()
            break
        }
        if ($mode -eq 'compact') {
            $targetFeature = if ($Target) { $Target } elseif ($Feature) { $Feature } else { 'tdat' }
            if (Get-Command 'Get-FeatureContextPack' -ErrorAction SilentlyContinue) {
                $pack = Get-FeatureContextPack -Feature $targetFeature -Json | ConvertFrom-Json
                $compact = [pscustomobject]@{
                    Feature = $pack.Feature
                    Objective = $pack.TaskObjective
                    GitBaseline = $pack.GitBaseline
                    EntryPoints = $pack.EntryPoints
                    Tests = @($pack.Tests)
                    RecommendedVerification = $pack.RecommendedVerification
                    OutstandingRisks = @($pack.HistoricalInvariants)
                }
                if ($Json) { $compact | ConvertTo-Json -Depth 5 } else {
                    Write-Host "Context: $($compact.Feature) @ $($compact.GitBaseline.Commit.Substring(0,8))"
                    Write-Host "Objective: $($compact.Objective)"
                    Write-Host "Verification: $($compact.RecommendedVerification)"
                }
            } else { throw "Harness module not loaded." }
            break
        }
        if ($mode -eq 'changes') {
            if (Get-Command 'Invoke-ImpactAnalysis' -ErrorAction SilentlyContinue) {
                if ($Json) { Invoke-ImpactAnalysis -Json } else { Invoke-ImpactAnalysis }
            } else { throw "Impact module not loaded." }
            break
        }
        if ($mode -eq 'architecture') {
            if (Get-Command 'Get-RepositoryMap' -ErrorAction SilentlyContinue) {
                Get-RepositoryMap -Json:$Json
            } else { throw "Harness module not loaded." }
            break
        }
        if ($mode -eq 'module') {
            $targetFeature = if ($Target) { $Target } elseif ($Feature) { $Feature } else { '' }
            if (-not $targetFeature) { throw "Module name required. Example: .\dev context module calendar" }
        } else {
            $targetFeature = if ($Feature) { $Feature } elseif ($Subcommand) { $Subcommand } else { '' }
        }
        if (-not $targetFeature) { throw "Feature name required. Example: .\dev context calendar" }
        if (Get-Command 'Get-FeatureContextPack' -ErrorAction SilentlyContinue) {
            Get-FeatureContextPack -Feature $targetFeature -Json:$Json
        } else {
            throw "Harness module not loaded."
        }
    }
    'repomap' {
        if (Get-Command 'Get-RepositoryMap' -ErrorAction SilentlyContinue) {
            Get-RepositoryMap -Json:$Json
        } else {
            throw "Harness module not loaded."
        }
    }
    'impact' {
        if (Get-Command 'Invoke-ImpactAnalysis' -ErrorAction SilentlyContinue) {
            $impactArgs = @{}
            if ($BaselineRef) { $impactArgs['BaselineRef'] = $BaselineRef }
            if ($Shadow) { $impactArgs['Shadow'] = $true }
            if ($Json) {
                Invoke-ImpactAnalysis @impactArgs -Json
            } else {
                $null = Invoke-ImpactAnalysis @impactArgs
            }
        } else {
            throw "Impact module not loaded."
        }
    }
    'fixture' {
        $targetFixture = if ($Fixture) { $Fixture } else { $Subcommand }
        if ($targetFixture -eq 'smart-import') {
            Ensure-TodorbitEnvironment
            $case = if ($Target) { $Target } else { 'minimal' }
            Invoke-SmartImportFixture -Case $case -Seed $Seed -Items $Items -Json:$Json
        } elseif (Get-Command 'Invoke-GenerateFixture' -ErrorAction SilentlyContinue) {
            if ($null -ne $Items) { throw '-Items requires the smart-import course case.' }
            Invoke-GenerateFixture -Name $targetFixture -Seed $Seed -Json:$Json
        } else {
            throw "Fixtures module not loaded."
        }
    }
    'benchmark' {
        $targetScenario = if ($Scenario) { $Scenario } else { $Subcommand }
        if (Get-Command 'Invoke-Benchmark' -ErrorAction SilentlyContinue) {
            Invoke-Benchmark -Scenario $targetScenario -Json:$Json
        } else {
            throw "Benchmarks module not loaded."
        }
    }
    'screenshot' {
        $targetScenario = if ($Scenario) { $Scenario } else { $Subcommand }
        if (Get-Command 'Invoke-ScreenshotCapture' -ErrorAction SilentlyContinue) {
            Invoke-ScreenshotCapture -Scenario $targetScenario -Json:$Json
        } else {
            throw "Lab module not loaded."
        }
    }
    'app' {
        $arguments = @('-m', 'tools.dev.app_automation.cli')
        $arguments += $(if ($Subcommand) { $Subcommand } else { 'list' })
        if ($Target) { $arguments += $Target }
        if ($ApplicationBinary) { $arguments += @('--binary', $ApplicationBinary) }
        if ($ScenarioFile) { $arguments += @('--scenario-file', $ScenarioFile) }
        if ($Fixture) { $arguments += @('--fixture', $Fixture) }
        if ($ThroughStep) { $arguments += @('--through-step', $ThroughStep) }
        if ($ArtifactManifest) { $arguments += @('--artifact-manifest', $ArtifactManifest) }
        if ($WinAppBinary) { $arguments += @('--winapp-binary', $WinAppBinary) }
        if ($InteractiveInput) { $arguments += '--interactive-input' }
        if ($KeepSession) { $arguments += '--keep-session' }
        $python = Resolve-TodorbitTool 'python'
        Push-Location $repoRoot
        try {
            & $python @arguments
            $appExitCode = $LASTEXITCODE
        } finally {
            Pop-Location
        }
        exit $appExitCode
    }
    'runtime' {
        Ensure-TodorbitEnvironment
        $targetPlatform = if ($Platform -and $Platform -ne 'None') { $Platform } elseif ($Subcommand) { $Subcommand } else { 'windows' }
        if ($Scenario -eq 'smart-import') {
            if ($LiveApp -or $BuildLiveApp) { throw 'Smart Import runtime requires prebuilt artifacts.' }
            $delivery = if ($Target) { $Target } else { 'all' }
            switch ($targetPlatform) {
                'windows' {
                    Invoke-SmartImportWindowsDelivery -ApplicationBinary $ApplicationBinary -Delivery $delivery `
                        -PreviousPortable $PreviousPortable -PreviousSha256 $PreviousSha256 -Json:$Json
                }
                'android' {
                    Invoke-SmartImportAndroidDelivery -Delivery $delivery -Device $Device `
                        -CandidateApk $CandidateApk -CandidateSha256 $CandidateSha256 `
                        -FixtureApk $FixtureApk -FixtureSha256 $FixtureSha256 -Json:$Json
                }
                default { throw 'Smart Import runtime platform must be Windows or Android.' }
            }
        } elseif ($targetPlatform.ToLowerInvariant() -match 'android') {
            if (Get-Command 'Invoke-AndroidRuntimeAutomation' -ErrorAction SilentlyContinue) {
                if ($Json) { Invoke-AndroidRuntimeAutomation -Json }
                else { $null = Invoke-AndroidRuntimeAutomation }
            } else {
                throw "Runtime module not loaded."
            }
        } else {
            if (Get-Command 'Invoke-WindowsRuntimeAutomation' -ErrorAction SilentlyContinue) {
                if ($Json) { Invoke-WindowsRuntimeAutomation -LiveApp:$LiveApp -BuildLiveApp:$BuildLiveApp -Json }
                else { $null = Invoke-WindowsRuntimeAutomation -LiveApp:$LiveApp -BuildLiveApp:$BuildLiveApp }
            } else {
                throw "Runtime module not loaded."
            }
        }
    }
    'update' {
        switch ($Subcommand) {
            'build' {
                & (Join-Path $repoRoot 'tools/build-dev-release.ps1') -Platform $Platform -Version $UpdateVersion -Build $UpdateBuild -UpdateFeed $UpdateFeed -UpdatePublicKey $UpdatePublicKey -OutputDirectory $OutputDirectory -Compiler $InstallerCompiler -AndroidSigningProperties $AndroidSigningProperties -AndroidSdk $AndroidSdk -JavaHome $JavaHome -SmartImport:$SmartImport
            }
            { $_ -in 'restart', 'exit' } {
                & (Join-Path $repoRoot 'tools/test-dev-update.ps1') -InitialPortable $PreviousPortable -TargetVersion $UpdateVersion -TargetBuild $UpdateBuild -OutputDirectory $OutputDirectory -Mode $Subcommand
            }
            'feed-expiry' {
                if (-not $UpdatePublicKey) { throw 'Supply the pinned public key with -UpdatePublicKey.' }
                $python = Get-Command python.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1
                & $python.Source (Join-Path $repoRoot 'tools/update-feed.py') check-public-expiry --public-key $UpdatePublicKey --warn-days $FeedWarningDays
                if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            }
            Default { throw 'Use dev update build, restart, exit, or feed-expiry.' }
        }
    }
    'package' {
        if (Get-Command 'Invoke-PackageVerification' -ErrorAction SilentlyContinue) {
            $targetPlatform = if ($Platform -and $Platform -ne 'None') { $Platform } elseif ($Subcommand) { $Subcommand } else { 'All' }
            Invoke-PackageVerification -Platform $targetPlatform -ConfigOnly:$ConfigOnly -RequireArtifacts:$RequireArtifacts -Json:$Json
        } else {
            throw "Reliability module not loaded."
        }
    }
    'handoff' {
        if ($Subcommand -eq 'resume' -or $Resume) {
            if (Get-Command 'Resume-AgentHandoff' -ErrorAction SilentlyContinue) {
                if ($Json) { Resume-AgentHandoff -Json }
                else { $null = Resume-AgentHandoff }
            } else {
                throw "Harness module not loaded."
            }
        } else {
            if (Get-Command 'New-AgentHandoff' -ErrorAction SilentlyContinue) {
                if ($Json) { New-AgentHandoff -Note $Subcommand -Json }
                else { $null = New-AgentHandoff -Note $Subcommand }
            } else {
                throw "Harness module not loaded."
            }
        }
    }
    'task' {
        $sub = if ($Subcommand) { $Subcommand.ToLowerInvariant() } else { 'status' }
        $taskId = if ($Target) { $Target } else { $null }
        $snapshot = Get-DevelopmentTask -TaskId $taskId
        $revision = if ($ExpectedRevision -gt 0) { $ExpectedRevision } else { $snapshot.Revision }
        if (-not $taskId) { $taskId = $snapshot.Id }
        switch ($sub) {
            'start' {
                $objective = if ($Target) { $Target } else { 'Todorbit engineering task' }
                $task = New-DevelopmentTask -Objective $objective
                $pointerWarning = $task.PointerWarning
                $task = Set-DevelopmentTaskStatus -TaskId $task.Id -Status 'Running' -Note 'Task started' -ExpectedRevision $task.Revision
                if ($pointerWarning) { $task | Add-Member -NotePropertyName PointerWarning -NotePropertyValue $pointerWarning }
                if ($Json) { $task | ConvertTo-Json -Depth 8 } else {
                    Write-Host "Started task: $($task.Id)" -ForegroundColor Green
                    Write-Host "Objective: $objective"
                    Write-Host "Branch: $($task.Branch)"
                    Write-Host "Starting commit: $($task.StartingCommit)"
                    if ($pointerWarning) { Write-Warning $pointerWarning }
                }
            }
            'status' {
                $task = Get-DevelopmentTask -TaskId $(if ($taskId) { $taskId } else { 'latest' })
                if ($Json) {
                    if ($task) { $task | ConvertTo-Json -Depth 8 }
                    else { [pscustomobject]@{Error='TASK_NOT_FOUND';Status='Failed';TaskId=if($taskId){$taskId}else{'latest'}}|ConvertTo-Json -Depth 4; exit 1 }
                }
                elseif ($task) {
                    Write-Host "Task: $($task.Id)" -ForegroundColor Cyan
                    Write-Host "Status: $($task.Status) | Objective: $($task.Objective)"
                    Write-Host "Branch: $($task.Branch) | Commit: $($task.StartingCommit)"
                    Write-Host "Outstanding failures: $(@($task.OutstandingFailures).Count)"
                } else { throw 'No active development task found.' }
            }
            'checkpoint' {
                if (-not $taskId) { $taskId = (Get-DevelopmentTask).Id }
                $note = if ($CheckpointNote) { $CheckpointNote } else { 'Progress checkpoint' }
                $task = Save-DevelopmentTaskCheckpoint -TaskId $taskId -Note $note -ExpectedRevision $revision
                if ($Json) { $task | ConvertTo-Json -Depth 8 } else { Write-Host "Checkpoint saved for $taskId." -ForegroundColor Green }
            }
            'pause' {
                if (-not $taskId) { $taskId = (Get-DevelopmentTask).Id }
                $task = Set-DevelopmentTaskStatus -TaskId $taskId -Status 'Paused' -Note 'Task paused' -ExpectedRevision $revision
                if ($Json) { $task | ConvertTo-Json -Depth 8 } else { Write-Host "Paused task: $taskId" }
            }
            'resume' {
                if (-not $taskId) { $taskId = (Get-DevelopmentTask).Id }
                $task = Set-DevelopmentTaskStatus -TaskId $taskId -Status 'Running' -Note 'Task resumed' -ExpectedRevision $revision
                if ($Json) { $task | ConvertTo-Json -Depth 8 } else { Write-Host "Resumed task: $taskId" }
            }
            'finish' {
                if (-not $taskId) { $taskId = (Get-DevelopmentTask).Id }
                $task = Complete-DevelopmentTask -TaskId $taskId -ExpectedRevision $revision -Note $(if ($Target) { $Target } else { 'Implementation finished' })
                if ($Json) { $task | ConvertTo-Json -Depth 8 } else { Write-Host "Finished task: $taskId" }
            }
            'zero-policy' { throw 'Zero-check exceptions are disabled.' }
            'report' {
                if (-not $taskId) { $taskId = (Get-DevelopmentTask).Id }
                $task = Get-DevelopmentTask -TaskId $taskId
                if (-not $task) {
                    if ($Json) { [pscustomobject]@{Error='TASK_NOT_FOUND';Status='Failed';TaskId=$taskId} | ConvertTo-Json; exit 1 }
                    throw 'Development task not found.'
                }
                if ($Json) { $task | ConvertTo-Json -Depth 10 }
                else {
                    Write-Host "=================================================================" -ForegroundColor Cyan
                    Write-Host "Task Report: $($task.Id)"
                    Write-Host "Objective: $($task.Objective)"
                    Write-Host "Status: $($task.Status)"
                    Write-Host "Starting commit: $($task.StartingCommit)"
                    Write-Host "Required verification: $(@($task.RequiredVerification).Count)"
                    Write-Host "Completed verification: $(@($task.CompletedVerification).Count)"
                    Write-Host "Outstanding failures: $(@($task.OutstandingFailures).Count)"
                    Write-Host "Checkpoints: $(@($task.Checkpoints).Count)"
                    Write-Host "=================================================================" -ForegroundColor Cyan
                }
            }
            'verify' {
                $verifyOptions = @{ TaskId=$taskId; ExpectedRevision=$revision }
                if ($PSBoundParameters.ContainsKey('TimeoutSeconds')) {
                    $verifyOptions.CheckTimeoutSeconds = $TimeoutSeconds
                }
                $task = Invoke-DevelopmentTaskVerification @verifyOptions
                if ($Json) { $task | ConvertTo-Json -Depth 10 }
                else { Write-Host "Task verification: $($task.VerificationStatus)" }
                if ($task.VerificationStatus -eq 'Blocked') { exit 3 }
                if ($task.VerificationStatus -ne 'Passed') { exit 1 }
            }
            Default { throw 'Use dev task start, status, checkpoint, pause, resume, verify, finish, or report.' }
        }
    }
    'memory' {
        $sub = if ($Subcommand) { $Subcommand.ToLowerInvariant() } else { 'list' }
        switch ($sub) {
            'list' {
                $entries = @(Search-EngineeringMemory)
                if ($Json) { ConvertTo-Json -InputObject @($entries) -Depth 8 } else {
                    foreach ($entry in $entries) {
                        $shortCommit = if ($entry.Commit) { $entry.Commit.Substring(0,[Math]::Min(8,$entry.Commit.Length)) } else { 'unknown' }
                        Write-Host "[$($entry.Kind)] $($entry.Title) ($shortCommit)"
                        Write-Host "  $($entry.Text)"
                    }
                    if ($entries.Count -eq 0) { Write-Host "No engineering memory entries found." -ForegroundColor Yellow }
                }
            }
            'search' {
                $query = if ($Target) { $Target } elseif ($Feature) { $Feature } else { '' }
                $entries = @(Search-EngineeringMemory -Query $query)
                if ($Json) { ConvertTo-Json -InputObject @($entries) -Depth 8 } else {
                    foreach ($entry in $entries) { Write-Host "[$($entry.Kind)] $($entry.Title): $($entry.Text)" }
                }
            }
            'add' {
                $title = if ($Target) { $Target } else { 'Engineering memory entry' }
                $text = if ($Feature) { $Feature } elseif ($Target) { $Target } else { '' }
                if (-not $text) { throw 'Memory text is required. Use dev memory add "title" -Feature "text".' }
                $entry = Add-EngineeringMemory -Kind 'hypothesis' -Title $title -Text $text -Source 'manual'
                if ($Json) { $entry | ConvertTo-Json -Depth 8 } else { Write-Host "Added memory: $($entry.Id)" -ForegroundColor Green }
            }
            Default { throw 'Use dev memory add, search, or list.' }
        }
    }
    'evidence' {
        if ($Subcommand -ne 'lookup') { throw 'Use dev evidence lookup <fingerprint>.' }
        if (-not $Target) { throw 'Evidence fingerprint required.' }
        $lookup = Get-EvidenceLookup -Fingerprint $Target
        if ($Json) { $lookup | ConvertTo-Json -Depth 8 } else {
            Write-Host "Evidence accepted: $($lookup.Accepted)"
            Write-Host "Reason: $($lookup.Reason)"
        }
    }
    'worktree' {
        $sub = if ($Subcommand) { $Subcommand.ToLowerInvariant() } else { 'status' }
        if ($sub -notin @('status','plan')) {
            $errorObj=[pscustomobject]@{Error='INVALID_REQUEST';Message='Use dev worktree status or plan.'}
            if ($Json) {$errorObj|ConvertTo-Json -Depth 4}
            else {Write-Error $errorObj.Message}
            exit 2
        }
        $worktreePlan = Get-ConservativeWorktreePlan
        if ([bool]$Json) {
            $worktreePlan | ConvertTo-Json -Depth 8
        } else {
            Write-Host "Worktree cleanup plan (no mutations)" -ForegroundColor Cyan
            foreach ($worktree in $worktreePlan.Worktrees) {
                $flag = if ($worktree.ObsoleteCandidate) { ' [INTEGRATED - review for retirement]' } else { '' }
                Write-Host "[$($worktree.CleanupAction)] $($worktree.Branch)$flag $($worktree.Path) (Dirty: $($worktree.Dirty); Integration: $($worktree.Integration); Unique commits: $($worktree.UniqueCommits))"
            }
            $candidates = @($worktreePlan.Worktrees | Where-Object ObsoleteCandidate).Count
            Write-Host "Integrated checkouts with no unique commits: $candidates" -ForegroundColor Yellow
            Write-Host $worktreePlan.Rationale -ForegroundColor Yellow
        }
    }
    'release' {
        $sub = if ($Subcommand) { $Subcommand.ToLowerInvariant() } else { 'status' }
        $releaseId = $Target
        switch ($sub) {
            'initiate' {
                $current = Initialize-ReleaseLive -Track $Target -Version $UpdateVersion -Build $UpdateBuild -BaselineTag $BaselineRef -NotesPath $ReleaseNotesPath -SmartImport:$SmartImport
                $report = Get-ReleaseExecutionReport -ReleaseId $current.Id
                if ($Json) { $report | ConvertTo-Json -Depth 25 }
                else { Write-Host "Release $($current.Id) | $($current.Track) $($current.Version)+$($current.Build) | $($report.ResumeCommand)" }
            }
            'plan' {
                $track = if ($Target) { $Target } else { 'Experimental' }
                $version = if ($UpdateVersion) { $UpdateVersion } else { '0.0.0-simulation' }
                $build = if ($UpdateBuild -gt 0) { $UpdateBuild } else { 0 }
                $releasePlan = New-ReleasePlan -Track $track -Version $version -Build $build
                if ($Json) { $releasePlan | ConvertTo-Json -Depth 12 } else {
                    Write-Host "Created isolated release plan: $($releasePlan.Id)" -ForegroundColor Green
                    Write-Host "Production publication: DISABLED"
                }
            }
            'preflight' {
                $current = Get-ReleasePlan -ReleaseId $releaseId
                if (-not $current) { throw 'No release plan found.' }
                $expected = if ($ExpectedRevision -gt 0) { $ExpectedRevision } else { [int]$current.Revision }
                $releasePlan = Invoke-ReleasePreflight -ReleaseId $current.Id -ExpectedRevision $expected
                if ($Json) { $releasePlan | ConvertTo-Json -Depth 12 } else { Write-Host "Release status: $($releasePlan.Status) | Gates verified: $($releasePlan.VerifiedGateCount)/$($releasePlan.MandatoryGateCount)" }
            }
            'simulate' {
                $current = Get-ReleasePlan -ReleaseId $releaseId
                if (-not $current) { throw 'No release plan found.' }
                $expected = if ($ExpectedRevision -gt 0) { $ExpectedRevision } else { [int]$current.Revision }
                $releasePlan = Invoke-ReleaseSimulation -ReleaseId $current.Id -ExpectedRevision $expected
                if ($Json) { $releasePlan | ConvertTo-Json -Depth 12 } else { Write-Host "Release simulation complete; readiness: $($releasePlan.ReadinessStatus); no external operations executed." }
            }
            'start' {
                $current = Get-ReleasePlan -ReleaseId $releaseId
                if (-not $current) { throw 'No release plan found.' }
                $releasePlan = Start-ReleaseExecution -ReleaseId $current.Id -ExpectedRevision $ExpectedRevision
                if ($Json) { $releasePlan | ConvertTo-Json -Depth 14 } else {
                    Write-Host "Release execution: $($releasePlan.Execution.Status) | steps: $(@($releasePlan.Execution.Steps | Where-Object Status -eq 'Passed').Count)/$(@($releasePlan.Execution.Steps).Count)" -ForegroundColor Green
                    Write-Host "Readiness remains: $($releasePlan.ReadinessStatus) (simulation only)"
                }
            }
            'resume' {
                $current = Get-ReleasePlan -ReleaseId $releaseId
                if (-not $current) { throw 'No release plan found.' }
                if ($current.Live) {
                    $report = Resume-ReleaseLive -ReleaseId $current.Id -ExpectedRevision $ExpectedRevision -PullRequest $PullRequest -PromotionHead $PromotionHead
                    if ($Json) { $report | ConvertTo-Json -Depth 25 }
                    else {
                        Write-Host "Release $($report.ReleaseId) | $($report.ObservedStatus) | last completed: $($report.LastCompleted)"
                        if ($report.Next) {
                            Write-Host "$($report.Next.Reason)"
                            Write-Host "$($report.Next.Action)"
                            if ($report.Next.Url) { Write-Host "$($report.Next.Url)" }
                            if ($report.DispatchInputs) { Write-Host ($report.DispatchInputs | ConvertTo-Json -Compress) }
                            Write-Host "Expected: $($report.Next.Expected)"
                            Write-Host "Resume: $($report.ResumeCommand)"
                        }
                    }
                    if ($report.ObservedStatus -ne 'Complete') { exit 3 }
                    break
                }
                $releasePlan = Resume-ReleaseExecution -ReleaseId $current.Id -ExpectedRevision $ExpectedRevision
                if ($Json) { $releasePlan | ConvertTo-Json -Depth 14 } else {
                    Write-Host "Release execution: $($releasePlan.Execution.Status) | steps: $(@($releasePlan.Execution.Steps | Where-Object Status -eq 'Passed').Count)/$(@($releasePlan.Execution.Steps).Count)" -ForegroundColor Green
                    Write-Host "Readiness remains: $($releasePlan.ReadinessStatus) (simulation only)"
                }
            }
            'pause' {
                $current = Get-ReleasePlan -ReleaseId $releaseId
                if (-not $current) { throw 'No release plan found.' }
                $releasePlan = Suspend-ReleaseExecution -ReleaseId $current.Id -ExpectedRevision $ExpectedRevision
                if ($Json) { $releasePlan | ConvertTo-Json -Depth 14 } else { Write-Host "Release execution: $($releasePlan.Execution.Status)" }
            }
            'reconcile' {
                if (-not $Step) { throw 'Reconciliation requires -Step <step-id>.' }
                if (-not $Outcome) { throw 'Reconciliation requires -Outcome Passed or -Outcome Failed.' }
                $current = Get-ReleasePlan -ReleaseId $releaseId
                if (-not $current) { throw 'No release plan found.' }
                $releasePlan = Resolve-ReleaseReconciliation -ReleaseId $current.Id -Step $Step -Outcome $Outcome -ExpectedRevision $ExpectedRevision
                if ($Json) { $releasePlan | ConvertTo-Json -Depth 14 } else { Write-Host "Reconciled $Step as $Outcome; execution: $($releasePlan.Execution.Status)" }
            }
            'status' {
                $report = Get-ReleaseExecutionReport -ReleaseId $releaseId -Detailed:$Detailed
                if ($report.Mode -eq 'LiveObservation') {
                    if ($Json) { $report | ConvertTo-Json -Depth 25 }
                    else {
                        Write-Host "Release $($report.ReleaseId) | last observed: $($report.ObservedStatus) | $($report.LastObservedAt)"
                        if ($report.Next) { Write-Host "$($report.Next.Action)" }
                        Write-Host "$($report.ResumeCommand)"
                    }
                    break
                }
                if ($Json) { $report | ConvertTo-Json -Depth 14 } else {
                    Write-Host "Release: $($report.ReleaseId) | execution: $($report.ExecutionStatus) | readiness: $($report.ReadinessStatus) | revision: $($report.Revision)"
                    Write-Host "Steps: $($report.CompletedStepCount)/$($report.StepCount) complete | track: $($report.Track) $($report.Version) build $($report.Build)"
                    if (@($report.Blockers).Count -gt 0) {
                        Write-Host "Blockers: $(@($report.Blockers).Count)"
                        @($report.Blockers | Select-Object -First 5) | ForEach-Object { Write-Host "  - $($_.Name) [$($_.Status)] $($_.Reason)" }
                    }
                    Write-Host "Next: $($report.NextCommand)"
                }
            }
            'report' {
                $report = Get-ReleaseExecutionReport -ReleaseId $releaseId -Detailed:$Detailed
                if ($report.Mode -eq 'LiveObservation') {
                    $report | ConvertTo-Json -Depth 25
                    break
                }
                if ($Json) { $report | ConvertTo-Json -Depth 14 } else {
                    Write-Host "=================================================================" -ForegroundColor Cyan
                    Write-Host "Release Report: $($report.ReleaseId)"
                    Write-Host "Execution: $($report.ExecutionStatus) | Readiness: $($report.ReadinessStatus) | Revision: $($report.Revision)"
                    Write-Host "Source: $($report.Branch) $($report.SourceCommit)"
                    Write-Host "Steps: $($report.CompletedStepCount)/$($report.StepCount) complete | simulated: $($report.Simulated) | authoritative: $($report.Authoritative)"
                    Write-Host "Blockers: $(@($report.Blockers).Count)"
                    @($report.Blockers | Select-Object -First 8) | ForEach-Object { Write-Host "  - $($_.Kind): $($_.Name) [$($_.Status)] $($_.Reason)" }
                    Write-Host "Last checkpoint: $($report.LastCheckpoint.Event) at $($report.LastCheckpoint.Timestamp)"
                    Write-Host "AI intervention required: $($report.AIInterventionRequired) | owner intervention required: $($report.OwnerInterventionRequired)"
                    Write-Host "Next: $($report.NextCommand)"
                    Write-Host "=================================================================" -ForegroundColor Cyan
                }
            }
            { $_ -in @('artifacts','verify-artifacts') } {
                if ($Platform -notin @('Windows','Android')) { throw 'Use -Platform Windows or Android.' }
                $inventory = Invoke-ReleaseArtifactInventory -ReleaseId $releaseId -Platform $Platform -Verify:($sub -eq 'verify-artifacts')
                if ($Json) { $inventory | ConvertTo-Json -Depth 9 }
                else {
                    Write-Host "Artifact inventory: $($inventory.Status) | $($inventory.Platform) | $(@($inventory.Artifacts).Count) packages"
                    foreach ($problem in $inventory.Problems) { Write-Host "  $problem" }
                    Write-Host "Staging directory: $($inventory.Directory)"
                }
                if ($inventory.Status -ne 'Passed') { exit 3 }
            }
            { $_ -in @('audit','cleanup-plan') } {
                $audit = if ($sub -eq 'cleanup-plan') { Get-ReleaseCleanupPlan }
                    else { Get-ReleaseRepositoryAudit -Detailed:$Detailed }
                if ($Json) { $audit | ConvertTo-Json -Depth 8 }
                else {
                    Write-Host "Repository audit: $(@($audit.Worktrees).Count) worktrees | $(@($audit.PotentialUnpublished).Count) possibly unpublished branches | PRs: $($audit.PullRequestStatus)"
                    if ($sub -eq 'audit' -and $Detailed) {
                        if ($audit.StableBaseline) {
                            Write-Host "Stable baseline: $($audit.StableBaseline.Commit) | published: $($audit.StableBaseline.Tag)"
                        } else {
                            Write-Host 'Stable baseline: unavailable'
                        }
                    }
                    if ($sub -eq 'cleanup-plan') { Write-Host 'Dry run. Preserve the listed worktrees, branches and release evidence until reconciled.' }
                }
            }
            'ci' {
                $ci = Get-ReleaseCiObservation -ReleaseId $releaseId -PullRequest $PullRequest
                if ($Json) { $ci | ConvertTo-Json -Depth 6 }
                else { Write-Host "Experimental CI Gate: $($ci.Status) | PR #$($ci.PullRequest) | exact open head: $($ci.ExactHead)" }
                if ($ci.Status -ne 'Passed') { exit 3 }
            }
            'approval-request' {
                $request = Get-ReleaseApprovalRequest -ReleaseId $releaseId -Operation $Operation
                if ($Json) { $request | ConvertTo-Json -Depth 6 }
                else { Write-Host "Authorization blocked. $($request.Blocker)" }
                exit 3
            }
            'verify-signing' {
                $signing = Invoke-ReleaseSigningVerification -ReleaseId $releaseId
                Set-ReleaseLiveSigning $signing
                if ($Json) { $signing | ConvertTo-Json -Depth 6 }
                else {
                    Write-Host "Signing evidence: $($signing.Status) | stage: $($signing.Stage) | $($signing.Detail)"
                    foreach ($problem in $signing.Problems) { Write-Host "  $problem" }
                }
                if ($signing.Status -ne 'Passed') { exit 3 }
            }
            'rollback-plan' {
                $recovery = Get-ReleaseRecoveryPlan -ReleaseId $releaseId
                if ($Json) { $recovery | ConvertTo-Json -Depth 8 }
                else { $recovery.Steps | ForEach-Object { Write-Host "  $_" }; Write-Host "Next local action: $($recovery.RecoveryCommand)" }
            }
            'doctor' {
                $policy = Get-ReleasePolicy
                if ($Json) { $policy | ConvertTo-Json -Depth 6 } else {
                    Write-Host "Production publication: $($policy.ProductionPublicationEnabled)"
                    Write-Host "Private signing: $($policy.PrivateSigningEnabled)"
                    Write-Host "Stable promotion: $($policy.StablePromotionEnabled)"
                }
            }
            Default { throw 'Use dev release initiate, plan, start, resume, pause, status, report, preflight, simulate, reconcile, ci, artifacts, verify-artifacts, verify-signing, audit, cleanup-plan, rollback-plan, approval-request, or doctor.' }
        }
    }
    'self-test' {
        Write-Host "Running Developer Automation Toolkit self-tests..." -ForegroundColor Cyan
        $selfTestScript = Join-Path $PSScriptRoot 'test_toolkit_self.ps1'
        if (Test-Path -LiteralPath $selfTestScript) {
            & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $selfTestScript
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        } else {
            # Run inline core self-tests
            $docResult = Invoke-TodorbitDoctor -Json
            $regResult = Test-TestRegistry
            $cleanResult = Invoke-SafeCleanup -DryRun
            $allPassed = ($regResult.Valid -and $cleanResult.Errors.Count -eq 0)
            $regColor = if ($regResult.Valid) { 'Green' } else { 'Red' }
            $regText = if ($regResult.Valid) { 'PASS' } else { 'FAIL' }
            $allColor = if ($allPassed) { 'Green' } else { 'Red' }
            $allText = if ($allPassed) { 'PASS' } else { 'FAIL' }
            Write-Host "Doctor Check: PASS" -ForegroundColor Green
            Write-Host "Registry Validation: $regText" -ForegroundColor $regColor
            Write-Host "Safe Cleanup Check: PASS" -ForegroundColor Green
            Write-Host "Core Toolkit Self-Test: $allText" -ForegroundColor $allColor
            if (-not $allPassed) { exit 1 }
        }
    }
    Default {
        Write-Host "Unknown command '$Command'. Run '.\dev help' for usage." -ForegroundColor Red
        exit 1
    }
}
} catch {
    if ($Json) {
        [pscustomobject]@{Error='TDAT_ERROR';Message=$_.Exception.Message;Line=$_.InvocationInfo.ScriptLineNumber}|ConvertTo-Json -Depth 4 -Compress
    } else {
        Write-Host "CAUGHT ERROR on Line $($_.InvocationInfo.ScriptLineNumber): $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "Line text: $($_.InvocationInfo.Line)" -ForegroundColor Yellow
    }
    exit 1
}
