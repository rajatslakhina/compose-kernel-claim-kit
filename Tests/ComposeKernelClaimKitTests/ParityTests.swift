import Testing
@testable import ComposeKernelClaimKit

/// The reader's verdict on each compose file the oracle ran, against what Compose and the Engine did with it.
struct ParityTests {
    /// Refused or not depending on the host's kernel (which `net.*` keys a network namespace has, whether a value is
    /// in range, the host's `fs.nr_open`): the kit stays silent.
    static let kernelDependent: Set<String> = ["sysctlBadValue", "sysctlRmemMax", "sysctlUnknownNet", "nofileAboveNrOpen"]

    @Test func everyRefusalIsFoundAndNothingElse() throws {
        let cases = try Oracle.load()
        #expect(cases.count == 92)
        var refused = 0
        var judged = 0
        // The `...Create` twins passed `create` and failed at start: their `up -d` twin is the one judged.
        for (name, entry) in cases where !Self.kernelDependent.contains(name) && !name.hasSuffix("Create") {
            guard let config = entry.config else { continue }
            judged += 1
            let failed = config.exit != 0 || (entry.create?.exit ?? 0) != 0
            if failed { refused += 1 }
            #expect(problems(entry.file).isEmpty != failed, "\(name): \(problems(entry.file))")
        }
        #expect(judged == 70)
        #expect(refused == 24)
    }

    @Test func configAndCreatePassWhatFailsAtStart() throws {
        let cases = try Oracle.load()
        let twins = cases.keys.filter { $0.hasSuffix("Create") }
        #expect(twins.count == 14)
        for name in twins {
            #expect(cases[name]?.config?.exit == 0 && cases[name]?.create?.exit == 0, "\(name)")
            let started = String(name.dropLast("Create".count))
            #expect(cases[started]?.create?.exit == 1, "\(started)")
            #expect(cases[started]?.inspect?.state.ExitCode ?? 0 >= 127, "\(started)")
        }
        #expect(cases["sysctlMaxMapCount"]?.create?.error.contains("is not in a separate kernel namespace") == true)
        #expect(cases["sysctlHostNetwork"]?.create?.error.contains("not allowed in host network namespace") == true)
        #expect(cases["nofileSoftAboveHard"]?.create?.error.contains("rlimit type 7: invalid argument") == true)
        #expect(cases["nofileUnlimited"]?.create?.error.contains("operation not permitted") == true)
        #expect(cases["ulimitsUnknownName"]?.create?.error.contains("RLIMIT_FOO") == true)
        for name in ["nofileSoftOnly", "nofileHardOnly", "nofileUnlimitedWord", "ulimitsList", "ulimitsTypoKey",
                     "sysctlTypoKey", "shmTypoKey"] {
            #expect(cases[name]?.config?.exit == 15, "\(name)")
        }
    }

    @Test func measuredValuesMatchTheFacts() throws {
        let cases = try Oracle.load()
        func probe(_ name: String) throws -> [String: String] { try #require(cases[name]?.probe) }
        // Facts 1, 6, 8: single values, -1, upper-case names.
        #expect(try probe("nofileSingle")["nofile"] == "65536/65536" && probe("nofileQuoted")["nofile"] == "65536/65536")
        #expect(try probe("memlockUnlimited")["memlock"] == "unlimited/unlimited")
        #expect(try probe("coreUnlimited")["core"] == "unlimited/unlimited")
        #expect(try probe("ulimitsUppercase")["nofile"] == "1024/1024")
        // Facts 9-10: non-root users, raising and lowering limits from inside.
        #expect(try probe("nofileUser")["nofile"] == "2048/2048")
        let mid = try probe("nofileRaiseMid")
        #expect(mid["raiseHard8192"] == "fail" && mid["lowerBoth"] == "ok")
        #expect(try probe("nofileRaiseMidSysResource")["raiseHard8192"] == "ok")
        #expect(try probe("nofileSoftHard")["nofile"] == "1024/4096" && probe("nofileSoftHard")["raiseSoft4096"] == "ok")
        // Facts 11-12: nproc exempts root and counts the uid's processes everywhere.
        #expect(try probe("nprocRootLow")["forks"] == "30" && probe("nprocRootLowDropAll")["forks"] == "30")
        #expect(try probe("nprocUser")["forks"] == "3")
        #expect(cases["nprocSharedUid"]?.inspect?.state.ExitCode == 255)
        #expect(try probe("nprocSharedUidControl")["forks"] == "8")
        // Facts 13, 17, 19-20, 22: sysctls that work, `/proc/sys`, non-root users, the port-start sysctl.
        #expect(try probe("sysctlMap")["somaxconn"] == "1024" && probe("sysctlList")["somaxconn"] == "1024")
        #expect(try probe("sysctlShmmax")["shmmax"] == "68719476736" && probe("sysctlMqueue")["mqMsgMax"] == "100")
        #expect(try probe("baseline")["procSys"] == "ro" && probe("baseline")["somaxconnWrite"] == "fail")
        #expect(try probe("sysctlUser")["somaxconn"] == "1024")
        #expect(try probe("sysctlPortStartDefault")["bind80"] == "ok" && probe("sysctlPortStart")["bind80"] == "fail")
        // Facts 23-29: shared memory.
        #expect(try probe("shmDefault")["shmSizeK"] == "65536")
        for name in ["shm256m", "shmBytes", "shmMiB"] { #expect(try probe(name)["shmSizeK"] == "262144", "\(name)") }
        #expect(try probe("shm1gb")["shmSizeK"] == "1048576" && probe("shm1G")["shmSizeK"] == "1048576")
        #expect(try probe("shmSmallInt")["shmSizeK"] == "4" && probe("shmAboveMemory")["shmSizeK"] == "4194304")
        #expect(cases["shmMemLimit"]?.inspect?.state.OOMKilled == true)
        #expect(try probe("shmWithinLimit")["dd"] == "0" && probe("shmFillDefault")["dd"] == "1")
        #expect(try probe("shmHostIpc")["shmSizeK"] != "262144")
    }

    @Test func lifecycleCasesMatchTheFacts() throws {
        let cases = try Oracle.load()
        let exec = try #require(cases["execLimits"]?.steps)
        #expect(exec.map(\.out) == ["1024\n4096", "1024", "262144", "1024\n4096", "1024", nil, "1024\n1024", "keep"])
        let restart = try #require(cases["restartShm"]?.steps)
        #expect(restart.map(\.exit) == [0, 0, 2, 0])
    }
}
