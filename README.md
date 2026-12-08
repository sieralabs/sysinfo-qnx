[![sysinfo for QNX 8.0 — watch the demo](docs/banner.png)](https://www.youtube.com/watch?v=ufOv-z_KjE0)

<div align="center">

# sysinfo for QNX 8.0 — by SIERA Labs

<p>
  <a href="https://github.com/GuillaumeGomez/sysinfo/pull/1841"><img src="https://img.shields.io/badge/Upstream_PR-%231841_Open-2ea043?style=for-the-badge&logo=github&logoColor=white" alt="Upstream PR #1841" /></a>
  <a href="https://github.com/sieralabs/sysinfo-qnx/actions/workflows/check.yml"><img src="https://img.shields.io/badge/CI-host--check-0ea5e9?style=for-the-badge&logo=githubactions&logoColor=white" alt="CI host-check" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-yellow.svg?style=for-the-badge" alt="License: MIT" /></a>
</p>

<p>
  <a href="https://www.rust-lang.org/"><img src="https://img.shields.io/badge/Rust-nightly--2026--11--09-dea584?style=flat-square&logo=rust&logoColor=white" alt="Rust nightly-2026-11-09" /></a>
  <a href="https://github.com/GuillaumeGomez/sysinfo"><img src="https://img.shields.io/badge/sysinfo-0.40.5-3178C6?style=flat-square&logo=rust&logoColor=white" alt="sysinfo 0.40.5" /></a>
  <a href="https://blackberry.qnx.com/"><img src="https://img.shields.io/badge/QNX-8.0_Neutrino-0ea5e9?style=flat-square&logo=blackberry&logoColor=white" alt="QNX 8.0" /></a>
  <a href="https://doc.rust-lang.org/nightly/rustc/platform-support.html"><img src="https://img.shields.io/badge/Targets-x86__64--pc--qnx_%7C_aarch64--unknown--qnx-8b5cf6?style=flat-square" alt="Targets" /></a>
  <a href="#verify"><img src="https://img.shields.io/badge/QNX_Live_Tests-13%2F13_Unit_%C2%B7_9%2F9_Integration-10b981?style=flat-square" alt="QNX Live Tests" /></a>
</p>

<p>
  <a href="#why-this-matters">Why This Matters</a> ·
  <a href="#architecture">Architecture</a> ·
  <a href="#abi--ffi-verification">ABI &amp; FFI Safety</a> ·
  <a href="#qtop-live-demo">qtop Live Demo</a> ·
  <a href="#patch-series--upstream-pr">Upstream PR #1841</a> ·
  <a href="#verify">Verify</a> ·
  <a href="#repository-structure">Structure</a>
</p>

</div>

---

> **sysinfo, Rust's most popular system-information crate, now runs on QNX 8.0.**

`sysinfo` powers Rust observability, telemetry, and process monitoring across **265.7 million+ downloads** and **2,386 dependent crates** — supporting Android, FreeBSD, NetBSD, iOS, Linux, macOS, Raspberry Pi, and Windows, while **QNX Neutrino was completely absent**. Built for the **BlackBerry QNX Global Hackathon (Open-Source Contribution & Ports)**, this repository implements an idiomatic pure-Rust QNX 8.0 backend, verifies every ABI offset on a live QNX 8.0 QEMU VM, ships an 80-column `qtop` demo CLI, and submits the entire port upstream in [`GuillaumeGomez/sysinfo#1841`](https://github.com/GuillaumeGomez/sysinfo/pull/1841).

---

## Why This Matters

Safety-critical robotics, automotive ECUs, medical systems, and industrial controllers run on BlackBerry QNX — yet any Rust daemon, watchdog, or health-check agent calling `sysinfo::System::new_all()` received no QNX backend at all. Instead of keeping an unmaintained private fork, landing this port upstream gives the entire Rust-on-QNX ecosystem zero-cost native telemetry on `crates.io`.

| Engineering Dimension | Ad-Hoc C / FFI Wrappers | Linux-Only Rust Crates | `sysinfo` for QNX 8.0 (SIERA Labs) |
| :--- | :--- | :--- | :--- |
| **ABI & Implementation** | Hand-rolled C glue + `bindgen` build-time fragility | Assumes `/proc/<pid>/stat` & `sysfs` (fails on QNX) | **Pure Rust `const fn` & `#[repr(C)]`** over QNX `/proc` + `devctl()`, zero vendored C |
| **Struct Layout Safety** | Silent field skew on OS header updates | N/A | **Dual-arch C probe verified** (`probe.c` + `probe_static.c`) in `qnx_layout_tests` |
| **CPU Utilization Accuracy** | Coarse ticks or unported Linux `/proc/stat` | Fails at compile or runtime | **Reads `procnto` pid `1` per-CPU idle threads** (`tid = cpu + 1`) via `DCMD_PROC_TIDSTATUS` |
| **Architecture Coverage** | Single target binary | Host-only | **Dual targets**: `x86_64-pc-qnx` & `aarch64-unknown-qnx` (`nightly-2026-11-09` + `-Zbuild-std`) |
| **Ecosystem Leverage** | Stuck in one app repo | Blocked on QNX | **Submitted upstream**: [PR #1841](https://github.com/GuillaumeGomez/sysinfo/pull/1841) (`+3,050 / -19` across 25 files) |

> [!NOTE]
> QNX SDP 7.x targets set `target_os = "nto"`, while QNX SDP 8.0 targets (`x86_64-pc-qnx`, `aarch64-unknown-qnx`) set `target_os = "qnx"`. Platform `cfg`s in this backend gate on both values (`any(target_os = "nto", target_os = "qnx")`) so `-D warnings` (`unexpected_cfgs`) passes cleanly on every non-QNX CI target.

## What This Port Ships

- **Complete QNX backend (`src/unix/qnx/`)** — implements `System`, `Cpu`, `Process`, `Disks`, `Networks`, and `Users`/`Groups` (via Unix `/etc/passwd` + `/etc/group`) with idiomatic Rust `const fn` ioctl constructors and `#[repr(C)]` FFI structs.
- **5 clean upstream patches (`patches/0001`–`0005`)** — rebased on pinned `GuillaumeGomez/sysinfo @ 2dc5b474` (`v0.40.5`), submitted upstream in [PR #1841](https://github.com/GuillaumeGomez/sysinfo/pull/1841) and continuously cross-checked via `.github/workflows/check.yml`.
- **Dual-architecture C ABI probe (`probe/`)** — compiles runtime (`probe.c`) and AArch64 compile-time (`probe_static.c` + `scripts/asm2kv.py`) layout checks so every struct size and offset matches QNX 8.0 SDK headers byte-for-byte.
- **Reproducible QEMU QNX 8.0 VM harness (`qnx/` + `scripts/`)** — builds a 4-core `x86_64` QNX 8.0 virtual target (`qnx/mkimage.sh`), stages and runs Rust Cargo tests over SSH (`qnx/run-on-target.sh`), and records native vs `qtop` truth comparisons (`scripts/record-evidence.sh`).
- **`qtop` live monitor (`qtop/`)** — an 80-column `top`-style telemetry CLI built directly on `sysinfo` plus `qnx-demo-busy` (`SCHED_FIFO` priority `20` spin binary) to prove real-time core and thread attribution.

## Who Uses `sysinfo` on QNX

- **Automotive & SDV Platforms** — in-vehicle Rust health watchdogs and ECU diagnostics monitoring process RSS, CPU headroom, and network link counters without C++ wrappers.
- **Autonomous Robotics & Drones** — ROS 2 / Rust runtime nodes tracking compute load, storage headroom (`statvfs`), and real-time thread scheduling directly on QNX Neutrino.
- **Industrial & Medical Telemetry Agents** — embedded observability daemons using standard `crates.io` observability crates (`sysinfo::System`, `Disks`, `Networks`) unmodified across Linux dev hosts and QNX 8.0 production targets.

---

## Architecture

Every public `sysinfo` abstraction routes through `src/unix/qnx/mod.rs` to pure-Rust modules reading QNX Neutrino kernel interfaces directly:

```mermaid
flowchart LR
  Caller["Rust Caller / qtop CLI (qtop/src/main.rs)"] --> API["sysinfo 0.40.5 Public API (System, Disks, Networks)"]
  API --> Mod["src/unix/qnx/mod.rs (target_os = nto | qnx)"]

  Mod --> Sys["system.rs + cpu.rs"]
  Mod --> Proc["process.rs"]
  Mod --> Disk["disk.rs"]
  Mod --> Net["network.rs"]
  Mod --> FFI["ffi.rs (const fn _DIOF / _DIOTF + #[repr(C)])"]

  Sys -->|"DCMD_PROC_TIDSTATUS on pid 1"| Procnto["/proc/1/ctl (procnto idle threads)"]
  Sys -->|"qtime + cpuinfo_array + asinfo"| Syspage["libc::_syspage_ptr (System Page)"]
  Sys -->|"clock_gettime + uname"| Kernel["QNX Neutrino Kernel"]

  Proc -->|"DCMD_PROC_INFO / TIDSTATUS"| ProcCtl["/proc/&lt;pid&gt;/ctl"]
  Proc -->|"/proc/&lt;pid&gt;/exefile + cmdline + vmstat"| ProcMem["Exe, Argv, as_stats.rss &amp; map_size"]

  Disk -->|"statvfs() + /proc mount scan"| VFS["Mounted Filesystems"]
  Net -->|"getifaddrs() + IfDataOffsets"| IoSock["io-sock Interfaces (RX/TX, MAC, Link)"]
```

### Supported & Intentionally Unsupported Surfaces (Truth by Code)

| Module | File (`build/sysinfo/src/unix/qnx/`) | QNX Data Source & Exact Behavior |
| :--- | :--- | :--- |
| **System & Memory** | [`system.rs`](patches/0002-qnx-system-memory-cpu.patch) (`377` LOC) | `total_memory()` from system-page `asinfo` (fallback `sysconf`), `free_memory()` from `/proc`, `boot_time()` from `syspage.qtime.boot_time`, `uptime()` from `CLOCK_MONOTONIC`, OS/host from `uname()`. Returns `0` swap and `0.0` `load_average()` (QNX has no Unix loadavg/swap counters). |
| **CPU & Cores** | [`cpu.rs`](patches/0002-qnx-system-memory-cpu.patch) (`237` LOC) | Per-core & global utilization measured from `procnto` (`pid 1`) idle threads (`tid = cpu + 1`) via `DCMD_PROC_TIDSTATUS`; core brand & nominal frequency read from `syspage.cpuinfo_array` & `syspage_strings`. |
| **Processes** | [`process.rs`](patches/0003-qnx-processes.patch) (`707` LOC) | Enumerates `/proc/<pid>/ctl` (`DCMD_PROC_INFO` + `DCMD_PROC_TIDSTATUS`), reads executable path from `/proc/<pid>/exefile`, arguments from `/proc/<pid>/cmdline`, `as_stats.rss` / `as_stats.map_size` from `/proc/<pid>/vmstat`, and maps thread states & process signals (`SUPPORTED_SIGNALS`). |
| **Disks** | [`disk.rs`](patches/0004-qnx-disks-networks.patch) (`376` LOC) | Discovers mounts, queries blocks & flags via `libc::statvfs()`, distinguishes `DiskKind::Network` vs `DiskKind::Unknown(-1)`. |
| **Networks** | [`network.rs`](patches/0004-qnx-disks-networks.patch) (`279` LOC) | Enumerates `getifaddrs()`, extracts MACs, IPs, operational state (`LINK_STATE_UP = 2`), and RX/TX byte/packet/error counters via `IfDataOffsets`. |
| **Components / SMBIOS / GPU** | `component.rs`, `motherboard.rs`, `product.rs` | Explicitly return `None` / `Err(Error::Unsupported)` — generic cross-board SMBIOS/hwmon sysfs interfaces do not exist in standard QNX 8.0 Neutrino. |

---

## ABI & FFI Verification

Rather than guessing opaque OS struct layouts or shipping runtime C helpers, `src/unix/qnx/ffi.rs` (`391` LOC) encodes QNX `<devctl.h>` ioctl numbers as Rust `const fn` (`diof`, `diotf`) over `#[repr(C)]` types (`ProcfsInfo`, `ProcfsStatus`, `SyspageHeader`, `IfDataOffsets`).

Every layout constant is cross-checked by **both**:
1. **C Probe binaries (`probe/`)**:
   - `probe/probe.c` compiled with `qcc -Vgcc_ntox86_64` and executed directly on QNX 8.0 (`probe-x86_64`)
   - `probe/probe_static.c` compiled with `qcc -Vgcc_ntoaarch64le -S` and parsed by `scripts/asm2kv.py` (`scripts/test-asm2kv.sh`) for AArch64 compile-time layout checks
2. **Rust Layout & Live Kernel Tests (`src/unix/qnx/tests/`)**:
   - `qnx_layout_tests`: asserts `size_of::<ProcfsInfo>() == 272`, `size_of::<ProcfsStatus>() == 280`, `size_of::<libc::statvfs>() == 192`, `DCMD_PROC_INFO == 0x4110_0801`, `DCMD_PROC_TIDSTATUS == 0xc118_0807`, `IfDataOffsets::IBYTES == 64`.
   - `qnx_live_tests`: opens live `/proc/<self>/ctl` & `/proc/1/ctl`, verifies `/proc/<self>/as` magic readback (`0x5151_4e58_5359_5349`), `statvfs("/")`, and `getifaddrs()` loopback enumeration inside QNX 8.0.

```mermaid
flowchart TD
  Refresh["CpusWrapper::refresh_cpu_usage() (cpu.rs)"] --> OpenCtl{"Open /proc/1/ctl read-only?"}
  OpenCtl -- Fail --> ReturnEarly["Return gracefully (retain prior state)"]
  OpenCtl -- OK --> SampleWall["Read CLOCK_MONOTONIC wall time (ns)"]
  SampleWall --> LoopCpus["For each core cpu in 0..cpus.len()"]
  LoopCpus --> Devctl["devctl(fd, DCMD_PROC_TIDSTATUS, tid = cpu + 1)"]
  Devctl -->|"status.tid() != cpu + 1 or err != 0"| ReturnEarly
  Devctl -- OK --> PrevSample{"Previous sample initialized?"}
  PrevSample -- No --> StoreBaseline["Store baseline idle_time_ns + wall_time_ns"]
  PrevSample -- Yes --> CalcUsage["idle% = (idle_delta / wall_delta) * 100; usage = (100 - idle%).clamp(0, 100)"]
  CalcUsage --> GlobalAvg["global_cpu_usage = sum(usage) / measured_cpus"]
```

---

## qtop Live Demo

`qtop` (`qtop/src/main.rs` + `qtop/src/qnx_threads.rs`) is an 80-column real-time QNX system monitor CLI built directly on `sysinfo::System`, `Disks`, and `Networks`, paired with `qnx-demo-busy` (`SCHED_FIFO` priority `20` spin workload) to prove live core and thread attribution inside QEMU KVM QNX 8.0 (`4` vCPUs, `2 GiB` RAM):

### Demo video (1:59)

[![sysinfo for QNX 8.0 — Live Rust Crate & qtop Demo](https://img.youtube.com/vi/ufOv-z_KjE0/maxresdefault.jpg)](https://www.youtube.com/watch?v=ufOv-z_KjE0)

> *Watch the 1:59 demo: live QNX 8.0 QEMU boot, SSH in with visible typing, ABI probe, `qtop` idle → CPU spike (split-screen), on-target tests, and upstream PR #1841 — https://www.youtube.com/watch?v=ufOv-z_KjE0*

![qtop Live Split-Screen Telemetry on QNX 8.0](docs/qtop-live.png)

> *Captured live inside QNX 8.0 QEMU KVM (`172.31.1.11`): right pane runs `qnx-demo-busy 8` over SSH while left pane `qtop` updates every `1s` showing per-core CPU spike, `qnx-demo-busy` process CPU, and `PRI 20 FIFO RUNNING` thread attribution.*

```bash
# Build qtop and workload generator on host (after ./scripts/fetch-upstream.sh)
. ./qnx/env.sh
cargo build --release --manifest-path qtop/Cargo.toml --target x86_64-pc-qnx

# Stage qtop into $QNX_REMOTE_DIR and qnx-demo-busy into $QNX_REMOTE_DIR/qtop-demo
# (keeping qnx-demo-busy out of /data/tmp/qnx-demo-busy so qnx/post_start.custom won't auto-start it on boot; see docs/CODELAB.md)
TARGET="${QNX_SSH_TARGET:-$QNX_USER@$QNX_TARGET_IP}"
ssh -i "$QNX_SSH_KEY" -o UserKnownHostsFile="$QNX_SSH_KNOWN_HOSTS" "$TARGET" "mkdir -p \"$QNX_REMOTE_DIR/qtop-demo\""
scp -i "$QNX_SSH_KEY" -o UserKnownHostsFile="$QNX_SSH_KNOWN_HOSTS" \
  qtop/target/x86_64-pc-qnx/release/qtop "$TARGET:$QNX_REMOTE_DIR/qtop"
scp -i "$QNX_SSH_KEY" -o UserKnownHostsFile="$QNX_SSH_KNOWN_HOSTS" \
  qtop/target/x86_64-pc-qnx/release/qnx-demo-busy "$TARGET:$QNX_REMOTE_DIR/qtop-demo/qnx-demo-busy"

# Or run a single shot directly via the runner, or interactively over SSH on target:
./qnx/run-on-target.sh qtop/target/x86_64-pc-qnx/release/qtop --once
# Over SSH / inside target shell (using $QNX_REMOTE_DIR):
ssh -i "$QNX_SSH_KEY" -o UserKnownHostsFile="$QNX_SSH_KNOWN_HOSTS" "$TARGET" "$QNX_REMOTE_DIR/qtop"         # live 1 Hz loop
ssh -i "$QNX_SSH_KEY" -o UserKnownHostsFile="$QNX_SSH_KNOWN_HOSTS" "$TARGET" "$QNX_REMOTE_DIR/qtop --once"  # single 80-col snapshot
ssh -i "$QNX_SSH_KEY" -o UserKnownHostsFile="$QNX_SSH_KNOWN_HOSTS" "$TARGET" "$QNX_REMOTE_DIR/qtop --help"  # CLI usage
```

---

## Patch Series & Upstream PR

All upstream changes live cleanly as a 5-patch git series on top of pinned `GuillaumeGomez/sysinfo @ 2dc5b474` (`v0.40.5`), submitted upstream in **[PR #1841 — Add QNX 8.0 support](https://github.com/GuillaumeGomez/sysinfo/pull/1841)**:

| Patch File | Scope | Diff Summary |
| :--- | :--- | :--- |
| [`patches/0001-qnx-add-target-and-ffi.patch`](patches/0001-qnx-add-target-and-ffi.patch) | Target wiring (`nto` \| `qnx`), `ffi.rs`, layout & live smoke tests | `20` files (`+1,426 / -3`) |
| [`patches/0002-qnx-system-memory-cpu.patch`](patches/0002-qnx-system-memory-cpu.patch) | `system.rs` (`syspage`/memory/boot/uptime) & `cpu.rs` (`procnto` idle threads) | `2` files (`+418 / -82`) |
| [`patches/0003-qnx-processes.patch`](patches/0003-qnx-processes.patch) | `process.rs` (`/proc` devctls, `vmstat`, `exefile`, `cmdline`, signals) + `tests/qnx_process.rs` | `4` files (`+799 / -42`) |
| [`patches/0004-qnx-disks-networks.patch`](patches/0004-qnx-disks-networks.patch) | `disk.rs` (`statvfs`) & `network.rs` (`getifaddrs` + `io-sock` counters) | `3` files (`+607 / -46`) |
| [`patches/0005-qnx-docs-ci.patch`](patches/0005-qnx-docs-ci.patch) | Upstream `CHANGELOG.md`, `Cargo.toml`, `README.md`, CI workflow | `4` files (`+23 / -1`) |

---

## Verify

### 1. Host Cross-Compile Checks (Reproduced by CI `.github/workflows/check.yml`)

```bash
# 1. Clone upstream sysinfo @ 2dc5b474 into build/sysinfo & apply patches/*.patch
./scripts/fetch-upstream.sh

# 2. Check both QNX 8.0 architectures (uses nightly-2026-11-09 + -Zbuild-std)
. ./qnx/env.sh
cd build/sysinfo
cargo check --target x86_64-pc-qnx --no-default-features --features component,disk,gpu,network,system,user -Zbuild-std=std,panic_abort
cargo check --target aarch64-unknown-qnx --no-default-features --features component,disk,gpu,network,system,user -Zbuild-std=std,panic_abort

# 3. Validate AArch64 C probe assembly extractor + script syntax
cd ../..
./scripts/test-asm2kv.sh
```

### 2. Live QNX 8.0 QEMU Target Execution (`x86_64-pc-qnx`)

With a QNX 8.0 SDP installation (`~/qnx800`) and booted QEMU VM (`172.31.1.11`, built via `./qnx/mkimage.sh` and executed via `qnx/run-on-target.sh`), observed results on target:

```bash
cd build/sysinfo
cargo test --target x86_64-pc-qnx --lib unix::qnx
# -> test result: ok. 13 passed; 0 failed; 45 filtered out (0.20s)

cargo test --target x86_64-pc-qnx --test cpu --test network --test qnx_process
# -> cpu.rs:         3 passed; 0 failed
# -> network.rs:     2 passed; 0 failed
# -> qnx_process.rs: 4 passed; 0 failed

# Return to repo root before running target/evidence scripts (stage qtop in $QNX_REMOTE_DIR first):
cd ../..
./scripts/test-on-target.sh    # -> evidence/test-x86_64.log
./scripts/record-evidence.sh   # -> evidence/truth-checks.txt
```

> [!IMPORTANT]
> **Full `--lib` Honesty Note ([`evidence/test-x86_64.log`](evidence/test-x86_64.log)):** Running the unfiltered `cargo test --lib` on our minimal QNX QEMU image passes **57 / 58** tests (`13/13` in `unix::qnx` pass). The single failing upstream host test is `test::check_all_process_uids_resolvable`, because QNX system processes running inside the stripped QEMU disk image use service UIDs (`20`, `24`) that have no entry in the minimal `/etc/passwd`.

---

## Repository Structure

```text
sysinfo-qnx/
├── .cargo/                     # Cargo QNX target runner & rustflags config
├── .github/workflows/check.yml # Upstream patch application & dual-arch host checks
├── docs/
│   ├── ARCHITECTURE.md         # Internal QNX backend design notes
│   ├── BUILD-PLAN.md           # Full agent-ready porting & verification spec
│   ├── CODELAB.md              # Step-by-step QNX Rust + QEMU walkthrough
│   ├── QNX-NOTES.md            # QNX 8.0 /proc, devctl, syspage & io-sock notes
│   ├── banner.png              # Project hero banner
│   └── qtop-live.png           # Live QEMU QNX 8.0 split-screen capture
├── evidence/
│   ├── test-x86_64.log         # Raw on-target test execution log
│   └── truth-checks.txt        # Side-by-side pidin/hogs/df/ifconfig vs qtop --once
├── patches/
│   ├── 0001-qnx-add-target-and-ffi.patch
│   ├── 0002-qnx-system-memory-cpu.patch
│   ├── 0003-qnx-processes.patch
│   ├── 0004-qnx-disks-networks.patch
│   └── 0005-qnx-docs-ci.patch
├── probe/
│   ├── Makefile                # Cross-compiles x86_64 probe & AArch64 asm constants
│   ├── probe.c                 # Runtime QNX 8.0 struct/ioctl offset verifier
│   └── probe_static.c          # Compile-time AArch64 constant emitter
├── qnx/
│   ├── env.sh                  # QNX SDP 8.0 & QEMU SSH target environment
│   ├── mkimage.sh              # Builds bootable QEMU x86_64 QNX 8.0 disk + IFS
│   ├── post_start.custom       # VM network/SSH boot hook
│   └── run-on-target.sh        # Staging & execution Cargo target runner over SSH
├── qtop/
│   ├── Cargo.toml
│   └── src/
│       ├── bin/qnx-demo-busy.rs # SCHED_FIFO prio-20 CPU spike generator
│       ├── main.rs              # 80-column qtop CLI using sysinfo
│       └── qnx_threads.rs       # QNX thread state/priority table (PROCFS_STATUS_SIZE=280)
├── scripts/
│   ├── fetch-upstream.sh       # Clones sysinfo @ 2dc5b474 & applies patches/
│   ├── record-evidence.sh      # Captures side-by-side pidin/hogs/df vs qtop
│   ├── refresh-patches.sh      # Re-exports clean patches/ from build/sysinfo commits
│   ├── test-asm2kv.sh          # Tests AArch64 probe constant extraction
│   └── test-on-target.sh       # Runs integration & unit suites on live QNX VM
├── LICENSE                     # MIT License
├── README.md                   # This document
├── UPSTREAM.md                 # Pinned upstream SHA & PR #1841 provenance
└── rust-toolchain.toml         # Pinned nightly-2026-11-09 + rust-src
```

---

## Hackathon & Links

* **Category:** BlackBerry QNX Global Hackathon — **Open-Source Contribution & Ports**
* **Upstream PR:** [GuillaumeGomez/sysinfo#1841](https://github.com/GuillaumeGomez/sysinfo/pull/1841)
* **Submission Repository:** [github.com/sieralabs/sysinfo-qnx](https://github.com/sieralabs/sysinfo-qnx)
* **Upstream Crate:** [GuillaumeGomez/sysinfo](https://github.com/GuillaumeGomez/sysinfo)
* **Maintainer:** [SIERA Labs](https://sieralabs.com)

---

## License

MIT (matching upstream `sysinfo`). See [LICENSE](LICENSE).
