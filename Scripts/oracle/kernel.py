#!/usr/bin/env python3
"""Oracle for ComposeKernelClaimKit: for each case it writes a fresh compose project, runs
`docker compose config --format json`, then `docker compose up -d` (or `create`) and reads the container's
`HostConfig` and `State` with `docker inspect`. The service runs a probe that prints its resource limits
(`/proc/self/limits`), a set of sysctls from `/proc/sys`, how `/proc/sys` is mounted, the size of `/dev/shm`, and
how many child processes it could fork; the oracle reads it back with `docker logs`. Only the cached `swift:6.0` image
is used (`pull_policy: never`); every project carries a run token and is taken down (with its volumes) after its case.
The only sysctl the probe ever writes is `net.core.somaxconn`, which belongs to the container's own network namespace;
no case uses `network_mode: host` or `ipc: host` with a write, and no case is privileged."""
import json, os, re, subprocess, sys, tempfile, time, uuid

TOKEN = "kn" + uuid.uuid4().hex[:6]
BASE = os.path.realpath(tempfile.mkdtemp(prefix="kernel-oracle-"))
ENV = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"]}
if "DOCKER_HOST" in os.environ:
    ENV["DOCKER_HOST"] = os.environ["DOCKER_HOST"]
IMAGE = "swift:6.0"

PROBE = r"""
echo "uid=$(id -u)"
lim() { awk -v n="$2" 'index($0, n) == 1 { print $(NF-2) "/" $(NF-1) }' /proc/self/limits | sed "s/^/$1=/"; }
lim nofile "Max open files"; lim nproc "Max processes"; lim core "Max core file size"
lim memlock "Max locked memory"; lim stack "Max stack size"; lim fsize "Max file size"
s() { if [ -r "/proc/sys/$2" ]; then echo "$1=$(tr '\t' ' ' < /proc/sys/$2)"; else echo "$1=absent"; fi; }
s somaxconn net/core/somaxconn; s portRange net/ipv4/ip_local_port_range; s ipForward net/ipv4/ip_forward
s keepalive net/ipv4/tcp_keepalive_time; s portStart net/ipv4/ip_unprivileged_port_start
s rmemMax net/core/rmem_max; s shmmax kernel/shmmax; s msgmax kernel/msgmax; s mqMsgMax fs/mqueue/msg_max
s swappiness vm/swappiness; s maxMapCount vm/max_map_count; s overcommit vm/overcommit_memory
s nrOpen fs/nr_open; s inotifyWatches fs/inotify/max_user_watches
echo "procSys=$(grep ' /proc/sys ' /proc/mounts | awk '{print $4}' | cut -d, -f1)"
if (echo 2048 > /proc/sys/net/core/somaxconn) 2>/dev/null; then echo "somaxconnWrite=ok"; else echo "somaxconnWrite=fail"; fi
echo "shmSizeK=$(df -k /dev/shm | tail -1 | awk '{print $2}')"
echo "memK=$(awk '/MemTotal/ {print $2}' /proc/meminfo)"
if (ulimit -Sn 4096) 2>/dev/null; then echo "raiseSoft4096=ok"; else echo "raiseSoft4096=fail"; fi
if (ulimit -Hn 2000000) 2>/dev/null; then echo "raiseHard=ok"; else echo "raiseHard=fail"; fi
if (ulimit -Hn 1024) 2>/dev/null; then echo "lowerHard=ok"; else echo "lowerHard=fail"; fi
if (ulimit -Hn 8192) 2>/dev/null; then echo "raiseHard8192=ok"; else echo "raiseHard8192=fail"; fi
if (ulimit -n 512) 2>/dev/null; then echo "lowerBoth=ok"; else echo "lowerBoth=fail"; fi
echo "forks=$(perl -e 'my $n=0; for (1..30) { my $p=fork(); last unless defined $p; if ($p==0) { sleep 3; exit 0 } $n++ } print $n')"
echo "probe=done"
"""


def run(args, cwd, timeout=120):
    try:
        result = subprocess.run(args, cwd=cwd, env=ENV, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return 124, "", "timeout"
    return result.returncode, result.stdout, result.stderr


def clean(text):
    text = re.sub(r'^time="[^"]*" level=(\w+) msg=', r"\1: ", text)
    text = re.sub(r"[0-9a-f]{64}", "<id>", text)
    return text.replace(BASE + "/", "").replace(TOKEN, "")


def first_error(stderr):
    lines = [line.strip() for line in stderr.splitlines() if line.strip()]
    errors = [line for line in lines if "rror" in line or "invalid" in line.lower() or "must" in line.lower()
              or "unknown" in line.lower() or "not" in line.lower() or "cannot" in line.lower()
              or "unable" in line.lower() or "failed" in line.lower()]
    return clean(errors[-1] if errors else (lines[-1] if lines else ""))


def command(script):
    return "    command: " + json.dumps(["bash", "-c", script.replace("$", "$$")]) + "\n"


PROBE_CMD = command(PROBE)
# Host-namespace cases never write: the probe without its one sysctl write.
READ_PROBE_CMD = command("\n".join(l for l in PROBE.splitlines() if "somaxconnWrite" not in l))
SLEEP_CMD = '    command: ["sleep", "300"]\n'


def project(name, service_yaml, tail=""):
    root = os.path.join(BASE, name + TOKEN)
    os.makedirs(root, exist_ok=True)
    with open(os.path.join(root, "compose.yaml"), "w") as handle:
        handle.write("services:\n  s:\n    image: " + IMAGE + "\n    pull_policy: never\n" + service_yaml + tail)
    return root, name.lower() + TOKEN


def config(root):
    code, out, err = run(["docker", "compose", "config", "--format", "json"], root)
    if code != 0:
        return code, None, first_error(err)
    svc = json.loads(out)["services"]["s"]
    keys = ["ulimits", "sysctls", "shm_size", "ipc", "network_mode", "user", "mem_limit", "cap_add"]
    return 0, {key: svc[key] for key in keys if key in svc}, ""


def inspect(container):
    code, out, _ = run(["docker", "inspect", container], "/")
    if code != 0:
        return None
    data = json.loads(out)[0]
    host, state = data["HostConfig"], data["State"]
    return {"host": {key: host.get(key) for key in ["Ulimits", "Sysctls", "ShmSize", "IpcMode", "NetworkMode",
                                                    "Memory"]},
            "state": {"Status": state.get("Status"), "ExitCode": state.get("ExitCode"),
                      "OOMKilled": state.get("OOMKilled"), "Error": clean(state.get("Error") or "")}}


def probe_output(container):
    code, out, err = run(["docker", "logs", container], "/")
    values = {}
    for line in out.splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            values[key.strip()] = value.strip()
    return values


def down(root, name):
    run(["docker", "compose", "-p", name, "down", "-v", "--remove-orphans"], root, timeout=120)


def wait_exit(container, seconds=30):
    for _ in range(seconds * 2):
        code, out, _ = run(["docker", "inspect", "-f", "{{.State.Status}}", container], "/")
        if code != 0 or out.strip() in ("exited", "dead", "created"):
            return
        time.sleep(0.5)


cases = {}
ONLY = set(filter(None, os.environ.get("ONLY", "").split(",")))


def case(label, service_yaml, action="up", tail="", body=PROBE_CMD):
    if ONLY and label not in ONLY:
        return
    root, name = project(label, body + service_yaml, tail)
    with open(os.path.join(root, "compose.yaml")) as handle:
        entry = {"file": handle.read(), "action": action}
    code, model, error = config(root)
    entry["config"] = {"exit": code, "error": error, "model": model}
    container = name + "-s-1"
    if code == 0:
        args = ["docker", "compose", "-p", name, "create"] if action == "create" else \
            ["docker", "compose", "-p", name, "up", "-d"]
        code, out, err = run(args, root, timeout=180)
        entry["create"] = {"exit": code, "error": first_error(err) if code != 0 else ""}
        if action == "up":
            wait_exit(container)
        entry["inspect"] = inspect(container)
        if action == "up" and entry["inspect"]:
            entry["probe"] = probe_output(container)
    down(root, name)
    cases[label] = entry


def twin(label, service_yaml, tail="", body=PROBE_CMD):
    """The same file twice: `create` only (what a create-only oracle would report) and `up -d`."""
    case(label + "Create", service_yaml, action="create", tail=tail, body=body)
    case(label, service_yaml, tail=tail, body=body)


# Baseline: what a service gets with none of these keys, as root and as a non-root user.
case("baseline", "")
case("baselineUser", '    user: "1000"\n')
# ulimits: the single-value form, the soft/hard form, and what is refused.
case("nofileSingle", "    ulimits:\n      nofile: 65536\n")
case("nofileSoftHard", "    ulimits:\n      nofile:\n        soft: 1024\n        hard: 4096\n")
case("nofileQuoted", '    ulimits:\n      nofile: "65536"\n')
twin("nofileSoftAboveHard", "    ulimits:\n      nofile:\n        soft: 8192\n        hard: 4096\n")
case("nofileSoftOnly", "    ulimits:\n      nofile:\n        soft: 1024\n")
case("nofileHardOnly", "    ulimits:\n      nofile:\n        hard: 4096\n")
twin("nofileAboveNrOpen", "    ulimits:\n      nofile: 2000000\n")
case("nofileAtNrOpen", "    ulimits:\n      nofile: 1048576\n")
twin("nofileUnlimited", "    ulimits:\n      nofile: -1\n")
case("nofileUnlimitedWord", "    ulimits:\n      nofile: unlimited\n")
case("ulimitsList", '    ulimits:\n      - "nofile=1024:2048"\n')
twin("ulimitsUnknownName", "    ulimits:\n      foo: 10\n")
case("ulimitsTypoKey", "    ulimit:\n      nofile: 1024\n")
case("ulimitsUppercase", "    ulimits:\n      NOFILE: 1024\n")
case("nofileUser", '    user: "1000"\n    ulimits:\n      nofile: 2048\n')
case("nofileSysResource", "    ulimits:\n      nofile: 1024\n    cap_add:\n      - SYS_RESOURCE\n")
case("coreZero", "    ulimits:\n      core: 0\n")
case("coreUnlimited", "    ulimits:\n      core: -1\n")
case("memlockUnlimited", "    ulimits:\n      memlock: -1\n")
case("memlockSoftHard", "    ulimits:\n      memlock:\n        soft: -1\n        hard: -1\n")
case("stackSet", "    ulimits:\n      stack: 16777216\n")
case("nprocUser", '    user: "1000"\n    ulimits:\n      nproc: 5\n')
case("nprocUserMany", '    user: "1000"\n    ulimits:\n      nproc: 100\n')
case("nprocRoot", "    ulimits:\n      nproc: 50\n")
case("nprocRootHigh", "    ulimits:\n      nproc: 2000\n")
case("nprocRootLow", "    ulimits:\n      nproc: 5\n")
case("nprocRootLowDropAll", "    ulimits:\n      nproc: 5\n    cap_drop:\n      - ALL\n")
case("nofileRaiseMid", "    ulimits:\n      nofile: 1024\n")
case("nofileRaiseMidSysResource", "    ulimits:\n      nofile: 1024\n    cap_add:\n      - SYS_RESOURCE\n")
# sysctls: the mapping and list forms, namespaced and host-wide names, and where a refusal shows up.
case("sysctlMap", "    sysctls:\n      net.core.somaxconn: 1024\n")
case("sysctlList", "    sysctls:\n      - net.core.somaxconn=1024\n")
case("sysctlListSpaced", "    sysctls:\n      - net.core.somaxconn = 1024\n")
case("sysctlPortRange", '    sysctls:\n      net.ipv4.ip_local_port_range: "1024 65000"\n')
case("sysctlIpForward", "    sysctls:\n      net.ipv4.ip_forward: 1\n")
case("sysctlIpForwardBool", "    sysctls:\n      net.ipv4.ip_forward: true\n")
case("sysctlKeepalive", "    sysctls:\n      net.ipv4.tcp_keepalive_time: 600\n")
BIND80 = ('if perl -MSocket -e "socket(S,PF_INET,SOCK_STREAM,0) or die; bind(S, sockaddr_in(80, INADDR_ANY)) or die" '
          '2>/dev/null; then echo "bind80=ok"; else echo "bind80=fail"; fi\n')
case("sysctlPortStart", '    user: "1000"\n    sysctls:\n      net.ipv4.ip_unprivileged_port_start: 1024\n',
     body=command(PROBE + BIND80))
case("sysctlPortStartDefault", '    user: "1000"\n', body=command(PROBE + BIND80))
twin("sysctlMaxMapCount", "    sysctls:\n      vm.max_map_count: 262144\n")
twin("sysctlOvercommit", "    sysctls:\n      vm.overcommit_memory: 1\n")
twin("sysctlSwappiness", "    sysctls:\n      vm.swappiness: 10\n")
twin("sysctlInotify", "    sysctls:\n      fs.inotify.max_user_watches: 524288\n")
twin("sysctlFileMax", "    sysctls:\n      fs.file-max: 100000\n")
twin("sysctlRmemMax", "    sysctls:\n      net.core.rmem_max: 2500000\n")
twin("sysctlUnknownNet", "    sysctls:\n      net.core.no_such_key: 1\n")
case("sysctlShmmax", "    sysctls:\n      kernel.shmmax: 68719476736\n")
case("sysctlMsgmax", "    sysctls:\n      kernel.msgmax: 65536\n")
case("sysctlMqueue", "    sysctls:\n      fs.mqueue.msg_max: 100\n")
twin("sysctlHostNetwork", "    network_mode: host\n    sysctls:\n      net.core.somaxconn: 1024\n", body=READ_PROBE_CMD)
twin("sysctlHostIpc", "    ipc: host\n    sysctls:\n      kernel.shmmax: 68719476736\n", body=READ_PROBE_CMD)
twin("sysctlPidMax", "    sysctls:\n      kernel.pid_max: 100000\n")
case("sysctlTypoKey", "    sysctl:\n      net.core.somaxconn: 1024\n")
case("sysctlBadValue", "    sysctls:\n      net.core.somaxconn: lots\n")
case("sysctlUser", '    user: "1000"\n    sysctls:\n      net.core.somaxconn: 1024\n')
# shm_size: the default, the units Compose takes, and what it does and does not do.
case("shmDefault", "")
case("shm256m", "    shm_size: 256m\n")
case("shm1gb", "    shm_size: 1gb\n")
case("shm1G", "    shm_size: 1G\n")
case("shmBytes", "    shm_size: 268435456\n")
case("shmSmallInt", "    shm_size: 2048\n")
case("shmMiB", "    shm_size: 256MiB\n")
case("shmAboveMemory", "    shm_size: 4g\n")
case("shmHostIpc", "    ipc: host\n    shm_size: 256m\n", body=READ_PROBE_CMD)
case("shmTypoKey", "    shm-size: 256m\n")
case("shmTmpfs", "    tmpfs:\n      - /dev/shm:size=128m\n")
FILL = ('dd if=/dev/zero of=/dev/shm/fill bs=1M count={n} 2>/dev/null; echo "dd=$?"; '
        'echo "shmUsedK=$(df -k /dev/shm | tail -1 | awk \'{{print $3}}\')"; echo "probe=done"')
case("shmMemLimit", "    shm_size: 256m\n    mem_limit: 64m\n", body=command(FILL.format(n=120)))
case("shmWithinLimit", "    shm_size: 256m\n    mem_limit: 256m\n", body=command(FILL.format(n=120)))
case("shmFillDefault", "", body=command(FILL.format(n=100)))


# Lifecycle: does `docker compose exec` get the service's ulimits and sysctls, and do they survive a restart?
def lifecycle(label, service_yaml, steps, tail=""):
    if ONLY and label not in ONLY:
        return
    root, name = project(label, SLEEP_CMD + service_yaml, tail)
    with open(os.path.join(root, "compose.yaml")) as handle:
        entry = {"file": handle.read(), "steps": []}
    run(["docker", "compose", "-p", name, "up", "-d"], root, timeout=180)
    time.sleep(1)
    for step in steps:
        if step == "restart":
            code, _, err = run(["docker", "compose", "-p", name, "restart"], root, timeout=120)
            entry["steps"].append({"step": "restart", "exit": code})
            time.sleep(1)
            continue
        user, script = step
        args = ["docker", "compose", "-p", name, "exec", "-T"] + (["-u", user] if user else []) + \
            ["s", "bash", "-c", script]
        code, out, err = run(args, root, timeout=60)
        entry["steps"].append({"user": user, "script": script, "exit": code, "out": out.strip()[-200:],
                               "error": first_error(err) if code != 0 else ""})
    down(root, name)
    cases[label] = entry


lifecycle("execLimits", "    ulimits:\n      nofile:\n        soft: 1024\n        hard: 4096\n"
          "    sysctls:\n      net.core.somaxconn: 1024\n    shm_size: 256m\n",
          [(None, "ulimit -Sn; ulimit -Hn"), (None, "cat /proc/sys/net/core/somaxconn"),
           (None, "df -k /dev/shm | tail -1 | awk '{print $2}'"), ("1000", "ulimit -Sn; ulimit -Hn"),
           (None, "echo 512 > /proc/sys/net/core/somaxconn; cat /proc/sys/net/core/somaxconn"), "restart",
           (None, "ulimit -Sn; cat /proc/sys/net/core/somaxconn"), (None, "touch /dev/shm/keep; ls /dev/shm")])
lifecycle("restartShm", "    shm_size: 256m\n",
          [(None, "touch /dev/shm/keep /keep-root"), "restart", (None, "ls /dev/shm/keep"), (None, "ls /keep-root")])


# nproc counts the processes of the uid, not of the container: service `a` (uid 1000) holds 8 sleepers while
# service `b` (uid 1000, the same `nproc: 10`) forks.
def shared_uid(label):
    if ONLY and label not in ONLY:
        return
    hold = command("for i in 1 2 3 4 5 6 7 8; do sleep 40 & done; wait")
    fork = command('sleep 6; echo "forks=$(perl -e \'my $n=0; for (1..30) { my $p=fork(); last unless defined $p; '
                   'if ($p==0) { sleep 3; exit 0 } $n++ } print $n\')"; echo "probe=done"')
    root = os.path.join(BASE, label + TOKEN)
    os.makedirs(root, exist_ok=True)
    text = ("services:\n  a:\n    image: " + IMAGE + "\n    pull_policy: never\n" + hold
            + '    user: "1000"\n    ulimits:\n      nproc: 10\n'
            + "  b:\n    image: " + IMAGE + "\n    pull_policy: never\n" + fork
            + '    user: "1000"\n    ulimits:\n      nproc: 10\n')
    with open(os.path.join(root, "compose.yaml"), "w") as handle:
        handle.write(text)
    name = label.lower() + TOKEN
    code, _, err = run(["docker", "compose", "-p", name, "up", "-d"], root, timeout=180)
    wait_exit(name + "-b-1", seconds=60)
    cases[label] = {"file": text, "create": {"exit": code, "error": first_error(err) if code else ""},
                    "probe": probe_output(name + "-b-1"), "inspect": inspect(name + "-b-1")}
    down(root, name)


shared_uid("nprocSharedUid")

version = run(["docker", "compose", "version", "--short"], "/")[1].strip()
engine = run(["docker", "version", "--format", "{{.Server.Version}}"], "/")[1].strip()
json.dump({"compose": version, "engine": engine, "cases": cases}, sys.stdout, indent=1, sort_keys=True)
print()
