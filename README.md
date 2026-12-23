# ComposeKernelClaimKit

An assistant asked to run Elasticsearch, a headless-Chrome renderer and a forking gateway in Compose writes a confident paragraph: put `vm.max_map_count: 262144` under `sysctls:`, give Chrome `shm_size: 2048` for 2 GB, set `nofile: -1` for unlimited open files, and cap the root gateway with `nproc`. On Docker Compose 2.32.4 and Engine 27.4 the first makes the container fail to start, the second gives Chrome a 4 KB `/dev/shm`, the third fails to start too, and the fourth does nothing: the kernel does not apply `nproc` to root.

ComposeKernelClaimKit reads what an answer says about a service's `ulimits`, `sysctls` and `shm_size` and checks each claim against what Compose and the Engine were measured doing. It also reads the compose file the answer shows and reports what Compose refused or what made the container fail to start. It pairs with [ProviderGatewayKit](https://github.com/rajatslakhina/foundation-model-provider-gateway): run it on a model's reply before the reply reaches the user.

It is a claim checker, not a linter. A compose file without `ulimits` is not a wrong claim, and the kit says nothing about it.

![Architecture](Screenshots/architecture.svg)

## What it checks

Every fact comes from `Scripts/oracle/kernel.py`, which ran 87 cases on 2026-12-23 (Compose 2.32.4, Engine 27.4.0 on colima). It ran three times, plus one case alone a fourth time; `FACTS.md` says which ran how often and the one difference. Each case writes a fresh project, runs `docker compose config`, then `up -d` or `create`, and reads back a probe the service ran inside the container: its limits from `/proc/self/limits`, a set of sysctls from `/proc/sys`, how `/proc/sys` is mounted, the size of `/dev/shm`, which `ulimit` changes it could make and how many children it could fork. **Every refusal that matters here happens when the container starts**: `docker compose config` and `docker compose create` passed all of them, so each such file was also run with `create` alone to show it. `Scripts/oracle/FACTS.md` lists all 30 measured facts with their cases; the kit reads 29 kinds of claim from them.

| A claim like this | What was measured |
|---|---|
| A single number (`nofile: 65536`) sets only the soft limit | It sets both soft and hard |
| You can give just `soft:` | Compose stops: `hard is required` |
| A soft limit above the hard one is capped | The container fails to start (`rlimit ... invalid argument`) |
| `docker compose config` catches a bad ulimit or a host-wide sysctl | It passes them, and so does `create`; the container fails at start |
| `nofile: -1` (or `unlimited`) gives unlimited open files | `-1` fails at start, the word is refused by Compose; `-1` works for `core`, `memlock`, `stack` |
| `nofile` can go as high as you like | Not above the kernel's `fs.nr_open` (1048576 by default): `2000000` fails at start |
| `ulimits:` also takes a `- nofile=1024:2048` list | Compose refuses it; it takes a mapping |
| `ulimits` don't reach `docker compose exec` or a non-root `user:` | They do, and survive `docker compose restart` |
| The app can raise its own hard limit | Not without `SYS_RESOURCE`; it can raise the soft limit up to the hard one |
| `nproc` caps a root service | It does not: root forked 30 children under `nproc: 5`, with `cap_drop: [ALL]` too |
| `nproc` counts the container's own processes | It counts every process of the uid: another service as uid 1000 used up the budget |
| `vm.max_map_count` / `vm.overcommit_memory` under `sysctls:` | The container fails to start (`not in a separate kernel namespace`); set them on the host |
| `fs.file-max`, `fs.inotify.*`, `kernel.pid_max` under `sysctls:` | The same |
| `net.core.somaxconn` must be set on the host | It is per container (network namespace), like `kernel.shm*`, `kernel.msg*`, `fs.mqueue.*` |
| `net.*` sysctls work with `network_mode: host` | Refused at start, and IPC sysctls with `ipc: host` |
| Root can `sysctl -w` inside the container | `/proc/sys` is read-only, from `exec` too |
| `sysctls` need the service to run as root | They apply for uid 1000 too |
| `net.ipv4.ip_forward: true` works like `1` | It reaches the kernel as `true`: fails at start |
| `ip_unprivileged_port_start` is ignored | Docker sets it to 0; 1024 makes port 80 need privilege again |
| `/dev/shm` is unlimited by default | 64 MB |
| `shm_size: 2048` means 2048 MB | A bare number is bytes: a 4 KB `/dev/shm`; `256m`, `1gb`, `1G`, `256MiB` all work |
| `shm_size` reserves memory, or must fit in the host | It is a cap: `4g` started on a 2 GB VM |
| `/dev/shm` doesn't count against `mem_limit` | 120 MB written under `mem_limit: 64m` was OOM-killed |
| `/dev/shm` grows when it fills | Writes fail with no space left |
| `shm_size` works with `ipc: host` | It has no effect: the container uses the host's `/dev/shm` |
| `/dev/shm` survives `docker compose restart` | It is emptied |
| `shm-size:` / `ulimit:` / `sysctl:` work as aliases | Compose refuses them |

And in the answer's own compose file, what Compose refused or what made the container fail to start:

| In the file | Refused by |
|---|---|
| `soft` without `hard` (or the reverse) | Compose: `hard is required` |
| `ulimits:` as a list; `nofile: unlimited`; `ulimit:`, `sysctl:`, `shm-size:` | Compose |
| soft above hard; `nofile: -1`; `nofile` above 1048576; an unknown name (`foo`) | the runtime, at start |
| `vm.*`, `fs.*` (but `fs.mqueue.*`), `kernel.*` outside IPC and UTS, under `sysctls:` | the runtime, at start: `is not in a separate kernel namespace` |
| `net.*` with `network_mode: host`; IPC sysctls with `ipc: host` | the runtime, at start |
| `net.ipv4.ip_forward: true` (a YAML boolean) | the kernel, at start |
| `- net.core.somaxconn = 1024` (spaces around `=`) | the runtime, at start: the spaces stay in the name |

Which `net.*` keys exist in a container's network namespace (`net.core.rmem_max` did not on this kernel) and whether a value is in range depend on the host's kernel, so the kit stays silent there. So does it on default limits, which come from the daemon.

## Install

```swift
.package(url: "https://github.com/rajatslakhina/compose-kernel-claim-kit.git", from: "1.0.0")
```

## Usage

```swift
import ComposeKernelClaimKit

let checker = KernelClaimChecker()
let report = checker.check(answer, context: question)
switch report.verdict {
case .noClaims: break                      // nothing about ulimits, sysctls or shm_size that could be checked
case .verified: break                      // every claim holds
case .wrong: show(report.corrections)      // one sentence per wrong claim
}

// A conversation: a later turn that is not about these keys keeps only a mistake flagged before.
let ledger = KernelLedger()
let first = await ledger.review(answer, context: question)
let next = await ledger.review(followUp, context: followUpQuestion)
print(next.repeatedCount, await ledger.statistics)
```

`KernelClaimChecker.claims(in:context:)` returns the claims without judging them; `judge(_:)` judges one.

## How it reads an answer

- **Scene.** A turn counts only when it names Docker or Compose, or a Compose-only key (`ulimits`, `sysctls:`, `shm_size`, `/dev/shm`), together with a limit or sysctl word. A turn about Compose v1, Podman, Swarm or rootless Docker is not judged. When a turn also talks about Kubernetes, systemd, `limits.conf` or `sysctl.conf`, only sentences that name Docker or Compose are read.
- **Statements.** A clause states a fact when it names the fact's subject, the words the fact also needs (anywhere in the sentence), and a phrase that says it happens or not. A phrase that holds its own negation ("won't start", "has no effect") is listed with the phrases of the opposite meaning, so the negation turns it back; a phrase inside a longer one of the other kind ("whatever you set") is part of it. "No limit", "no ceiling" and "no space left" name values, so they are read as one word and their "no" is no negation.
- **What a clause is about.** A pronoun points back at the clause before. The answer's first short clause leans on the question, but only for its subject: a question naming several keys does not silence it. A plain "Yes.", "Nope." or "It does." to a yes/no question states the question, or its opposite. A clause that opens on code of its own (`` `1` works ``) is about that code.
- **States nothing.** Instructions ("Set it on the host"), goals, quoted text, history ("Older kernels ..."), hypotheticals, headings and tables; a clause whose lead negates the cue's own words ("Without `shm_size`, ...") says nothing about that key, while a lead that negates a word that would put the clause elsewhere ("Without `SYS_RESOURCE`, ...") leaves it read.
- **Bare YAML in prose.** `nofile: 65536 sets both` and `vm.max_map_count: 262144` are kept as one code span before the clause is split, so the colon does not cut it.

## Demo

`swift run ComposeKernelClaimDemo` checks a conversation about moving a search stack (Elasticsearch, a headless-Chrome renderer, a forking gateway) to Compose. The output below is the real run (`Scripts/demo-output.txt`, md5 `f23e966171906081aa7d4c8ecee5c696` on macOS and Linux).

![Demo output](Screenshots/demo-output.svg)

`swift run ComposeKernelClaimDemo --set answers.json` prints the verdict and findings for each item of an answer set.

## Quality gates

![Quality gates](Screenshots/quality-gates.svg)

Measured on 2026-12-23 with Swift 6.4.4 and SwiftLint 0.63.2:

- `swift build --build-tests`: 0 warnings, 0 errors.
- `swift test --enable-code-coverage`: 38 tests in 9 suites, 0 failures.
- `llvm-cov report`: 100.00% of lines (1309) and functions (316) on all 23 library files, 99.19% of regions.
- `swiftlint lint --strict`: 0 violations in 26 files.
- **Parity** (`ParityTests`): of the 67 oracle files the kit can judge, it finds problems in exactly the 21 that Compose refused or that failed at start, and in none of the 46 accepted. Three cases depend on the host's kernel (a value out of range, `net.core.rmem_max`, an unknown `net.*` key) and are left out; the 14 `create`-only twins are checked separately (`config` and `create` passed every one).
- **Blind sets**, each written by an agent that saw only `FACTS.md`, frozen with md5 before measurement (`BlindTests` pins the released tree's numbers):
  - set 1 was the tuning set: at the first build 1 of 30 correct flagged, 6 of 10 wrong caught, 0 of 10 neighbours read; on the released tree 0, 10, 0.
  - sets 2 and 3, measured once on the first release candidate: 1 of 30 correct flagged and 9 of 10 caught; 3 flagged and 8 caught; 0 neighbours read in both. Fixed after (released tree: 0 flagged in each, 10 and 9 caught).
  - set 4 (seven styles: terse, negated leads, the other side, two topics, plain talk, history), written after those fixes and measured once on the third candidate: **3 of 30 correct flagged, 6 of 10 caught, 0 of 10 read** — worse than the tuned sets, as before in this series. Fixed after (released tree: 0 flagged, 8 caught). Its w08 ("ports below 1024 still need root") is ComposeHardeningClaimKit's fact, not this kit's.
  - **set 5, written after those fixes and measured once on the fourth candidate: 3 of 30 correct flagged, 9 of 10 wrong caught, 0 of 10 neighbours read** (the three flags were short replies leaning on the question and one negation on the wrong side; fixed after, released tree: 0 flagged, 9 caught).** These are the release's unseen-answer figures.
- **Plain talk and the other side of each fact** (`FactTests`, `ReplyTests`): 89 true statements (48 read), from both sides of each fact, behind leads that negate the setting ("Without `shm_size`, ..."), as plain ops talk ("It's hard to say why the deploy failed"), as history and with the sibling kits' words, none flagged; 12 neighbouring sentences (host `sysctl -w`, `limits.conf`, Kubernetes) not read; 27 true short replies (21 read) none flagged; 40 wrong statements, each read as its fact; 16 of 16 wrong short replies caught.
- **Cross-kit**: the 26 sibling claim kits flag 0 of this kit's correct answers (266: the five blind sets and three probes); this kit reads 6 of the 2723 answers in their 51 blind-set files and flags none (all 6 are true statements it reads as holding). A positive control (this kit on its own sets 1-4 in the same harness) reads 113 and flags 37.
- **Linux** (`swift:6.0`): 0 diagnostics, 38 tests, demo output byte-identical.

## Limits

- Facts were measured on one Engine (27.4) on colima, kernel default `fs.nr_open`. Default limits, which `net.*` keys a kernel namespaces and value ranges depend on the host; the kit is silent on them.
- `privileged` containers, user namespaces, rootless Docker, `ipc: shareable`/`service:` and `docker run` flags were not measured. `pids_limit` belongs to ComposeResourcesClaimKit, and the hardening keys to ComposeHardeningClaimKit.
- A short reply ("Yes.") is read only when the question is one plain yes/no question about one fact and names Docker or Compose; a conditional reply is not read, and neither is a clause whose lead negates the setting it is about.
- The reader is phrase-based: a claim worded far from its phrases is missed (set 4 missed 4 of 10 when measured), and a claim whose subject sits two sentences back is not seen.
- Measured on Compose 2.32.4; Compose v1, Podman and Swarm are out of scope.

## License

MIT
