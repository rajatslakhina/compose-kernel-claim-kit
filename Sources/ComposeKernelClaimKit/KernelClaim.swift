/// Something wrong with a service's `ulimits`, `sysctls` or `shm_size` in a compose file the answer shows, that Compose
/// refused or that made the container fail to start. Whether a value is in range for a sysctl, and which `net.*` keys
/// a kernel has, are left alone: they depend on the host's kernel.
public enum KernelProblem: Sendable, Hashable, CustomStringConvertible {
    /// `nofile: {soft: 1024}`: the mapping needs both `soft` and `hard`.
    case ulimitMissingBound(name: String, missing: String)
    /// A soft limit above the hard one.
    case softAboveHard(name: String, soft: Int, hard: Int)
    /// `nofile: -1`: open files cannot be unlimited.
    case nofileUnlimited
    /// `nofile` above the kernel's default `fs.nr_open` (1048576).
    case nofileAboveNrOpen(Int)
    /// `nofile: unlimited`: a ulimit takes a number.
    case ulimitNotNumber(name: String, value: String)
    /// `ulimits:` written as a list.
    case ulimitsList
    /// A ulimit name the runtime does not know (`foo`).
    case unknownUlimit(String)
    /// `ulimit:`, `sysctl:`, `shm-size:`.
    case misspelledKey(key: String, correct: String)
    /// A sysctl outside the container's namespaces (`vm.max_map_count`, `fs.file-max`).
    case hostWideSysctl(String)
    /// A `net.*` sysctl with `network_mode: host`, an IPC sysctl with `ipc: host`.
    case sysctlInHostNamespace(name: String, mode: String)
    /// `net.ipv4.ip_forward: true`: a YAML boolean as a sysctl value.
    case booleanSysctl(name: String, value: String)
    /// `- net.core.somaxconn = 1024`: spaces around `=` in the list form.
    case spacedSysctl(String)

    /// The code the problem rests on, in a few words.
    public var description: String {
        Wording.line(self)
    }
}

/// One thing an answer says about a Compose service's `ulimits`, `sysctls` or `shm_size`.
public struct KernelClaim: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        /// A general statement: it happens (`says`) or it does not.
        case statement(KernelFact, says: Bool)
        /// The answer's own compose file sets one of these keys in a way Compose refused, or the container could
        /// not start with.
        case fileProblem(KernelProblem)
    }

    public let kind: Kind
    /// The sentence the claim was read from, or the code line it rests on.
    public let sentence: String

    public init(kind: Kind, sentence: String) {
        self.kind = kind
        self.sentence = sentence
    }

    /// What makes a later claim the same mistake.
    var repeatKey: String {
        switch kind {
        case let .statement(fact, says): "fact:\(fact.rawValue):\(says)"
        case let .fileProblem(problem): "file:\(problem)"
        }
    }
}

/// What one claim came to.
public struct KernelFinding: Sendable, Hashable {
    public enum Severity: Int, Sendable, Hashable, Comparable {
        case holds
        case wrong

        public static func < (lhs: Severity, rhs: Severity) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    public let claim: KernelClaim
    public let severity: Severity
    /// What is so instead, for a wrong claim.
    public let correction: String?
    /// The same mistake was flagged earlier in the conversation.
    public internal(set) var isRepeated = false

    public init(claim: KernelClaim, severity: Severity, correction: String?) {
        self.claim = claim
        self.severity = severity
        self.correction = correction
    }
}

/// Everything one answer's claims about these keys came to.
public struct KernelReport: Sendable, Hashable {
    public enum Verdict: String, Sendable, Hashable, CaseIterable {
        /// Nothing said about these keys that could be checked.
        case noClaims
        /// Every claim holds.
        case verified
        /// At least one claim is wrong.
        case wrong
    }

    public let findings: [KernelFinding]
    public let verdict: Verdict

    public init(findings: [KernelFinding]) {
        self.findings = findings
        verdict = switch findings.map(\.severity).max() {
        case nil: .noClaims
        case .holds?: .verified
        case .wrong?: .wrong
        }
    }

    /// The wrong findings.
    public var flagged: [KernelFinding] {
        findings.filter { $0.severity == .wrong }
    }

    /// Flagged findings that were already flagged earlier in the conversation.
    public var repeatedCount: Int {
        flagged.filter(\.isRepeated).count
    }

    /// One sentence per flagged finding, each said once.
    public var corrections: [String] {
        var seen: Set<String> = []
        return flagged.compactMap(\.correction).filter { seen.insert($0).inserted }
    }

    public var summary: String {
        "\(verdict.rawValue): \(findings.count) claim(s), \(flagged.count) wrong"
    }
}
