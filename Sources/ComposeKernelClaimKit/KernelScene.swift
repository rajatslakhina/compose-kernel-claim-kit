import Foundation

/// What the conversation shows that a claim about `ulimits`, `sysctls` or `shm_size` is read against.
public struct KernelScene: Sendable, Hashable {
    /// The conversation is about a Compose service's `ulimits`, `sysctls` or `shm_size`.
    public internal(set) var aboutKernel = false
    /// This turn is about them itself, not only an earlier turn.
    public internal(set) var ownMarker = false
    /// The turn speaks of a setup the measurements do not cover (Compose v1, Podman, Swarm, rootless Docker): nothing
    /// in it is judged.
    public internal(set) var pinned = false
    /// The turn also speaks of limits outside Compose (Kubernetes, systemd, `limits.conf`, a host's `sysctl.conf`):
    /// only sentences that name Docker or Compose are read.
    public internal(set) var foreign = false

    public init() {}
}

enum SceneReader {
    static let dockerWords = ["docker", "compose", "container", "containers", "compose.yaml", "docker-compose.yml",
                              "docker-compose.yaml", "compose.yml", "services:", "docker compose", "docker-compose",
                              "compose file"]
    static let notCompose = ["jetpack compose", "compose multiplatform", "composable", "@composable", "compose ui",
                             "kotlin compose", "compose a message", "compose an email", "no docker", "without docker"]
    /// Words that put a turn on a service's limits, sysctls or shared memory (with Docker or Compose words around
    /// them).
    static let kernelWords = ["ulimits", "ulimit", "nofile", "nproc", "memlock", "rlimit", "rlimits", "open files",
                              "file descriptors", "file descriptor", "soft limit", "hard limit", "sysctls", "sysctl",
                              "somaxconn", "max_map_count", "overcommit_memory", "swappiness", "ip_forward",
                              "ip_local_port_range", "tcp_keepalive_time", "ip_unprivileged_port_start", "shmmax",
                              "msgmax", "fs.mqueue", "fs.file-max", "fs.inotify", "pid_max", "nr_open", "/proc/sys",
                              "shm_size", "/dev/shm", "shared memory", "shm", "ipc: host", "core dumps"]
    /// Keys and values only a service's limits, sysctls or shared memory have.
    static let composeKeys = ["ulimits:", "ulimits", "sysctls:", "sysctls", "shm_size", "shm_size:", "nofile:",
                              "nproc:", "memlock:", "vm.max_map_count", "net.core.somaxconn", "/dev/shm"]
    static let pins = ["podman-compose", "podman compose", "podman", "compose v1", "docker-compose v1",
                       "docker-compose 1.", "compose 1.", "python docker-compose", "legacy docker-compose",
                       "docker-compose (v1)", "compose (v1)", "v1 docker-compose", "swarm", "docker stack deploy",
                       "docker service create", "docker stack", "rootless docker", "rootless mode",
                       "userns-remap", "user namespace remapping", "docker desktop for windows", "wsl"]
    static let foreignWords = ["kubernetes", "k8s", "kubectl", "pod", "pods", "securitycontext", "podsecurity",
                               "helm", "openshift", "systemd", "systemctl", "limitnofile", "limitnproc",
                               "limits.conf", "/etc/security", "pam_limits", "sysctl.conf", "/etc/sysctl.d",
                               "launchctl", "ecs", "task definition", "fargate", "lambda", "daemon.json",
                               "default-ulimits"]

    static func read(answer: String, context: String, earlier: KernelScene?) -> KernelScene {
        var scene = KernelScene()
        let all = answer + "\n" + context
        let folded = Sentences.plain(all)
        let composeFile = AnswerBlocks.split(all).contains { block in
            guard case .code = block.kind else { return false }
            return block.lines.contains { $0.hasPrefix("services:") }
        }
        let marker = Words.containsAny(folded, kernelWords)
        // `ulimits`, `sysctls:`, `shm_size`: words only a container's limits have.
        let composeKey = Words.containsAny(folded, composeKeys)
        let docker = (Words.containsAny(folded, dockerWords) || composeFile || composeKey)
            && !(Words.containsAny(folded, notCompose) && !Words.containsAny(folded, ["docker"]))
        scene.ownMarker = docker && marker
        scene.aboutKernel = earlier?.aboutKernel == true || scene.ownMarker
        scene.pinned = Words.containsAny(folded, pins)
        // A question that names other limits and nothing of Docker puts the turn there.
        let question = Sentences.plain(context)
        let foreignQuestion = Words.containsAny(question, foreignWords)
            && !Words.containsAny(question, dockerWords.filter { !$0.hasPrefix("container") } + composeKeys)
        scene.foreign = Words.containsAny(Sentences.plain(answer), foreignWords) || foreignQuestion
        return scene
    }
}
