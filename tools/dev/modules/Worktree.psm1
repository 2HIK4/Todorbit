# Read-only preservation planning. Cleanup authorization stays outside this module.
$ErrorActionPreference = 'Stop'

function Test-LiveResourceLock($LockFile, [string]$Worktree) {
    $owner = Get-Content -LiteralPath $LockFile.FullName -Raw | ConvertFrom-Json
    if (-not $owner.PID -or -not $owner.Worktree) { throw 'Resource lock lacks owner identity.' }
    if ([IO.Path]::GetFullPath([string]$owner.Worktree) -ine $Worktree) { return $false }
    return [bool](Get-Process -Id $owner.PID -ErrorAction SilentlyContinue)
}

function Get-ConservativeWorktreePlan {
    [CmdletBinding()]
    param([switch]$Json)
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $output = @(& git -C $repoRoot -c core.quotePath=false worktree list --porcelain)
    if ($LASTEXITCODE -ne 0) { throw 'Worktree inventory could not be established.' }
    $records = ($output -join [Environment]::NewLine) -split '(?:\r?\n){2,}'
    $globalLocks = Join-Path ([IO.Path]::GetTempPath()) 'todorbit_global_locks'
    $worktrees = foreach ($record in $records) {
        $fields = @{}
        foreach ($line in ($record -split '\r?\n')) {
            if ($line -match '^(\S+)(?: (.*))?$') { $fields[$Matches[1]] = $Matches[2] }
        }
        if (-not $fields['worktree']) { continue }
        $path = $fields['worktree']
        $branch = if ($fields['branch']) { $fields['branch'] -replace '^refs/heads/', '' } else { '(detached)' }
        $reasons = [Collections.Generic.List[string]]::new()
        $dirty = $false
        $unmerged = $false
        $active = $false
        $locked = $fields.ContainsKey('locked')
        $protected = $branch -match '^(main|master|stable|feature/todorbit-beta27-refinement)$'
        if ($protected) { $reasons.Add('Protected branch') }
        if ($locked) { $reasons.Add('Git administrative lock') }
        if ($fields.ContainsKey('prunable')) { $reasons.Add('Git registration requires recovery review') }
        try {
            $canonical = [IO.Path]::GetFullPath($path)
            if (-not (Test-Path -LiteralPath $canonical -PathType Container)) { throw 'Worktree path missing.' }
            $top = & git -C $canonical rev-parse --show-toplevel
            if ($LASTEXITCODE -ne 0 -or [IO.Path]::GetFullPath($top) -ine $canonical) { throw 'Worktree identity is uncertain.' }
            $changes = @(& git -C $canonical status --porcelain)
            if ($LASTEXITCODE -ne 0) { throw 'Git status failed.' }
            $dirty = $changes.Count -gt 0
            if ($dirty) { $reasons.Add('Dirty worktree') }
            $refs = @(& git -C $repoRoot branch -r --contains $fields['HEAD'])
            if ($LASTEXITCODE -ne 0) { throw 'Integration inspection failed.' }
            $unmerged = $refs.Count -eq 0
            if ($unmerged) { $reasons.Add('Head is absent from fetched remote branches') }
            foreach ($directory in @((Join-Path $canonical '.buildlog/locks'), $globalLocks)) {
                if (-not (Test-Path -LiteralPath $directory)) { continue }
                foreach ($file in Get-ChildItem -LiteralPath $directory -Filter '*.lock' -File) {
                    if (Test-LiveResourceLock $file $canonical) { $active = $true; $locked = $true }
                }
            }
            $stateLocks = Join-Path $canonical '.buildlog/tdat/state-locks'
            if (Test-Path -LiteralPath $stateLocks) {
                foreach ($file in Get-ChildItem -LiteralPath $stateLocks -Filter '*.lock' -File) {
                    try {
                        $handle = [IO.File]::Open($file.FullName, 'Open', 'Read', 'ReadWrite')
                        $handle.Dispose()
                    } catch [IO.IOException] { $active = $true; $locked = $true }
                }
            }
        } catch {
            $reasons.Add("Inspection incomplete: $($_.Exception.Message)")
        }
        if ($active) { $reasons.Add('Active TDAT lock') }
        $reasons.Add('Recovery evidence requires explicit reconciliation before removal')
        [pscustomobject]@{
            Path=$path; Branch=$branch; Head=$fields['HEAD']; Dirty=$dirty; Protected=$protected
            Unmerged=$unmerged; Active=$active; Locked=$locked; PreservationReasons=@($reasons)
            CleanupAction='Preserve'
        }
    }
    $plan = [pscustomobject]@{
        Timestamp=(Get-Date -Format o); Repository=$repoRoot; Worktrees=@($worktrees)
        CleanupAllowed=$false; Rationale='Recovery and removal require the manual worktree lifecycle.'
    }
    if ($Json) { return ($plan | ConvertTo-Json -Depth 8) }
    return $plan
}

Export-ModuleMember -Function Get-ConservativeWorktreePlan
