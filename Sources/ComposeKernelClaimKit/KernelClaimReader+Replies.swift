extension KernelClaimReader {
    /// Words that answer yes on their own, also before more words ("Yes it does").
    static let interjections = ["yes", "yep", "yeah", "correct", "right", "true", "exactly", "absolutely", "sure"]
    /// A pronoun and an auxiliary: a yes only as the whole reply or before punctuation ("It does.", not "It's not").
    static let affirmations = ["it does", "they do", "it is", "they are", "it will", "they will", "it can", "they can",
                               "it has", "they have", "it's", "they're", "there is", "there are"]
    /// Checked first: "it is not" starts like "it is".
    static let denials = ["no", "nope", "false", "it doesn't", "it does not", "they don't", "they do not", "it isn't",
                          "it is not", "they aren't", "they are not", "it won't", "it will not", "it can't",
                          "it cannot", "they can't", "they won't", "it hasn't", "they haven't", "not at all", "never",
                          "not really", "there isn't", "there is not", "there's no", "there aren't"]
    /// A reply with any of these is not a plain yes or no.
    static let hedges = ["depends", "not necessarily", "not always", "both", "either", "only if", "unless", "partly",
                         "sort of", "mostly", "usually", "sometimes", "yes and no", "and no", "if", "when",
                         "as long as", "provided", "except"]
    static let auxiliaries: Set<String> = ["do", "does", "did", "is", "are", "can", "will", "would", "has", "have",
                                           "was", "were"]
    static let stops: [String] = [",", ".", ":", ";", "!"]

    /// "They do." "No, it isn't.": a short reply that is a plain yes (`true`) or no (`false`).
    static func polarity(_ clause: String) -> Bool? {
        let text = clause.folded.trimmed
        guard text.split(separator: " ").count <= 7, !Words.containsAny(text, hedges) else { return nil }
        func opens(_ phrases: [String], before ends: [String]) -> Bool {
            phrases.contains { phrase in text == phrase || ends.contains { text.hasPrefix(phrase + $0) } }
        }
        if opens(denials, before: stops + [" "]) { return false }
        // A negation no denial matched ("Yes, but not with `privileged`") leaves it open.
        guard Sentences.negationCount(text) == 0 else { return nil }
        return opens(interjections, before: stops + [" "]) || opens(affirmations, before: stops) ? true : nil
    }

    /// The question's last sentence as a statement, when it is a plain yes/no question: "Do tmpfs contents survive
    /// `docker compose restart`?" states "tmpfs contents survive `docker compose restart`". A question with "or", or
    /// one that opens on a negation, is not.
    static func declarative(_ question: String?) -> String? {
        guard let question else { return nil }
        var ask = (Sentences.split(question.components(separatedBy: "\n")).last ?? question).trimmed
        // "Before we switch, does it change ...?": the question starts after a leading clause that is not a question.
        if let start = auxiliaries.compactMap({ ask.range(of: ", " + $0 + " ", options: .caseInsensitive)?.lowerBound })
            .min(), !auxiliaries.contains(String(ask.prefix { $0 != " " }).folded) {
            // "If I don't set `read_only`, can root write?" asks about the setting's absence: not read.
            guard !FactReader.negates(String(ask[..<start])) else { return nil }
            ask = String(ask[ask.index(start, offsetBy: 2)...])
        }
        var words = ask.split(separator: " ").map(String.init)
        // "Does X ..., and is Y ...?" asks two things.
        let second = auxiliaries.contains { aux in
            ask.folded.contains(", " + aux + " ") || ask.folded.contains(" and " + aux + " ")
        }
        guard ask.hasSuffix("?"), let first = words.first?.folded, auxiliaries.contains(first), !second,
              !Words.contains(Sentences.prose(ask), "or") else { return nil }
        if ["do", "does", "did"].contains(first) { words.removeFirst() }
        return normalized(unquoted(wrapped(String(words.joined(separator: " ").dropLast()))))
    }

    /// What a plain yes or no to the question states, when the reply states nothing itself. The whole question puts
    /// it in or out of scope (`network_mode: host`, history), and a question that asks about two facts gets none.
    static func answered(_ clause: String, question: String?) -> [FactReader.Statement] {
        guard let yes = polarity(clause), let ask = declarative(question), let question,
              !Words.containsAny(Sentences.plain(question), history) else { return [] }
        let read = FactReader.statements(Scan(Clause(ask)), condition: question, stated: question, sentence: ask)
        guard Set(read.map(\.fact)).count == 1 else { return [] }
        return read.map { FactReader.Statement(fact: $0.fact, says: $0.says == yes) }
    }
}
