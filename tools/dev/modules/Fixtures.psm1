<#
.SYNOPSIS
    Todorbit Developer Automation Toolkit - Synthetic Fixture Generator Module
.DESCRIPTION
    Generates deterministic, isolated synthetic workspaces in .buildlog/fixtures/<name>/
    without touching user data in %APPDATA%\TodoPilot.
#>

$ErrorActionPreference = 'Stop'

function Invoke-GenerateFixture {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true, Position=0)]
        [ValidateSet('empty', 'small', 'typical', 'large', 'calendar-stress', 'sync-conflict', 'migration')]
        [string]$Name,

        [Parameter(Position=1)]
        [string]$DestinationPath,

        [int]$Seed = 42,
        [switch]$Json
    )

    $scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
    $repoRoot = (Resolve-Path (Join-Path $scriptDir '..\..\..')).Path

    if (-not $DestinationPath) {
        $DestinationPath = Join-Path $repoRoot ".buildlog\fixtures\$Name"
    }

    $genScript = Join-Path $scriptDir '..\generate_fixture.py'
    if (-not (Test-Path -LiteralPath $genScript)) {
        throw "Fixture generator script not found: $genScript"
    }

    $pythonExe = (Get-Command 'python' -ErrorAction SilentlyContinue).Source
    if (-not $pythonExe) {
        throw "Python executable not found in PATH."
    }

    $jsonOutput = & $pythonExe $genScript $Name $DestinationPath $Seed
    if ($LASTEXITCODE -ne 0) {
        throw "Fixture generator failed with exit code ${LASTEXITCODE}: $jsonOutput"
    }

    $res = $jsonOutput | ConvertFrom-Json

    if ($Json) {
        return ($res | ConvertTo-Json -Depth 4)
    }

    Write-Host "=================================================================" -ForegroundColor Cyan
    Write-Host "           SYNTHETIC FIXTURE GENERATED SUCCESSFULLY             " -ForegroundColor Cyan
    Write-Host "=================================================================" -ForegroundColor Cyan
    Write-Host "Fixture Name:     $($res.Fixture)" -ForegroundColor White
    Write-Host "Random Seed:      $($res.Seed) (Deterministic)" -ForegroundColor Gray
    Write-Host "Database File:    $($res.DatabasePath)" -ForegroundColor Green
    Write-Host "Database Size:    $([math]::Round($res.DatabaseSizeBytes / 1024, 2)) KB" -ForegroundColor Gray
    Write-Host "Schema Version:   $($res.SchemaVersion)" -ForegroundColor White
    Write-Host "Tasks Populated:  $($res.TaskCount)" -ForegroundColor White
    Write-Host "Events Populated: $($res.EventCount)" -ForegroundColor White
    Write-Host "Generated At:     $($res.GeneratedAt)" -ForegroundColor Gray
    Write-Host "=================================================================" -ForegroundColor Cyan
}

function Invoke-SmartImportFixture {
    param([string]$Case, [int]$Seed, [Nullable[int]]$Items, [switch]$Json)

    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    if ($Case -notmatch '^[A-Za-z0-9-]+$') { throw 'Invalid fixture case.' }
    $arguments = @('tools/smart_import/generate.dart', $Case,
        (Join-Path $repoRoot '.buildlog/fixtures/smart-import'), [string]$Seed)
    if ($null -ne $Items) { $arguments += [string]$Items }
    $result = Invoke-BoundedProcess -FilePath (Resolve-TodorbitTool 'dart') `
        -Arguments $arguments -WorkingDirectory $repoRoot -RepoRoot $repoRoot `
        -TimeoutSeconds 30 -InactivityTimeoutSeconds 25
    if ($result.ExitCode -ne 0) {
        throw "Smart Import fixture generation failed (exit $($result.ExitCode)). Log: $($result.LogFile)"
    }
    $fixture = $result.Output | ConvertFrom-Json
    if ($Json) { return ($fixture | ConvertTo-Json -Depth 4) }
    Write-Host "$($fixture.Fixture): $($fixture.ExpectedOutcome), $($fixture.Bytes) bytes, SHA-256 $($fixture.Sha256)"
    Write-Host $fixture.Path
}

Export-ModuleMember -Function Invoke-GenerateFixture, Invoke-SmartImportFixture
