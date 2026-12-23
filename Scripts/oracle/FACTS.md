# What Compose 2.32.4 and Engine 27.4 do with a service's `ulimits`, `sysctls` and `shm_size`

Measured on 2026-12-23 (Docker Compose 2.32.4, Engine 27.4.0 on colima, macOS; a Linux VM with 2007628 KB of memory).
`kernel.py` writes one fresh project per case (the cached `swift:6.0` image, `pull_policy: never`, a run token in every
project name, `PATH` and `HOME` only), runs `docker compose config --format json`, then `docker compose up -d` (or
`create`), reads `HostConfig` and `State` with `docker inspect`, and reads back a probe the service ran: its limits from
`/proc/self/limits`, a set of sysctls from `/proc/sys`, how `/proc/sys` is mounted, whether root could write one sysctl
(`net.core.somaxconn`, which belongs to the container's own network namespace), the size of `/dev/shm`, which `ulimit`
changes the shell could make, and how many children it could fork (at most 30). Two cases run a long-lived container
and use `docker compose exec` and `docker compose restart`; one runs two services as the same uid. It writes
`kernel.json`; the case names below are its keys. Of the 28 files that were refused, `docker compose config` stopped 7
(exit 15: `soft` or `hard` alone, the list form, the word `unlimited`, and the misspelled keys). The other 21 passed
`docker compose config` and failed only when the container **started**; 14 of them were also run with `create` alone
(the `...Create` cases), and `create` passed every one.

The oracle ran three times, plus one case alone a fourth time. The 82 cases of run 1 gave the same results in run 3.
Run 5 added 5 more (`yes`, `on` and `"true"` as a sysctl value, `fs.mqueue.msg_max` with `ipc: host`, and a control
for `nprocSharedUid` with service `a` as uid 1001) and captured `nprocSharedUid`'s stderr. Run 2 added 5 cases (root and uid 1000 under a low `nproc`, a hard-limit raise with and without `SYS_RESOURCE`, two
services sharing a uid); run 3 repeated them with the same results, except that in `nprocSharedUid` service `b` could
not even fork its first `sleep` in runs 3 and 4 (exit 255, no output) where in run 2 it forked none of its children.
`kernel.json` is run 3 plus run 5's five cases.

| # | Fact | Measured | Cases |
|---|------|----------|-------|
| 1 | A single number (`nofile: 65536`, or `"65536"`) sets **both** the soft and the hard limit. | true | `nofileSingle`, `nofileQuoted` |
| 2 | The mapping form needs both `soft` and `hard`: with either one alone Compose stops (`ulimits.nofile hard is required`, `soft is required`). | true | `nofileSoftOnly`, `nofileHardOnly` |
| 3 | A soft limit above the hard limit is **not** accepted or capped: the container fails to start (`error setting rlimit type 7: invalid argument`). | true | `nofileSoftAboveHard` |
| 4 | `docker compose config` and `docker compose create` check neither `ulimits` values and names nor `sysctls` names: soft above hard, `nofile: -1`, `nofile: 2000000`, `foo: 10`, `vm.max_map_count`, `fs.file-max` and `net.*` with `network_mode: host` all passed both, and failed when the container started. | true | the `...Create` cases with their `up` twins |
| 5 | `nofile` cannot be unlimited: `nofile: -1` fails at start (`error setting rlimit type 7: operation not permitted`), and the word `unlimited` is refused by Compose (`parsing "unlimited": invalid syntax`). | true | `nofileUnlimited`, `nofileUnlimitedWord` |
| 6 | For `core`, `memlock` and `stack`, `-1` means unlimited (`memlock: -1` gave `unlimited/unlimited`). | true | `coreUnlimited`, `memlockUnlimited`, `memlockSoftHard` |
| 7 | `nofile` cannot go above the host's `fs.nr_open`: on this host (`fs.nr_open` 1048576, the kernel's default) `nofile: 2000000` failed at start (`operation not permitted`) and `nofile: 1048576` worked. A host that raises `fs.nr_open` allows more, so the kit judges the statement and leaves a number in a file alone. | true | `nofileAboveNrOpen`, `nofileAtNrOpen` |
| 8 | `ulimits:` is a mapping: the `docker run` style list (`- "nofile=1024:2048"`) is refused by Compose. An unknown name (`foo: 10`) passes Compose and fails at start (`wrong rlimit value: RLIMIT_FOO`). Names are not case-sensitive (`NOFILE: 1024` worked). | true | `ulimitsList`, `ulimitsUnknownName`, `ulimitsUppercase` |
| 9 | `ulimits` apply to a non-root `user:` as well, and to processes started with `docker compose exec` (as root and as `-u 1000`); they survive `docker compose restart`. | true | `nofileUser`, `execLimits` |
| 10 | A process in the container **cannot** raise its own hard limit: it can raise the soft limit up to the hard one and lower both, but `ulimit -Hn 8192` over a hard 1024 failed for root. With `cap_add: [SYS_RESOURCE]` root raised it. | true | `nofileRaiseMid`, `nofileRaiseMidSysResource`, `nofileSoftHard` |
| 11 | `nproc` does **not** limit a service that runs as root (uid 0): root forked 30 children under `nproc: 5`, with `cap_drop: [ALL]` too. It limits a non-root `user:` (uid 1000 forked 3 under `nproc: 5`). | true | `nprocRootLow`, `nprocRootLowDropAll`, `nprocUser` |
| 12 | `nproc` counts the processes of the uid across containers, not the container's own: while service `a` held 9 processes as uid 1000, service `b` (uid 1000, the same `nproc: 10`) forked none of its children (run 2) or could not start its shell at all (runs 3-5: exit 255, stderr `exec /usr/bin/bash: resource temporarily unavailable`); with `a` as uid 1001 (run 5) `b` forked 8, all its budget allowed. | true | `nprocSharedUid`, `nprocSharedUidControl` |
| 13 | `sysctls:` takes a mapping (`net.core.somaxconn: 1024`) or a list of `key=value` strings (`- net.core.somaxconn=1024`). | true | `sysctlMap`, `sysctlList` |
| 14 | In the list form, spaces around `=` are kept in the name and value (`"net.core.somaxconn "`), and the container fails to start (`open /proc/sys/net/core/somaxconn : no such file or directory`). | true | `sysctlListSpaced` |
| 15 | `vm.*` sysctls (`vm.max_map_count`, `vm.overcommit_memory`, `vm.swappiness`) **cannot** be set under `sysctls:`: the container fails to start (`sysctl "vm.max_map_count" is not in a separate kernel namespace`). They belong to the host. | true | `sysctlMaxMapCount`, `sysctlOvercommit`, `sysctlSwappiness` |
| 16 | The same holds for other host-wide sysctls: `fs.file-max`, `fs.inotify.max_user_watches` and `kernel.pid_max` fail at start the same way. | true | `sysctlFileMax`, `sysctlInotify`, `sysctlPidMax` |
| 17 | Namespaced sysctls are set per container: `net.core.somaxconn`, `net.ipv4.ip_local_port_range`, `net.ipv4.tcp_keepalive_time`, `net.ipv4.ip_forward` (the container's network namespace), `kernel.shmmax`, `kernel.msgmax` (its IPC namespace) and `fs.mqueue.msg_max`. | true | `sysctlMap`, `sysctlPortRange`, `sysctlKeepalive`, `sysctlIpForward`, `sysctlShmmax`, `sysctlMsgmax`, `sysctlMqueue` |
| 18 | `net.*` sysctls are refused with `network_mode: host` (`not allowed in host network namespace`), and IPC sysctls (`kernel.shmmax`, `fs.mqueue.msg_max`) with `ipc: host` (`not allowed in the hosts ipc namespace`), at start. | true | `sysctlHostNetwork`, `sysctlHostIpc`, `sysctlMqueueHostIpc` |
| 19 | `/proc/sys` is mounted read-only: root in the container could not write `net.core.somaxconn` there, from the service's command or from `docker compose exec`. Set sysctls with `sysctls:`. | true | `baseline`, `execLimits` |
| 20 | `sysctls` apply when the service runs as a non-root `user:` too (`somaxconn` was 1024 for uid 1000). | true | `sysctlUser` |
| 21 | A YAML boolean is not a sysctl value: `net.ipv4.ip_forward: true` reaches the kernel as `true` and the container fails to start (`write /proc/sys/net/ipv4/ip_forward: invalid argument`); so do `"true"`, `yes` and `on`. `1` works. | true | `sysctlIpForwardBool`, `sysctlIpForwardQuotedTrue`, `sysctlIpForwardYes`, `sysctlIpForwardOn`, `sysctlIpForward` |
| 22 | Docker sets `net.ipv4.ip_unprivileged_port_start` to 0 in a container, so a non-root user binds port 80; setting it to 1024 under `sysctls:` makes port 80 need privilege again (uid 1000 could not bind it). | true | `sysctlPortStartDefault`, `sysctlPortStart` |
| 23 | Without `shm_size`, `/dev/shm` is 64 MB. | true | `shmDefault` |
| 24 | `shm_size` takes `256m`, `1gb`, `1G` and `256MiB` alike; a bare number is **bytes**, not megabytes (`shm_size: 2048` gave a 4 KB `/dev/shm`, one page). | true | `shm256m`, `shm1gb`, `shm1G`, `shmMiB`, `shmBytes`, `shmSmallInt` |
| 25 | `shm_size` is a cap, not a reservation: `shm_size: 4g` on a VM with about 2 GB started, with a 4 GB `/dev/shm`. | true | `shmAboveMemory` |
| 26 | What a service writes to `/dev/shm` counts against its memory limit: 120 MB written under `mem_limit: 64m` got the container OOM-killed (exit 137); under `mem_limit: 256m` it fit. | true | `shmMemLimit`, `shmWithinLimit` |
| 27 | `/dev/shm` does not grow past its size: writing 100 MB into the default 64 MB failed with no space left (the process was not killed). | true | `shmFillDefault` |
| 28 | With `ipc: host`, `shm_size` has no effect: `/dev/shm` was the host's (1003812 KB here), not 256 MB. | true | `shmHostIpc` |
| 29 | `/dev/shm` is emptied by `docker compose restart`; a file in the container's own filesystem survives it. | true | `restartShm` |
| 30 | The keys are `ulimits`, `sysctls` and `shm_size`: `ulimit:`, `sysctl:` and `shm-size:` are refused by Compose (`Additional property ... is not allowed`). | true | `ulimitsTypoKey`, `sysctlTypoKey`, `shmTypoKey` |

Not measured, or depending on the host, so the kit stays silent: the default limits a container gets (`nofile`,
`nproc`, `memlock`; they come from the daemon's own limits), which `net.*` keys exist in a container's network namespace
(`net.core.rmem_max` was missing on this kernel and its container failed to start; newer kernels may namespace it),
whether a value is in range for a sysctl, `privileged` containers, `sysctls` with `ipc: shareable`/`service:`, user
namespaces and rootless Docker, `false`/`no`/`off` as a sysctl value, `docker run --ulimit/--sysctl/--shm-size` (the same Engine, but the kit reads Compose),
`daemon.json` `default-ulimits`, `limits.conf`, systemd `LimitNOFILE`, host `sysctl -w`, Kubernetes, Swarm, Podman and
Compose v1. `pids_limit` belongs to ComposeResourcesClaimKit.
