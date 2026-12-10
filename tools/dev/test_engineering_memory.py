"""Exercise shared engineering memory without touching the host repository."""
from tools.dev.test_task_orchestration import TdatFixture


class TestEngineeringMemory(TdatFixture):
    def test_manual_hypotheses_cannot_be_promoted_or_leak_sensitive_metadata(self):
        added = self.dev("memory", "add", "Review claim", "-Feature", "Synthetic unverified evidence")
        self.assertEqual(added["Kind"], "hypothesis")
        rejected = self.dev("memory", "add", "password=synthetic", "-Feature", "Safe body", code=1)
        self.assertIn("Sensitive content", rejected["Message"])
        self.run_ps("""
Import-Module ./tools/dev/modules/Memory.psm1 -DisableNameChecking
foreach ($case in @(
    @{Kind='verified'; Title='Fake verified'; Text='Unsupported'; Source='manual'},
    @{Title='Fake proof'; Text='Unsupported'; ProvenanceValidated=$true},
    @{Title='Bad provenance'; Text='Unsupported'; Commit='nonexistent'},
    @{Title='Bad supersession'; Text='Unsupported'; Supersedes='missing'}
)) {
    $rejected=$false
    try { Add-EngineeringMemory @case } catch { $rejected=$true }
    if (-not $rejected) { throw 'Untrusted memory input was accepted' }
}
""")

    def test_shared_hypothesis_and_validated_supersession(self):
        self.git("worktree", "add", "--detach", ".buildlog/linked", "HEAD")
        self.run_ps("""
Import-Module ./tools/dev/modules/Memory.psm1 -DisableNameChecking
$old=Add-EngineeringMemory -Title 'Initial fixture' -Text 'Initial hypothesis'
$new=Add-EngineeringMemory -Title 'Revised fixture' -Text 'Updated hypothesis' -Supersedes $old.Id
try {
    Add-EngineeringMemory -Title 'Competing revision' -Text 'Another hypothesis' -Supersedes $old.Id
    throw 'Duplicate predecessor accepted'
} catch { if ($_.Exception.Message -notmatch 'unsuperseded') { throw } }
Remove-Module Memory
Import-Module ./.buildlog/linked/tools/dev/modules/Memory.psm1 -DisableNameChecking
$visible=@(Search-EngineeringMemory -Query 'Revised fixture')
if ($visible.Count -ne 1 -or $visible[0].Id -ne $new.Id) { throw 'Linked checkout did not see common memory' }
""")
