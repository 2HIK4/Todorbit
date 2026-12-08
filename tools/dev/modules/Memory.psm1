# Lightweight deterministic engineering memory for TDAT.
$ErrorActionPreference = 'Stop'

function Get-MemoryDirectory {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $dir = Join-Path $repoRoot '.buildlog\tdat\memory'
    if (-not (Test-Path -LiteralPath $dir)) {
        [void](New-Item -ItemType Directory -Force -Path $dir)
    }
    return $dir
}

function Add-EngineeringMemory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][ValidateSet('verified','hypothesis','superseded','historical','authority')][string]$Kind,
        [Parameter(Mandatory=$true)][string]$Title,
        [Parameter(Mandatory=$true)][string]$Text,
        [string[]]$Tags = @(),
        [string]$Source = '',
        [string]$Commit = ''
    )
    if (-not $Commit) { $Commit = (& git rev-parse HEAD 2>$null).Trim() }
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
        Timestamp = (Get-Date -Format 'o')
    }
    $path = Join-Path (Get-MemoryDirectory) "$id.json"
    $tmp = "$path.tmp.$([Guid]::NewGuid().ToString('N'))"
    [IO.File]::WriteAllText($tmp, ($entry | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
    Move-Item -LiteralPath $tmp -Destination $path -Force
    return $entry
}

function Search-EngineeringMemory {
    [CmdletBinding()]
    param([string]$Query = '', [string]$Kind = '')
    $entries = [Collections.Generic.List[object]]::new()
    foreach ($file in @(Get-ChildItem -LiteralPath (Get-MemoryDirectory) -Filter 'memory-*.json' -File -ErrorAction SilentlyContinue)) {
        try {
            $entry = Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8 | ConvertFrom-Json
            $haystack = "$($entry.Id) $($entry.Kind) $($entry.Title) $($entry.Text) $(@($entry.Tags) -join ' ') $($entry.Source)".ToLowerInvariant()
            if ($Query -and $haystack -notlike "*$($Query.ToLowerInvariant())*") { continue }
            if ($Kind -and $entry.Kind -ne $Kind) { continue }
            $entries.Add($entry) | Out-Null
        } catch {}
    }
    return @($entries | Sort-Object Timestamp -Descending)
}

Export-ModuleMember -Function Add-EngineeringMemory,Search-EngineeringMemory
