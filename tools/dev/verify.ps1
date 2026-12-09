param(
  [ValidateSet('Quick','Feature','Full','Governance')][string]$Mode = 'Quick',
  [string]$Feature,
  [string[]]$ChangedPaths = @(),
  [string[]]$Tests = @(),
  [ValidateSet('None','Android','Windows','All')][string]$Platform = 'None',
  [string]$Device,
  [string]$JavaHome = $env:JAVA_HOME,
  [string]$AndroidSdk = $env:ANDROID_HOME,
  [string]$GradleUserHome = $env:GRADLE_USER_HOME,
  [switch]$AllowDebugDowngrade,
  [switch]$Plan,
  [switch]$Resume,
  [switch]$FreshEvidence,
  [ValidateRange(1, 86400)][int]$TimeoutSeconds = 180,
  [ValidateRange(1, 86400)][int]$InactivityTimeoutSeconds = 120,
  [int]$MaxRetries = 1,
  [string]$WorktreeReport,
  [string]$OuterVerificationRetry
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$MaxRetries = [math]::Max(0, [math]::Min(1, $MaxRetries))
Import-Module (Join-Path $PSScriptRoot 'modules\Session.psm1') -DisableNameChecking -Force
Import-Module (Join-Path $PSScriptRoot 'modules\Diagnostics.psm1') -DisableNameChecking -Force
Import-Module (Join-Path $PSScriptRoot 'modules\Evidence.psm1') -DisableNameChecking -Force
$steps = [Collections.Generic.List[object]]::new()
function Add-Step([string]$Tool, [string[]]$Arguments) {
  $steps.Add([pscustomobject]@{ tool=$Tool; arguments=$Arguments })
}
function Add-ScriptStep([string]$Script, [string[]]$Arguments) {
  Add-Step (Get-Process -Id $PID).Path (@('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$Script) + $Arguments)
}
if ($Feature) {
  $catalog = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'features.json') -Raw | ConvertFrom-Json
}
if ($Feature -and $Feature -notin $catalog.PSObject.Properties.Name) {
  throw "Unknown feature '$Feature'. Choose: $($catalog.PSObject.Properties.Name -join ', ')"
}
if ($Mode -eq 'Feature' -and !$Feature) { throw 'Feature mode requires -Feature.' }
if ($Mode -eq 'Quick' -and (!$ChangedPaths.Count -or !$Tests.Count)) {
  throw 'Quick requires explicit -ChangedPaths and -Tests; tests are never guessed.'
}
if ($Mode -eq 'Governance' -and ($Feature -or $ChangedPaths.Count -or $Tests.Count -or $Platform -ne 'None' -or $Resume)) {
  throw 'Governance runs a fresh repository check. Select app or platform checks separately.'
}
if ($WorktreeReport -and $Mode -ne 'Governance') {
  throw 'WorktreeReport requires Governance mode.'
}
if ($Mode -in @('Full','Governance')) {
  $docArguments = @('tools/dev/check-docs.py')
  if ($WorktreeReport) {
    $docArguments += @('--worktree-report', $WorktreeReport)
  }
  Add-Step 'python' $docArguments
  Add-Step 'python' @('-m','unittest','tools.test_dev_governance')
  Add-Step 'python' @('-m','unittest','discover','-s','tools/dev','-p','test_repository_context.py','-k','capability')
}
if ($Mode -ne 'Governance') {
  if ($Mode -eq 'Full') {
    $formatPaths = @('lib','test','integration_test','test_driver')
    $analysisPaths = $formatPaths
    $testPaths = @('test')
  } else {
    $formatPaths = @($ChangedPaths)
    if ($Mode -eq 'Feature') { $formatPaths += @($catalog.$Feature.paths) }
    $testPaths = @($Tests)
    if ($Mode -eq 'Feature') { $testPaths += @($catalog.$Feature.tests) }
    $formatPaths = @($formatPaths | Select-Object -Unique)
    $testPaths = @($testPaths | Select-Object -Unique)
    $analysisPaths = @($formatPaths + $testPaths | Select-Object -Unique)
  }
  foreach ($relative in @($formatPaths + $testPaths)) {
    $absolute = [IO.Path]::GetFullPath((Join-Path $repo $relative))
    if (!$absolute.StartsWith($repo + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or !(Test-Path -LiteralPath $absolute)) {
      throw "Verification path must exist inside the repository: $relative"
    }
  }
  $dartFormatPaths = @($formatPaths | Where-Object {
    $abs = Join-Path $repo $_
    ($_ -match '\.dart$') -or (Test-Path -LiteralPath $abs -PathType Container)
  } | Select-Object -Unique)
  $dartAnalysisPaths = @($analysisPaths | Where-Object {
    $abs = Join-Path $repo $_
    ($_ -match '\.dart$') -or (Test-Path -LiteralPath $abs -PathType Container)
  } | Select-Object -Unique)
  $flutterTestPaths = @($testPaths | Where-Object {
    $abs = Join-Path $repo $_
    ($_ -match '\.dart$') -or (Test-Path -LiteralPath $abs -PathType Container)
  } | Select-Object -Unique)

  if ($dartFormatPaths.Count -gt 0) {
    Add-Step 'dart' (@('format','--output=none','--set-exit-if-changed') + $dartFormatPaths)
  }
  # Explicit source roots avoid analyzing ignored temporary checkouts and SDKs.
  if ($dartAnalysisPaths.Count -gt 0) {
    Add-Step 'flutter' (@('analyze','--no-pub') + $dartAnalysisPaths)
  }
  if ($flutterTestPaths.Count -gt 0) {
    Add-Step 'flutter' (@('test','--no-pub','--concurrency=1','--reporter=expanded') + $flutterTestPaths)
  }
  foreach ($path in @($testPaths | Where-Object { $_ -match '\.py$' })) {
    $suiteDirectory = (Split-Path -Parent $path).Replace('\', '/')
    Add-Step 'python' @('-m','unittest','discover','-s',$suiteDirectory,'-p',(Split-Path -Leaf $path))
  }
}
if ($Mode -eq 'Full' -or $Feature -eq 'android-updates') {
  Add-Step 'python' @('-m','unittest','discover','-s','tools','-p','test_prepare_android_release.py')
}
if ($Mode -eq 'Full') {
  Add-Step 'python' @('-m','unittest','discover','-s','tools','-p','test_dev_verify.py')
  Add-Step 'python' @('-m','unittest','discover','-s','tools','-p','test_windows_sandbox_prepare.py')
}
if ($Platform -in @('Android','All')) {
  if (!$Device -or $Device -notmatch '^emulator-\d+$') { throw 'Android platform verification requires -Device emulator-N for an isolated disposable AVD.' }
  # Existing harness builds candidates, validates fixtures and runs native/UI integration.
  $arguments = @('-Device',$Device)
  if ($JavaHome) { $arguments += @('-JavaHome',$JavaHome) }
  if ($AndroidSdk) { $arguments += @('-AndroidSdk',$AndroidSdk) }
  if ($GradleUserHome) { $arguments += @('-GradleUserHome',$GradleUserHome) }
  if ($AllowDebugDowngrade) { $arguments += '-AllowDebugDowngrade' }
  Add-ScriptStep './tools/test-android-update.ps1' $arguments
}
if ($Platform -in @('Windows','All')) {
  Add-ScriptStep './tools/build-windows-release.ps1' @()
  Add-ScriptStep './tools/dev/native-self-test.ps1' @()
}
Add-Step 'git' @('diff','--check','HEAD')
if ($Plan) { ConvertTo-Json -InputObject @($steps.ToArray()) -Depth 5; return }
Push-Location $repo
try {
  $logRoot = Join-Path $repo ('.buildlog/verify/' + (Get-Date -Format 'yyyyMMdd-HHmmss-ffff'))
  New-Item -ItemType Directory -Path $logRoot -Force | Out-Null
  $results = [Collections.Generic.List[object]]::new()
  $source = (& git rev-parse HEAD).Trim()
  $porcelain = @(& git status --porcelain --untracked-files=normal)
  $dirty = [bool]$porcelain
  $diffText = (& git diff HEAD --) -join "`n"
  $stepScope = ConvertTo-Json -InputObject @($steps.ToArray()) -Depth 5 -Compress
  $rawScope = "$source|$Mode|$Feature|$Platform|$(@($ChangedPaths) -join ',')|$(@($Tests) -join ',')|$stepScope|$($porcelain -join ';')|$diffText"
  $sha = [Security.Cryptography.SHA256]::Create()
  try {
    $scopeBytes = [Text.UTF8Encoding]::new($false).GetBytes($rawScope)
    $scopeSignature = ([BitConverter]::ToString($sha.ComputeHash($scopeBytes))).Replace('-', '').ToLowerInvariant()
  } finally {
    $sha.Dispose()
  }
  $checkpointName = "checkpoint_$($Mode.ToLowerInvariant())$(if ($Feature) { "_$Feature" })_$($Platform.ToLowerInvariant()).json"
  $priorCheckpoint = if ($Resume -and -not $FreshEvidence) { Get-VerificationCheckpoint -Name $checkpointName } else { $null }
  $completedKeys = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
  if ($priorCheckpoint -and $priorCheckpoint.Source -eq $source -and $priorCheckpoint.ScopeSignature -eq $scopeSignature -and $priorCheckpoint.Completed) {
    foreach ($ck in $priorCheckpoint.Completed) { $null = $completedKeys.Add([string]$ck) }
  }
  $executedSuites = [Collections.Generic.List[string]]::new()
  $reusedSuites = [Collections.Generic.List[string]]::new()
  $failed = $false

  # Expand multi-file `flutter test ... a_test.dart b_test.dart` into bounded single-suite steps during execution
  $execUnits = [Collections.Generic.List[object]]::new()
  foreach ($step in $steps) {
    if ($step.tool -eq 'flutter' -and $step.arguments.Count -ge 2 -and $step.arguments[0] -eq 'test') {
      $flags = [Collections.Generic.List[string]]::new()
      $targets = [Collections.Generic.List[string]]::new()
      foreach ($arg in $step.arguments) {
        if ($targets.Count -eq 0 -and ($arg -eq 'test' -or $arg.StartsWith('-'))) {
          $flags.Add($arg)
        } else {
          $targets.Add($arg)
        }
      }
      if ($targets.Count -gt 1 -and ($targets | Where-Object { $_ -match '\.dart$' }).Count -eq $targets.Count) {
        foreach ($singleTarget in $targets) {
          $execUnits.Add([pscustomobject]@{
            tool = $step.tool
            arguments = @($flags.ToArray()) + @($singleTarget)
            suiteTarget = $singleTarget
            stepKey = "flutter-test::$singleTarget"
          })
        }
        continue
      }
      $execUnits.Add([pscustomobject]@{
        tool = $step.tool
        arguments = $step.arguments
        suiteTarget = ($targets -join ' ')
        stepKey = "flutter-test::$($targets -join ',')"
      })
    } else {
      $execUnits.Add([pscustomobject]@{
        tool = $step.tool
        arguments = $step.arguments
        suiteTarget = ''
        stepKey = "$($step.tool)::$($step.arguments -join ' ')"
      })
    }
  }

  $receiptPath = Join-Path $logRoot 'result.json'
  $retryOptions = [ordered]@{
    Feature=$Feature; ChangedPaths=$ChangedPaths; Tests=$Tests; Platform=$Platform
    TimeoutSeconds=$TimeoutSeconds; InactivityTimeoutSeconds=$InactivityTimeoutSeconds
    MaxRetries=$MaxRetries; FreshEvidence=$FreshEvidence; WorktreeReport=$WorktreeReport
  }
  if ($Platform -in @('Android', 'All')) {
    $retryOptions['Device'] = $Device
    $retryOptions['JavaHome'] = $JavaHome
    $retryOptions['AndroidSdk'] = $AndroidSdk
    $retryOptions['GradleUserHome'] = $GradleUserHome
    $retryOptions['AllowDebugDowngrade'] = $AllowDebugDowngrade
  }
  $retryCommand = if ($OuterVerificationRetry) { $OuterVerificationRetry }
    else { Format-VerificationRetry -Mode $Mode -Options $retryOptions }
  $receipt = [ordered]@{
    schemaVersion=1; source=$source; dirty=$dirty; mode=$Mode; feature=$Feature; platform=$Platform
    plannedStepCount=$execUnits.Count; status='running'; startedAt=[DateTimeOffset]::UtcNow.ToString('o')
    finishedAt=$null; powerShell=$PSVersionTable.PSVersion.ToString()
    os=[Environment]::OSVersion.VersionString; skipped=0; steps=@(); reused=@()
    recovery=$null; retryCommand=$null
  }
  function Write-Receipt {
    $receipt.steps = @($results.ToArray())
    $receipt.reused = @($reusedSuites.ToArray())
    $receipt | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath "$receiptPath.tmp" -Encoding UTF8
    Move-Item -LiteralPath "$receiptPath.tmp" -Destination $receiptPath -Force
  }
  Write-Receipt

  function Resolve-StepExecutable([string]$ToolName) {
    $resolvedTool = $ToolName
    $firstCmd = Get-Command $ToolName -ErrorAction SilentlyContinue
    if ($firstCmd -and $firstCmd.Extension -in @('.exe', '.bat', '.cmd', '.ps1')) {
      return $firstCmd.Source
    }
    if ($ToolName -eq 'flutter') {
      $candBat = Get-Command 'flutter.bat' -ErrorAction SilentlyContinue
      if ($candBat) { return $candBat.Source }
    }
    if ($ToolName -eq 'dart') {
      $candExe = Get-Command 'dart.exe' -ErrorAction SilentlyContinue
      if ($candExe) { return $candExe.Source }
      $candBat = Get-Command 'dart.bat' -ErrorAction SilentlyContinue
      if ($candBat) { return $candBat.Source }
    }
    return $resolvedTool
  }

  foreach ($unit in $execUnits) {
    # 1. Resume checkpoint & evidence check for single Dart suites
    $unitFp = $null
    if ($unit.suiteTarget -and $unit.suiteTarget -match '\.dart$') {
      $srcPaths = @($ChangedPaths | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $repo ($_.Replace('/','\')))) -and $_ -notmatch '\.md$' -and $_ -notmatch '^docs/' })
      $unitFp = Get-TestCompositeFingerprint -TestPath $unit.suiteTarget -SourcePaths $srcPaths -Arguments '--no-pub --concurrency=1 --reporter=expanded'
      $cached = if (-not $FreshEvidence -and (Test-IsTestEligibleForReuse -TestPath $unit.suiteTarget)) { Get-EvidenceRecord -Fingerprint $unitFp.CompositeFingerprint }
      if ($cached) {
        $reusedSuites.Add($unit.suiteTarget)
        $receipt.skipped++
        Write-Output "[REUSED] $($unit.suiteTarget) ($($unitFp.CompositeFingerprint.Substring(0,8)))"
        continue
      }
    } elseif ($Resume -and $completedKeys.Contains($unit.stepKey)) {
      $receipt.skipped++
      Write-Output "[RESUMED-SKIP] $($unit.stepKey)"
      continue
    }

    $safeSuffix = [IO.Path]::GetFileNameWithoutExtension($unit.tool)
    if ($unit.suiteTarget) { $safeSuffix = "$safeSuffix-$([IO.Path]::GetFileNameWithoutExtension($unit.suiteTarget))" }
    $log = Join-Path $logRoot "$($results.Count)-$safeSuffix.log"
    Write-Output "$($unit.tool) $($unit.arguments -join ' ')"

    $unitTimeout = if ($unit.tool -match 'powershell' -or ($unit.suiteTarget -and $unit.suiteTarget -eq 'test')) { [math]::Max($TimeoutSeconds, 600) } elseif ($unit.tool -eq 'git' -or $unit.tool -eq 'dart') { 90 } else { $TimeoutSeconds }
    $unitIdle = if ($unit.tool -match 'powershell' -or ($unit.suiteTarget -and $unit.suiteTarget -eq 'test')) { [math]::Max($InactivityTimeoutSeconds, 300) } else { [math]::Min($unitTimeout, $InactivityTimeoutSeconds) }

    $attempt = 0
    $runRes = $null
    do {
      $attempt++
      try {
        $resolvedTool = Resolve-StepExecutable $unit.tool
        $null = Get-Command $resolvedTool -ErrorAction Stop
        $runRes = Invoke-BoundedProcess -FilePath $resolvedTool -Arguments @($unit.arguments) -WorkingDirectory $repo -LogFile $log -TimeoutSeconds $unitTimeout -InactivityTimeoutSeconds $unitIdle -RepoRoot $repo
      } catch {
        $message = $_.Exception.Message
        Add-Content -LiteralPath $log -Value $message
        $runRes = [pscustomobject]@{
          Status='BLOCKED'; ExitCode=1; Output=$message; DurationSeconds=$null; Diagnostics=$null
        }
      }

      # Bounded single retry strictly on recoverable repo worker lock (e.g., sqlite3.dll held by crashed dart/flutter_tester)
      $isLockRetryable = ($runRes.ExitCode -ne 0) -and ($runRes.Output -match 'Failed to delete file at .*sqlite3\.dll|used by another process')
      if ($runRes.ExitCode -eq 0 -or -not $isLockRetryable -or $attempt -gt $MaxRetries) {
        break
      }
      Write-Output "[TDAT-RETRY] Detected transient repo asset lock ($attempt/$MaxRetries); inspecting and cleaning repo-scoped workers before retry..."
      $diagPre = Get-RepoWorkerDiagnostics -RepoRoot $repo
      foreach ($w in $diagPre.RepoWorkers) {
        if ($w.Name -match '^(dart|flutter_tester)\.exe$') {
          $null = Stop-RepoSubprocessTree -RootProcessId $w.ProcessId -RepoRoot $repo -OnlyRepoScopedDescendants
        }
      }
      Start-Sleep -Milliseconds 350
    } while ($attempt -le $MaxRetries)

    $code = $runRes.ExitCode
    $results.Add([pscustomobject]@{
      tool = $unit.tool
      arguments = $unit.arguments
      status = $runRes.Status
      exitCode = $code
      seconds = $runRes.DurationSeconds
      attempts = $attempt
      timeoutSeconds = $unitTimeout
      inactivityTimeoutSeconds = $unitIdle
      log = $log
      diagnostics = $runRes.Diagnostics
    })

    if ($code -eq 0) {
      $null = $completedKeys.Add($unit.stepKey)
      if ($unit.suiteTarget -and $unit.suiteTarget -match '\.dart$' -and $unitFp) {
        $executedSuites.Add($unit.suiteTarget)
        $srcPaths = @($ChangedPaths | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $repo ($_.Replace('/','\')))) -and $_ -notmatch '\.md$' -and $_ -notmatch '^docs/' })
        $null = Save-EvidenceRecord -TestPath $unit.suiteTarget -SourcePaths $srcPaths -Outcome 'PASS' -DurationSeconds $runRes.DurationSeconds -Arguments '--no-pub --concurrency=1 --reporter=expanded' -PreRunFingerprint $unitFp.CompositeFingerprint -LogPath $log
      }
      if ($Mode -ne 'Governance') {
        $null = Save-VerificationCheckpoint -Name $checkpointName -Checkpoint ([pscustomobject]@{
          Timestamp = (Get-Date -Format 'o')
          Source = $source
          ScopeSignature = $scopeSignature
          Mode = $Mode
          Feature = $Feature
          Platform = $Platform
          Completed = @($completedKeys)
        })
      }
    } else {
      $receipt.recovery = Get-VerificationRecovery -Status $runRes.Status -Output $runRes.Output
      $receipt.retryCommand = $retryCommand
      $null = Save-FailureRecord -TestPath $(if ($unit.suiteTarget) { $unit.suiteTarget } else { $unit.tool }) -Command "$($unit.tool) $($unit.arguments -join ' ')" -RawLog $runRes.Output -LogFile $log -Status $runRes.Status -Diagnostics $(if ($runRes.Diagnostics) { $runRes.Diagnostics } else { Get-RepoWorkerDiagnostics -RepoRoot $repo }) -ExitCode $runRes.ExitCode -VerificationRetry $retryCommand -Recovery $receipt.recovery
    }

    Write-Receipt
    Write-Output "status=$($runRes.Status) exit=$code seconds=$($runRes.DurationSeconds) log=$log"
    Get-Content -LiteralPath $log -Tail $(if ($code) {20} else {3})
    if ($code) { $failed = $true; break }
  }
  $receipt.status = if ($failed) { 'failed' } else { 'passed' }
  $receipt.finishedAt = [DateTimeOffset]::UtcNow.ToString('o')
  Write-Receipt
  if (-not $failed -and $Mode -ne 'Governance') { Clear-VerificationCheckpoint -Name $checkpointName }
  if ($failed) {
    throw "Verification $($receipt.recovery.Kind). Evidence: $receiptPath. $($receipt.recovery.Action) Retry: $retryCommand"
  }
} finally { Pop-Location }
