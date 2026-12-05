# Architecture

This repository carries a QNX 8.0 backend for the Rust `sysinfo` crate as a patch series against upstream `sysinfo`, plus the probe, QEMU support files, demo, evidence, and documentation needed by the QNX Global Hackathon submission.

## Backend shape

The upstream backend lives in `src/unix/qnx/` and follows the same module layout as the other Unix backends:

```text
src/unix/qnx/
├── ffi.rs       # QNX-only devctl commands, procfs structs, probe constants
├── utils.rs     # small shared helpers
├── system.rs    # system identity, memory, uptime, process map ownership
├── cpu.rs       # CPU count, frequency, and usage
├── process.rs   # process discovery and refresh logic
├── disk.rs      # mounts and statvfs data
├── network.rs   # interface counters and addresses
└── component.rs # empty sensor list
```

`ffi.rs` is the only module that knows the C structure layouts. It is generated from probe results and is intentionally small. The rest of the backend uses safe Rust control flow around narrow `unsafe` syscall boundaries.

## Process backend

`process.rs` owns all process-specific `/proc` behavior. `SystemInner` owns only the process map and delegates enumeration through this interface:

```rust
pub(crate) fn refresh_processes(
    process_list: &mut HashMap<Pid, Process>,
    processes_to_update: ProcessesToUpdate<'_>,
    refresh_kind: ProcessRefreshKind,
) -> usize
```

The integration contract is:

1. `SystemInner` stores the map in a field named `process_list`.
2. `SystemInner::refresh_processes_specifics` delegates directly to the helper above.
3. `process.rs` does not mutate CPU, memory, disk, network, or FFI state.
4. Lane-specific modules do not edit `ffi.rs`; layout corrections go through the platform lane.

### Refresh pipeline

Each refresh performs these steps:

1. Enumerate numeric entries in `/proc`, or use the caller-provided PID list.
2. Open `/proc/<pid>/ctl` read-only.
3. Call `devctl(fd, DCMD_PROC_INFO)` and validate that the returned PID matches the directory.
4. Use `start_time` as the process-identity guard. If a PID is reused, the changed start time causes replacement rather than updating stale state.
5. Read `/proc/<pid>/exefile` and `/proc/<pid>/cmdline` when requested by `ProcessRefreshKind`.
6. Parse `/proc/<pid>/vmstat` when memory refresh is requested.
7. Enumerate threads with `DCMD_PROC_TIDSTATUS` for status and task IDs.
8. Compute CPU usage from the delta of `utime + stime` divided by the delta of monotonic wall time.

The implementation is read-only except for the public `kill` API, which uses the normal POSIX `kill` function after translating a `sysinfo::Signal`.

## Data mapping

| sysinfo value | QNX source | Notes |
|---|---|---|
| PID list | numeric entries in `/proc` | non-numeric entries such as `boot`, `mount`, and `vm` are ignored |
| parent, UID, GID, thread count, times | `DCMD_PROC_INFO` | real and effective IDs come from `uid/gid` and `euid/egid` |
| executable | `/proc/<pid>/exefile` | NUL-trimmed path bytes, with symlink-target tolerance |
| command line | `/proc/<pid>/cmdline` | NUL-separated arguments, including empty interior arguments |
| name | executable basename, falling back to basename of argv zero | QNX has no separate bounded process-name field |
| resident memory | `as_stats.rss` in `/proc/<pid>/vmstat` | page count converted with `_SC_PAGESIZE` |
| virtual memory | `as_stats.map_size` in `/proc/<pid>/vmstat` | page count converted with `_SC_PAGESIZE` |
| status | first returned thread state | QNX state values are mapped into `ProcessStatus` |
| tasks | process-local thread IDs | QNX thread IDs are not global process IDs |
| CPU usage | `utime + stime` deltas | nanoseconds divided by monotonic wall-clock nanoseconds |
| start time | `ProcfsInfo.start_time` | nanoseconds since the Unix epoch, exposed as seconds |
| run time | current epoch seconds minus start time | saturates at zero |

## Thread model

QNX thread IDs start at 1 and are unique only within their process. This is different from Linux task IDs, which can be represented as system-wide process entries.

The backend therefore uses this rule:

- `Process::tasks()` on QNX contains process-local thread IDs.
- These IDs must not be looked up with `System::process()`.
- Detailed thread inspection for the demo is a qtop concern, not public sysinfo API.

Thread enumeration uses the QNX next-live-thread behavior:

1. Request thread 1 with `DCMD_PROC_TIDSTATUS`.
2. If that thread no longer exists, QNX returns the next higher live thread in the same call.
3. Continue from `returned_tid + 1`.
4. Stop on `ESRCH` or when the process thread count from `ProcfsInfo` has been reached.

Fixed status offsets are documented in `ffi.rs`; probe-generated offsets are required only for fields after the `siginfo` unions.

## Error and permission behavior

QNX sanitizes `/proc` data when the caller lacks the required abilities. The backend treats this as missing data rather than as a fatal refresh error:

- inaccessible `cmdline`, `exefile`, or `vmstat` leaves the corresponding fields empty or zero;
- a failed `DCMD_PROC_INFO` skips that process for the current refresh;
- a failed thread-status read ends thread enumeration for that process;
- PID reuse is handled by comparing process start times.

This behavior matches sysinfo's cross-platform model: refresh APIs return a count and keep partial data rather than failing the whole system snapshot because one process exited or denied access.

## Patch-series ownership

The process patch is intentionally limited to process-backend concerns:

- `src/unix/qnx/process.rs`;
- QNX-specific process tests;
- the `Process::tasks()` public API cfg and documentation needed to expose process-local QNX thread IDs.

Target selection, `ffi.rs`, probe constants, and the errno wiring belong to the platform patch. System memory and CPU code belong to the system/CPU patch. Disk and network support belong to their own patch.

## Validation strategy

Validation has three layers:

1. Host-independent type checking for `x86_64-pc-qnx` and `aarch64-unknown-qnx` using the pinned nightly and `-Zbuild-std`.
2. Probe-backed layout and live devctl tests on QNX 8.0 before backend code is considered runnable.
3. On-target process tests comparing sysinfo results with `/proc` and validating signal delivery with a child process.

QEMU evidence must record the exact command, target architecture, test count, and comparison with numeric `/proc` entries.
