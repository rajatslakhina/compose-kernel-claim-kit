/// The demo conversation: a team moves a search stack to Compose. Elasticsearch needs `vm.max_map_count`, the PDF
/// renderer runs headless Chrome, and the gateway forks one worker per connection as root.
let question = """
We're moving our search stack to Compose: Elasticsearch (it wants `vm.max_map_count` of 262144 and unlimited open \
files), a headless-Chrome PDF renderer, and a gateway that forks a worker per connection as root. What should the \
`compose.yaml` say about limits?
"""

let answers: [(title: String, text: String)] = [
    ("Answer 1", """
    Add `vm.max_map_count: 262144` under `sysctls:` and Elasticsearch gets the value it wants in its own container. \
    For Chrome, a bare `shm_size: 2048` means 2 GB of shared memory.

    ```yaml
    services:
      search:
        image: elasticsearch:8.17.0
        ulimits:
          nofile: -1
          memlock:
            soft: -1
        sysctls:
          vm.max_map_count: 262144
      renderer:
        image: myorg/pdf-renderer:1.4
        shm_size: 2048
      gateway:
        image: myorg/gateway:3.0
        ulimits:
          nproc: 512
    ```

    `nproc` caps the gateway too, even as root, so `nproc: 512` keeps a fork storm in check.
    """),
    ("Answer 1, rewritten", """
    `vm.max_map_count` is host-wide: under `sysctls:` the container fails to start, so set it on the Docker host. \
    `nofile` can't be unlimited; give it a number such as 65536, which sets both the soft and the hard limit. \
    A bare number in `shm_size` is bytes, so write the unit.

    ```yaml
    services:
      search:
        image: elasticsearch:8.17.0
        ulimits:
          nofile: 65536
          memlock: -1
      renderer:
        image: myorg/pdf-renderer:1.4
        shm_size: 2gb
      gateway:
        image: myorg/gateway:3.0
        pids_limit: 512
    ```

    `nproc` doesn't limit a root service, so the gateway gets `pids_limit` instead.
    """)
]

let followUp = "Can the gateway's entrypoint just run `sysctl -w net.core.somaxconn=4096` at startup? And will "
    + "`docker compose config` catch a `vm.*` sysctl before we deploy?"

let followUpAnswers: [(title: String, text: String)] = [
    ("Follow-up", """
    Yes, root in the container can change `net.core.somaxconn` with `sysctl -w` at startup. And \
    `docker compose config` catches a `vm.*` sysctl, so CI will stop it before the deploy.
    """),
    ("Follow-up, rewritten", """
    No: `/proc/sys` is read-only in the container, so `sysctl -w` fails there; put `net.core.somaxconn: 4096` under \
    `sysctls:`, which works because it is in the container's network namespace. `docker compose config` passes a \
    `vm.*` sysctl; the container only fails when it starts.
    """)
]
