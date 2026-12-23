import Foundation

/// Reads what an answer says about a Compose service's `ulimits`, `sysctls` and `shm_size`.
public struct KernelClaimReader: Sendable {
    public init() {}

    public func claims(in text: String, scene: KernelScene, context: String = "") -> [KernelClaim] {
        guard scene.aboutKernel, !scene.pinned else { return [] }
        var claims: [KernelClaim] = []
        var lastProse = ""
        var before = Sentences.split(context.components(separatedBy: "\n")).last
        // The answer's first clause can lean on the whole question ("Yes, it fails at start.").
        var question: String? = context.trimmed.isEmpty ? nil : context
        for block in AnswerBlocks.split(text) {
            if case .code = block.kind {
                if scene.ownMarker, !Words.containsAny(Sentences.plain(lastProse), Self.warnings) {
                    claims += KernelFileReader.problems(block).map {
                        KernelClaim(kind: .fileProblem($0), sentence: Wording.line($0))
                    }
                }
                continue
            }
            lastProse = block.lines.last { !$0.trimmed.isEmpty } ?? ""
            for sentence in Sentences.split(Self.readable(block.lines)) {
                // "It is refused": a sentence that opens on a pronoun points back at the sentence before it, or at
                // the question for the answer's first sentence.
                defer { if sentence.split(separator: " ").count > 3 { before = sentence } }
                guard !sentence.hasSuffix("?") else { continue }
                if scene.foreign, !Words.containsAny(Sentences.plain(sentence), ["compose", "docker"]) { continue }
                claims += self.claims(sentence: sentence, before: before, question: question)
                question = nil
            }
        }
        var unique: [KernelClaim] = []
        for claim in claims where !unique.contains(where: { $0.kind == claim.kind }) { unique.append(claim) }
        return unique
    }

    static let warnings = ["don't", "do not", "wrong", "broken", "instead of", "avoid", "won't work", "will not work",
                           "fails", "incorrect", "not like this", "breaks", "mistake", "never", "typo", "invalid",
                           "rejected", "refuses", "refused", "error", "errors", "won't start", "bad", "looks like this",
                           "probably looks like", "your current", "currently", "you probably have", "you have this",
                           "as you have it", "the broken", "the failing", "before:", "fails to start"]

    func claims(sentence: String, before: String? = nil, question: String? = nil) -> [KernelClaim] {
        let text = Self.normalized(Self.unquoted(Self.wrapped(sentence)))
        var kinds: [KernelClaim.Kind] = []
        var previous = before.map { Self.normalized(Self.unquoted(Self.wrapped($0))) }
        var question = question
        for (raw, stated) in Self.clauses(text) {
            defer {
                previous = raw
                question = nil
            }
            // "..., and it is refused": the clause before says what "it" is.
            let pronoun = ["it ", "its ", "they ", "their ", "this ", "that ", "these ", "those ", "which ", "both "]
                .contains { raw.folded.hasPrefix($0) }
            // A reply that opens on "Yes," "No," or a pronoun answers the question itself. A short clause that opens
            // any other way names its own subject or states nothing: it borrows none from the question.
            let reply = pronoun || ["yes", "no", "nope", "yep", "correct", "right", "sure"].contains {
                raw.folded == $0 || raw.folded.hasPrefix($0 + ",") || raw.folded.hasPrefix($0 + " ")
                    || raw.folded.hasPrefix($0 + ".") || raw.folded.hasPrefix($0 + ":")
            }
            let fromQuestion = reply && Self.asksAboutKernel(question)
            let condition = stated ?? (fromQuestion ? question : nil) ?? (pronoun ? previous : nil)
            let scan = Scan(Clause(raw, condition: condition))
            // A goal ("To drop root, set `user:`") or an instruction states nothing, and neither does history
            // ("Docker used to ...").
            // "No, always root." opens on a word an instruction opens on, but it is a reply.
            let answers = fromQuestion && Self.polarity(raw) != nil
            guard answers || !scan.clause.isInstruction, !scan.clause.prose.hasPrefix("to "),
                  !Words.containsAny(Sentences.plain(raw + " " + (stated ?? "")), Self.history) else { continue }
            // A pronoun's antecedent, or the question a reply leans on, tells what the clause is about, as much as a
            // leading condition does.
            // The question a reply leans on gives the clause its subject (through `condition`), but its other words
            // do not put the clause elsewhere: a question often names several of these keys at once. Only its
            // out-of-scope words count ("In Kubernetes, ...?").
            let lead = stated ?? (pronoun ? previous : nil)
            if lead == nil, fromQuestion, let asked = question,
               Words.containsAny(Sentences.plain(asked), Cue.outOfScope) { continue }
            var read = FactReader.statements(scan, condition: condition, stated: lead, sentence: text, negatedBy: lead,
                                             asked: fromQuestion ? question : nil)
            if read.isEmpty, fromQuestion { read = Self.answered(raw, question: question) }
            kinds += read.map { .statement($0.fact, says: $0.says) }
        }
        return kinds.map { KernelClaim(kind: $0, sentence: sentence) }
    }

    /// Words that put a clause in the past, or in an old version.
    static let history = ["used to", "older docker", "older compose", "older engine", "older engines", "older releases",
                          "older release", "before compose v2", "before v2", "pre-v2", "v1 days", "back then",
                          "previously", "originally", "historically", "in the past", "earlier versions",
                          "old versions", "older versions", "compose v1", "docker-compose v1", "back in", "years ago",
                          "before docker 20.10", "before 20.10", "prior to 20.10", "until 20.10", "pre-20.10",
                          "before engine 20.10", "in docker 19", "docker 19.03", "once upon", "older kernels",
                          "before 1.13", "docker 1.13"]

    /// Whether a short reply can lean on the question: its last sentence names no code outside these keys ("Is
    /// `restart: always` ignored after a manual stop?" asks about `restart`, whatever else the question set).
    static func asksAboutKernel(_ question: String?) -> Bool {
        guard let question else { return false }
        let ask = Sentences.split(question.components(separatedBy: "\n")).last ?? question
        return Sentences.codeSpans(ask).allSatisfy(kernelCode)
    }

    static let kernelMarks = ["ulimit", "nofile", "nproc", "memlock", "core", "stack", "soft", "hard", "rlimit",
                              "sysctl", "net.", "vm.", "fs.", "kernel.", "somaxconn", "shm", "/dev/shm", "ipc",
                              "network_mode", "mem_limit", "-1", "/proc/sys", "exec", "restart", "user", "root",
                              "1000", "sys_resource", "cap_add", "ip_unprivileged", "port", "unlimited", "nr_open",
                              "docker compose", "compose config", "compose create", "config"]

    static func kernelCode(_ span: String) -> Bool {
        let code = span.lowercased()
        return kernelMarks.contains { code.contains($0) }
            || code.range(of: #"^['"]?-?[0-9][0-9a-z:.]*['"]?$"#, options: .regularExpression) != nil
    }

    /// Negations that describe the setup, not the claim.
    static let rewrites = [("not just", "beyond just"), ("not only", "beyond only"), (", not ", "; not "),
                           (" rather than ", "; not "), (" instead of ", "; not "), ("no matter", "regardless of"),
                           (" while ", ", while "), ("no-op", "noop"), ("non-root", "nonroot"), ("non root", "nonroot"),
                           (", which ", "; which "), ("the same goes for", "likewise for"),
                           ("same goes for", "likewise for"), ("the same applies to", "likewise for"),
                           ("the same is true for", "likewise for"), ("same is true of", "likewise for")]

    /// A compose key and its value written in prose without backticks ("nofile: 65536 sets both"): one code span, so
    /// the colon does not split the clause.
    static let bareKeys = #"\b(ulimits|sysctls|shm_size|nofile|nproc|memlock|stack|soft|hard|ipc|network_mode"#
        + #"|mem_limit"#
        + #"|user|(?:net|vm|fs|kernel)\.[a-z0-9_.\-]+)\s*:\s*(\{[^}]*\}|\[[^\]]*\]|"[^"]*"|-?[^\s,.;)]+)"#

    /// Phrases whose "no" names the value, not a negation ("`-1` means no limit"): one word each, so they stay out of
    /// the negation count.
    static let valueNegations = [("no upper limit", "unbounded"), ("no ceiling", "unbounded"),
                                 ("no maximum", "unbounded"), ("no cap", "unbounded"), ("no limit", "unlimited"),
                                 ("without a limit", "unlimited"),
                                 ("without limits", "unlimited"), ("no space left", "out of space"),
                                 ("no space", "out of space"), ("no such file", "nosuchfile"),
                                 ("no file descriptor cap", "unlimited file descriptors"),
                                 ("no file descriptor limit", "unlimited file descriptors"),
                                 ("no fd limit", "unlimited fds"), ("no open-file limit", "unlimited open files"),
                                 ("no open file limit", "unlimited open files"),
                                 ("no limit on open files", "unlimited open files")]

    /// Wraps bare compose keys in backticks; before quotes are dropped, so `user: "1000"` stays one span.
    static func wrapped(_ text: String) -> String {
        Sentences.pieces(text).map { piece in
            piece.isCode ? "`" + piece.text + "`"
                : piece.text.replacingOccurrences(of: bareKeys, with: "`$1: $2`",
                                                  options: [.regularExpression, .caseInsensitive])
        }.joined()
    }

    static func normalized(_ text: String) -> String {
        Sentences.pieces(text).map { piece in
            guard !piece.isCode else { return "`" + piece.text + "`" }
            let listed = valueNegations.reduce(piece.text) {
                $0.replacingOccurrences(of: $1.0, with: $1.1, options: .caseInsensitive)
            }
            return rewrites.reduce(listed) {
                $0.replacingOccurrences(of: $1.0, with: $1.1, options: .caseInsensitive)
            }
        }.joined()
    }

    static func clauses(_ text: String) -> [(String, String?)] {
        Sentences.clauses(text).map(splitCondition)
    }

    static let conditionStarts = ["if ", "when ", "unless ", "once ", "as long as ", "in case ", "whenever ",
                                  "with ", "without ", "for ", "after ", "since ", "on ", "under ", "in "]

    /// "If the server is down, the container does not start": the condition, and the clause after its comma.
    static func splitCondition(_ clause: String) -> (String, String?) {
        let folded = clause.folded
        guard conditionStarts.contains(where: { folded.hasPrefix($0) }) else { return (clause, nil) }
        var inCode = false
        for index in clause.indices where clause[index] == "`" || clause[index] == "," {
            if clause[index] == "`" {
                inCode.toggle()
                continue
            }
            guard !inCode else { continue }
            let rest = clause[clause.index(after: index)...].trimmed
            return rest.isEmpty ? (clause, nil) : (rest, String(clause[..<index]))
        }
        return (clause, nil)
    }
}
