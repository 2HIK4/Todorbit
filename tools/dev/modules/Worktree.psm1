# Conservative worktree discovery and cleanup planning for TDAT.
$ErrorActionPreference = 'Stop'

function Get-ConservativeWorktreePlan {
    [CmdletBinding()]
    param([switch]$Json)
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
    $lines = @(& git -C $repoRoot worktree list --porcelain 2>$null)
    $worktrees = [Collections.Generic.List[object]]::new()
    $current = @{}
    foreach ($line in (@($lines) + '')) {
        if ([string]::IsNullOrWhiteSpace($line)) {
            if ($current.Count -gt 0) {
                $path = [string]$current['worktree']
                $branch = [string]$current['branch']
                $dirty = if (Test-Path -LiteralPath $path) { [bool]@(& git -C $path status --porcelain 2>$null) } else { $false }
                $protected = ($branch -match '/(main|master|stable)$|^main$|^master$')
                $worktrees.Add([pscustomobject]@{
                    Path=$path
                    Branch=$branch
                    Head=$current['HEAD']
                    Dirty=$dirty
                    Protected=$protected
                    CleanupAction=if ($dirty -or $protected) {'Preserve'} else {'Review before removal'}
                }) | Out-Null
                $current = @{}
            }
        } elseif ($line -match '^worktree (.+)$') { $current['worktree']=$Matches[1] }
        elseif ($line -match '^HEAD ([0-9a-f]+)$') { $current['HEAD']=$Matches[1] }
        elseif ($line -match '^branch refs/heads/(.+)$') { $current['branch']=$Matches[1] }
        elseif ($line -eq 'detached') { $current['branch']='(detached)' }
    }
    $plan = [pscustomobject]@{
        Timestamp=(Get-Date -Format 'o')
        Repository=$repoRoot
        Worktrees=@($worktrees)
        CleanupAllowed=$false
        Rationale='Only explicitly verified, integrated and clean worktrees may be removed; this report never deletes anything.'
    }
    if ($Json) { return ($plan | ConvertTo-Json -Depth 8) }
    return $plan
}

Export-ModuleMember -Function Get-ConservativeWorktreePlan
