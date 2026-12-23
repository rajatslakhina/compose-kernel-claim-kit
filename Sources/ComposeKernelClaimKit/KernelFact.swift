/// One general thing Compose 2.32.4 and Engine 27.4 do or do not do with a service's `ulimits`, `sysctls` and
/// `shm_size`, measured with `docker compose config`, `create`/`up -d`, `exec`, `restart`, `docker inspect` and a
/// probe run inside the container. A claim says it happens (`true`) or not; it holds when that matches what was
/// measured.
public enum KernelFact: String, Sendable, Hashable, CaseIterable {
    /// A single number (`nofile: 65536`) sets both the soft and the hard limit.
    case singleValueSetsBoth
    /// The `soft`/`hard` mapping needs both keys.
    case mappingNeedsBoth
    /// A soft limit above the hard limit is accepted (or capped to it).
    case softAboveHardAccepted
    /// `docker compose config` or `create` catches a bad `ulimits` value or a refused sysctl.
    case configCatchesBadValues
    /// `nofile` can be unlimited (`-1`, `unlimited`).
    case nofileCanBeUnlimited
    /// `-1` means unlimited for `core`, `memlock` and `stack`.
    case minusOneIsUnlimited
    /// `nofile` can be set above the kernel's `fs.nr_open`.
    case nofileHasNoCeiling
    /// `ulimits:` takes a `docker run` style list (`- nofile=1024:2048`).
    case ulimitsListAccepted
    /// `ulimits` apply to a non-root `user:` and to `docker compose exec` processes.
    case ulimitsReachEveryProcess
    /// A process in the container can raise its own hard limit.
    case processRaisesHardLimit
    /// `nproc` limits a service that runs as root.
    case nprocLimitsRoot
    /// `nproc` counts only the container's own processes.
    case nprocPerContainer
    /// `sysctls:` takes a mapping or a list of `key=value` strings.
    case sysctlsBothForms
    /// `vm.*` sysctls (`vm.max_map_count`, `vm.overcommit_memory`) can be set under `sysctls:`.
    case vmSysctlsAllowed
    /// Host-wide sysctls (`fs.file-max`, `fs.inotify.*`, `kernel.pid_max`) can be set under `sysctls:`.
    case hostWideSysctlsAllowed
    /// Namespaced sysctls (`net.*`, `kernel.shm*`, `kernel.msg*`, `fs.mqueue.*`) are applied per container.
    case namespacedSysctlsApplied
    /// `net.*` sysctls work with `network_mode: host` (IPC sysctls with `ipc: host`).
    case hostNamespaceSysctlsAllowed
    /// A process in the container can change sysctls at runtime (`/proc/sys`, `sysctl -w`).
    case procSysWritable
    /// `sysctls` only take effect when the service runs as root.
    case sysctlsNeedRoot
    /// A YAML boolean (`true`) works as a sysctl value.
    case booleanSysctlAccepted
    /// `net.ipv4.ip_unprivileged_port_start` under `sysctls:` changes who can bind ports below 1024.
    case portStartSysctlApplies
    /// Without `shm_size`, `/dev/shm` is 64 MB.
    case shmDefaults64
    /// `shm_size` takes `256m`, `1gb`, `1G` and `256MiB` alike.
    case shmUnitsFlexible
    /// A bare number in `shm_size` is bytes.
    case bareShmIsBytes
    /// `shm_size` reserves memory up front, or must fit in the host's memory.
    case shmReservesMemory
    /// What a service writes to `/dev/shm` counts against its memory limit.
    case shmCountsAgainstMemory
    /// `/dev/shm` grows past its size when it fills up.
    case shmGrowsPastSize
    /// `shm_size` takes effect with `ipc: host`.
    case shmWorksWithHostIpc
    /// `/dev/shm` keeps its files across `docker compose restart`.
    case shmSurvivesRestart
    /// `ulimit:`, `sysctl:` or `shm-size:` are accepted as keys.
    case misspelledKeysAccepted

    /// What was measured.
    public var truth: Bool {
        switch self {
        case .softAboveHardAccepted, .configCatchesBadValues, .nofileCanBeUnlimited, .nofileHasNoCeiling,
             .ulimitsListAccepted, .processRaisesHardLimit, .nprocLimitsRoot, .nprocPerContainer,
             .vmSysctlsAllowed, .hostWideSysctlsAllowed, .hostNamespaceSysctlsAllowed, .procSysWritable,
             .sysctlsNeedRoot, .booleanSysctlAccepted, .shmReservesMemory, .shmGrowsPastSize, .shmWorksWithHostIpc,
             .shmSurvivesRestart, .misspelledKeysAccepted:
            false
        default:
            true
        }
    }
}
