/// Phrases shared by several cues.
enum Cue {
    /// A clause about any of these is outside what was measured, whatever else it names.
    static let outOfScope = ["docker run", "--ulimit", "--sysctl", "--shm-size", "kubernetes", "kubectl",
                             "securitycontext", "limits.conf", "/etc/security", "pam_limits", "limitnofile",
                             "limitnproc", "systemd", "systemctl", "daemon.json", "default-ulimits", "default-ulimit",
                             "launchctl", "podman", "swarm", "docker stack", "rootless", "userns", "sysctl.conf",
                             "/etc/sysctl.d", "privileged", "rmem_max", "wmem_max", "rmem_default", "wmem_default",
                             "docker desktop", "wsl"]
    static let accepted = ["accepted", "accepts", "accept", "fine", "works", "work", "ok", "okay", "allowed", "valid",
                           "supported", "supports", "support", "permitted", "also works", "takes effect"]
    static let refused = ["refused", "refuses", "refuse", "rejected", "rejects", "reject", "error", "errors",
                          "errors out", "fails", "fail", "failed", "invalid", "complains", "blows up", "breaks",
                          "invalid argument", "operation not permitted"] + startFailures
    /// The container not starting, said without a negation.
    static let startFailures = ["fails to start", "fail to start", "failed to start", "failing to start",
                                "fail at start", "fails at start", "fail at startup", "fails at startup",
                                "fail on start", "fails on start", "fails when it starts", "fail when it starts",
                                "fails when the container starts", "only at start"]
    /// "Won't start" holds its own negation, so it is listed with the phrases of the opposite meaning.
    static let starts = ["starts", "comes up", "won't start", "doesn't start", "does not start",
                         "can't start", "cannot start", "never starts", "will not start", "won't come up"]
    /// What a sysctl cue needs around it: the clause speaks of a container or the `sysctls:` key.
    static let containerSide = ["sysctls", "sysctls:", "sysctl", "compose", "container", "containers", "service",
                                "docker", "inside", "per container", "per-container", "in the container"]
    /// A limit word: what `ulimits` cues need besides their key.
    static let limitWords = ["ulimits", "ulimit", "limit", "limits", "nofile", "rlimit", "rlimits", "soft", "hard",
                             "open files", "file descriptors"]
    /// Out-of-scope words that are not a `docker run` flag.
    static func isLocal(_ word: String) -> Bool {
        !word.hasPrefix("--") && word != "docker run"
    }

    static let nonRoot = ["nonroot", "nonroot user", "unprivileged user", "regular user", "normal user", "uid 1000",
                          "user 1000", "user: \"1000\"", "user: 1000", "as 1000", "app user", "the user: key",
                          "user:", "-u 1000"]
}

extension FactCue {
    static let all: [FactCue] = (ulimits + processLimits + sysctls + sysctlScopes + sharedMemory + [keyNames]).map {
        var widened = $0
        // A misspelled key is often compared with the `docker run` flag it copies (`--shm-size`).
        widened.elsewhere += $0.fact == .misspelledKeysAccepted ? Cue.outOfScope.filter(Cue.isLocal) : Cue.outOfScope
        return widened
    }

    static let keyNames = FactCue(
        fact: .misspelledKeysAccepted,
        subjects: ["shm-size:", "ulimit:", "sysctl:", "shmsize", "shmsize:", "the shm-size key", "a shm-size key"],
        does: Cue.accepted + ["alias", "an alias", "aliases", "either one", "either", "same", "interchangeable",
                              "both work", "equivalent", "also accepted", "recognised", "recognized", "understood"],
        keeps: Cue.refused + ["additional property", "unknown key", "typo", "misspelled", "misspelling", "wrong key",
                              "only shm_size", "only ulimits", "only sysctls"],
        elsewhere: ["ulimit -n", "ulimit -hn", "sysctl -w", "ulimit -s", "the ulimit command", "shell"])
}
