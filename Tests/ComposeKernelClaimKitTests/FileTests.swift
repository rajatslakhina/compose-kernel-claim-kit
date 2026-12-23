import Testing
@testable import ComposeKernelClaimKit

/// The answer's own compose file: what Compose refused, or what made the container fail to start.
struct FileTests {
    @Test func ulimitProblems() {
        #expect(problems("services:\n  s:\n    ulimits:\n      nofile:\n        soft: 1024\n")
            == [.ulimitMissingBound(name: "nofile", missing: "hard")])
        #expect(problems("services:\n  s:\n    ulimits:\n      nofile:\n        hard: 4096\n")
            == [.ulimitMissingBound(name: "nofile", missing: "soft")])
        #expect(problems("services:\n  s:\n    ulimits:\n      nofile: {soft: 8192, hard: 4096}\n")
            == [.softAboveHard(name: "nofile", soft: 8192, hard: 4096)])
        #expect(problems("services:\n  s:\n    ulimits:\n      memlock:\n        soft: -1\n        hard: 65536\n")
            == [.softAboveHard(name: "memlock", soft: -1, hard: 65536)])
        #expect(problems("services:\n  s:\n    ulimits:\n      nofile: -1\n") == [.nofileUnlimited])
        #expect(problems("services:\n  s:\n    ulimits:\n      nofile: unlimited\n")
            == [.ulimitNotNumber(name: "nofile", value: "unlimited")])
        #expect(problems("services:\n  s:\n    ulimits:\n      nofile: {soft: 1024, hard: lots}\n")
            == [.ulimitNotNumber(name: "nofile", value: "lots")])
        #expect(problems("services:\n  s:\n    ulimits:\n      - \"nofile=1024:2048\"\n") == [.ulimitsList])
        #expect(problems("services:\n  s:\n    ulimits:\n      foo: 10\n") == [.unknownUlimit("foo")])
        #expect(problems("services:\n  s:\n    ulimits:\n      nofile: {}\n")
            == [.ulimitMissingBound(name: "nofile", missing: "soft")])
    }

    @Test func ulimitsThatWorkAreQuiet() {
        for yaml in ["services:\n  s:\n    ulimits:\n      nofile: 65536\n      memlock: -1\n      core: 0\n",
                     "services:\n  s:\n    ulimits:\n      nofile: \"65536\"\n      NOFILE: 1024\n",
                     "services:\n  s:\n    ulimits:\n      nofile:\n        soft: 1024\n        hard: 4096\n",
                     "services:\n  s:\n    ulimits: {nofile: 1048576, stack: 16777216}\n",
                     "services:\n  s:\n    ulimits:\n      memlock:\n        soft: -1\n        hard: -1\n",
                     "services:\n  s:\n    ulimits:\n      nproc: 65535 # per uid\n    shm_size: 2gb\n",
                     // Above the host's `fs.nr_open` it fails, but a host can raise that: numbers are left alone.
                     "services:\n  s:\n    ulimits:\n      nofile: 2000000\n"] {
            #expect(problems(yaml).isEmpty, "\(yaml)")
        }
    }

    @Test func sysctlProblems() {
        #expect(problems("services:\n  s:\n    sysctls:\n      vm.max_map_count: 262144\n")
            == [.hostWideSysctl("vm.max_map_count")])
        #expect(problems("services:\n  s:\n    sysctls:\n      - fs.file-max=100000\n      - kernel.pid_max=100000\n")
            == [.hostWideSysctl("fs.file-max"), .hostWideSysctl("kernel.pid_max")])
        #expect(problems("services:\n  s:\n    network_mode: host\n    sysctls:\n      net.core.somaxconn: 1024\n")
            == [.sysctlInHostNamespace(name: "net.core.somaxconn", mode: "network_mode: host")])
        #expect(problems("services:\n  s:\n    ipc: \"host\"\n    sysctls: [kernel.shmmax=68719476736, fs.mqueue.msg_max=100]\n")
            == [.sysctlInHostNamespace(name: "kernel.shmmax", mode: "ipc: host"),
                .sysctlInHostNamespace(name: "fs.mqueue.msg_max", mode: "ipc: host")])
        #expect(problems("services:\n  s:\n    sysctls:\n      net.ipv4.ip_forward: true\n")
            == [.booleanSysctl(name: "net.ipv4.ip_forward", value: "true")])
        #expect(problems("services:\n  s:\n    sysctls:\n      net.ipv4.ip_forward: \"true\"\n      a.b: yes\n      c.d: On\n")
            == [.booleanSysctl(name: "net.ipv4.ip_forward", value: "\"true\""), .booleanSysctl(name: "a.b", value: "yes"),
                .booleanSysctl(name: "c.d", value: "On")])
        #expect(problems("services:\n  s:\n    sysctls:\n      - net.core.somaxconn = 1024\n")
            == [.spacedSysctl("net.core.somaxconn = 1024")])
        #expect(problems("services:\n  s:\n    sysctls: {vm.swappiness: 10}\n") == [.hostWideSysctl("vm.swappiness")])
    }

    @Test func sysctlsThatWorkAreQuiet() {
        for yaml in ["services:\n  s:\n    sysctls:\n      net.core.somaxconn: 1024\n      kernel.shmmax: 68719476736\n",
                     "services:\n  s:\n    sysctls:\n      - net.ipv4.ip_local_port_range=1024 65000\n      - nothing\n",
                     "services:\n  s:\n    sysctls:\n      net.ipv4.ip_forward: \"1\"\n      kernel.hostname: x\n",
                     "services:\n  s:\n    sysctls:\n      dev.raid.speed_limit_min: 1000\n      fs.mqueue.msg_max: 100\n",
                     "services:\n  s:\n    ipc: host\n    shm_size: 256m\n    sysctls:\n      net.core.somaxconn: 1024\n"] {
            #expect(problems(yaml).isEmpty, "\(yaml)")
        }
    }

    @Test func misspelledKeys() {
        #expect(problems("services:\n  s:\n    shm-size: 256m\n    ulimit:\n      nofile: 1024\n    sysctl:\n      a: 1\n")
            == [.misspelledKey(key: "ulimit", correct: "ulimits"), .misspelledKey(key: "sysctl", correct: "sysctls"),
                .misspelledKey(key: "shm-size", correct: "shm_size")])
    }

    @Test func notAComposeFileOrNotAService() {
        #expect(problems("ulimits:\n  nofile: -1\n").isEmpty)
        #expect(problems("services:\n  # comment\n\n  s:\n    image: x\nvolumes:\n  data: {}\n").isEmpty)
        #expect(problems("services:\n  s:\n    - stray\n    image:x\n    : nothing\n").isEmpty)
    }

    @Test func aFileAfterAWarningIsTheBrokenOneAndStaysQuiet() {
        let answer = "Your current file is wrong:\n```yaml\nservices:\n  s:\n    ulimits:\n      nofile: -1\n```"
        #expect(kinds(answer).isEmpty)
        let shown = "Use this:\n```yaml\nservices:\n  s:\n    ulimits:\n      nofile: -1\n```"
        #expect(kinds(shown) == [.fileProblem(.nofileUnlimited)])
    }

    @Test func everyProblemHasALineAndACorrection() {
        let all: [KernelProblem] = [
            .ulimitMissingBound(name: "nofile", missing: "hard"), .softAboveHard(name: "nofile", soft: 2, hard: 1),
            .nofileUnlimited, .ulimitNotNumber(name: "nofile", value: "x"),
            .ulimitsList, .unknownUlimit("foo"), .misspelledKey(key: "ulimit", correct: "ulimits"),
            .hostWideSysctl("vm.swappiness"), .sysctlInHostNamespace(name: "net.core.somaxconn", mode: "ipc: host"),
            .booleanSysctl(name: "net.ipv4.ip_forward", value: "true"), .spacedSysctl("a = 1")
        ]
        for problem in all {
            #expect(!problem.description.isEmpty && !Wording.problem(problem).isEmpty)
        }
        #expect(Set(all.map(Wording.problem)).count == all.count)
    }
}
