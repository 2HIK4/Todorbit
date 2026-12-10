<#
.SYNOPSIS
    Todorbit Developer Automation Toolkit - Application & UI Laboratory Module
.DESCRIPTION
    Provides headless offscreen UI rendering, responsive viewport verification,
    and screenshot capture across desktop and mobile layouts.
#>

$ErrorActionPreference = 'Stop'

function Invoke-ScreenshotCapture {
    [CmdletBinding()]
    param(
        [Parameter(Position=0)]
        [string]$Scenario = 'all',

        [string]$OutputDir,
        [switch]$Json
    )

    $scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
    $repoRoot = (Resolve-Path (Join-Path $scriptDir '..\..\..')).Path

    if (-not $OutputDir) {
        $OutputDir = Join-Path $repoRoot '.buildlog\lab\screenshots'
    }
    $isSmartImport = $Scenario -eq 'smart-import'
    if ($isSmartImport) {
        $OutputDir = Join-Path $OutputDir ("smart-import-" + [guid]::NewGuid().ToString('N'))
    }
    if (-not (Test-Path -LiteralPath $OutputDir)) {
        New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
    }

    $flutterBat = Resolve-TodorbitTool -Tool 'flutter'
    $testScript = Join-Path $repoRoot $(if ($isSmartImport) { 'test/smart_import_preview_test.dart' } else { 'test/lab_render_test.dart' })
    $filterArg = if (-not $isSmartImport -and $Scenario -and $Scenario -ne 'all') { @('--plain-name', $Scenario) } else { @() }
    $testArgs = @('test', $testScript, '--no-pub', '--concurrency=1') + $filterArg
    $run = Invoke-BoundedProcess -FilePath $flutterBat -Arguments $testArgs `
        -WorkingDirectory $repoRoot -RepoRoot $repoRoot `
        -Environment @{UIUX_CAPTURE_DIR = $OutputDir}
    $exitCode = $run.ExitCode
    $durationMs = $run.DurationSeconds * 1000

    $capturedFiles = @(Get-ChildItem -Path $OutputDir -Filter '*.png' -ErrorAction SilentlyContinue)

    $completeCapture = $true
    if ($isSmartImport) {
        $completeCapture = ($capturedFiles.Count -ge 12) -and -not @(
            $capturedFiles | Where-Object { -not (Test-Path -LiteralPath ([IO.Path]::ChangeExtension($_.FullName, '.json'))) }
        ).Count
    }

    $result = [pscustomobject]@{
        Scenario = $Scenario
        Success = ($exitCode -eq 0 -and $completeCapture)
        LogFile = $run.LogFile
        ExitCode = $exitCode
        DurationMs = $durationMs
        ScreenshotsCaptured = $capturedFiles.Count
        OutputDir = $OutputDir
        Screenshots = @($capturedFiles | Select-Object -ExpandProperty Name)
    }

    if ($isSmartImport) {
        $result | Add-Member -NotePropertyName 'Status' -NotePropertyValue $(if ($result.Success) { 'PASS' } else { 'FAIL' })
        $result | Add-Member -NotePropertyName 'Source' -NotePropertyValue (git -C $repoRoot rev-parse HEAD)
        $result | Add-Member -NotePropertyName 'Dirty' -NotePropertyValue ([bool]@(git -C $repoRoot status --porcelain))
        $result | Add-Member -NotePropertyName 'ToolkitVersion' -NotePropertyValue (Get-TestRegistry).Version
        $result | Add-Member -NotePropertyName 'EvidenceType' -NotePropertyValue 'Flutter offscreen widget capture'
        $result | Add-Member -NotePropertyName 'ReceiptPath' -NotePropertyValue (Join-Path $OutputDir 'result.json')
        [IO.File]::WriteAllText($result.ReceiptPath, ($result | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))
    }

    if ($Json) {
        $result | ConvertTo-Json -Depth 4
        if (-not $result.Success) { throw "Capture failed. Log: $($run.LogFile)" }
        return
    }

    $statusColor = if ($result.Success) { 'Green' } else { 'Red' }
    $statusText = if ($result.Success) { 'PASS' } else { 'FAIL' }

    Write-Host "=================================================================" -ForegroundColor Cyan
    Write-Host "           APPLICATION LAB: OFFSCREEN UI RENDER CHECK           " -ForegroundColor Cyan
    Write-Host "=================================================================" -ForegroundColor Cyan
    Write-Host "Scenario:              $($result.Scenario)" -ForegroundColor White
    Write-Host "Status:                $statusText" -ForegroundColor $statusColor
    Write-Host "Duration:              $($result.DurationMs) ms" -ForegroundColor Gray
    Write-Host "Output Directory:      $($result.OutputDir)" -ForegroundColor Gray
    Write-Host "Screenshots Captured:  $($result.ScreenshotsCaptured)" -ForegroundColor Green
    foreach ($sc in $result.Screenshots) {
        Write-Host " - $sc" -ForegroundColor White
    }
    Write-Host "=================================================================" -ForegroundColor Cyan

    if (-not $result.Success) {
        Write-Host "Render error output:" -ForegroundColor Red
        Get-Content -LiteralPath $run.LogFile -Tail 15 | ForEach-Object { Write-Host "  $_" -ForegroundColor DarkGray }
        throw "UI render check failed for scenario: $Scenario"
    }
}

Export-ModuleMember -Function Invoke-ScreenshotCapture
