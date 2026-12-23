import Foundation

/// Reads which facts a clause states and whether it says Compose does each one.
enum FactReader {
    struct Statement: Hashable {
        let fact: KernelFact
        let says: Bool
    }

    /// `stated` is the clause's own leading condition ("If both are set, ..."): a word there that puts the clause
    /// elsewhere counts as much as one in the clause. `sentence` is the whole sentence: the topic words a cue also
    /// needs may sit in another of its clauses ("With `read_only: true` the root is locked, and volumes stay
    /// writable").
    /// `negatedBy` is the lead whose negation counts: the clause's own condition or a pronoun's antecedent, not the
    /// question a short reply leans on ("Why can't my service bind port 80?" asks about a failure; it does not
    /// describe a setting's absence).
    /// `asked` is the question a short reply leans on: its out-of-scope words count only for a clause that names
    /// no subject of its own ("That won't work." leans on the question entirely; "`ulimits` apply to exec" does not).
    static func statements(_ scan: Scan, condition: String?, stated: String? = nil,
                           sentence: String = "", negatedBy: String? = nil, asked: String? = nil) -> [Statement] {
        let around = Sentences.plain(condition ?? "")
        let lead = Sentences.plain(stated ?? "")
        let whole = Sentences.plain(sentence)
        // A clause that opens on a specific key or path of its own ("`/dev/shm` stays writable") is about that, not
        // about a subject it could borrow from the question or the clause before.
        let opening = scan.plain.prefix(while: { !$0.isWhitespace })
        let named = specificSubjects.filter { opening.hasPrefix($0) }
        // "`1` works": a clause that opens on code of its own is about that code; it borrows no subject.
        let openingCode = scan.codes.first { $0.range.lowerBound == scan.plain.startIndex }?.code.folded
            ?? (opening.allSatisfy { $0.isNumber || $0 == "," } && !opening.isEmpty ? String(opening) : nil)
        let question = Sentences.plain(asked ?? "")
        // "Without `read_only: true`, `/tmp` is writable": a lead that negates the cue's own words describes the
        // setting's absence, so the clause says nothing about the setting.
        let negatedLead = negates(negatedBy)
        return FactCue.all.compactMap { cue -> Statement? in
            guard !negatedLead || !((cue.subjects + cue.alsoNeeds.flatMap(\.self)).contains { lead.contains($0) }),
                  named.isEmpty || about(cue.subjects, scan, "") || cue.subjects.contains(where: named.contains),
                  openingCode == nil || about(cue.subjects, scan, ""),
                  about(cue.subjects, scan, "") || !Words.containsAny(question, cue.elsewhere),
                  about(cue.subjects, scan, around),
                  cue.alsoNeeds.allSatisfy({ about($0, scan, around) || about($0, Scan(Clause(whole)), "") }),
                  Scan(Clause(whole)).match(cue.elsewhereInSentence, code: true) == nil,
                  // "Without `SYS_RESOURCE`, ...": a negated lead says the setting that puts a cue elsewhere is absent.
                  scan.match(cue.elsewhere, code: true) == nil, negatedLead || !Words.containsAny(lead, cue.elsewhere)
            else {
                return nil
            }
            return says(cue, scan).map { Statement(fact: cue.fact, says: $0) }
        }
    }

    /// A leading condition that negates what it names: "without ...", "unless ...", "if you don't set ...",
    /// "with `privileged: false`".
    static func negates(_ lead: String?) -> Bool {
        guard let lead else { return false }
        let text = KernelClaimReader.normalized(lead)
        let plain = Sentences.plain(text)
        return Sentences.negationCount(Sentences.prose(text)) > 0 || Words.containsAny(plain, ["without", "unless"])
            || plain.contains(": false") || plain.contains("=false")
    }

    /// Subjects that name a key, a path or a flag: `/dev/shm`, `cap_drop`, `user:`.
    static let specificSubjects: Set<String> = Set(FactCue.all.flatMap(\.subjects).filter { subject in
        subject.hasPrefix("/") || subject.contains("_") || subject.hasSuffix(":")
    })

    /// One of the phrases occurs in the clause (code counts) or in its leading condition. A phrase that starts with
    /// a symbol (`-1`, `--compatibility`) counts anywhere, inside a longer code span too.
    static func about(_ phrases: [String], _ scan: Scan, _ around: String) -> Bool {
        scan.match(phrases, code: true) != nil || Words.containsAny(around, phrases)
            || phrases.contains { phrase in
                phrase.first.map { !$0.isLetter && !$0.isNumber } == true
                    && (scan.plain.contains(phrase) || around.contains(phrase))
            }
    }

    /// Where the clause names the subject: a polarity word inside it is part of the name.
    static func subjectRanges(_ cue: FactCue, _ scan: Scan) -> [Range<String.Index>] {
        (cue.subjects + cue.alsoNeeds.flatMap(\.self)).flatMap { phrase in
            var ranges: [Range<String.Index>] = []
            var start = scan.plain.startIndex
            while start < scan.plain.endIndex,
                  let range = scan.plain.range(of: phrase, range: start..<scan.plain.endIndex) {
                ranges.append(range)
                start = scan.plain.index(after: range.lowerBound)
            }
            return ranges
        }
    }

    static func says(_ cue: FactCue, _ scan: Scan) -> Bool? {
        let names = subjectRanges(cue, scan)
        func hits(_ phrases: [String]) -> [Hit] {
            phrases.compactMap { phrase -> Hit? in
                let code = cue.codeCounts || phrase.first == "-" || phrase.first == "$"
                guard let position = scan.position(of: phrase, code: code),
                      !names.contains(where: { $0.contains(position) && $0.lowerBound != position }) else {
                    return nil
                }
                return (position, phrase)
            }
        }
        // "only works with", "whatever you set": a phrase inside a longer one of the other kind is part of it.
        func outside(_ found: [Hit], _ others: [Hit]) -> Hit? {
            found.filter { hit in
                !others.contains { $0.phrase.count > hit.phrase.count && span($0, scan).contains(hit.position) }
            }.min { ($0.position, -$0.phrase.count) < ($1.position, -$1.phrase.count) }
        }
        let doesHits = hits(cue.does)
        let keepsHits = hits(cue.keeps)
        let does = outside(doesHits, keepsHits)
        let keeps = outside(keepsHits, doesHits)
        if let does, let keeps { return agreeing(does: does, keeps: keeps, scan) }
        guard let hit = does ?? keeps, !afterUnless(cue, scan, hit) else { return nil }
        // A negation inside the subject's own words ("the none driver") says nothing about the claim; one inside code
        // (`driver: none`) is not in the prose to begin with.
        let named = (cue.subjects + cue.alsoNeeds.flatMap(\.self)).filter { scan.position(of: $0) != nil }
        let ignoring = named.map(Sentences.negationCount).max() ?? 0
        guard !scan.hypothetical(before: hit.position),
              let turned = scan.turned(at: hit.position, words: hit.phrase, ignoring: ignoring) else { return nil }
        return (does != nil) != turned
    }

    /// "It won't start unless you set `fluentd-async`": the hit describes the case without the subject, which is named
    /// only after "unless", so the clause says nothing plain about it.
    static func afterUnless(_ cue: FactCue, _ scan: Scan, _ hit: Hit) -> Bool {
        guard let unless = scan.position(of: "unless"), hit.position < unless else { return false }
        let named = cue.subjects.compactMap { scan.position(of: $0, code: true) }
        return !named.isEmpty && named.allSatisfy { $0 > unless }
    }

    /// Where a hit's phrase sits in the clause (it was found there, so it fits).
    static func span(_ hit: Hit, _ scan: Scan) -> Range<String.Index> {
        hit.position..<scan.plain.index(hit.position, offsetBy: hit.phrase.count)
    }

    /// "It is applied, it is not ignored": both kinds of phrase, each turned only by a negation just before it,
    /// saying the same thing. Any other negation, or a disagreement, leaves it unsaid.
    typealias Hit = (position: String.Index, phrase: String)

    static func agreeing(does: Hit, keeps: Hit, _ scan: Scan) -> Bool? {
        let doesTurned = scan.negated(before: does.position)
        let keepsTurned = scan.negated(before: keeps.position)
        let negations = Sentences.negationCount(does.phrase) + Sentences.negationCount(keeps.phrase)
        let turnedCount = (doesTurned ? 1 : 0) + (keepsTurned ? 1 : 0)
        guard negations == 0, Sentences.negationCount(scan.clause.prose) == turnedCount,
              !scan.hypothetical(before: min(does.position, keeps.position)),
              !doesTurned == keepsTurned else { return nil }
        return !doesTurned
    }
}
