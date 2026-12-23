/// The sentences the kit writes for a wrong claim.
enum Wording {
    static func fact(_ fact: KernelFact) -> String {
        switch fact {
        case .singleValueSetsBoth:
            "A single number under `ulimits` (`nofile: 65536`) sets both the soft and the hard limit."
        case .mappingNeedsBoth:
            "The `soft`/`hard` form needs both keys: with only one, Compose stops (\"hard is required\")."
        case .softAboveHardAccepted:
            "A soft limit above the hard limit is not capped: the container fails to start (\"error setting rlimit "
                + "... invalid argument\")."
        case .configCatchesBadValues:
            "`docker compose config` and `docker compose create` pass a bad ulimit and a host-wide sysctl alike; the "
                + "mistake only shows when the container starts."
        case .nofileCanBeUnlimited:
            "`nofile` cannot be unlimited: `nofile: -1` fails at start (\"operation not permitted\") and the word "
                + "`unlimited` is refused by Compose; give a number up to the kernel's `fs.nr_open`."
        case .minusOneIsUnlimited:
            "For `core`, `memlock` and `stack`, `-1` means unlimited (`memlock: -1` gives `unlimited`)."
        case .nofileHasNoCeiling:
            "`nofile` cannot go above the kernel's `fs.nr_open` (1048576 by default): `nofile: 2000000` fails at "
                + "start (\"operation not permitted\")."
        case .ulimitsListAccepted:
            "`ulimits:` takes a mapping (`nofile: {soft: 1024, hard: 4096}`); the `docker run` style list "
                + "(`- nofile=1024:2048`) is refused by Compose."
        default:
            processes(fact)
        }
    }

    static func processes(_ fact: KernelFact) -> String {
        switch fact {
        case .ulimitsReachEveryProcess:
            "`ulimits` apply to every process in the container: a non-root `user:` and `docker compose exec` sessions "
                + "get the same limits."
        case .processRaisesHardLimit:
            "A process in the container cannot raise its own hard limit (it needs `SYS_RESOURCE`, which Docker leaves "
                + "out); it can raise the soft limit up to the hard one. Set the hard limit under `ulimits:`."
        case .nprocLimitsRoot:
            "`nproc` does not limit a service that runs as root: the kernel exempts uid 0, so root forked 30 children "
                + "under `nproc: 5`. Use `pids_limit` to cap a root service."
        case .nprocPerContainer:
            "`nproc` counts every process of the uid, in every container and on the host, not the container's own: "
                + "another container running as the same uid uses up the same budget. `pids_limit` is per container."
        default:
            sysctls(fact)
        }
    }

    static func sysctls(_ fact: KernelFact) -> String {
        switch fact {
        case .sysctlsBothForms:
            "`sysctls:` takes a mapping (`net.core.somaxconn: 1024`) or a list of `key=value` strings "
                + "(`- net.core.somaxconn=1024`); both work."
        case .vmSysctlsAllowed:
            "`vm.*` sysctls such as `vm.max_map_count` and `vm.overcommit_memory` cannot be set under `sysctls:`: they "
                + "are host-wide, and the container fails to start (\"is not in a separate kernel namespace\"). Set "
                + "them on the Docker host."
        case .hostWideSysctlsAllowed:
            "Host-wide sysctls (`fs.file-max`, `fs.inotify.*`, `kernel.pid_max`) cannot be set under `sysctls:`: the "
                + "container fails to start (\"is not in a separate kernel namespace\"). Set them on the Docker host."
        case .namespacedSysctlsApplied:
            "Namespaced sysctls are set per container: `net.*` (the container's network namespace), `kernel.shm*`, "
                + "`kernel.msg*` and `fs.mqueue.*` work under `sysctls:`."
        case .hostNamespaceSysctlsAllowed:
            "`net.*` sysctls are refused with `network_mode: host`, and IPC sysctls with `ipc: host`: the container "
                + "fails to start."
        case .procSysWritable:
            "`/proc/sys` is read-only in a container: even root (also via `docker compose exec`) cannot change a "
                + "sysctl at runtime. Set it under `sysctls:`."
        case .sysctlsNeedRoot:
            "`sysctls` apply to the container's namespaces whatever `user:` the service runs as; they do not need root."
        case .booleanSysctlAccepted:
            "A YAML boolean is not a sysctl value: `net.ipv4.ip_forward: true` reaches the kernel as `true` and the "
                + "container fails to start; write `1`."
        case .portStartSysctlApplies:
            "`net.ipv4.ip_unprivileged_port_start` under `sysctls:` does apply: Docker sets it to 0, and setting it to "
                + "1024 makes ports below 1024 need privilege again."
        default:
            sharedMemory(fact)
        }
    }

    static func sharedMemory(_ fact: KernelFact) -> String {
        switch fact {
        case .shmDefaults64:
            "Without `shm_size`, a container's `/dev/shm` is 64 MB."
        case .shmUnitsFlexible:
            "`shm_size` takes `256m`, `1gb`, `1G` and `256MiB` alike."
        case .bareShmIsBytes:
            "A bare number in `shm_size` is bytes, not megabytes: `shm_size: 2048` gives a 4 KB `/dev/shm`. Write a "
                + "unit (`2g`)."
        case .shmReservesMemory:
            "`shm_size` is a cap, not a reservation: `shm_size: 4g` starts on a host with 2 GB, and memory is used "
                + "only as the service writes to `/dev/shm`."
        case .shmCountsAgainstMemory:
            "What a service writes to `/dev/shm` counts against its memory limit: filling it past `mem_limit` gets the "
                + "container OOM-killed (exit 137)."
        case .shmGrowsPastSize:
            "`/dev/shm` does not grow past its size: writes beyond it fail with \"no space left on device\"."
        case .shmWorksWithHostIpc:
            "With `ipc: host`, `shm_size` has no effect: the container uses the host's `/dev/shm`."
        case .shmSurvivesRestart:
            "`/dev/shm` is emptied by `docker compose restart`; only the container's own filesystem keeps its files."
        default:
            "The keys are `ulimits`, `sysctls` and `shm_size`: `ulimit:`, `sysctl:` and `shm-size:` are refused by "
                + "Compose (\"Additional property ... is not allowed\")."
        }
    }

    static func problem(_ problem: KernelProblem) -> String {
        switch problem {
        case let .ulimitMissingBound(name, missing):
            "`\(name)` needs both `soft` and `hard`; Compose stops with \"\(missing) is required\". Give both, or one "
                + "number for both."
        case let .softAboveHard(name, _, _):
            "`\(name)`'s soft limit is above its hard limit: the container fails to start. Keep soft at or below hard."
        case .nofileUnlimited:
            "`nofile: -1` (unlimited) makes the container fail to start: open files need a number, at most the "
                + "kernel's `fs.nr_open` (1048576 by default)."
        case let .nofileAboveNrOpen(value):
            "`nofile` \(value) is above the kernel's default `fs.nr_open` (1048576): the container fails to start."
        case let .ulimitNotNumber(name, value):
            "`\(name): \(value)` is refused by Compose: a ulimit takes a number (`-1` for unlimited, except "
                + "`nofile`)."
        case .ulimitsList:
            "`ulimits:` is written as a list, which Compose refuses: use a mapping "
                + "(`nofile: {soft: 1024, hard: 4096}`)."
        case let .unknownUlimit(name):
            "`\(name)` is not a ulimit the runtime knows: the container fails to start (\"wrong rlimit value\")."
        case let .misspelledKey(key, correct):
            "`\(key):` is not a service key; Compose stops (\"Additional property \(key) is not allowed\"). The key is "
                + "`\(correct):`."
        default:
            sysctlProblem(problem)
        }
    }

    static func sysctlProblem(_ problem: KernelProblem) -> String {
        switch problem {
        case let .hostWideSysctl(name):
            "`\(name)` is host-wide: under `sysctls:` the container fails to start (\"is not in a separate kernel "
                + "namespace\"). Set it on the Docker host."
        case let .sysctlInHostNamespace(name, mode):
            "`\(name)` cannot be set with `\(mode)`: the container fails to start. Drop one of the two."
        case let .booleanSysctl(name, value):
            "`\(name): \(value)` reaches the kernel as `\(value)` and the container fails to start: write `1` or `0`."
        default:
            "Spaces around `=` in a `sysctls` list item stay in the sysctl's name: the container fails to start. "
                + "Write `name=value` without spaces."
        }
    }

    /// The code a problem rests on.
    static func line(_ problem: KernelProblem) -> String {
        switch problem {
        case let .ulimitMissingBound(name, missing): "ulimits.\(name) without \(missing)"
        case let .softAboveHard(name, soft, hard): "ulimits.\(name): soft \(soft), hard \(hard)"
        case .nofileUnlimited: "ulimits.nofile: -1"
        case let .nofileAboveNrOpen(value): "ulimits.nofile: \(value)"
        case let .ulimitNotNumber(name, value): "ulimits.\(name): \(value)"
        case .ulimitsList: "ulimits: a list"
        case let .unknownUlimit(name): "ulimits.\(name)"
        default: sysctlLine(problem)
        }
    }

    static func sysctlLine(_ problem: KernelProblem) -> String {
        switch problem {
        case let .misspelledKey(key, _): "\(key):"
        case let .hostWideSysctl(name): "sysctls: \(name)"
        case let .sysctlInHostNamespace(name, mode): "sysctls: \(name) with \(mode)"
        case let .booleanSysctl(name, value): "sysctls: \(name): \(value)"
        default: spacedLine(problem)
        }
    }

    static func spacedLine(_ problem: KernelProblem) -> String {
        guard case let .spacedSysctl(item) = problem else { return "" }
        return "sysctls: \(item)"
    }
}
