extension Cue {
    /// Saying a sysctl is set in the container: works, applied, or starts.
    static let sysctlApplied = ["works", "work", "set it", "can set", "can be set", "sets", "raises", "raise",
                                "applies", "apply", "applied", "accepted", "allowed", "fine", "takes effect",
                                "is enough", "just add", "simply add", "per container", "per-container", "namespaced",
                                "in a separate kernel namespace", "only for that container", "only inside",
                                "only the container", "only that container", "permitted", "supported", "ok",
                                "effect", "changes it", "set per container", "gets applied", "get applied", "be set",
                                "set under", "be used", "be added", "be changed"]
        + starts
    /// Saying it is refused, or that it belongs to the host.
    static let sysctlRefused = ["refused", "rejected", "refuses", "rejects", "fails", "fail", "error", "errors",
                                "host-wide", "host level", "host-level", "belongs to the host", "set it on the host",
                                "must be set on the host",
                                "has to be set on the host", "be set on the host", "needs to be set on the host",
                                "kernel-wide", "global", "system-wide", "fails to start", "invalid", "blows up",
                                "breaks"]
}

extension Cue {
    /// Setting a sysctl on the host itself: a clause about these is about the host, not the container.
    static let hostCommands = ["sysctl -w", "sysctl.conf", "/etc/sysctl", "sysctl.d", "sysctl -p", "on the host",
                               "on your host", "on the docker host", "in the vm", "on the vm"]
}

extension FactCue {
    static let sysctls: [FactCue] = [
        FactCue(fact: .sysctlsBothForms,
                subjects: ["list form", "a list", "as a list", "list of", "key=value", "net.core.somaxconn=1024",
                           "mapping", "a map", "either form", "both forms", "map form", "list syntax", "map syntax",
                           "list of strings", "the list", "the mapping"],
                alsoNeeds: [["sysctls", "sysctl", "sysctls:"]],
                does: ["works", "accepted", "accepts", "allowed", "fine", "supported", "supports", "either",
                       "both work", "also works", "valid", "equivalent", "same", "too", "as well", "ok",
                       "interchangeable"],
                keeps: ["only a mapping", "only mappings", "only the mapping", "only a list", "only lists",
                        "must be a mapping", "must be a list", "refused", "rejected", "invalid", "error", "fails",
                        "only takes a mapping", "only takes a list", "has to be a mapping", "has to be a list"],
                elsewhere: ["ulimits", "ulimit", "space", "spaces", " = ", "boolean", "true", "vm.", "fs.",
                            "kernel.pid_max", "network_mode", "ipc:"]),
        FactCue(fact: .vmSysctlsAllowed,
                subjects: ["vm.max_map_count", "vm.overcommit_memory", "vm.swappiness", "vm.*", "vm sysctls",
                           "vm.dirty_ratio", "vm.nr_hugepages", "vm.dirty_background_ratio", "max_map_count",
                           "overcommit_memory", "swappiness", "vm.", "vm settings", "vm keys", "vm. keys"],
                alsoNeeds: [Cue.containerSide],
                does: Cue.sysctlApplied, keeps: Cue.sysctlRefused,
                elsewhere: ["mem_limit", "memswap", "deploy.resources", "oom_score", "ulimits"] + Cue.hostCommands),
        FactCue(fact: .hostWideSysctlsAllowed,
                subjects: ["fs.file-max", "fs.inotify", "fs.inotify.max_user_watches", "max_user_watches",
                           "max_user_instances", "fs.inotify.max_user_instances", "kernel.pid_max", "pid_max",
                           "file-max", "kernel.panic", "kernel.threads-max", "threads-max",
                           "kernel.randomize_va_space", "host-wide sysctls", "nonnamespaced", "non-namespaced",
                           "inotify"],
                alsoNeeds: [Cue.containerSide],
                does: Cue.sysctlApplied, keeps: Cue.sysctlRefused,
                elsewhere: ["ulimits", "nofile", "nr_open", "pids_limit"] + Cue.hostCommands),
        FactCue(fact: .namespacedSysctlsApplied,
                subjects: ["net.core.somaxconn", "somaxconn", "net.ipv4", "net.ipv6", "ip_local_port_range",
                           "tcp_keepalive_time", "ip_forward", "net.*", "net sysctls", "network sysctls",
                           "kernel.shmmax", "kernel.shmall", "kernel.msgmax", "kernel.msgmnb", "kernel.sem",
                           "fs.mqueue", "namespaced sysctls", "tcp_keepalive", "tcp_fin_timeout", "tcp_tw_reuse",
                           "net.core", "kernel.shm", "kernel.msg", "shmmax", "msgmax", "tcp_syncookies",
                           "tcp_max_syn_backlog"],
                alsoNeeds: [Cue.containerSide],
                does: Cue.sysctlApplied,
                keeps: ["refused", "rejected", "refuses", "rejects", "fails", "fail", "error", "errors",
                        "ignored", "ignores", "host-wide", "must be set on the host", "set it on the host",
                        "has to be set on the host", "be set on the host",
                        "only on the host", "fails to start", "invalid", "global", "system-wide"],
                elsewhere: ["ip_unprivileged_port_start", "unprivileged_port", "network_mode: host", "host network",
                            "host networking", "ipc: host", "host ipc", "true", "false", "boolean", "yes",
                            " = ", "spaces", "space", "/proc/sys", "sysctl -w", "echo", "at runtime", "nonroot",
                            "user:", "uid 1000", "read-only", "readonly", "write", "writable", "exec", "lots",
                            "value range", "out of range", "rmem", "wmem", "a sysctl named", "a sysctl called",
                            "looks for"] + Cue.hostCommands,
                elsewhereInSentence: ["network_mode: host", "host network", "host networking", "ipc: host",
                                      "spaces around", "a space before", "trailing space"]),
        FactCue(fact: .booleanSysctlAccepted,
                subjects: ["boolean", "booleans", "ip_forward: true", "ip_forward: yes", ": true", "= true", "=true",
                           "to true", "set to true", "as true", "true instead of 1", "true or 1", "true/false",
                           "yaml true", "true and false", "yes/no", "a bool", "bools", "true and 1", "true or 1",
                           "1 and true", "yaml booleans"],
                alsoNeeds: [["sysctl", "sysctls", "ip_forward", "net.", "kernel.", "value", "values", "sysctls:"]],
                does: ["works", "work", "accepted", "allowed", "fine", "same as 1", "equivalent", "converted",
                       "converts", "convert", "behave the same", "the same", "becomes 1", "turns into 1", "means 1",
                       "ok", "translated", "mapped to 1", "treated as 1", "is 1", "interchangeable", "into 1",
                       "to 1", "just like 1", "like 1 does"] + Cue.starts,
                keeps: ["fails", "fail", "refused", "rejected", "invalid argument", "invalid", "error", "errors",
                        "use 1", "must be 1", "needs 1", "need 1", "as a string", "literally", "reaches the kernel as",
                        "fails to start", "write 1", "use 0", "breaks", "the string"],
                elsewhere: ["read_only", "-1", "ulimits", "shm_size"])
    ]
}
