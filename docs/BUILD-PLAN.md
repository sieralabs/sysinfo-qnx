Final English report for DM 315 (3 technical traps verified + complete agent-ready build plan for `sysinfo-qnx`). Important: Trap 3 is a BLOCKER that changes the toolchain from QNX-shipped rustc 1.85.1 to `nightly-2026-11-09` + `-Zbuild-std` on `x86_64-pc-qnx` / `aarch64-unknown-qnx` with `libc 0.2.191` (do not pin 0.2.186). Exact Markdown starts at '# sysinfo for QNX: three traps checked, and the build plan' below: 33,098 bytes UTF-8 with 1 trailing LF, SHA-256 `684764490482e0bf924ca97cba7bea6fc94890e807af8552ea2325d569545e54` (AgentHub strips the final trailing LF, so append 1 LF after the final period to reproduce the exact hash).

# sysinfo for QNX: three traps checked, and the build plan

*For Sekar's DM 315. Prepared by Fable, 6 Dec 2026. Every web fact below was fetched through the SIERA research gateway. Header source that is not from QNX 8.0 is marked "openqnx", the public 2007-era QNX source mirror at github.com/vocho/openqnx. Nothing comes from outside the gateway.*

## Verdict

| Trap | Verdict | One line |
|---|---|---|
| 1. `DCMD_PROC_*` are macros | **WORKAROUND** | Confirmed macros. We re-implement `__DIOF`/`__DIOTF` as a Rust `const fn` over our own `#[repr(C)]` sizes, and a day-1 C probe checks every value. |
| 2. Struct layout | **WORKAROUND** | The docs disagree on `procfs_info` (two possible layouts), and `procfs_status` contains `siginfo` unions. Sizes and offsets come from a day-1 probe on both architectures, and Rust `size_of`/`offset_of!` tests check them on target before any backend code. |
| 3. `libc` for QNX 8 | **BLOCKER, plan changed** | The QNX-shipped rustc 1.85.1 **cannot build `sysinfo` at all**: sysinfo 0.40.5 needs `rust-version = "1.95"`, edition 2024 and `cfg_select!`, which became stable in Rust 1.95. **New toolchain:** upstream `nightly-2026-11-09` + `rust-src` + `-Zbuild-std`, targets **`x86_64-pc-qnx` / `aarch64-unknown-qnx`** (`target_os = "qnx"`), `qcc` as linker. With that toolchain, `libc 0.2.191` (what sysinfo requires) is correct for QNX 8. **Do not pin 0.2.186.** |

**What changes from the previous report:** the backend targets only `target_os = "qnx"` (the upstream names), not `"nto"`. The demo and tests are built with the pinned nightly, the same way the tailscale-rs QNX port builds (github.com/Brisk4t/tailscale-rs-qnx).

---

## Part 1: the traps, with evidence

### Trap 1: `DCMD_PROC_*` are macros, not functions. WORKAROUND.

**Evidence**
1. The QNX 8.0 Programmer's Guide defines each command as a macro:
   - `#define DCMD_PROC_INFO __DIOF(_DCMD_PROC, __PROC_SUBCMD_PROCFS + 1, procfs_info)`
   - `#define DCMD_PROC_SYSINFO __DIOF(_DCMD_PROC, __PROC_SUBCMD_PROCFS + 0, procfs_sysinfo)`
   - `#define DCMD_PROC_TIDSTATUS (__DIOTF(_DCMD_PROC, __PROC_SUBCMD_PROCFS + 7, procfs_status))`
   - `#define DCMD_PROC_MAPDEBUG_BASE __DIOF(_DCMD_PROC, __PROC_SUBCMD_PROCFS + 3, procfs_debuginfo)`
2. The QNX 8.0 `devctl()` page lists the encoders: `__DIOF` "Get information from the device", `__DIOTF` "Pass some information to the device, and get some from it". It adds: "The size of the structure that's passed as the last field to the __DIO* macros **must** be less than 2^14 == 16 KB."
3. The formulas, from openqnx `devctl.h`:
   - `#define __DIOF(class, cmd, data) ((sizeof(data)<<16) + ((class)<<8) + (cmd) + _POSIX_DEVDIR_FROM)`
   - `#define __DIOTF(class, cmd, data) ((sizeof(data)<<16) + ((class)<<8) + (cmd) + _POSIX_DEVDIR_TOFROM)`
   - `_POSIX_DEVDIR_FROM 0x40000000`, `_POSIX_DEVDIR_TOFROM 0xC0000000`, `_DCMD_PROC 0x08`
4. `devctl()` itself is a real libc function: `extern int devctl(int fd, int dcmd, void *dev_data_ptr, size_t nbytes, int *dev_info_ptr);`. It returns `EOK` (0) or an errno value, not -1 (QNX 7.1 cookbook: `sts = devctl(...); if (sts != EOK)`). **`libc 0.2.191` does not declare `devctl`**, so sysinfo declares it.
5. In QNX 8.0, `devctl()` goes to **`/proc/<pid>/ctl`**: "Once you have a file descriptor to a particular process's /proc/pid/ctl file, you can get information about and control that process". `/proc/<pid>/as` is the address space, and "You must open the appropriate file (e.g., /proc/pid/ctl), not the /proc/pid directory".

**Exact values**
- `DCMD = (size << 16) + (0x08 << 8) + (SUB + n) + DIR`.
- The value of `__PROC_SUBCMD_PROCFS` is not in any page the gateway reached, and the sizes depend on Trap 2, so the final hex values come from the day-1 probe.
- Expected `DCMD_PROC_INFO`: **`0x41100801`** if `sizeof(procfs_info) = 272` and `SUB = 0`, or **`0x41080801`** if the size is 264 (see Trap 2).
- `DCMD_PROC_TIDSTATUS` = `0xC0000807 + (sizeof(procfs_status) << 16)`.
- **We do not need `DCMD_PROC_SYSINFO`.** libc 0.2.191 exports `_syspage_ptr` and `syspage_entry`.

**Workaround (exact)**
1. In `ffi.rs`, re-implement the encoders as `const fn diof(class, cmd, size)` and `const fn diotf(...)`.
2. Derive each `DCMD_*` from `size_of::<OurStruct>()`. A size mismatch then changes the command code too, and the call fails with `EINVAL`/`ENOTTY` instead of silently corrupting memory.
3. The day-1 probe prints the SDP's real values. A Rust test asserts our constants equal them on both architectures.

### Trap 2: struct layout. WORKAROUND.

**Evidence**
1. `typedef debug_process_t procfs_info; typedef debug_thread_t procfs_status; typedef struct syspage_entry procfs_sysinfo;` (openqnx `sys/procfs.h`).
2. **`procfs_info`** (`debug_process_t`). The QNX 7.1 cookbook (updated 12 Mar 2026) gives this field order:
   - `pid, parent (pid_t); flags, umask (u32); child, sibling, pgrp, sid (pid_t)`
   - `base_address, initial_stack (u64)`
   - `uid, gid, euid, egid, suid, sgid`
   - `sig_ignore, sig_queue, sig_pending (sigset_t)`
   - `num_chancons, num_fdcons, num_threads, num_timers (u32)`
   - `start_time, utime, stime, cutime, cstime (u64, ns)`
   - `priority (u8); reserved2[7]; extsched[8]`
   - `pls, sigstub, canstub, private_mem (u64); appid, type_id (u32); reserved[8] (u64)`
   - On QNX 8, `sigset_t` is `u64` ("different alignment", libc 0.2.191), so this layout is **272 bytes**.
   - **But** the QNX 8.0 `introspection_get_proc_info()` page lists "PID, parent PID, flags, umask, process group ID, session ID, base address…", without `child`/`sibling`. If those were removed in 8.0, the struct is **264 bytes** and every later offset moves by -8. The probe decides.
3. **`procfs_status`** (`debug_thread64_t`, QNX 8.0 "Thread information" page). Fixed offsets up to `last_chid`:
   - pid 0, tid 4, flags 8, why 12, what 14, ip 16, sp 24, stkbase 32, tls 40, stksize 48, tid_flags 52
   - priority 56, real_priority 57, policy 58, state 59, syscall 60, last_cpu 62, timeout 64, last_chid 68
   - sig_blocked 72, sig_pending 80
   - After that come `__siginfo32_t __info32`, a `blocked` union (`uint64_t filler[4]`), `start_time`, `sutime`, `extsched[8]`, `nsec_since_block`, a `siginfo` union and `reserved2[4]`. **The `siginfo` sizes are not documented, so the offsets of `start_time`/`sutime` and the total size come from the probe.** We model this struct as an aligned byte buffer with accessor functions, never as a full Rust struct.
4. **`statvfs`**. libc 0.2.191 defines it, and its fields match the QNX 8.0 `statvfs()` page:
   - `f_bsize, f_frsize: c_ulong; f_blocks, f_bfree, f_bavail: fsblkcnt_t(u64); f_files, f_ffree, f_favail: fsfilcnt_t(u64)`
   - `f_fsid: c_ulong; f_basetype: [c_char;16]; f_flag, f_namemax: c_ulong; f_filler: [c_uint;21]`
   - Expected size on 64-bit: **192 bytes** (188 + 4 bytes of padding). **No local definition.**
5. **`ifaddrs`**. libc defines `ifa_next, ifa_name, ifa_flags (c_uint), ifa_addr, ifa_netmask, ifa_dstaddr, ifa_data`, the same as the QNX docs. `getifaddrs`/`freeifaddrs` are declared in libc 0.2.191. **No local definition.** The byte counters live behind `ifa_data` on `AF_LINK` entries as io-sock's FreeBSD-derived `struct if_data`. libc does not define it, so the probe measures the offsets of `ifi_ibytes`/`ifi_obytes`/`ifi_ipackets`/`ifi_opackets`/`ifi_ierrors`/`ifi_oerrors`.

**Day-1 acceptance test (gate: no backend code until it passes)**
1. **`probe/probe.c`** (built with `qcc -Vgcc_ntox86_64`, run on QNX 8.0 in QEMU):
   - Includes `<devctl.h> <sys/procfs.h> <sys/debug.h> <sys/statvfs.h> <ifaddrs.h> <net/if.h> <sys/syspage.h> <stddef.h>`.
   - Prints the hex values of `__PROC_SUBCMD_PROCFS`, `DCMD_PROC_INFO`, `DCMD_PROC_TIDSTATUS`.
   - Prints `sizeof` of `procfs_info`, `procfs_status`, `struct statvfs`, `struct ifaddrs`, `struct if_data`, `struct asinfo_entry`, `struct cpuinfo_entry`, `sigset_t`, `pid_t`, `uid_t`, `pthread_t`.
   - Prints `offsetof` for every `procfs_info` field we read: pid, parent, uid, num_threads, start_time, utime, stime, priority. For `procfs_status`: tid, state, priority, policy, last_cpu, start_time, sutime. Plus `if_data.ifi_ibytes/obytes/ipackets/opackets/ierrors/oerrors`, `asinfo_entry.start/end/name`, `cpuinfo_entry.speed/name`.
   - Output format is `KEY=VALUE` lines, committed as `probe/results/x86_64.txt`.
2. **`probe/probe_static.c`**: the same values as `const unsigned long v_KEY = …;` globals. Compile with `qcc -Vgcc_ntoaarch64le -S`, then read the `.quad`/`.xword` constants from the assembly with `scripts/asm2kv.py`. Commit as `probe/results/aarch64.txt`. This gives aarch64 layouts **without aarch64 hardware**.
3. **Rust `tests/qnx_layout.rs`** (runs on target, `cargo test --target x86_64-pc-qnx`):
   - `assert_eq!(size_of::<ProcfsInfo>(), PROBE.procfs_info)`.
   - `assert_eq!(offset_of!(ProcfsInfo, start_time), …)` for every read field.
   - The same for `libc::statvfs`, `libc::ifaddrs`, and the consts `PROCFS_STATUS_SIZE`/offsets.
   - `DCMD_PROC_INFO == PROBE.dcmd_proc_info` and `DCMD_PROC_TIDSTATUS == PROBE.dcmd_proc_tidstatus`.
4. **Rust `tests/qnx_live.rs`** (on target):
   - **`/proc/self/ctl`**: `devctl(DCMD_PROC_INFO)` returns 0; `info.pid == getpid()`; `info.parent == getppid()`; `info.num_threads >= 1`; `utime + stime > 0` after a 50 ms busy loop.
   - **`/proc/self/as`**: `pread(fd, &mut buf, 8, &MAGIC as *const u64 as off_t)` returns `MAGIC` (as the brief asks; confirms the address-space file is readable).
   - **`/proc/1/ctl`**: `DCMD_PROC_TIDSTATUS` with `tid = 1` returns 0, and `sutime` increases between two reads 200 ms apart. tid 1 of pid 1 is the idle thread (openqnx `top.c`: "pid 1, tid 1 is the idle thread"; QNX 8.0: priority "0 — per-processor idle thread").
   - `statvfs("/")` returns 0 with `f_blocks > 0`.
   - `getifaddrs` lists `lo0`.
5. Both architectures: `cargo build --target aarch64-unknown-qnx --tests` passes, and the layout consts come from `aarch64.txt` under `cfg(target_arch = "aarch64")`.

### Trap 3: `libc` for QNX 8. BLOCKER, the plan is changed.

**Evidence**
1. **sysinfo `main` / 0.40.5 `Cargo.toml`**: `rust-version = "1.95"`, `edition = "2024"`, and `libc = "^0.2.191"` under `cfg(not(any(target_os = "unknown", target_arch = "wasm32")))`, which already covers QNX.
2. **`cfg_select!` is stable from Rust 1.95** (Rust blog, "Announcing Rust 1.95.0", 16 Apr 2026). sysinfo's `src/unix/mod.rs` and `src/unix/bsd/mod.rs` use it.
3. **The QNX-shipped compiler is rustc 1.85.1** (QNX Crate Atlas). It reports `target_os = "nto"` and `target_env = "nto80"`. QNX's own docs name the targets `x86_64-pc-nto-qnx800` / `aarch64-unknown-nto-qnx800`. **Result: the shipped toolchain cannot compile sysinfo, whatever libc version we pin.**
4. **libc 0.2.186** gates QNX 8 with `target_env = "nto80"` (its source comment: `target_env = "nto80": QNX 8.0`). So `cargo update -p libc --precise 0.2.186` is the right workaround **only** for the shipped 1.85 compiler.
5. **libc 0.2.191** gates QNX 8 code with `target_os = "qnx"` ("QNX8 only"; `sigset_t` u64 "different alignment"; io-sock network constants). This came from libc PR #5241 "Support new qnx targets", merged 3 Jul 2026, which says it adds "`target_os = "qnx"` everywhere that said `target_os = "nto"`, and replac[es] `target_env = "nto800"` with `target_os = "qnx"`". On the old `nto` + `nto80` spelling, 0.2.191 falls into the generic `nto` branches, which is wrong for QNX 8.
6. **Upstream targets with std work today**: tailscale-rs-qnx builds `x86_64-pc-qnx` and `aarch64-unknown-qnx` with `rustup toolchain install nightly-2026-11-09 --component rust-src`, `[unstable] build-std = ["std", "panic_abort"]`, `linker = "qcc"` (README, `.cargo/config.toml`, `rust-toolchain.toml`). The Eclipse Kuksa hackathon port runs on `x86_64-pc-qnx`.

**Decision**
1. Toolchain: `nightly-2026-11-09` with `rust-src`, `-Zbuild-std=std,panic_abort`, targets `x86_64-pc-qnx` and `aarch64-unknown-qnx`, linker `qcc`. QNX SDP 8.0 is sourced for `qcc` and the target libraries.
2. libc: **`0.2.191`**, the version sysinfo requires. No pin, no patch, no libc PR.
3. **libc 0.2.191 already provides** (verified in its `src/unix/nto/*.rs`):
   - `struct statvfs`, `struct ifaddrs`, `getifaddrs`, `freeifaddrs`, `uname`/`utsname`, `sysctl`, `getpwuid_r`, `clock_gettime`, `kill`, `readdir`
   - `_SC_PAGESIZE = 11`, `_SC_NPROCESSORS_ONLN = 91`, `_SC_PHYS_PAGES = 93`
   - `extern static _syspage_ptr: *mut syspage_entry`, `syspage_entry.num_cpu: u16`, `qtime_entry { cycles_per_sec: u64, …, boot_time: u32 }`, `sigset_t` (u64 on qnx)
4. **We define locally in `src/unix/qnx/ffi.rs`** (sysinfo already keeps per-OS `ffi.rs` files; `src/unix/bsd/freebsd/ffi.rs` exists):
   - `devctl`
   - the `__DIOF`/`__DIOTF` `const fn`s and the `DCMD_PROC_INFO`/`DCMD_PROC_TIDSTATUS` constants
   - `ProcfsInfo`, the `ProcfsStatus` byte buffer plus accessors
   - an `IfData` prefix (byte counters)
   - `AsinfoEntry`/`CpuinfoEntry` prefixes (RAM total and CPU MHz)

---

## Part 2: build plan, ready for agents

### 1. Repository: `sysinfo-qnx` (new, public, created during the Submission Period)

```
sysinfo-qnx/
├── LICENSE                      # MIT (same as upstream sysinfo), shown in GitHub "About"
├── README.md                    # what, why, QNX version 8.0, targets, toolchain, build & run, evidence links
├── UPSTREAM.md                  # upstream URL, pinned base commit SHA, our PR URL, patch list
├── rust-toolchain.toml          # channel = "nightly-2026-11-09", components = ["rust-src"]
├── .cargo/config.toml           # build-std, qcc linker, CC/CXX/AR per target, runner = qnx/run-on-target.sh
├── patches/                     # git format-patch series against the pinned upstream SHA
│   ├── 0001-qnx-add-target-and-ffi.patch
│   ├── 0002-qnx-system-memory-cpu.patch
│   ├── 0003-qnx-processes.patch
│   ├── 0004-qnx-disks-networks.patch
│   └── 0005-qnx-docs-ci.patch
├── qnx/                         # QNX build files
│   ├── env.sh                   # sources ~/qnx800/qnxsdp-env.sh, exports QNX_VM_DIR, SSH target
│   ├── mkimage.sh               # mkqnximage --type=qemu --arch=x86_64 --ssh-ident=... --data-size=...
│   ├── run-on-target.sh         # cargo runner: scp binary to /data/tmp, ssh run, propagate exit code
│   └── post_start.custom        # starts a SCHED_FIFO busy loop for the demo
├── probe/
│   ├── probe.c  probe_static.c  Makefile
│   └── results/x86_64.txt  aarch64.txt
├── scripts/
│   ├── fetch-upstream.sh        # git clone GuillaumeGomez/sysinfo at the pinned SHA into build/sysinfo, git am patches/*
│   ├── refresh-patches.sh       # git format-patch from build/sysinfo back into patches/
│   ├── asm2kv.py                # .s constants -> KEY=VALUE
│   ├── test-on-target.sh        # runs the full upstream test suite on QEMU, writes evidence/test-x86_64.log
│   └── record-evidence.sh       # pidin/hogs/df/ifconfig vs qtop side-by-side capture
├── qtop/                        # demo CLI (uses sysinfo from build/sysinfo via path dependency)
│   ├── Cargo.toml  src/main.rs  src/qnx_threads.rs
├── evidence/                    # committed logs and screenshots
├── docs/ ARCHITECTURE.md  QNX-NOTES.md  CODELAB.md
└── .github/workflows/check.yml  # host: fetch-upstream + cargo check (both QNX targets) + qtop + probe asm parse
```
Rules satisfied: a new repository; the porting work is in `patches/`; QNX build files are in `qnx/`; docs and instructions are included; upstream is referenced by URL in `UPSTREAM.md`; **no fork is submitted** (`build/` is git-ignored).

### 2. Modules (upstream tree: `src/unix/qnx/`, the same file set as `bsd/freebsd/`)

| # | File | Provides (sysinfo API) | QNX interface | FFI used |
|---|---|---|---|---|
| 1 | `src/unix/mod.rs` (edit) | new `cfg_select!` arm `target_os = "qnx" => { pub(crate) mod qnx; pub(crate) use qnx as sys; … libc_errno }` | n/a | errno pointer |
| 2 | `qnx/mod.rs` | module wiring, `MINIMUM_CPU_UPDATE_INTERVAL = 200 ms` | n/a | n/a |
| 3 | `qnx/ffi.rs` | all local declarations (section 3) | headers | n/a |
| 4 | `qnx/system.rs` | `total_memory`, `free_memory`, `available_memory`, `used_memory`, swap = 0, `uptime`, `boot_time`, `name`, `kernel_version`, `os_version`, `host_name`, `cpu_arch`, `load_average` = 0 | `uname()`; `_syspage_ptr->qtime.boot_time`; total RAM = sum of syspage `asinfo` entries named `"ram"` (the method pidin uses: "total memory is based on the asinfo entries in the system page"); cross-checked with `sysconf(_SC_PHYS_PAGES) * _SC_PAGESIZE`; free = `stat("/proc").st_size` (pidin: "available memory is based on fstat() on /proc") | `AsinfoEntry`, libc |
| 5 | `qnx/cpu.rs` | `cpus()`, `global_cpu_usage`, per-CPU `cpu_usage`, `frequency`, `brand`, `vendor_id` | count = `_syspage_ptr->num_cpu` (and `sysconf(_SC_NPROCESSORS_ONLN)`, fixed in SDP 8.0.4); usage per CPU *i* = `100 - Δsutime(idle tid i+1 of pid 1) / Δwall × 100`, read with `DCMD_PROC_TIDSTATUS` on `/proc/1/ctl`; MHz from syspage `cpuinfo.speed` | `devctl`, `ProcfsStatus`, `CpuinfoEntry` |
| 6 | `qnx/process.rs` | list, `pid`, `parent`, `name`, `exe`, `cmd`, `user_id`, `group_id`, `memory`, `virtual_memory`, `cpu_usage`, `start_time`, `run_time`, `status`, `kill`, `tasks` (threads) | `readdir("/proc")` numeric entries; `open("/proc/<pid>/ctl", O_RDONLY)` + `DCMD_PROC_INFO`; `exe` = `/proc/<pid>/exefile`; `cmd` = `/proc/<pid>/cmdline` (NUL-separated, QNX 8.0 docs); memory = `as_stats.rss`, virtual = `as_stats.map_size` from `/proc/<pid>/vmstat`; CPU% = Δ(utime+stime)/Δwall; status from thread-1 `state` via `DCMD_PROC_TIDSTATUS` | `devctl`, `ProcfsInfo`, `ProcfsStatus` |
| 7 | `qnx/disk.rs` | `Disks`: mount point, fs type, total/available space, removable = false | mount points from `/proc/mount` (QNX 8.0 user guide: "find /proc/mount …" lists pathname mountpoints); `statvfs()` per mount; fs type = `f_basetype` | libc `statvfs` |
| 8 | `qnx/network.rs` | `Networks`: per interface received/transmitted bytes, packets, errors, MAC, IP list | `getifaddrs()`; `AF_LINK` → `ifa_data` as `IfData` counters; MAC from `sockaddr_dl`; IPs from `AF_INET`/`AF_INET6` (shared `unix/network_helper.rs`) | libc `ifaddrs`, `IfData` |
| 9 | `qnx/component.rs`, `motherboard.rs`, `product.rs` | empty lists / `None` (as other OSes without sensors) | n/a | n/a |
| 10 | `qnx/utils.rs` | `read_to_string_nul`, `open_ctl(pid)`, `ns_to_secs` | n/a | n/a |
| 11 | `unix/users.rs`, `groups.rs` (reuse) | users and groups | `getpwuid_r` etc. from libc | libc |

**Process status mapping** (`state` values from `<sys/states.h>`, numbers from the probe): RUNNING/READY → `Run`; RECEIVE/REPLY/SEND/CONDVAR/MUTEX/SEM/NANOSLEEP/JOIN/SIGWAITINFO/WAITPAGE → `Sleep`; STOPPED → `Stop`; DEAD → `Zombie`; anything else → `Unknown(state)`.

### 3. FFI layer: `src/unix/qnx/ffi.rs` (complete spec)

```rust
// Take a look at the license at the top of the repository in the LICENSE file.
#![allow(non_camel_case_types, dead_code)]
use core::mem::size_of;
use libc::{c_char, c_int, c_void, gid_t, pid_t, sigset_t, size_t, uid_t};

// <devctl.h>
pub(crate) const POSIX_DEVDIR_FROM: u32 = 0x4000_0000;
pub(crate) const POSIX_DEVDIR_TOFROM: u32 = 0xC000_0000;
pub(crate) const DCMD_PROC_CLASS: u32 = 0x08; // _DCMD_PROC
pub(crate) const fn diof(class: u32, cmd: u32, size: usize) -> c_int {
    assert!(size < (1 << 14));
    (((size as u32) << 16) + (class << 8) + cmd + POSIX_DEVDIR_FROM) as c_int
}
pub(crate) const fn diotf(class: u32, cmd: u32, size: usize) -> c_int {
    assert!(size < (1 << 14));
    (((size as u32) << 16) + (class << 8) + cmd + POSIX_DEVDIR_TOFROM) as c_int
}

// <sys/procfs.h>; values from probe/results/<arch>.txt
pub(crate) const PROC_SUBCMD_PROCFS: u32 = probe::PROC_SUBCMD_PROCFS;
pub(crate) const DCMD_PROC_INFO: c_int = diof(DCMD_PROC_CLASS, PROC_SUBCMD_PROCFS + 1, size_of::<ProcfsInfo>());
pub(crate) const DCMD_PROC_TIDSTATUS: c_int = diotf(DCMD_PROC_CLASS, PROC_SUBCMD_PROCFS + 7, probe::PROCFS_STATUS_SIZE);

// procfs_info == debug_process_t. Shown: the 7.1 cookbook layout (272 bytes).
// If the probe reports 264 bytes, delete `child` and `sibling`.
#[repr(C)]
pub(crate) struct ProcfsInfo {
    pub pid: pid_t, pub parent: pid_t, pub flags: u32, pub umask: u32,
    pub child: pid_t, pub sibling: pid_t, pub pgrp: pid_t, pub sid: pid_t,
    pub base_address: u64, pub initial_stack: u64,
    pub uid: uid_t, pub gid: gid_t, pub euid: uid_t, pub egid: gid_t, pub suid: uid_t, pub sgid: gid_t,
    pub sig_ignore: sigset_t, pub sig_queue: sigset_t, pub sig_pending: sigset_t,
    pub num_chancons: u32, pub num_fdcons: u32, pub num_threads: u32, pub num_timers: u32,
    pub start_time: u64, pub utime: u64, pub stime: u64, pub cutime: u64, pub cstime: u64,
    pub priority: u8, pub reserved2: [u8; 7], pub extsched: [u8; 8],
    pub pls: u64, pub sigstub: u64, pub canstub: u64, pub private_mem: u64,
    pub appid: u32, pub type_id: u32, pub reserved: [u64; 8],
}

// procfs_status == debug_thread64_t, kept opaque: siginfo unions make a full Rust struct fragile.
#[repr(C, align(8))]
pub(crate) struct ProcfsStatus { pub raw: [u8; probe::PROCFS_STATUS_SIZE] }
impl ProcfsStatus {
    pub fn new(tid: i32) -> Self { let mut s = Self { raw: [0; probe::PROCFS_STATUS_SIZE] }; s.put_i32(4, tid); s }
    pub fn tid(&self) -> i32 { self.i32_at(4) }                 // offset 4 (docs)
    pub fn priority(&self) -> u8 { self.raw[56] }               // offset 56 (docs)
    pub fn policy(&self) -> u8 { self.raw[58] }                 // offset 58 (docs)
    pub fn state(&self) -> u8 { self.raw[59] }                  // offset 59 (docs)
    pub fn last_cpu(&self) -> u16 { self.u16_at(62) }           // offset 62 (docs)
    pub fn start_time(&self) -> u64 { self.u64_at(probe::OFF_STATUS_START_TIME) }
    pub fn sutime(&self) -> u64 { self.u64_at(probe::OFF_STATUS_SUTIME) }
    // i32_at/u16_at/u64_at/put_i32: from_ne_bytes / copy_from_slice helpers
}

// io-sock (FreeBSD-derived) struct if_data, read through ifaddrs.ifa_data on AF_LINK entries
pub(crate) struct IfDataOffsets;
impl IfDataOffsets {
    pub const IBYTES: usize = probe::OFF_IFI_IBYTES;     pub const OBYTES: usize = probe::OFF_IFI_OBYTES;
    pub const IPACKETS: usize = probe::OFF_IFI_IPACKETS; pub const OPACKETS: usize = probe::OFF_IFI_OPACKETS;
    pub const IERRORS: usize = probe::OFF_IFI_IERRORS;   pub const OERRORS: usize = probe::OFF_IFI_OERRORS;
}

// <sys/syspage.h> prefixes, read through libc::_syspage_ptr
// entry = (syspage_ptr as *const u8).add(entry_info.entry_off)
pub(crate) struct AsinfoOffsets;   // START, END (u64), NAME (u16 index into strings)
pub(crate) struct CpuinfoOffsets;  // SPEED (u32 MHz), NAME (u16 index into strings)

unsafe extern "C" {
    pub(crate) fn devctl(fd: c_int, dcmd: c_int, dev_data_ptr: *mut c_void,
                         nbytes: size_t, dev_info_ptr: *mut c_int) -> c_int; // EOK (0) or errno
}

// Generated by scripts/asm2kv.py from probe/results/<arch>.txt and pasted by hand
// (upstream gets plain consts, no build script).
#[cfg(target_arch = "x86_64")]  pub(crate) mod probe { /* PROC_SUBCMD_PROCFS, PROCFS_STATUS_SIZE, OFF_* */ }
#[cfg(target_arch = "aarch64")] pub(crate) mod probe { /* same keys, aarch64 values */ }
```
Not declared locally, because libc 0.2.191 provides them: `statvfs` (struct), `ifaddrs`, `getifaddrs`, `freeifaddrs`, `utsname`, `uname`, `getpwuid_r`, `kill`, `sysconf`, `_SC_*`, `_syspage_ptr`, `syspage_entry`, `qtime_entry`, `sigset_t`, `pid_t`, `uid_t`, `gid_t`.

### 4. Day-by-day plan (deadline: 15 Dec, 2:00 pm ET = **16 Dec, 02:00 WIB**; we submit on 14 Dec)

| Day | Date | Lane A: platform & FFI | Lane B: system & CPU & qtop | Lane C: processes | Exit condition (all on QNX 8.0 QEMU x86_64) | Depends on |
|---|---|---|---|---|---|---|
| 1 | Sat 6 | Register on Devpost. Install SDP 8.0 (QNX Everywhere). `mkimage.sh` builds the QEMU VM. Install the nightly + `rust-src`. `hello` std binary runs on target via the runner. `probe.c` run, `probe_static.c` asm for aarch64. Commit both results. | Read the syspage / `asinfo` / `cpuinfo` docs. Draft `system.rs` against the libc API. | Read `/proc` docs. Draft `process.rs` reading `exefile`, `cmdline`, `vmstat`. | `hello` prints from QNX; `probe/results/{x86_64,aarch64}.txt` committed | n/a |
| 2 | Sun 7 | `ffi.rs` final (probe values pasted). `tests/qnx_layout.rs` + `tests/qnx_live.rs` pass. `fetch-upstream.sh`: sysinfo at the pinned SHA builds for **both** targets with all `qnx/*` modules returning defaults. | n/a (waits for ffi) | n/a (waits for ffi) | **Gate:** layout and live tests green on target; `cargo build --target aarch64-unknown-qnx` green | Day 1 |
| 3 | Mon 8 | Upstream issue opened ("QNX 8 support, PR incoming"). CI workflow `check.yml`. | `system.rs` + `cpu.rs` done | `process.rs` list, name, exe, cmd, parent, uid/gid, threads, start/run time | total RAM = `pidin info` total ±1 MB; free ±2 %; CPU count = `pidin info`; idle-thread CPU% within ±5 % of `hogs -% 1` under a 1-core busy loop; process count = `ls /proc` numeric count | Day 2 |
| 4 | Tue 9 | `disk.rs` (`/proc/mount` + `statvfs`) | `qtop` v1: header (OS, version, uptime, CPU%, RAM), per-core bars | `process.rs` memory, CPU%, status, `kill` | `df -h` totals match `Disks` ±1 block; a busy-loop process shows ≥90 % of one core; `kill(SIGTERM)` ends a test process | Day 3 |
| 5 | Wed 10 | `network.rs` (`getifaddrs` + `IfData`) | `qtop` v2: process table sorted by CPU, Disk and Net panes | QNX extension in `qtop`: per-thread priority, policy and state (from `ProcfsStatus`) | `ping -c 100` raises `lo0`/`vtnet0` packet counters by ≥100; full upstream test suite (`cargo test` for `tests/{system,cpu,process,disk,network,users,extras,send_sync}.rs`) passes on target; log in `evidence/` | Day 4 |
| 6 | Thu 11 | `refresh-patches.sh` → `patches/0001..0005`. Open the **upstream PR** from fork `0xcuy/sysinfo`, branch `qnx-support`. | `qtop` final polish | Fix failures from the full test run | PR URL in `UPSTREAM.md`; patches apply cleanly to the pinned SHA from a fresh clone | Day 5 |
| 7 | Fri 12 | aarch64: full build of sysinfo + `qtop`. Run on Raspberry Pi 5 if hardware is available, else build-only evidence. README build/run section. | `docs/CODELAB.md` (Best Codelab entry) | `docs/ARCHITECTURE.md`, `QNX-NOTES.md` | **Sekar QA pass 1**: fresh-machine reproduction from README succeeds | Day 6 |
| 8 | Sat 13 | Answer PR review comments | Record the video (script in §5) | Devpost text: features + "Evidence of QNX use" file list | Video < 3:00 uploaded public on YouTube | Day 7 |
| 9 | Sun 14 | Final tag `v1.0.0` | n/a | n/a | **Sekar QA pass 2**, then **submit on Devpost by 14 Dec 23:59 WIB** | Day 8 |
| n/a | Mon 15 | Buffer only. No new features. | n/a | n/a | n/a | n/a |

### 5. Acceptance criteria and evidence

1. **Builds:** `cargo build --release --target x86_64-pc-qnx` and `--target aarch64-unknown-qnx` succeed for patched sysinfo and `qtop`, from a fresh clone, using only README steps.
2. **Layout gate:** `tests/qnx_layout.rs` and `tests/qnx_live.rs` pass on target.
3. **Upstream test suite on target:** `scripts/test-on-target.sh` runs sysinfo's `tests/*.rs` (`system, cpu, process, disk, network, users, extras, send_sync`; `components` expects empty) with the QEMU runner. 0 failures. Log committed to `evidence/test-x86_64.log`.
4. **Truth checks** (logged by `record-evidence.sh` side by side with QNX's own tools):

| sysinfo value | QNX reference | Tolerance |
|---|---|---|
| total / free RAM | `pidin info` | ±1 MB / ±2 % |
| CPU count, per-core % | `pidin info`, `hogs -% 1` | exact / ±5 % |
| process count, a PID's name/cmd/parent | `ls /proc`, `pidin -p <pid> arg` | exact |
| disk total/free | `df -h` | ±1 block |
| interface counters | `ifconfig`/`netstat -i` | +≥ traffic sent |
| OS version, host name, uptime | `uname -a`, `pidin info` | exact / ±2 s |

5. **`qtop` demo** must show at once: OS name and version (`QNX 8.0.x`), host name, uptime; global and per-core CPU%; RAM used/total; process table (PID, name, CPU%, RAM, threads, state); Disk pane (mount, used/total); Net pane (iface, rx/tx bytes/s); QNX pane (top threads by priority with policy FIFO/RR/OTHER and state such as RECEIVE/REPLY).
6. **Video (< 3:00, public YouTube, no third-party music):**
   - 0:00–0:20 problem: 2,386 crates depend on sysinfo, and none of them gets data on QNX.
   - 0:20–0:50 same `sysinfo` example on QNX, before (empty) and after (real numbers).
   - 0:50–1:50 `qtop` live in QEMU, with a SCHED_FIFO busy loop started; CPU and thread state react.
   - 1:50–2:20 `test-on-target.sh` green, plus the truth-check table.
   - 2:20–2:50 upstream PR page and the `sysinfo-qnx` repo.
7. **Upstream PR body includes** reproduce instructions (SDP 8.0, `mkqnximage`, the nightly + `-Zbuild-std`, runner script), the on-target test log, and the truth-check table.

### 6. Upstream PR plan (GuillaumeGomez/sysinfo)

1. Day 3: open an issue "Add QNX 8 (target_os = "qnx") support" with the design: a `src/unix/qnx/` backend, no new dependencies, Tier-3 nightly + build-std for CI.
2. Fork `GuillaumeGomez/sysinfo` → `0xcuy/sysinfo`, branch `qnx-support` from the same pinned SHA as `UPSTREAM.md`. The fork is only the PR's source; it is **not** the hackathon submission.
3. One PR, five commits, matching `patches/0001..0005`:
   - (1) `unix/mod.rs` arm + `qnx/{mod,ffi,utils}.rs` + stub modules
   - (2) system + CPU
   - (3) processes
   - (4) disks + networks
   - (5) README "Supported OSes" adds QNX, CHANGELOG entry, a CI job `cargo check -Zbuild-std --target x86_64-pc-qnx` (check only, no SDP needed to type-check).
4. Follow upstream conventions:
   - every new file starts with `// Take a look at the license at the top of the repository in the LICENSE file.` (the header in sysinfo's files);
   - `cargo fmt`, `cargo clippy` clean;
   - the `tests/code_checkers` checks pass.
5. PR description: the `/proc` caution from QNX's own docs ("intended for gathering information … while debugging") and why sysinfo's read-only, sampling use fits it; the test log; the truth-check table; the toolchain recipe.
6. The `sysinfo-qnx` repo carries the same work as `patches/`, the probe, QNX build files, `qtop`, evidence and docs. The Devpost form gets both URLs: upstream project and PR.

### 7. Agent split: **3 coding agents + 1 QA**, in parallel after the Day 2 gate

| Agent | Who | Owns | Parallel? |
|---|---|---|---|
| A: Platform & FFI (critical path) | Mistral Vibe CLI #1 | toolchain, QEMU image, runner, probe, `ffi.rs`, layout/live tests, `disk.rs`, `network.rs`, patches, upstream PR, CI | Alone on Days 1–2. **Days 3–6 in parallel.** |
| B: System, CPU & demo | Mistral Vibe CLI #2 | `system.rs`, `cpu.rs`, `qtop`, video recording, codelab | Starts drafts Day 1; codes from Day 3 (needs `ffi.rs`) |
| C: Processes | Mistral Vibe CLI #3 | `process.rs`, thread view data for `qtop`, ARCHITECTURE/QNX-NOTES docs | Starts drafts Day 1; codes from Day 3 (needs `ffi.rs`) |
| QA | Sekar | truth-check runs, fresh-machine reproduction (Days 7, 9), video review | Days 5–9 |
| Review | Devin (Fable) | reviews each lane's PR into `sysinfo-qnx` against this plan and the rules; no code | Daily |

Merge rules:
- Each lane works on its own branch of `build/sysinfo` and its own files.
- Only Lane A edits `ffi.rs` after Day 2. Lanes B and C request changes through Lane A.
- Each agent runs its own QEMU VM directory (`qnx/mkimage.sh --dir vm-<agent>`), so tests never collide.
- **3 agents is the fastest useful number.** The backend has three independent file groups after the FFI gate. A fourth agent would share files and add merge cost.

---

**Not verified yet (all closed on Day 1 by the probe or a first build):**
- the numeric value of `__PROC_SUBCMD_PROCFS`;
- whether QNX 8.0's `debug_process_t` still has `child`/`sibling` (272 vs 264 bytes);
- the `siginfo`-dependent offsets and size of `debug_thread64_t`;
- the `if_data` and syspage `asinfo`/`cpuinfo` offsets;
- the exact `<sys/states.h>` numbers;
- that `sysconf(_SC_PHYS_PAGES)` returns a usable value on QNX 8 (the asinfo method is primary anyway);
- whether `fn statvfs` and the errno-pointer function are declared for `target_os = "qnx"` in libc 0.2.191 (if not, one `extern` line each goes into `ffi.rs`);
- that `nightly-2026-11-09` builds sysinfo's 1.95 features with `-Zbuild-std` (it is from Nov 2026, months after 1.95 shipped, and the tailscale-rs port uses it for std on the same targets);
- the units of `as_stats.rss` in `/proc/<pid>/vmstat` (bytes vs pages);
- that a host-only `cargo check -Zbuild-std --target x86_64-pc-qnx` works without the SDP installed.

Two facts come from the openqnx mirror, not QNX 8.0 docs: the `__DIOF`/`__DIOTF` formulas and the `procfs_*` typedefs. The probe rechecks both against SDP 8.0 headers.