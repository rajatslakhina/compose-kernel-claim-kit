import Foundation

/// Reads the `ulimits`, `sysctls` and `shm_size` of each service in a compose file the answer shows, and returns what
/// Compose 2.32.4 refused or what made the container fail to start on Engine 27.4. A sysctl value out of range, or a
/// `net.*` key the host's kernel lacks, is left alone: both depend on the kernel.
enum KernelFileReader {
    /// The names the runtime knows (`RLIMIT_*`), in lower case; the names are not case-sensitive.
    static let ulimitNames: Set<String> = ["as", "core", "cpu", "data", "fsize", "locks", "memlock", "msgqueue",
                                           "nice", "nofile", "nproc", "rss", "rtprio", "rttime", "sigpending",
                                           "stack"]
    /// The kernel's default `fs.nr_open`: `nofile` above it made the container fail to start.
    static let nrOpen = 1_048_576
    /// IPC sysctls, in the container's own IPC namespace.
    static let ipcSysctls: Set<String> = ["kernel.msgmax", "kernel.msgmnb", "kernel.msgmni", "kernel.sem",
                                          "kernel.shmall", "kernel.shmmax", "kernel.shmmni", "kernel.shm_rmid_forced"]
    /// UTS sysctls, in the container's own UTS namespace.
    static let utsSysctls: Set<String> = ["kernel.domainname", "kernel.hostname"]
    static let misspelled = [("ulimit", "ulimits"), ("sysctl", "sysctls"), ("shm-size", "shm_size"),
                             ("shmsize", "shm_size"), ("shm_sz", "shm_size")]

    static func problems(_ block: AnswerBlock) -> [KernelProblem] {
        parse(block).flatMap(problems(in:))
    }

    static func problems(in service: Service) -> [KernelProblem] {
        var found: [KernelProblem] = []
        for (key, correct) in misspelled where service.keys[key] != nil {
            found.append(.misspelledKey(key: key, correct: correct))
        }
        found += ulimitProblems(service)
        found += sysctlProblems(service)
        return found
    }

    static func ulimitProblems(_ service: Service) -> [KernelProblem] {
        var found: [KernelProblem] = []
        if !service.items["ulimits", default: []].isEmpty { found.append(.ulimitsList) }
        for (name, limit) in service.ulimits {
            let lower = name.lowercased()
            if !ulimitNames.contains(lower) {
                found.append(.unknownUlimit(name))
                continue
            }
            switch limit {
            case let .single(value):
                found += checked(lower, name, soft: value, hard: value)
            case let .pair(soft?, hard?):
                found += checked(lower, name, soft: soft, hard: hard)
            case let .pair(soft, _):
                found.append(.ulimitMissingBound(name: name, missing: soft == nil ? "soft" : "hard"))
            }
        }
        return found
    }

    /// One limit's values: numbers (or `-1`) Compose takes, and what the runtime then refused.
    static func checked(_ lower: String, _ name: String, soft: String, hard: String) -> [KernelProblem] {
        guard let softValue = Int(unquoted(soft)) else { return [.ulimitNotNumber(name: name, value: unquoted(soft))] }
        guard let hardValue = Int(unquoted(hard)) else { return [.ulimitNotNumber(name: name, value: unquoted(hard))] }
        if lower == "nofile", softValue < 0 || hardValue < 0 { return [.nofileUnlimited] }
        let highest = max(softValue, hardValue)
        if lower == "nofile", highest > nrOpen { return [.nofileAboveNrOpen(highest)] }
        // `-1` is unlimited, the largest value.
        if softValue != hardValue, hardValue >= 0, softValue < 0 || softValue > hardValue {
            return [.softAboveHard(name: name, soft: softValue, hard: hardValue)]
        }
        return []
    }

    static func sysctlProblems(_ service: Service) -> [KernelProblem] {
        var found: [KernelProblem] = []
        var pairs: [(String, String)] = service.sysctls
        for item in service.items["sysctls", default: []] {
            let text = unquoted(item)
            guard let equals = text.firstIndex(of: "=") else { continue }
            let name = String(text[..<equals])
            let value = String(text[text.index(after: equals)...])
            if name.hasSuffix(" ") || value.hasPrefix(" ") {
                found.append(.spacedSysctl(text))
                continue
            }
            pairs.append((name, value))
        }
        let hostNetwork = unquoted(service.keys["network_mode"] ?? "") == "host"
        let hostIpc = unquoted(service.keys["ipc"] ?? "") == "host"
        for (name, value) in pairs {
            let lower = name.lowercased()
            if isHostWide(lower) {
                found.append(.hostWideSysctl(name))
            } else if hostNetwork, lower.hasPrefix("net.") {
                found.append(.sysctlInHostNamespace(name: name, mode: "network_mode: host"))
            } else if hostIpc, ipcSysctls.contains(lower) || lower.hasPrefix("fs.mqueue.") {
                found.append(.sysctlInHostNamespace(name: name, mode: "ipc: host"))
            } else if !isQuoted(value), ["true", "false", "yes", "no", "on", "off"].contains(value.lowercased()) {
                found.append(.booleanSysctl(name: name, value: value))
            }
        }
        return found
    }

    /// `vm.*`, `fs.*` other than `fs.mqueue.*`, and `kernel.*` outside the IPC and UTS namespaces: the runtime refused
    /// them ("is not in a separate kernel namespace").
    static func isHostWide(_ name: String) -> Bool {
        if name.hasPrefix("vm.") { return true }
        if name.hasPrefix("fs.") { return !name.hasPrefix("fs.mqueue.") }
        if name.hasPrefix("kernel.") { return !ipcSysctls.contains(name) && !utsSysctls.contains(name) }
        return false
    }

    static func isQuoted(_ value: String) -> Bool {
        guard value.count >= 2, let first = value.first, first == "\"" || first == "'" else { return false }
        return value.last == first
    }

    static func unquoted(_ value: String) -> String {
        isQuoted(value) ? String(value.dropFirst().dropLast()) : value
    }

    /// A ulimit as written: one value, or the `soft`/`hard` mapping (either may be missing).
    enum Limit: Equatable {
        case single(String)
        case pair(soft: String?, hard: String?)
    }

    /// A service's keys (directly under the service) with their raw values, the items of its lists, its ulimits and
    /// its mapping-form sysctls.
    struct Service {
        var keys: [String: String] = [:]
        var items: [String: [String]] = [:]
        var ulimitOrder: [String] = []
        var limits: [String: Limit] = [:]
        var sysctls: [(String, String)] = []

        var ulimits: [(String, Limit)] {
            ulimitOrder.compactMap { name in limits[name].map { (name, $0) } }
        }

        mutating func setLimit(_ name: String, _ limit: Limit) {
            if limits[name] == nil { ulimitOrder.append(name) }
            limits[name] = limit
        }

        mutating func setBound(_ name: String, _ bound: String, _ value: String) {
            var soft: String?
            var hard: String?
            if case let .pair(oldSoft, oldHard)? = limits[name] { (soft, hard) = (oldSoft, oldHard) }
            if bound == "soft" { soft = value } else if bound == "hard" { hard = value }
            setLimit(name, .pair(soft: soft, hard: hard))
        }
    }

    /// Each service under a top-level `services:`.
    static func parse(_ block: AnswerBlock) -> [Service] {
        guard block.lines.contains(where: { $0.hasPrefix("services:") }) else { return [] }
        var parser = Parser()
        for line in block.lines { parser.read(line) }
        return parser.order.compactMap { parser.services[$0] }
    }

    /// `{soft: 1024, hard: 4096}` or `{net.core.somaxconn: 1024}`: a one-level flow mapping's pairs.
    static func flowPairs(_ value: String) -> [(String, String)]? {
        guard value.hasPrefix("{"), value.hasSuffix("}") else { return nil }
        return value.dropFirst().dropLast().split(separator: ",").compactMap { pair(String($0).trimmed) }
    }
}
