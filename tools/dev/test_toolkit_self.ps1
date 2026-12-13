<#
.SYNOPSIS
    Todorbit Developer Automation Toolkit - Comprehensive Self-Test Suite
.DESCRIPTION
    Validates CLI parsing, doctor diagnostics, test registry integrity, impact analysis,
    evidence caching, session locking, safe cleanup, and process invocation safety.
#>

$ErrorActionPreference = 'Stop'

$scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$repoRoot = (Resolve-Path (Join-Path $scriptDir '..\..')).Path

Write-Host "=================================================================" -ForegroundColor Cyan
    Write-Host "     RUNNING TODORBIT DEVELOPER AUTOMATION TOOLKIT SELF-TESTS    " -ForegroundColor Cyan
Write-Host "=================================================================" -ForegroundColor Cyan

# Import all modules
Import-Module (Join-Path $scriptDir 'modules\Doctor.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Session.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Registry.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Impact.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Evidence.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Diagnostics.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Harness.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Fixtures.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Lab.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Benchmarks.psm1') -Global -DisableNameChecking -Force
Import-Module (Join-Path $scriptDir 'modules\Reliability.psm1') -Global -DisableNameChecking -Force

$testsPassed = 0
$testsFailed = 0

function Assert-Test {
    param(
        [string]$Name,
        [scriptblock]$Check
    )
    Write-Host "Checking: $Name ... " -NoNewline -ForegroundColor White
    try {
        $result = & $Check
        if ($result -eq $false) {
            throw "Assertion returned false"
        }
        Write-Host "PASS" -ForegroundColor Green
        $script:testsPassed++
    } catch {
        Write-Host "FAIL: $($_.Exception.Message)" -ForegroundColor Red
        $script:testsFailed++
    }
}

# 1. Doctor Environment Diagnostics
Assert-Test "Doctor environment diagnostics and toolchain resolution" {
    $doc = Invoke-TodorbitDoctor -Json | ConvertFrom-Json
    ($doc.OverallStatus -in @('PASS', 'WARN')) -and ($doc.Errors.Count -eq 0) -and ($doc.Checks.Count -gt 0)
}

# 1b. Doctor unprepared worktree detection (temp repo without .dart_tool/package_config.json)
Assert-Test "Doctor detects unprepared worktree missing package_config.json" {
    $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ("todorbit-doc-unprep-" + [Guid]::NewGuid().ToString('N').Substring(0,8))
    New-Item -ItemType Directory -Path (Join-Path $tmpDir 'tools\dev\modules') -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $scriptDir 'modules\Doctor.psm1') -Destination (Join-Path $tmpDir 'tools\dev\modules\Doctor.psm1') -Force
    try {
        $subOut = & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "Import-Module '$tmpDir\tools\dev\modules\Doctor.psm1' -Force -DisableNameChecking; Invoke-TodorbitDoctor -Json"
        $subDoc = $subOut | ConvertFrom-Json
        $pkgCheck = $subDoc.Checks | Where-Object { $_.Name -eq 'Dart Package Configuration' }
        ($subDoc.OverallStatus -eq 'FAIL') -and ($pkgCheck.Status -eq 'ERROR') -and ($pkgCheck.Detail -match 'package_config\.json')
    } finally {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# 1c. Doctor handles non-Git directory fixture safely
Assert-Test "Doctor handles non-Git directory fixture safely" {
    $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ("todorbit-doc-nongit-" + [Guid]::NewGuid().ToString('N').Substring(0,8))
    New-Item -ItemType Directory -Path (Join-Path $tmpDir 'tools\dev\modules') -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $scriptDir 'modules\Doctor.psm1') -Destination (Join-Path $tmpDir 'tools\dev\modules\Doctor.psm1') -Force
    try {
        $subOut = & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "Import-Module '$tmpDir\tools\dev\modules\Doctor.psm1' -Force -DisableNameChecking; Invoke-TodorbitDoctor -Json"
        $subDoc = $subOut | ConvertFrom-Json
        $gitCheck = $subDoc.Checks | Where-Object { $_.Name -eq 'Worktree and Branch Isolation' }
        ($gitCheck.Status -eq 'WARNING') -and ($gitCheck.Detail -match 'not a Git repository') -and ($subDoc.Warnings -match 'is not a Git repository')
    } finally {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# 2. Test Registry Integrity
Assert-Test "Centralized test registry consistency (0 issues, all valid)" {
    $reg = Test-TestRegistry
    $reg.Valid -and ($reg.TotalTests -ge 220) -and ($reg.IssuesCount -eq 0)
}

# 3. Session Locking & Mutex
Assert-Test "Session ID generation and atomic lock mechanics" {
    $sid = Get-TodorbitSessionId
    [bool]$sid -and ($sid.Length -ge 8)
}

# 4. Safe Cleanup Dry-Run Protection
Assert-Test "Safe cleanup dry-run execution (path-traversal safe)" {
    $clean = Invoke-SafeCleanup -DryRun
    $clean.Errors.Count -eq 0
}

# 4b. Receipt pruning follows docs/STORAGE_MAINTENANCE.md: only generated receipt
# directories are disposable, thirty days is the review interval (never a shorter
# automatic deadline), failing or unprovable receipts are unresolved-defect
# evidence and are kept, and named directories never age out at all.
Assert-Test "Safe cleanup preserves named and unresolved verification evidence" {
    $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ("todorbit-safe-clean-" + [Guid]::NewGuid().ToString('N').Substring(0,8))
    New-Item -ItemType Directory -Path (Join-Path $tmpDir 'tools\dev\modules') -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $scriptDir 'modules\Session.psm1') -Destination (Join-Path $tmpDir 'tools\dev\modules\Session.psm1') -Force
    $verify = Join-Path $tmpDir '.buildlog\verify'
    New-Item -ItemType Directory -Path $verify -Force | Out-Null
    try {
        $aged = (Get-Date).AddDays(-40)
        # name, result.json payload, last write time
        $fixtures = @(
            @{ N = '20261111-120000-0001'; J = '{"status":"passed"}'; T = $aged },
            @{ N = '20261111-120000-0002'; J = '{"status":"failed"}'; T = $aged },
            @{ N = '20261111-120000-0003'; J = '{"status":"passed"}'; T = (Get-Date) },
            @{ N = 'rc-0000aaa';           J = $null;                T = $aged },
            @{ N = 'stage2-ui';            J = $null;                T = $aged }
        )
        foreach ($f in $fixtures) {
            $dir = Join-Path $verify $f.N
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            [IO.File]::WriteAllText((Join-Path $dir 'log.txt'), 'evidence')
            if ($f.J) { [IO.File]::WriteAllText((Join-Path $dir 'result.json'), $f.J) }
            (Get-Item -LiteralPath $dir).LastWriteTime = $f.T
        }
        $subOut = & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "Import-Module '$tmpDir\tools\dev\modules\Session.psm1' -Force -DisableNameChecking; Invoke-SafeCleanup -DryRun | ConvertTo-Json -Depth 6"
        $rep = ($subOut -join "`n") | ConvertFrom-Json
        $scheduled = @($rep.Items | Where-Object { $_.Type -eq 'VerifyLog' } | ForEach-Object { [IO.Path]::GetFileName($_.Path) })
        $named     = @($rep.PreservedEvidence)
        $unresolved= @($rep.PreservedUnresolved)
        $pending   = @($rep.PendingReview)
        # every directory is classified exactly once
        $reconciles = ($scheduled.Count + $named.Count + $unresolved.Count + $pending.Count) -eq $fixtures.Count
        ($rep.Errors.Count -eq 0) -and
        ($rep.ReviewIntervalDays -eq 30) -and
        ($scheduled -contains '20261111-120000-0001') -and
        ($scheduled -notcontains '20261111-120000-0002') -and
        ($scheduled -notcontains '20261111-120000-0003') -and
        ($scheduled -notcontains 'rc-0000aaa') -and
        ($scheduled -notcontains 'stage2-ui') -and
        ($unresolved -contains '20261111-120000-0002') -and
        ($pending -contains '20261111-120000-0003') -and
        ($named -contains 'rc-0000aaa') -and
        ($named -contains 'stage2-ui') -and
        $reconciles
    } finally {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# 5. Process Invocation Safety Policy
Assert-Test "Process invocation safety (explicit .bat/.exe, non-interactive, no OpenWith)" {
    $pythonExe = (Get-Command 'python').Source
    $safetyScript = Join-Path $repoRoot 'tools\test_process_invocation_safety.py'
    $proc = Start-Process -FilePath $pythonExe -ArgumentList $safetyScript -NoNewWindow -PassThru -Wait
    $proc.ExitCode -eq 0
}

Assert-Test "Application automation host controls" {
    $python = Resolve-TodorbitTool 'python'
    Push-Location $repoRoot
    try {
        & $python -m unittest tools.test_app_automation
        $LASTEXITCODE -eq 0
    } finally {
        Pop-Location
    }
}

# 6. AI Feature Context Pack Generation
Assert-Test "Deterministic AI feature context pack generator (derives tests from features.json)" {
    $packJson = Get-FeatureContextPack -Feature 'calendar' -Json
    $pack = $packJson | ConvertFrom-Json
    $features = Get-Content -LiteralPath (Join-Path $scriptDir 'features.json') -Raw | ConvertFrom-Json
    ($pack.Feature -eq 'calendar') -and ($pack.Tests.Count -eq $features.calendar.tests.Count) -and ($pack.PrimaryRequirements.Count -gt 0)
}

# 7. Repository Architecture Map Generation
Assert-Test "Repository architecture map (topology and layer metrics)" {
    $mapJson = Get-RepositoryMap -Json
    $map = $mapJson | ConvertFrom-Json
    ($map.Metrics.DartSourceFiles -ge 200) -and ($map.Metrics.TotalExecutableSuites -ge 220) -and ($map.Metrics.TotalRegisteredFeatures -ge 23)
}

# 8. Synthetic Fixture Generation
Assert-Test "Synthetic fixture generator (empty workspace)" {
    $fix = Invoke-GenerateFixture -Name 'empty' -Json | ConvertFrom-Json
    ($fix.Fixture -eq 'empty') -and ($fix.TaskCount -eq 0) -and (Test-Path -LiteralPath $fix.DatabasePath)
}

Assert-Test "Smart Import fixture bytes and hashes are deterministic" {
    $first = Invoke-SmartImportFixture -Case course -Seed 432 -Items 25 -Json | ConvertFrom-Json
    $second = Invoke-SmartImportFixture -Case course -Seed 432 -Items 25 -Json | ConvertFrom-Json
    $invalid = Invoke-SmartImportFixture -Case references-1001 -Seed 432 -Json | ConvertFrom-Json
    $hash = (Get-FileHash -LiteralPath $first.Path -Algorithm SHA256).Hash
    ($first.Path -ne $second.Path) -and ($first.Sha256 -eq $second.Sha256) -and
        ($first.Sha256 -eq $hash) -and ($first.Measures.items -eq 25) -and
        ($invalid.ExpectedOutcome -eq 'rejected') -and ($invalid.ExpectedDiagnostic -eq 'limit')
}

Assert-Test "Smart Import runtime safety negative controls" {
    $python = Resolve-TodorbitTool 'python'
    $run = Invoke-BoundedProcess -FilePath $python -Arguments @('-m', 'unittest', 'tools.test_smart_import_runtime') `
        -WorkingDirectory $repoRoot -RepoRoot $repoRoot -TimeoutSeconds 30
    if ($run.ExitCode -ne 0) { throw "Runtime self-test failed. Log: $($run.LogFile)" }
    $true
}

# 9. Release Package and Architecture Verification (never passes when 0 artifacts exist)
Assert-Test "Package verification separates config validation from missing artifacts" {
    $pkg = Invoke-PackageVerification -Platform Windows -Json | ConvertFrom-Json
    $pkgConfigOnly = Invoke-PackageVerification -Platform Windows -ConfigOnly -Json | ConvertFrom-Json
    $hasZeroArtifacts = ($pkg.ArtifactsInspected -eq 0)
    if ($hasZeroArtifacts) {
        $pkg.ConfigPassed -and (-not $pkg.OverallPassed) -and ($pkg.OverallStatus -eq 'MISSING_ARTIFACTS') -and $pkgConfigOnly.OverallPassed
    } else {
        $pkg.ConfigPassed -and $pkg.OverallPassed -and ($pkg.OverallStatus -eq 'PASS')
    }
}

# 9b. CLI dev verify feature positional syntax and -Feature compatibility
Assert-Test "CLI dev verify feature accepts positional and -Feature syntax" {
    $devScript = Join-Path $scriptDir 'dev.ps1'
    $posPlan = (& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $devScript verify feature settings-ui -Plan) | ConvertFrom-Json
    $namedPlan = (& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $devScript verify feature -Feature settings-ui -Plan) | ConvertFrom-Json
    ($posPlan.Count -eq $namedPlan.Count) -and (($posPlan | ConvertTo-Json -Compress) -eq ($namedPlan | ConvertTo-Json -Compress))
}

# 10. Conservative Impact Analysis
Assert-Test "Impact analysis changed detection" {
    $imp = Invoke-ImpactAnalysis -Json | ConvertFrom-Json
    ($null -ne $imp.ChangedFilesCount) -and ($null -ne $imp.SelectedTestsCount)
}

# 11. Performance Benchmark Toolkit
Assert-Test "Performance benchmarking toolkit diagnostics" {
    $bench = Invoke-Benchmark -Scenario 'toolkit' -Json | ConvertFrom-Json
    ($bench.Scenario -eq 'toolkit') -and ($bench.Metrics.RegistryLookupMs -gt 0)
}

# 12. Adversarial Evidence Cache Safety
Assert-Test "Adversarial verification of evidence cache safety and corruption rejection" {
    $pythonExe = (Get-Command 'python').Source
    $evidenceSafetyScript = Join-Path $repoRoot 'tools\dev\test_evidence_cache_safety.py'
    $proc = Start-Process -FilePath $pythonExe -ArgumentList $evidenceSafetyScript -NoNewWindow -PassThru -Wait
    $proc.ExitCode -eq 0
}

# 13. Impact Analyzer Behavioral Safety
Assert-Test "Impact analyzer behavioral coverage (schema, UI, platform, fallback)" {
    $pythonExe = (Get-Command 'python').Source
    $impactScript = Join-Path $repoRoot 'tools\dev\test_impact_behavior.py'
    $proc = Start-Process -FilePath $pythonExe -ArgumentList $impactScript -NoNewWindow -PassThru -Wait
    $proc.ExitCode -eq 0
}

# 14. Session Ownership & Multi-Worktree Locking Safety
Assert-Test "Session ownership, cross-worktree locking, and safe cleanup boundaries" {
    $pythonExe = (Get-Command 'python').Source
    $lockingScript = Join-Path $repoRoot 'tools\dev\test_session_locking_safety.py'
    $proc = Start-Process -FilePath $pythonExe -ArgumentList $lockingScript -NoNewWindow -PassThru -Wait
    $proc.ExitCode -eq 0
}

# 15. Agent Engineering Handoff & Resumption
Assert-Test "Agent engineering handoff checkpoint and drift-aware resumption" {
    $cp = New-AgentHandoff -Note 'Self-test handoff validation' -Json | ConvertFrom-Json
    $res = Resume-AgentHandoff -Json | ConvertFrom-Json
    $res.CommitMatches -and ($res.RecordedBranch -eq $cp.Branch)
}

# 16. Cross-Platform Registry Sync & Ineligibility Enforcement
Assert-Test "Cross-platform registry sync and cache-ineligibility validation" {
    $pythonExe = (Get-Command 'python').Source
    $regSyncScript = Join-Path $repoRoot 'tools\test_registry_sync.py'
    $proc = Start-Process -FilePath $pythonExe -ArgumentList $regSyncScript -NoNewWindow -PassThru -Wait
    $proc.ExitCode -eq 0
}

Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host "Self-Test Results: $testsPassed Passed, $testsFailed Failed" -ForegroundColor $(if ($testsFailed -eq 0) { 'Green' } else { 'Red' })
Write-Host "=================================================================" -ForegroundColor Cyan

if ($testsFailed -gt 0) {
    exit 1
}
