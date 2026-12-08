# Lightweight deterministic engineering memory for TDAT.
$ErrorActionPreference = 'Stop'

function Get-MemoryDirectory {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $commonDir = (& git -C $repoRoot rev-parse --git-common-dir 2>$null | Out-String).Trim()
    if (-not $commonDir) { $commonDir = Join-Path $repoRoot '.git' }
    if (-not [IO.Path]::IsPathRooted($commonDir)) { $commonDir = Join-Path $repoRoot $commonDir }
    $dir = Join-Path $commonDir 'tdat-memory'
    if (-not (Test-Path -LiteralPath $dir)) {
        [void](New-Item -ItemType Directory -Force -Path $dir)
    }
    return $dir
}

function Add-EngineeringMemory {
    [CmdletBinding()]
    param(
        [ValidateSet('verified','hypothesis','superseded','historical','authority')][string]$Kind='hypothesis',
        [Parameter(Mandatory=$true)][string]$Title,
        [Parameter(Mandatory=$true)][string]$Text,
        [string[]]$Tags = @(),
        [string]$Source = '',
        [string]$Commit = '',
        [string]$Supersedes = '',
        [switch]$ProvenanceValidated
    )
    if ([string]::IsNullOrWhiteSpace($Title) -or [string]::IsNullOrWhiteSpace($Text)) { throw 'Memory title and text are required.' }
    if ($Text -match '(?i)(bearer\s+[A-Za-z0-9._-]+|password\s*[:=]\s*\S+|api[_-]?key\s*[:=]\s*\S+|private[_ -]?key|-----BEGIN)' ) {
        throw 'Sensitive content is not allowed in engineering memory.'
    }
    if (-not $Commit) { $Commit = (& git rev-parse HEAD 2>$null).Trim() }
    if ($Kind -eq 'verified' -and (-not $ProvenanceValidated -or [string]::IsNullOrWhiteSpace($Source) -or [string]::IsNullOrWhiteSpace($Commit))) {
        throw 'Verified memory requires validated provenance, source and commit.'
    }
    $id = "memory-$((Get-Date).ToString('yyyyMMdd-HHmmss'))-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
    $entry = [pscustomobject]@{
        SchemaVersion = 1
        Id = $id
        Kind = $Kind
        Title = $Title
        Text = $Text
        Tags = @($Tags)
        Source = $Source
        Commit = $Commit
        Supersedes = $Supersedes
        ProvenanceValidated = [bool]$ProvenanceValidated
        Timestamp = (Get-Date -Format 'o')
    }
    $path = Join-Path (Get-MemoryDirectory) "$id.json"
    $tmp = "$path.tmp.$([Guid]::NewGuid().ToString('N'))"
    $lock=Join-Path (Get-MemoryDirectory) 'memory.lock'
    $deadline=(Get-Date).AddSeconds(5)
    while ((Get-Date)-lt $deadline) {
        try { $stream=[IO.File]::Open($lock,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None); $stream.Close(); break } catch { Start-Sleep -Milliseconds 100 }
    }
    if (-not (Test-Path -LiteralPath $lock)) { throw 'Unable to acquire engineering memory lock.' }
    [IO.File]::WriteAllText($tmp, ($entry | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $tmp -Destination $path -Force
    Remove-Item -LiteralPath $lock -Force -ErrorAction SilentlyContinue
    return $entry
}

function Search-EngineeringMemory {
    [CmdletBinding()]
    param([string]$Query = '', [string]$Kind = '')
    $entries = [Collections.Generic.List[object]]::new()
    foreach ($file in @(Get-ChildItem -LiteralPath (Get-MemoryDirectory) -Filter 'memory-*.json' -File -ErrorAction SilentlyContinue)) {
        try {
            $entry = Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8 | ConvertFrom-Json
            if ($entry.SchemaVersion -ne 1 -or [string]::IsNullOrWhiteSpace([string]$entry.Id) -or [string]::IsNullOrWhiteSpace([string]$entry.Title) -or [string]::IsNullOrWhiteSpace([string]$entry.Text) -or [string]::IsNullOrWhiteSpace([string]$entry.Timestamp)) { continue }
            if ($entry.Kind -eq 'verified' -and (-not $entry.ProvenanceValidated -or [string]::IsNullOrWhiteSpace([string]$entry.Source) -or [string]::IsNullOrWhiteSpace([string]$entry.Commit))) { continue }
            $haystack = "$($entry.Id) $($entry.Kind) $($entry.Title) $($entry.Text) $(@($entry.Tags) -join ' ') $($entry.Source)".ToLowerInvariant()
            if ($Query -and $haystack -notlike "*$($Query.ToLowerInvariant())*") { continue }
            if ($Kind -and $entry.Kind -ne $Kind) { continue }
            $entries.Add($entry) | Out-Null
        } catch {}
    }
    return @($entries | Sort-Object Timestamp -Descending)
}

Export-ModuleMember -Function Add-EngineeringMemory,Search-EngineeringMemory
