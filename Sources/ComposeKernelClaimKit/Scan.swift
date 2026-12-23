import Foundation

/// A clause ready for matching: its words folded with code marks removed, and where each code span sits in them.
struct Scan {
    let clause: Clause
    let plain: String
    let codes: [(code: String, range: Range<String.Index>)]

    init(_ clause: Clause) {
        self.clause = clause
        var plain = ""
        var offsets: [(code: String, span: Range<Int>)] = []
        for piece in Sentences.pieces(clause.text) {
            let folded = piece.text.folded
            if piece.isCode { offsets.append((piece.text, plain.count..<plain.count + folded.count)) }
            plain += folded
        }
        codes = offsets.map { code, span in
            let start = plain.index(plain.startIndex, offsetBy: span.lowerBound)
            return (code, start..<plain.index(start, offsetBy: span.count))
        }
        self.plain = plain
    }

    func inCode(_ index: String.Index) -> Bool {
        codes.contains { $0.range.contains(index) }
    }

    /// The first place a phrase occurs as words, starting in prose unless `code` allows code too.
    func position(of phrase: String, code: Bool = false) -> String.Index? {
        var start = plain.startIndex
        while start < plain.endIndex, let range = plain.range(of: phrase, range: start..<plain.endIndex) {
            if Words.bounded(plain, range, phrase), code || !inCode(range.lowerBound) { return range.lowerBound }
            start = plain.index(after: range.lowerBound)
        }
        return nil
    }

    /// The earliest of the phrases found, and which.
    func match(_ phrases: [String], code: Bool = false) -> (position: String.Index, phrase: String)? {
        phrases.compactMap { phrase in position(of: phrase, code: code).map { ($0, phrase) } }
            .min { $0.0 < $1.0 }
    }

    /// A negation just before `index`: "does not strip", "isn't kept", "never expands".
    func negated(before index: String.Index) -> Bool {
        var words = plain[..<index].split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: .punctuationCharacters) }
        while let last = words.last, ["actually", "really", "always", "ever", "even", "necessarily", "just", "a", "an",
                                      "the", "be", "get", "being", "simply", "at", "all"].contains(last) {
            words.removeLast()
        }
        guard let last = words.last else { return false }
        return ["not", "never", "cannot", "no", "nor"].contains(last) || last.hasSuffix("n't")
    }

    /// Whether a phrase found at `index` is turned round: a negation just before it or inside it turns it; `nil`
    /// when the clause holds any other negation, which leaves it unsaid.
    func turned(at index: String.Index, words: String, ignoring: Int = 0) -> Bool? {
        let before = negated(before: index)
        let inside = Sentences.negationCount(words)
        guard Sentences.negationCount(clause.prose) - ignoring == (before ? 1 : 0) + inside else { return nil }
        return before != (inside % 2 == 1)
    }

    /// A word of expectation or supposition before `index`.
    func hypothetical(before index: String.Index) -> Bool {
        Words.containsAny(String(plain[..<index]), Clause.hypotheticals)
    }
}
