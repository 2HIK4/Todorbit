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

function Test-SensitiveMemory([string[]]$Fields) {
    return ($Fields -join ' ') -match '(?i)(bearer\s+[a-z0-9._-]+|(?:password|passphrase|api[_-]?key|token|secret)\s*[:=]\s*\S+|private[_ -]?key|-----BEGIN)'
}

function Add-EngineeringMemory {
    [CmdletBinding()]
    param(
        [ValidateSet('hypothesis')][string]$Kind='hypothesis',
        [Parameter(Mandatory=$true)][string]$Title,
        [Parameter(Mandatory=$true)][string]$Text,
        [string[]]$Tags = @(),
        [ValidateSet('manual')][string]$Source = 'manual',
        [string]$Supersedes = ''
    )
    if ([string]::IsNullOrWhiteSpace($Title) -or [string]::IsNullOrWhiteSpace($Text)) { throw 'Memory title and text are required.' }
    if (Test-SensitiveMemory @($Title, $Text, ($Tags -join ' '), $Source, $Supersedes)) {
        throw 'Sensitive content is not allowed in engineering memory.'
    }
    $root = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $Commit = & git -C $root rev-parse HEAD
    if ($LASTEXITCODE -ne 0) { throw 'Unable to establish memory source commit.' }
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
        Timestamp = (Get-Date -Format 'o')
    }
    $path = Join-Path (Get-MemoryDirectory) "$id.json"
    $tmp = "$path.tmp.$([Guid]::NewGuid().ToString('N'))"
    $lockPath = Join-Path (Get-MemoryDirectory) 'memory-state.lock'
    $lock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        if ($Supersedes) {
            $entries = @(Search-EngineeringMemory)
            if ($Supersedes -notmatch '^memory-[0-9]{8}-[0-9]{6}-[a-f0-9]{8}$' -or
                -not ($entries | Where-Object Id -eq $Supersedes) -or
                ($entries | Where-Object Supersedes -eq $Supersedes)) {
                throw 'Supersession requires an existing, unsuperseded hypothesis.'
            }
        }
        [IO.File]::WriteAllText($tmp, ($entry | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
        [IO.File]::Move($tmp, $path)
        return $entry
    } finally { $lock.Dispose() }
}

function Search-EngineeringMemory {
    [CmdletBinding()]
    param([string]$Query = '', [string]$Kind = '')
    $entries = [Collections.Generic.List[object]]::new()
    foreach ($file in @(Get-ChildItem -LiteralPath (Get-MemoryDirectory) -Filter 'memory-*.json' -File -ErrorAction SilentlyContinue)) {
        try {
            $entry = Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8 | ConvertFrom-Json
            if ($entry.SchemaVersion -ne 1 -or [string]::IsNullOrWhiteSpace([string]$entry.Id) -or [string]::IsNullOrWhiteSpace([string]$entry.Title) -or [string]::IsNullOrWhiteSpace([string]$entry.Text) -or [string]::IsNullOrWhiteSpace([string]$entry.Timestamp)) { continue }
            if ($entry.Kind -ne 'hypothesis' -or "$($entry.Id).json" -ne $file.Name -or
                $entry.Commit -notmatch '^[a-f0-9]{40,64}$' -or
                (Test-SensitiveMemory @($entry.Title, $entry.Text, ($entry.Tags -join ' '), $entry.Source, $entry.Supersedes, $entry.Timestamp))) { continue }
            $haystack = "$($entry.Id) $($entry.Kind) $($entry.Title) $($entry.Text) $(@($entry.Tags) -join ' ') $($entry.Source)".ToLowerInvariant()
            if ($Query -and $haystack -notlike "*$($Query.ToLowerInvariant())*") { continue }
            if ($Kind -and $entry.Kind -ne $Kind) { continue }
            $entries.Add(($entry | Select-Object SchemaVersion,Id,Kind,Title,Text,Tags,Source,Commit,Supersedes,Timestamp))
        } catch {}
    }
    return @($entries | Sort-Object Timestamp -Descending)
}

Export-ModuleMember -Function Add-EngineeringMemory,Search-EngineeringMemory
