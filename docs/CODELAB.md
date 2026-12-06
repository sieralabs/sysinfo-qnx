# Codelab: Inspect QNX 8.0 from Rust with `sysinfo` and `qtop`

This codelab builds the QNX 8.0 port of the Rust [`sysinfo`](https://github.com/GuillaumeGomez/sysinfo) crate, runs its test suite on a QNX x86_64 QEMU target, and demonstrates the port with `qtop`, a small terminal system monitor.

By the end you will have:

1. a patched `sysinfo` build for `x86_64-pc-qnx` and `aarch64-unknown-qnx`;
2. on-target test evidence from QNX 8.0 in QEMU;
3. a live `qtop` display showing OS, host, uptime, CPU, memory, processes, disks, network interfaces, and QNX thread scheduling states;
4. a truth-check procedure comparing Rust values with QNX's own `pidin`, `hogs`, `df`, and network tools.

## 1. Prerequisites

You need a Linux host with:

- QNX SDP 8.0 installed through QNX Software Center (the free QNX Everywhere license is sufficient);
- the QNX quickstart QEMU package (`com.qnx.qnx800.quickstart.qemu`);
- QEMU with KVM support;
- Rustup;
- Git, OpenSSH client, and a C compiler for host tools.

The QNX SDP installation is expected at `~/qnx800`. If yours is elsewhere, adjust `qnx/env.sh` before running the commands.

> Important: do not use the rustc shipped inside the QNX SDP for this port. That compiler is too old for current `sysinfo` (edition 2024, Rust 1.95 features, and `cfg_select!`). This project uses upstream Rust `nightly-2026-11-09` plus `-Zbuild-std`.

## 2. Install the Rust cross toolchain

```sh
rustup toolchain install nightly-2026-11-09 --component rust-src
```

The repository already contains:

- `rust-toolchain.toml`, selecting `nightly-2026-11-09` and `rust-src`;
- `.cargo/config.toml`, enabling `-Zbuild-std` and selecting `qcc` as the linker for `x86_64-pc-qnx` and `aarch64-unknown-qnx`.

The required libc version is the normal `sysinfo` dependency, `libc 0.2.191` or compatible. Do **not** pin `libc` to `0.2.186`; that workaround belongs to the older QNX-shipped `nto` toolchain, not to the upstream `target_os = "qnx"` targets.

## 3. Load the QNX environment

```sh
source qnx/env.sh
```

This sources `~/qnx800/qnxsdp-env.sh` and sets the QEMU target variables used by the runner. Check the toolchain:

```sh
which qcc
qcc -Vgcc_ntox86_64 -v
rustc +nightly-2026-11-09 --version
```

## 4. Create or unpack the QNX QEMU target

Use the quickstart image supplied by QNX. A typical flow is:

```sh
cd ~/qnx800/images/qemu
./unpack_qemu_image.sh
cd -
```

Then start the x86_64 image with SSH enabled. Keep the exact command used by your image packaging; the important properties are:

- x86_64 QNX 8.0;
- user networking or a host-forwarded SSH port;
- enough RAM for the test suite;
- a writable `/data/tmp` directory.

Set the target variable if it differs from the default:

```sh
export QNX_SSH_TARGET=root@127.0.0.1
```

If SSH is forwarded to a nonstandard port, configure `~/.ssh/config` instead:

```sshconfig
Host qnx-qemu
  HostName 127.0.0.1
  Port 2222
  User root
```

Then use that alias rather than the direct target above:

```sh
export QNX_SSH_TARGET=qnx-qemu
```

Verify connectivity:

```sh
ssh "$QNX_SSH_TARGET" 'uname -a; pidin info | head'
```

You should see QNX 8.0 and the target's memory/CPU inventory.

## 5. Fetch and patch upstream `sysinfo`

This codelab describes the integrated repository after the lane pull requests are combined. The fetch, target-test, and evidence scripts are part of that integrated tree.

```sh
./scripts/fetch-upstream.sh
```

The script clones `GuillaumeGomez/sysinfo` at the pinned commit recorded in `UPSTREAM.md` into `build/sysinfo` and applies the patch series in `patches/`.

The checkout in `build/` is a build artifact and is intentionally not the submission. The submission repository carries the patches, probe, target scripts, demo, documentation, and evidence.

## 6. Build for QNX

For x86_64 QEMU:

```sh
cd build/sysinfo
cargo build --release --target x86_64-pc-qnx
```

For the AArch64 cross-check:

```sh
cargo build --release --target aarch64-unknown-qnx
```

The first build is slow because Cargo rebuilds `std` with `-Zbuild-std`.

## 7. Run the layout and live FFI gates

The QNX process-control interface is binary and version-sensitive. The port therefore validates layouts on the real target before relying on them:

```sh
cargo test --target x86_64-pc-qnx --test qnx_layout
cargo test --target x86_64-pc-qnx --test qnx_live
```

The layout test compares Rust sizes, offsets, and `DCMD_PROC_*` command values with the C probe. The live test verifies:

- `/proc/self/ctl` accepts `DCMD_PROC_INFO`;
- the process ID, parent process ID, thread count, and CPU time are sane;
- `/proc/self/as` can read memory from the process address space;
- `/proc/1/ctl` accepts `DCMD_PROC_TIDSTATUS` for the per-CPU idle threads;
- `statvfs("/")` works;
- `getifaddrs()` lists the loopback interface.

If these tests fail, do not patch around them in the backend. Fix the FFI layout or probe constants first.

## 8. Run the upstream test suite on target

Return to the repository root, then run the target-test script:

```sh
cd ../..
./scripts/test-on-target.sh
```

The script uses Cargo's QNX runner to copy test binaries to the target, run them there, and write `evidence/test-x86_64.log`. The expected result is zero failures for the supported test groups: system, CPU, processes, disks, networks, users, extras, and send/sync.

## 9. Build and run `qtop`

Use an exclusive, disposable QEMU guest for this demo. The documented `/data/tmp` paths are fixed for readability and are not a multi-operator deployment mechanism.

From the repository root:

```sh
cd qtop
cargo build --release --target x86_64-pc-qnx
ssh "$QNX_SSH_TARGET" 'mkdir -p /data/tmp/qtop-demo'
scp target/x86_64-pc-qnx/release/qtop "$QNX_SSH_TARGET:/data/tmp/qtop"
scp target/x86_64-pc-qnx/release/qnx-demo-busy "$QNX_SSH_TARGET:/data/tmp/qtop-demo/qnx-demo-busy"
ssh "$QNX_SSH_TARGET" /data/tmp/qtop
```

The helper is placed in `qtop-demo` so the optional boot hook that watches `/data/tmp/qnx-demo-busy` does not restart it after a reboot.

For a single terminal-frame snapshot instead of the refreshing display:

```sh
ssh "$QNX_SSH_TARGET" /data/tmp/qtop --once
```

The display contains these panes at once:

- OS name/version, host name, and uptime;
- global CPU use and RAM use;
- one bar per CPU core;
- processes sorted by CPU use;
- disk use by mount point;
- network receive/transmit rates and totals;
- QNX threads sorted by priority, including FIFO/RR/OTHER policy and states such as RECEIVE, REPLY, RUNNING, READY, and NANOSLEEP.

## 10. Make the scheduler demo visible

Start the SCHED_FIFO busy-loop helper built by the project. It stops automatically after ten minutes by default; pass a different number of seconds when a shorter or longer bounded run is needed:

```sh
ssh "$QNX_SSH_TARGET" '/data/tmp/qtop-demo/qnx-demo-busy >/dev/null 2>&1 </dev/null & echo $! > /data/tmp/qtop-demo/qnx-demo-busy.pid'
```

Then watch:

1. one per-core CPU bar rises toward 100%;
2. the process table shows the busy process near the top;
3. the QNX thread pane shows the thread priority, FIFO policy, and RUNNING/READY state;
4. kernel and service threads remain visible with RECEIVE/REPLY/NANOSLEEP states.

Stop the demo process after recording:

```sh
ssh "$QNX_SSH_TARGET" 'if test -f /data/tmp/qtop-demo/qnx-demo-busy.pid; then pid=$(cat /data/tmp/qtop-demo/qnx-demo-busy.pid); if pidin -p "$pid" arg 2>/dev/null | grep -q qnx-demo-busy; then kill "$pid"; fi; rm -f /data/tmp/qtop-demo/qnx-demo-busy.pid; fi'
```

This stops the process ID recorded for the codelab instance after verifying that it still belongs to the helper. If no process is running, the helper has already reached its runtime limit and exited.


## 11. Truth-check the values

Run `./scripts/record-evidence.sh` or compare manually:

| `sysinfo` value | QNX reference | Expected agreement |
|---|---|---|
| total/free RAM | `pidin info` | total within ±1 MiB, free within ±2% |
| CPU count and per-core use | `pidin info`, `hogs -% 1` | exact count, use within ±5 percentage points |
| process count/name/parent | `ls /proc`, `pidin -p PID arg` | exact |
| disk total/free | `df -h` | within one filesystem block |
| interface counters | `ifconfig`, `netstat -i` | increase by at least generated traffic |
| OS version/host/uptime | `uname -a`, `pidin info` | exact except uptime within ±2 s |

Useful commands:

```sh
ssh "$QNX_SSH_TARGET" 'pidin info'
ssh "$QNX_SSH_TARGET" 'hogs -% 1'
ssh "$QNX_SSH_TARGET" 'df -h'
ssh "$QNX_SSH_TARGET" 'ifconfig'
ssh "$QNX_SSH_TARGET" 'uname -a'
```

## 12. Troubleshooting

### `qcc` is not found

Load the SDP environment:

```sh
source ~/qnx800/qnxsdp-env.sh
```

### rustc cannot find the QNX target standard library

Use the pinned nightly and `rust-src`; do not install a prebuilt standard library for these targets:

```sh
rustup toolchain install nightly-2026-11-09 --component rust-src
```

The repository's `.cargo/config.toml` supplies `-Zbuild-std`.

### `DCMD_PROC_TIDSTATUS` returns `EINVAL` or `ENOTTY`

This almost always means the encoded `procfs_status` size or the procfs subcommand value does not match QNX 8.0. Re-run the C probe and update the probe-backed constants in `ffi.rs`. Do not hide the error by retrying random sizes.

### CPU usage stays at zero

CPU usage is differential. Call `refresh_cpu_usage()` twice with at least `sysinfo::MINIMUM_CPU_UPDATE_INTERVAL` between calls. Also confirm that `/proc/1/ctl` can be opened and that idle thread `sutime` increases:

```sh
ssh "$QNX_SSH_TARGET" 'pidin -p 1'
```

### Memory total looks wrong

Compare the address-space hierarchy with:

```sh
ssh "$QNX_SSH_TARGET" 'pidin syspage=asinfo'
```

The backend sums syspage `asinfo` entries whose leaf name is `ram`; it must not sum child `sysram` entries a second time.

## 13. Why the implementation uses these interfaces

QNX exposes process and thread introspection through `/proc/<pid>/ctl` and `devctl()`. The structures are binary interfaces, so the port validates them with a C probe instead of guessing. System memory and CPU inventory come from the kernel system page (`_syspage_ptr`), the same underlying source used by QNX's own utilities. Per-CPU usage is derived from procnto's per-CPU idle threads: busy time is the inverse of idle-thread runtime over a sampling interval.

This design adds no runtime dependency beyond the QNX C library and keeps `sysinfo` read-only: it samples system state without stopping, signaling, or modifying processes.
