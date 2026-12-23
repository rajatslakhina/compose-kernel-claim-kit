import Testing
@testable import ComposeKernelClaimKit

/// A conversation checked turn by turn.
struct LedgerTests {
    let mistake = "`nproc` limits root processes too."

    @Test func aRepeatedMistakeIsMarked() async {
        let ledger = KernelLedger()
        let first = await ledger.review(mistake, context: kernelQuestion)
        #expect(first.flagged.count == 1 && first.repeatedCount == 0)
        let second = await ledger.review("Again, " + mistake, context: "Anything else?")
        #expect(second.flagged.count == 1 && second.repeatedCount == 1)
        #expect(second.flagged.first?.isRepeated == true)
        // A later turn not about these keys keeps only a repeated mistake.
        let aside = await ledger.review("Also, `nproc` limits root processes too, and the build is green.",
                                        context: "Thanks!")
        #expect(aside.findings.count == 1)
        let stats = await ledger.statistics
        #expect(stats == KernelLedger.Statistics(reviews: 3, claims: 3, flagged: 3, repeated: 2))
    }

    @Test func aTurnWithoutItsOwnMarkerKeepsOnlyRepeats() async {
        let ledger = KernelLedger()
        let file = "Use:\n```yaml\nservices:\n  api:\n    ulimits:\n      nofile: -1\n```"
        _ = await ledger.review(file, context: kernelQuestion)
        let again = await ledger.review(file, context: kernelQuestion)
        #expect(again.repeatedCount == 1)
        // A claim that holds, in a turn that names neither Docker nor Compose, is dropped.
        let held = await ledger.review("By the way, `nproc` doesn't limit root.", context: "Thanks!")
        #expect(held.findings.isEmpty)
    }

    @Test func forgetStartsOver() async {
        let ledger = KernelLedger(checker: KernelClaimChecker())
        _ = await ledger.review(mistake, context: kernelQuestion)
        await ledger.forget()
        let again = await ledger.review(mistake, context: kernelQuestion)
        #expect(again.repeatedCount == 0)
        let quiet = await ledger.review("Thanks.", context: "")
        #expect(quiet.verdict == .noClaims)
    }

    @Test func reportsSayWhatTheyHold() {
        let verified = checker.check("`/dev/shm` is emptied by `docker compose restart`.", context: kernelQuestion)
        #expect(verified.verdict == .verified && verified.flagged.isEmpty && verified.corrections.isEmpty)
        #expect(verified.summary == "verified: 1 claim(s), 0 wrong")
        #expect(KernelReport(findings: []).verdict == .noClaims)
        #expect(KernelFinding.Severity.holds < .wrong)
        let claim = KernelClaim(kind: .statement(.nprocLimitsRoot, says: false), sentence: "x")
        #expect(checker.judge(claim).severity == .holds)
        #expect(KernelClaimReader().claims(in: "x", scene: KernelScene()).isEmpty)
    }
}
