/// One clause of a sentence, ready for matching: its code spans, its words without code marks, and its prose with
/// the code masked.
struct Clause: Sendable, Hashable {
    let text: String
    /// Code marks removed, folded.
    let plain: String
    /// Code replaced by a bullet, folded.
    let prose: String
    let codes: [String]
    /// A leading condition split off the clause ("If the shell does not set it, ..."): it states nothing itself, but
    /// tells what the clause is about.
    var condition: String?

    static let leadIns = ["note that", "remember that", "keep in mind that", "be aware that", "beware that", "also,",
                          "also", "so", "and", "but", "here,", "in short,", "in other words,", "because", "since",
                          "that's because", "this is because", "the reason is that", "that is,", "now,", "then,",
                          "otherwise,", "instead,", "in fact,", "actually,", "however,", "no,", "yes,", "right,",
                          "correct,", "exactly,", "indeed,", "sure,"]

    init(_ raw: String, condition: String? = nil) {
        self.condition = condition
        var text = raw.trimmed
        var changed = true
        while changed {
            changed = false
            for leadIn in Self.leadIns where text.folded.hasPrefix(leadIn + " ") {
                text = String(text.dropFirst(leadIn.count)).trimmed
                changed = true
            }
        }
        self.text = text
        plain = Sentences.plain(text)
        prose = Sentences.prose(text)
        codes = Sentences.codeSpans(text)
    }

    static let imperatives: Set<String> = ["use", "wrap", "write", "put", "add", "set", "change", "replace", "try",
                                           "make", "remember", "avoid", "prefer", "keep", "move", "switch", "quote",
                                           "escape", "split", "run", "call", "pass", "define", "declare", "consider",
                                           "do", "don't", "never", "always", "rewrite", "check", "drop", "remove",
                                           "give", "list", "turn", "start", "override", "point", "fix", "create",
                                           "mount", "bind", "back", "store", "delete", "name", "rename", "rebuild",
                                           "recreate", "stop", "see", "mark", "share", "pass", "rerun", "encrypt",
                                           "commit", "generate", "copy", "chmod", "chown", "export", "publish",
                                           "pin", "map", "prefix", "scale", "bind", "open", "expose", "edit",
                                           "tag", "push", "pull", "include", "extend", "inherit", "reference", "refer",
                                           "close", "strip", "trim", "convert", "save", "leave", "unquote", "load",
                                           "reload", "test", "look", "note", "notice", "raise", "lower", "bump",
                                           "increase", "pick", "give", "hold"]

    static let conditions: Set<String> = ["if", "when", "once", "before", "after", "for", "to", "unless"]

    /// The clause tells the reader to do something, at its start or after a leading condition ("If the file goes
    /// into git, encrypt it first").
    var isInstruction: Bool {
        let words = prose.split(whereSeparator: \.isWhitespace).map { String($0) }
        let first = words.first.map { $0.trimmingCharacters(in: .punctuationCharacters) }
        if let first, Self.imperatives.contains(first) { return true }
        guard let first, Self.conditions.contains(first),
              let comma = words.firstIndex(where: { $0.hasSuffix(",") }), comma + 1 < words.count else { return false }
        return Self.imperatives.contains(words[comma + 1].trimmingCharacters(in: .punctuationCharacters))
    }

    static let hypotheticals = ["would", "might", "could", "may", "expect", "expected", "expects", "think", "thought",
                                "seems", "looks like", "intended", "meant to", "want", "wanted", "suppose",
                                "assume", "imagine", "you'd", "should", "hoped", "myth", "misconception",
                                "mistakenly", "wrongly", "not true", "contrary to", "popular belief",
                                "supposed to", "as if", "pretend", "say", "says", "said", "claim", "claims", "claimed",
                                "warns", "warn", "advice", "tutorial", "tutorials", "believe", "believes", "belief",
                                "many people", "a lot of people", "people think", "the idea that", "assumption",
                                "it's tempting", "tempting to", "as long as", "provided that", "assuming",
                                "unless"]
}
