/// The words that put a clause on one fact, and the words that say it happens or not.
///
/// A phrase that holds a negation of its own ("has no effect", "doesn't matter") is turned by it: list it with the
/// phrases of the opposite meaning, so that "has no effect" sits among the "applied" phrases and reads as "not
/// applied".
struct FactCue: Sendable {
    let fact: KernelFact
    /// One of these must occur (inline code counts) for the clause to be about the fact.
    let subjects: [String]
    /// Each group needs one of its phrases as well.
    var alsoNeeds: [[String]] = []
    /// Phrases saying it happens; a negation just before one turns it.
    let does: [String]
    /// Phrases saying it does not.
    let keeps: [String]
    /// A clause with any of these is about something else.
    var elsewhere: [String] = []
    /// A sentence with any of these, in any clause, is about something else (`network_mode: host` named in the
    /// clause before).
    var elsewhereInSentence: [String] = []
    /// The `does`/`keeps` phrases count inside inline code too (numbers such as `536870912`, `137`).
    var codeCounts = false
}
