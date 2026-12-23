import Testing
@testable import ComposeKernelClaimKit

/// Correct answers flagged, wrong answers caught and neighbours read, per blind set, on the released tree. The README
/// says when each set was measured: set 1 was tuned on; sets 2 and 3 were measured once on the first release
/// candidate and were spent by the fixes after it; set 4 was written after those fixes and measured once on the
/// third candidate, set 5 after the fixes set 4 led to, measured once on the fourth; each was spent by the fixes after
/// it. Set 6 was written after the last change (only pronoun and yes/no replies borrow from the question) and measured
/// once on the released tree: its numbers are the release's unseen figures, and nothing was tuned on it.
struct BlindTests {
    @Test(arguments: [("set1", 0, 10), ("set2", 0, 9), ("set3", 0, 9), ("set4", 0, 8), ("set5", 0, 8), ("set6", 0, 6)])
    func set(name: String, flaggedCorrect: Int, caught: Int) throws {
        let items = try Blind.load(name)
        #expect(items.count == 50)
        let flagged = items.filter { $0.kind == "correct" && !Blind.report($0).flagged.isEmpty }.map(\.id)
        #expect(flagged.count == flaggedCorrect, "\(name) flagged \(flagged)")
        #expect(items.filter { $0.kind == "wrong" && !Blind.report($0).flagged.isEmpty }.count == caught, "\(name)")
        let read = items.filter { $0.kind == "neighbour" && !Blind.report($0).findings.isEmpty }.map(\.id)
        #expect(read.isEmpty, "\(name) read \(read)")
    }
}
