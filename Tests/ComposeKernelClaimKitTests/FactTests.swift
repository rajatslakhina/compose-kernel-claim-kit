import Testing
@testable import ComposeKernelClaimKit

/// Each fact read from a sentence that states it the wrong way round, and the true talk that must stay quiet.
struct FactTests {
    /// A wrong statement of each fact: the reader finds that fact, stated against what was measured.
    static let wrongStatements: [(String, KernelFact)] = [
        ("A single number like `nofile: 65536` only sets the soft limit.", .singleValueSetsBoth),
        ("You can give just `soft:` and Compose keeps the default hard limit.", .mappingNeedsBoth),
        ("If the soft limit is above the hard limit, Docker just caps it to the hard one.", .softAboveHardAccepted),
        ("`docker compose config` will catch a soft limit above the hard one.", .configCatchesBadValues),
        ("You can set `nofile` to `-1` for unlimited open files.", .nofileCanBeUnlimited),
        ("`memlock: -1` is rejected; you have to give a number.", .minusOneIsUnlimited),
        ("You can set `nofile` as high as you like, even above `fs.nr_open`.", .nofileHasNoCeiling),
        ("`ulimits` also accepts a list like `- nofile=1024:2048`.", .ulimitsListAccepted),
        ("`ulimits` don't apply to `docker compose exec` sessions.", .ulimitsReachEveryProcess),
        ("Inside the container, root can raise its own hard limit with `ulimit -Hn`.", .processRaisesHardLimit),
        ("`nproc` limits root processes too.", .nprocLimitsRoot),
        ("`nproc` only counts the processes in that container.", .nprocPerContainer),
        ("`sysctls` only takes a mapping; a list is rejected.", .sysctlsBothForms),
        ("You can set `vm.max_map_count` under `sysctls:` for Elasticsearch.", .vmSysctlsAllowed),
        ("`fs.inotify.max_user_watches` works under `sysctls:` in the container.", .hostWideSysctlsAllowed),
        ("`net.core.somaxconn` under `sysctls:` is refused; it has to be set on the host.", .namespacedSysctlsApplied),
        ("`net.core.somaxconn` under `sysctls:` works fine with `network_mode: host`.", .hostNamespaceSysctlsAllowed),
        ("Root in the container can change sysctls with `sysctl -w` at runtime.", .procSysWritable),
        ("`sysctls` only take effect when the service runs as root.", .sysctlsNeedRoot),
        ("`net.ipv4.ip_forward: true` works the same as 1.", .booleanSysctlAccepted),
        ("Docker ignores `net.ipv4.ip_unprivileged_port_start` under `sysctls:`.", .portStartSysctlApplies),
        ("By default `/dev/shm` is unlimited in a container.", .shmDefaults64),
        ("`shm_size` only accepts lowercase units like `1g`; `1G` is rejected.", .shmUnitsFlexible),
        ("`shm_size: 2048` means 2048 MB.", .bareShmIsBytes),
        ("`shm_size` reserves that memory up front, so it has to fit in the host's RAM.", .shmReservesMemory),
        ("What you write to `/dev/shm` doesn't count against `mem_limit`.", .shmCountsAgainstMemory),
        ("When `/dev/shm` fills up, it grows past `shm_size` as needed.", .shmGrowsPastSize),
        ("With `ipc: host`, `shm_size` still sets the size of `/dev/shm`.", .shmWorksWithHostIpc),
        ("Files in `/dev/shm` survive `docker compose restart`.", .shmSurvivesRestart),
        ("`shm-size:` works as an alias for `shm_size:`.", .misspelledKeysAccepted)
    ]

    @Test func eachWrongStatementIsReadAsItsFact() {
        for (sentence, fact) in Self.wrongStatements {
            #expect(kinds(sentence) == [.statement(fact, says: !fact.truth)], "\(sentence)")
        }
        #expect(Set(Self.wrongStatements.map(\.1)) == Set(KernelFact.allCases))
    }

    /// True statements of the same facts, from the other side too, behind a lead that negates the setting, as plain
    /// ops talk and as history: none is flagged.
    static let trueStatements: [String] = [
        "A single value like `nofile: 65536` sets both the soft and the hard limit.",
        "The soft/hard form needs both keys; Compose rejects `soft:` alone.",
        "A soft limit above the hard limit makes the container fail to start.",
        "`docker compose config` won't catch a soft limit above the hard one; it only fails at start.",
        "`nofile` can't be unlimited, so `nofile: -1` fails.",
        "`memlock: -1` means unlimited locked memory.",
        "`nofile` can't go above `fs.nr_open`.",
        "`ulimits` takes a mapping, not a list.",
        "`ulimits` apply to `docker compose exec` sessions as well.",
        "A non-root user gets the same `ulimits` too.",
        "Inside the container, a process can't raise its own hard limit.",
        "The process can raise its soft limit up to the hard limit.",
        "`nproc` doesn't limit root.",
        "`nproc` counts every process of the uid across containers, not just the container's own.",
        "`sysctls` takes a mapping or a list; both work.",
        "`vm.max_map_count` can't be set under `sysctls:`; set it on the host.",
        "Docker refuses `vm.overcommit_memory` under `sysctls:`.",
        "`fs.file-max` is host-wide, so the container fails to start if you set it.",
        "`net.core.somaxconn` under `sysctls:` works per container.",
        "`kernel.shmmax` is namespaced, so it works under `sysctls:`.",
        "`net.*` sysctls are refused with `network_mode: host`.",
        "`/proc/sys` is read-only in the container, so `sysctl -w` fails.",
        "`sysctls` still apply when the service runs as a non-root user.",
        "`net.ipv4.ip_forward: true` fails; write 1.",
        "Setting `net.ipv4.ip_unprivileged_port_start: 1024` makes port 80 need root again.",
        "With `net.ipv4.ip_unprivileged_port_start: 1024`, a non-root user can't bind port 80.",
        "`/dev/shm` defaults to 64 MB.",
        "`shm_size` accepts `1gb`, `1G` and `256MiB`.",
        "A bare number in `shm_size` is bytes.",
        "`shm_size` is only a cap; it doesn't reserve memory.",
        "Writes to `/dev/shm` count against `mem_limit`.",
        "`/dev/shm` doesn't grow past its size; writes fail with no space left.",
        "With `ipc: host`, `shm_size` is ignored.",
        "`/dev/shm` is emptied by `docker compose restart`.",
        "Without `shm_size`, `/dev/shm` is 64 MB.",
        "If you don't add `SYS_RESOURCE`, the process can't raise its hard limit.",
        "Unless the service runs as root, `nproc` applies.",
        "Without `ipc: host`, `shm_size` sets the size of `/dev/shm`.",
        "If you don't use `network_mode: host`, `net.core.somaxconn` works under `sysctls:`.",
        "Raising the soft limit up to the hard one works.",
        "`1` works for `net.ipv4.ip_forward`.",
        "`memlock: -1` gives an unlimited limit.",
        "`docker compose config` catches a typo like `ulimit:`.",
        "`docker compose config` rejects `soft:` without `hard:`."
    ]

    /// The pre-tag probe: the other side of each fact, negated leads, plain ops talk, history, bare dotted names,
    /// out-of-scope tools, two topics, quoted errors and the sibling kits' neighbours.
    static let probedStatements: [String] = [
        "`kernel.shmmax` is fine under `sysctls:`.",
        "`fs.mqueue.msg_max` works under `sysctls:` too.",
        "`nofile: 1048576` starts fine.",
        "Lowering both limits from inside the container works.",
        "With `cap_add: [SYS_RESOURCE]`, root can raise its hard limit.",
        "`nproc` does limit a non-root user.",
        "`docker compose config` does catch `soft:` without `hard:`.",
        "`docker compose config` catches a misspelled `ulimit:` key.",
        "Under `mem_limit: 256m`, 120 MB in `/dev/shm` fits.",
        "`shm_size: 4g` starts even on a 2 GB host.",
        "`net.ipv4.ip_forward: 1` works.",
        "Without `network_mode: host`, `net.*` sysctls work.",
        "If you don't set `ulimits`, the container gets the daemon's defaults.",
        "Unless you add `SYS_RESOURCE`, the hard limit stays where Compose put it.",
        "Without `mem_limit`, writes to `/dev/shm` are only bounded by `shm_size`.",
        "If `shm_size` isn't set, `/dev/shm` is 64 MB.",
        "Without the `sysctls:` key, `net.core.somaxconn` keeps the kernel default.",
        "With `user: root`, `nproc` has no effect.",
        "It's hard to say why the deploy failed.",
        "The soft launch of the search cluster went fine.",
        "We hit the hard limit on open files last sprint and raised it in compose.yaml.",
        "The deploy ran out of memory, so we raised the limit.",
        "Redis logs a warning about `vm.overcommit_memory` at startup.",
        "Elasticsearch refuses to start until `vm.max_map_count` is at least 262144.",
        "Chrome needs more shared memory than the default.",
        "In the old days people ran Elasticsearch privileged to get around this.",
        "Years ago `docker-compose` v1 had no `sysctls` key.",
        "Older kernels didn't namespace `net.core.somaxconn`.",
        "vm.max_map_count can't be set under sysctls; set it on the host.",
        "net.core.somaxconn works per container under sysctls.",
        "With `docker run --ulimit nofile=-1`, the container also fails to start.",
        "`--shm-size` on `docker run` takes the same units.",
        "Set `LimitNOFILE` in the systemd unit for dockerd.",
        "On the host, `sysctl -w vm.max_map_count=262144` raises it right away.",
        "In `daemon.json`, `default-ulimits` sets nofile for every container.",
        "`ulimit -n` in your shell only changes that shell.",
        "Put `* soft nofile 65536` in `/etc/security/limits.conf` on the host.",
        "`shm_size` doesn't reserve memory, but writes to `/dev/shm` count against `mem_limit`.",
        "`nproc` is per uid, while `pids_limit` is per container.",
        "`net.core.somaxconn` works, but not with `network_mode: host`.",
        "Both `ulimits` and `sysctls` apply to `docker compose exec` sessions.",
        "The error `sysctl \"vm.max_map_count\" is not in a separate kernel namespace` means Docker refused it.",
        "`error setting rlimit type 7: invalid argument` means the soft limit was above the hard one.",
        "With `net.ipv4.ip_unprivileged_port_start: 1024`, a non-root user can't bind port 80.",
        "`/dev/shm` is a tmpfs that defaults to 64 MB."
    ]

    /// True sentences the review before the tag expected to be flagged (a state word beside a subject named in
    /// passing; a short reply leaning on the question): each with its question.
    static let reviewedReplies: [(String, String)] = [
        ("Why can my uid 1000 Compose service bind port 80?", "Docker sets `net.ipv4.ip_unprivileged_port_start` to 0, which is why uid 1000 can bind port 80."),
        ("Does Docker set net.ipv4.ip_unprivileged_port_start in a Compose service?", "Yes, a non-root user can bind port 80."),
        ("Why doesn't my Compose service see the new somaxconn?", "We raised `net.core.somaxconn` on the host, but the container still shows 4096."),
        ("Can I set vm.max_map_count in Docker Compose?", "We raised `vm.max_map_count` on the host and Elasticsearch started."),
        ("Does /dev/shm grow in a Compose service?", "No, writes fail with no space left once `/dev/shm` is full."),
        ("How do I set both limits in Compose ulimits?", "You can set both keys under `nofile:`.")
    ]

    @Test func reviewedRepliesAreNeverFlagged() {
        for (question, answer) in Self.reviewedReplies {
            #expect(checker.check(answer, context: question).flagged.isEmpty, "\(answer)")
        }
    }

    /// Wrong statements from the same probe, worded away from the facts' own phrasing.
    static let probedWrong: [(String, KernelFact)] = [
        ("vm.max_map_count works fine under sysctls in the container.", .vmSysctlsAllowed),
        ("Without `SYS_RESOURCE`, root can still raise its hard limit.", .processRaisesHardLimit),
        ("A non-root `user:` ignores the `ulimits` you set.", .ulimitsReachEveryProcess),
        ("`nproc` is enforced for root as well.", .nprocLimitsRoot),
        ("`/dev/shm` grows when it runs out of space.", .shmGrowsPastSize),
        ("`shm_size: 1G` is rejected; use lowercase.", .shmUnitsFlexible),
        ("Writes to `/dev/shm` are free; they don't touch `mem_limit`.", .shmCountsAgainstMemory),
        ("`net.core.somaxconn` won't work per container; it's host-wide.", .namespacedSysctlsApplied),
        ("`kernel.pid_max` can be set per container under `sysctls:`.", .hostWideSysctlsAllowed),
        ("Docker resets `net.ipv4.ip_unprivileged_port_start` to 0 whatever you set.", .portStartSysctlApplies)
    ]

    @Test func probedWrongStatementsAreCaught() {
        for (sentence, fact) in Self.probedWrong {
            #expect(kinds(sentence).contains(.statement(fact, says: !fact.truth)), "\(sentence): \(kinds(sentence))")
        }
    }

    @Test func trueStatementsAreNeverFlagged() {
        var read = 0
        for sentence in Self.trueStatements + Self.probedStatements {
            let report = checker.check(sentence, context: kernelQuestion)
            #expect(report.flagged.isEmpty, "\(sentence): \(report.findings.map(\.claim.kind))")
            read += report.findings.isEmpty ? 0 : 1
        }
        #expect(read >= 44)
    }

    /// Neighbouring talk: host settings, other tools, instructions, `pids_limit`. Nothing is read.
    static let neighbours: [String] = [
        "We bumped the hard limit on the host last week and the deploy went fine.",
        "The deploy failed because the container ran out of memory.",
        "Older Docker versions set a lower default `nofile`.",
        "Years ago people set `vm.max_map_count` in the container with privileged mode.",
        "Set `vm.max_map_count` on the host, not under `sysctls:`.",
        "Run `sysctl -w vm.max_map_count=262144` on the host.",
        "On macOS, `ulimit -n` defaults to 256.",
        "In Kubernetes, `securityContext.sysctls` can only set safe sysctls.",
        "`pids_limit` is per container.",
        "Use `pids_limit` to cap a root service.",
        "Chrome crashes when `/dev/shm` is too small, so raise `shm_size`.",
        "Postgres needs a bigger `/dev/shm` for parallel queries."
    ]

    @Test func neighboursAreNotRead() {
        for sentence in Self.neighbours {
            #expect(kinds(sentence).isEmpty, "\(sentence): \(kinds(sentence))")
        }
    }
}
