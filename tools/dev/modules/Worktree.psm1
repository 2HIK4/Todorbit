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
                $reasons=[Collections.Generic.List[string]]::new()
                $inspectionFailed=$false
                $dirty=$false
                $unmerged=$false
                $active=$false
                $locked=$false
                $head=[string]$current['HEAD']
                if (-not (Test-Path -LiteralPath $path)) { $inspectionFailed=$true; $reasons.Add('Worktree path missing') }
                else {
                    $statusOutput=@(& git -C $path status --porcelain 2>&1)
                    if ($LASTEXITCODE -ne 0) { $inspectionFailed=$true; $reasons.Add('Git inspection failed') }
                    else { $dirty=[bool]$statusOutput }
                    $mergedRefs=@(& git -C $repoRoot branch -r --contains $head 2>&1)
                    if ($LASTEXITCODE -ne 0) { $inspectionFailed=$true; $reasons.Add('Integration inspection failed') }
                    elseif ($branch -notmatch '^\(detached\)$' -and @($mergedRefs).Count -eq 0) { $unmerged=$true; $reasons.Add('Head is not contained by a remote branch') }
                    $lockRoot=Join-Path $repoRoot '.buildlog\locks'
                    if (Test-Path -LiteralPath $lockRoot) {
                        foreach ($lockFile in Get-ChildItem -LiteralPath $lockRoot -Filter *.lock -File -ErrorAction SilentlyContinue) {
                            try {
                                $owner=Get-Content -LiteralPath $lockFile.FullName -Raw|ConvertFrom-Json
                                if ([string]$owner.Worktree -eq $path) { $locked=$true;$active=$true;$reasons.Add('Active repository lock') }
                            } catch { $locked=$true;$reasons.Add('Unreadable lock file') }
                        }
                    }
                }
                if ($dirty) {$reasons.Add('Dirty worktree')}
                $protected = ($branch -match '/(main|master|stable)$|^main$|^master$')
                if ($protected) {$reasons.Add('Protected branch')}
                if ($unmerged) {$reasons.Add('Unmerged work')}
                if ($active) {$reasons.Add('Active agent worktree')}
                if ($locked) {$reasons.Add('Locked worktree')}
                if ($inspectionFailed) {$reasons.Add('Ownership or integration unknown')}
                $preserve=($dirty -or $protected -or $unmerged -or $active -or $locked -or $inspectionFailed -or $reasons.Count -gt 0)
                $worktrees.Add([pscustomobject]@{
                    Path=$path
                    Branch=$branch
                    Head=$current['HEAD']
                    Dirty=$dirty
                    Protected=$protected
                    Unmerged=$unmerged
                    Active=$active
                    Locked=$locked
                    PreservationReasons=@($reasons)
                    CleanupAction=if ($preserve) {'Preserve'} else {'Review before removal'}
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
