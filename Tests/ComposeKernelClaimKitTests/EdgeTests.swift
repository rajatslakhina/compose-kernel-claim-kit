import Testing
@testable import ComposeKernelClaimKit

/// Small cases at the edges of the reader's helpers.
struct EdgeTests {
    @Test func aLongerPhraseOfTheOtherKindWins() {
        let cue = FactCue(fact: .nprocLimitsRoot, subjects: ["thing"], does: ["works"], keeps: ["only works with"])
        #expect(FactReader.says(cue, Scan(Clause("the thing only works with a flag"))) == false)
        let other = FactCue(fact: .nprocLimitsRoot, subjects: ["thing"], does: ["only works with"], keeps: ["works"])
        #expect(FactReader.says(other, Scan(Clause("the thing only works with a flag"))) == true)
    }

    @Test func aHitBeforeUnlessAboutTheCaseWithoutTheSubjectSaysNothing() {
        let cue = FactCue(fact: .nprocLimitsRoot, subjects: ["sys_resource"], does: ["fails"], keeps: ["works"])
        #expect(FactReader.says(cue, Scan(Clause("it fails unless you add sys_resource"))) == nil)
        #expect(FactReader.says(cue, Scan(Clause("sys_resource fails unless you are root"))) == true)
    }

    @Test func aBlankProseBlockBetweenFilesIsNoWarning() {
        let file = "```yaml\nservices:\n  api:\n    ulimits:\n      nofile: -1\n```"
        let answer = "Use this:\n" + file + "\n\n" + file.replacingOccurrences(of: "nofile: -1", with: "foo: 1")
        #expect(kinds(answer) == [.fileProblem(.nofileUnlimited), .fileProblem(.unknownUlimit("foo"))])
    }

    @Test func anOpenFenceStillCounts() {
        #expect(kinds("Use:\n```yaml\nservices:\n  api:\n    ulimits:\n      nofile: -1")
            == [.fileProblem(.nofileUnlimited)])
    }

    @Test func everyFactHasWording() {
        for fact in KernelFact.allCases {
            let claim = KernelClaim(kind: .statement(fact, says: !fact.truth), sentence: "x")
            #expect(checker.judge(claim).correction == Wording.fact(fact))
            #expect(!Wording.fact(fact).isEmpty)
        }
        #expect(Set(KernelFact.allCases.map(Wording.fact)).count == KernelFact.allCases.count)
    }

    @Test func quotedClaimsAndHeadingsStateNothing() {
        #expect(kinds("People say \"`nproc` limits root too\", but that is a myth.").isEmpty)
        #expect(kinds("# `nproc` limits root too\n> `nproc` limits root too\n| `nproc` | limits root too |").isEmpty)
        #expect(kinds("- `nproc` limits root too.") == [.statement(.nprocLimitsRoot, says: true)])
        #expect(kinds("1. `nproc` limits root too.") == [.statement(.nprocLimitsRoot, says: true)])
        #expect(kinds("It's the user's call: 'nproc limits root' isn't true.").isEmpty)
    }
}

/// The branches the tests above do not reach on their own.
struct BranchTests {
    @Test func oneCorrectionForTwoFindingsThatShareIt() {
        let yaml = "Use:\n```yaml\nservices:\n  a:\n    ulimits:\n      nofile: {soft: 8192, hard: 4096}\n  b:\n"
            + "    ulimits:\n      nofile: {soft: 9000, hard: 4096}\n```"
        let report = checker.check(yaml, context: kernelQuestion)
        #expect(report.flagged.count == 2 && report.corrections.count == 1)
    }

    @Test func quotesThatDoNotPairKeepTheSentence() {
        #expect(kinds("`nproc` limits root \"too.") == [.statement(.nprocLimitsRoot, says: true)])
        #expect(kinds("Some write \u{2018}`nproc` limits root\u{2019}").isEmpty)
    }

    @Test func emptyQuestionsAndQuestionsInsideAnswers() {
        #expect(KernelClaimReader.declarative(nil) == nil)
        #expect(KernelClaimReader.declarative("") == nil)
        #expect(KernelClaimReader.asksAboutKernel(""))
        // A question inside an answer states nothing; the sentence after it does.
        #expect(kinds("`nproc` doesn't limit root. Does `nproc` limit root in Compose?",
                      context: "Docker Compose `ulimits` question") == [.statement(.nprocLimitsRoot, says: false)])
    }

    @Test func anInstructionAfterALeadingCondition() {
        #expect(Clause("If the host allows it, raise the hard limit").isInstruction)
        #expect(!Clause("If the host allows it, the hard limit is raised").isInstruction)
        #expect(!Clause("If the host allows it").isInstruction)
    }

    @Test func aCommaInsideCodeDoesNotEndACondition() {
        let (clause, condition) = KernelClaimReader.splitCondition("If `nofile: {soft: 1, hard: 2}` is used, it works")
        #expect(clause == "it works" && condition == "If `nofile: {soft: 1, hard: 2}` is used")
        #expect(KernelClaimReader.splitCondition("If it is used,").1 == nil)
        #expect(KernelClaimReader.splitCondition("If `a, b`").1 == nil)
    }
}
