# Live reconciliation extends the same release plan and lock as simulation.
function Initialize-ReleaseLive {
    param([string]$Track, [string]$Version, [int]$Build, [string]$BaselineTag,
          [string]$NotesPath, [switch]$SmartImport)
    if ($Track -notin @('Stable','Experimental') -or $Build -le 0 -or
        $Version -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+(?:-[a-z0-9]+(?:[.-][a-z0-9]+)*)?$' -or
        $BaselineTag -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+(?:-[a-z0-9]+(?:[.-][a-z0-9]+)*)?$' -or
        $BaselineTag -eq "v$Version" -or ($Track -eq 'Stable') -eq $Version.Contains('-') -or
        ($Track -eq 'Stable') -eq $BaselineTag.Contains('-') -or
        $NotesPath -cnotmatch '\Adocs/[a-zA-Z0-9][a-zA-Z0-9_.-]*\.md\z') {
        throw 'Use a public track, exact version/build, prior same-channel -BaselineRef v<tag>, and tracked -ReleaseNotesPath docs/<notes>.md.'
    }
    $context = Get-ReleaseEvidenceContext
    if ($context.Dirty) { throw 'Initiate from the clean release source checkout.' }
    $pubspec = Get-Content -LiteralPath (Join-Path $context.Root 'pubspec.yaml') -Raw
    $expected = [regex]::Escape("$Version+$Build")
    if ($pubspec -notmatch "(?m)^version:\s*$expected\s*$") { throw 'The release identity must match pubspec.yaml.' }
    & git.exe -C $context.Root cat-file -e "HEAD:$NotesPath"
    if ($LASTEXITCODE -ne 0) { throw 'The release notes must exist in the committed candidate.' }
    $live = [pscustomobject]@{
        SchemaVersion=1
        Inputs=[pscustomobject]@{ BaselineTag=$BaselineTag; NotesPath=$NotesPath; SmartImport=[bool]$SmartImport }
        Promotion=$null; LocalGates=$null; Signing=$null; Snapshot=$null
        KnownRuns=[pscustomobject]@{}; KnownPublication=$null; Baseline=$null; History=@()
        LastObservedAt=$null
    }
    $lock = Enter-ReleaseLock "live-$Track-$Version"
    try {
        foreach ($file in @(Get-ChildItem -LiteralPath (Get-ReleaseStatePath) -Filter 'release-*.json' -File -ErrorAction SilentlyContinue)) {
            $candidate = Get-ReleasePlan $file.BaseName
            if (-not $candidate.Live -or $candidate.Track -ne $Track -or $candidate.Version -ne $Version) { continue }
            if ($candidate.SourceCommit -ne $context.Head -or $candidate.Build -ne $Build -or
                $candidate.Live.Inputs.BaselineTag -cne $BaselineTag -or
                $candidate.Live.Inputs.NotesPath -cne $NotesPath -or
                $candidate.Live.Inputs.SmartImport -ne [bool]$SmartImport) {
                throw "Release tag v$Version is already bound to plan $($candidate.Id) with different inputs. Preserve that plan for reconciliation."
            }
            return $candidate
        }
        return New-ReleasePlan -Track $Track -Version $Version -Build $Build -Live $live
    } finally { $lock.Dispose() }
}

function Get-ReleaseLiveReport($Plan, [switch]$Detailed) {
    $live = $Plan.Live
    $snapshot = $live.Snapshot
    $status = if ($snapshot) { $snapshot.State } else { 'Pending' }
    $summary = [pscustomobject]@{
        SchemaVersion=1; Mode='LiveObservation'; ReleaseId=$Plan.Id; Revision=$Plan.Revision
        SourceCommit=$Plan.SourceCommit; Track=$Plan.Track; Version=$Plan.Version; Build=$Plan.Build
        ObservedStatus=$status; LastObservedAt=$live.LastObservedAt
        LastCompleted=$snapshot.LastCompleted; Next=$snapshot.Next; Publication=$snapshot.Publication
        RemoteQueries=$snapshot.RemoteQueries; AcceptanceTemplate=$snapshot.AcceptanceTemplate
        DispatchInputs=$snapshot.DispatchInputs
        Promotion=$snapshot.Promotion; Runs=$snapshot.Runs; Approvals=$snapshot.Approvals
        Gates=@($snapshot.Gates | ForEach-Object { [pscustomobject]@{ Gate=$_.Gate; Status=$_.Status; Category=$_.Category } })
        FinalReceipt=$snapshot.Receipt; ProductionAuthorized=$false
        ResumeCommand=".\dev.cmd release resume $($Plan.Id)"
    }
    if ($Detailed) {
        $summary | Add-Member -NotePropertyMembers @{ Snapshot=$snapshot; History=$live.History; Inputs=$live.Inputs; KnownRuns=$live.KnownRuns }
    }
    return $summary
}

function Set-ReleaseLiveSigning($Result) {
    if ($Result.Status -ne 'Passed') { return }
    $plan = Get-ReleasePlan $Result.ReleaseId
    if (-not $plan.Live) { return }
    $lock = Enter-ReleaseLock $plan.Id
    try {
        $plan = Get-ReleasePlan $plan.Id
        $context = Get-ReleaseEvidenceContext
        if ($context.Dirty -or $context.Fingerprint -cne $Result.InputFingerprint) {
            throw 'The release source or configuration changed before signing evidence could be checkpointed.'
        }
        if ($plan.Track -eq 'Stable' -and $Result.StableBaselineTag -cne $plan.Live.Inputs.BaselineTag) {
            throw 'The signer baseline differs from the bound Stable donor. Preserve the observed state and investigate.'
        }
        $plan.Live.Signing = $Result
        [void](Save-ReleaseState $plan)
    } finally { $lock.Dispose() }
}

function Resume-ReleaseLive {
    param([string]$ReleaseId, [int]$ExpectedRevision, [int]$PullRequest, [string]$PromotionHead)
    $lock = Enter-ReleaseLock $ReleaseId
    try {
        $plan = Get-ReleasePlan $ReleaseId
        if (-not $plan.Live -or $plan.Live.SchemaVersion -ne 1) { throw 'A supported live release plan is required.' }
        if ($ExpectedRevision -gt 0 -and $ExpectedRevision -ne $plan.Revision) { throw 'Release revision conflict.' }
        $live = $plan.Live
        if ($PullRequest -or $PromotionHead) {
            if ($PullRequest -le 0 -or $PromotionHead -cnotmatch '\A[a-f0-9]{40}\z') {
                throw 'Supply both -PullRequest and the exact 40-character -PromotionHead.'
            }
            if ($live.Promotion -and $live.Promotion.Number -ne $PullRequest) {
                throw 'Another promotion PR is already bound. Preserve it and investigate.'
            }
            if ($live.Promotion -and $live.Promotion.Head -cne $PromotionHead) {
                $observations = @($live.Snapshot) + @($live.History | ForEach-Object { $_.Snapshot })
                $boundObservations = @($observations | Where-Object {
                    $_.Promotion.Number -eq $live.Promotion.Number -and $_.Promotion.Head -ceq $live.Promotion.Head
                })
                $lastBound = if ($boundObservations.Count) {
                    if ($boundObservations[0] -eq $live.Snapshot) { $boundObservations[0] }
                    else { $boundObservations[-1] }
                }
                $previousApproval = @($boundObservations | Where-Object { $_.Approvals.promote }).Count -gt 0
                if ($ExpectedRevision -ne $plan.Revision -or $lastBound.Promotion.State -ne 'open' -or
                    $previousApproval -or $live.KnownPublication.State -eq 'Published') {
                    throw 'A new head requires the current -ExpectedRevision and an open, unapproved PR before publication.'
                }
            }
        }

        $context = Get-ReleaseEvidenceContext
        if ($context.Dirty -or $context.Head -cne $plan.SourceCommit) {
            throw 'Resume on the clean, exact candidate source checkout. Status remains available by release ID.'
        }
        $config = $live.LocalGates.'Package configuration'
        $checkLog = if ($config.ReceiptId -cmatch '\Apackage-configuration-[a-f0-9]{32}\.log\z') {
            Join-Path $context.Root ".buildlog/tdat/release-checks/$($config.ReceiptId)"
        }
        if (-not $checkLog -or -not (Test-ReleaseCanonicalPath $checkLog $context.Root) -or
            -not (Test-Path -LiteralPath $checkLog -PathType Leaf) -or
            $config.Status -ne 'Passed' -or $config.EvidenceFingerprint -cne $context.Fingerprint -or
            $config.ReceiptHash -cne (Get-ReleaseFileHash $checkLog)) {
            $config = Get-ReleasePackageEvidence $plan $context
        }
        $gates = [ordered]@{
            Governance=(Get-ReleaseGovernanceEvidence)
            'Changed verification'=(Get-ReleaseChangedEvidence)
            'Package configuration'=$config
        }
        $live.LocalGates = [pscustomobject]@{}
        foreach ($gate in $gates.GetEnumerator()) {
            $evidence = $gate.Value
            $live.LocalGates | Add-Member -NotePropertyName $gate.Key -NotePropertyValue ([pscustomobject]@{
                Status=$evidence.Status; ReceiptId=$evidence.ReceiptId; ReceiptHash=$evidence.ReceiptHash
                EvidenceFingerprint=$evidence.EvidenceFingerprint
            })
        }
        $staleSigning = $false
        if ($live.Signing) {
            $staleSigning = $live.Signing.InputFingerprint -cne $context.Fingerprint -or
                @($live.Signing.Checks).Count -ne 8
            foreach ($check in $live.Signing.Checks) {
                if (-not $check.Log -or -not (Test-ReleaseCanonicalPath $check.Log $context.Root) -or
                    -not (Test-Path -LiteralPath $check.Log -PathType Leaf) -or
                    $check.LogSha256 -cne (Get-ReleaseFileHash $check.Log)) {
                    $staleSigning = $true
                    break
                }
            }
        }
        if ($staleSigning) {
            $plan.Journal = @($plan.Journal) + [pscustomobject]@{
                Timestamp=(Get-Date -Format o); Event='signing-evidence-stale'; Evidence=$live.Signing; External=$false
            }
            $live.Signing = $null
        }
        # Snapshot inputs before making bounded, read-only observations.
        $plan = Save-ReleaseState $plan
        $path = Join-Path (Get-ReleaseStatePath) "$ReleaseId.json"
        $python = (Get-Command python.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
        $options = @{ FilePath=$python; Arguments=@('tools/dev/release_live.py',$path); WorkingDirectory=$context.Root
            RepoRoot=$context.Root; TimeoutSeconds=150; InactivityTimeoutSeconds=150 }
        if ($PullRequest) { $options.Arguments += @([string]$PullRequest,$PromotionHead) }
        $result = Invoke-BoundedProcess @options
        $newSnapshot = if ($result.Status -eq 'PASS') { ConvertFrom-Json -InputObject $result.Output }
        if (-not $newSnapshot -or (Get-ReleaseEvidenceContext).Fingerprint -cne $context.Fingerprint) {
            $newSnapshot = [pscustomobject]@{
                State='Blocked'; LastCompleted=$null; Receipt=$null; Gates=@(); Runs=[pscustomobject]@{}
                Next=[pscustomobject]@{
                    Category='Infrastructure'; Reason='The bounded observer stopped or release inputs changed.'
                    Log=$result.LogFile
                    Action='Inspect the retained process result and resume on the clean exact candidate.'
                    Expected='A complete current observation.'; Resume=".\dev.cmd release resume $ReleaseId"
                }
            }
        }
        $validatedRequest = $PullRequest -and $newSnapshot.Promotion.Number -eq $PullRequest -and
            $newSnapshot.Promotion.Head -ceq $PromotionHead
        if ($validatedRequest -or (-not $live.Promotion -and $newSnapshot.Promotion.ApprovalFingerprint)) {
            $live.Promotion = [pscustomobject]@{ Number=$newSnapshot.Promotion.Number; Head=$newSnapshot.Promotion.Head }
        }
        if ($newSnapshot.Baseline) { $live.Baseline = $newSnapshot.Baseline }
        if ($newSnapshot.Publication.Id) { $live.KnownPublication = $newSnapshot.Publication }
        foreach ($run in $newSnapshot.Runs.PSObject.Properties) {
            if ($run.Value.RunId) { $live.KnownRuns | Add-Member -Force -NotePropertyName $run.Name -NotePropertyValue $run.Value }
        }
        $before = ConvertTo-Json -InputObject $live.Snapshot -Depth 25 -Compress
        $after = ConvertTo-Json -InputObject $newSnapshot -Depth 25 -Compress
        if ($before -cne $after -and $live.Snapshot) {
            $live.History = @($live.History) + [pscustomobject]@{ At=$live.LastObservedAt; Snapshot=$live.Snapshot }
        }
        $live.Snapshot = $newSnapshot
        $live.LastObservedAt = Get-Date -Format o
        $plan = Save-ReleaseState $plan
        Get-ReleaseLiveReport $plan
    } finally { $lock.Dispose() }
}
