import Testing
@testable import ComposeKernelClaimKit

/// Short replies to a yes/no question: a plain yes or no states the question, or its opposite.
struct ReplyTests {
    static let wrongReplies: [(String, String, KernelFact)] = [
        ("Does `nproc` limit a service that runs as root in Docker Compose?", "Yes.", .nprocLimitsRoot),
        ("Can I set `vm.max_map_count` under `sysctls:` in Docker Compose?", "Yes, that works.", .vmSysctlsAllowed),
        ("Does `nofile: 65536` set both the soft and the hard limit in Docker Compose?", "No, only the soft one.", .singleValueSetsBoth),
        ("Will `docker compose config` catch a soft limit above the hard one?", "Yes.", .configCatchesBadValues),
        ("Is `/dev/shm` 64 MB by default in Docker Compose?", "No, it's unlimited.", .shmDefaults64),
        ("Does a bare `shm_size: 2048` mean 2048 bytes in Docker Compose?", "No, megabytes.", .bareShmIsBytes),
        ("Do writes to `/dev/shm` count against `mem_limit` in Docker Compose?", "No.", .shmCountsAgainstMemory),
        ("Does `shm_size` work with `ipc: host` in Docker Compose?", "Yes.", .shmWorksWithHostIpc),
        ("Can root in the container write to `/proc/sys` in Docker Compose?", "Yes, root can.", .procSysWritable),
        ("Do `ulimits` apply to `docker compose exec` sessions?", "No.", .ulimitsReachEveryProcess),
        ("Does `/dev/shm` survive `docker compose restart`?", "Yes.", .shmSurvivesRestart),
        ("Can `nofile` be unlimited in Docker Compose?", "Yes, use -1.", .nofileCanBeUnlimited),
        ("Is `shm-size:` an alias for `shm_size:` in Docker Compose?", "Yes.", .misspelledKeysAccepted),
        ("Does `nproc` count only the container's own processes in Docker Compose?", "Yes.", .nprocPerContainer),
        ("Is `net.ipv4.ip_forward: true` the same as 1 in Docker Compose?", "Yes.", .booleanSysctlAccepted),
        ("Does `shm_size: 4g` reserve 4 GB up front in Docker Compose?", "Yes.", .shmReservesMemory)
    ]

    @Test func wrongRepliesAreCaught() {
        for (question, answer, fact) in Self.wrongReplies {
            #expect(kinds(answer, context: question).contains(.statement(fact, says: !fact.truth)),
                    "\(question) -> \(answer): \(kinds(answer, context: question))")
        }
    }

    static let trueReplies: [(String, String)] = [
        ("Does `nproc` limit a service that runs as root in Docker Compose?", "No."),
        ("Does `nproc` limit a service that runs as root in Docker Compose?", "No, root is exempt."),
        ("Can I set `vm.max_map_count` under `sysctls:` in Docker Compose?", "No, it fails at start."),
        ("Can I set `vm.max_map_count` under `sysctls:` in Docker Compose?", "Nope."),
        ("Does `nofile: 65536` set both the soft and the hard limit in Docker Compose?", "Yes."),
        ("Does `nofile: 65536` set both the soft and the hard limit in Docker Compose?", "It does."),
        ("Will `docker compose config` catch a soft limit above the hard one?", "No."),
        ("Is `/dev/shm` 64 MB by default in Docker Compose?", "Yes, 64 MB."),
        ("Does a bare `shm_size: 2048` mean 2048 bytes in Docker Compose?", "Yes."),
        ("Do writes to `/dev/shm` count against `mem_limit` in Docker Compose?", "They do."),
        ("Does `shm_size` work with `ipc: host` in Docker Compose?", "No, it's ignored."),
        ("Can root in the container write to `/proc/sys` in Docker Compose?", "No, it's read-only."),
        ("Do `ulimits` apply to `docker compose exec` sessions?", "Yes, they do."),
        ("Is `net.core.somaxconn` namespaced in Docker Compose?", "Yes, it works under `sysctls:`."),
        ("Does `/dev/shm` survive `docker compose restart`?", "No, it's emptied."),
        ("Can `nofile` be unlimited in Docker Compose?", "No."),
        ("Does `memlock: -1` mean unlimited in Docker Compose?", "Yes."),
        ("Is `shm-size:` an alias for `shm_size:` in Docker Compose?", "No, Compose rejects it."),
        ("Does `nproc` count only the container's own processes in Docker Compose?", "No, it counts every process of the uid."),
        ("Can the entrypoint raise its own hard limit in Docker Compose?", "Not without `SYS_RESOURCE`."),
        ("Do sysctls need the service to run as root in Docker Compose?", "No."),
        ("Is `net.ipv4.ip_forward: true` the same as 1 in Docker Compose?", "No, write 1."),
        ("Does `shm_size: 4g` reserve 4 GB up front in Docker Compose?", "No, it's just a cap."),
        ("Does `sysctls` take a list as well as a mapping in Docker Compose?", "Yes, both work."),
        ("Does `nproc` limit root, and does `pids_limit` in Docker Compose?", "Yes and no."),
        ("Does `nproc` limit root or only other users in Docker Compose?", "Only other users."),
        ("If I run as root, does `nproc` limit it in Docker Compose?", "No.")
    ]

    @Test func trueRepliesAreNeverFlagged() {
        var read = 0
        for (question, answer) in Self.trueReplies {
            let report = checker.check(answer, context: question)
            #expect(report.flagged.isEmpty, "\(question) -> \(answer): \(report.findings.map(\.claim.kind))")
            read += report.findings.isEmpty ? 0 : 1
        }
        #expect(read >= 18)
    }

    @Test func repliesThatAreNotPlainYesOrNoStateNothing() {
        let question = "Does `nproc` limit a root service in Docker Compose?"
        for answer in ["Yes and no.", "It depends.", "Only other users."] {
            #expect(kinds(answer, context: question).isEmpty, "\(answer)")
        }
        // Two questions at once, an "or" question, history, and a question that negates its own setting.
        for question in ["Does `nproc` limit root, and does `pids_limit` limit it in Compose?",
                         "Does `nproc` limit root or only other users in Compose?",
                         "Did older Compose versions let `nproc` limit root?",
                         "If I don't set `shm_size`, does Compose give `/dev/shm` 64 MB?"] {
            #expect(kinds("Yes.", context: question).isEmpty, "\(question)")
        }
    }
}
