# QNX 8.0 implementation notes

These notes record the QNX-specific facts used by the process backend. They are written for maintainers who need to understand why the implementation does not look like the Linux or FreeBSD backends.

## `/proc` is a debugging interface

QNX documents `/proc` as an interface intended for gathering information or controlling processes while debugging. It is not a complete filesystem interface. This backend uses it read-only for sampling process information and keeps each read small and bounded.

Relevant permission behavior:

- callers with limited access can usually still read `exefile`, the first `cmdline` argument, `DCMD_PROC_INFO`, and `DCMD_PROC_TIDSTATUS` in sanitized form;
- full command lines and memory details can require matching credentials or QNX process-manager abilities;
- `/proc/<pid>/ctl` must be opened, not the `/proc/<pid>` directory.

## `devctl` commands are encoded macros

`DCMD_PROC_INFO` and `DCMD_PROC_TIDSTATUS` are not numeric constants with fixed values independent of structure size. They are encoded with the QNX `__DIOF` and `__DIOTF` macros:

```text
command = (sizeof(data) << 16) + (_DCMD_PROC << 8) + subcommand + direction
```

The backend therefore derives the command values from the Rust structure sizes. If a structure layout is wrong, the encoded command is wrong as well and the target returns an error instead of silently interpreting memory with the wrong layout.

The exact subcommand base, structure sizes, and offsets after the `siginfo` unions must come from the probe results for each architecture.

## `ProcfsInfo` time fields

`DCMD_PROC_INFO` fills a `debug_process_t`/`procfs_info` structure. Its time fields are nanoseconds:

- `start_time`: nanoseconds since January 1, 1970;
- `utime`: user CPU nanoseconds;
- `stime`: system CPU nanoseconds;
- `cutime` and `cstime`: terminated-child CPU nanoseconds.

`sysinfo` exposes start and run times in seconds. The backend divides `start_time` by one billion and stores accumulated CPU time in CPU-milliseconds.

`start_time` is also the PID-reuse guard. A repeated PID with a different start time is a different process.

## Thread enumeration

QNX thread IDs are unique only within their process. They are not system-wide task IDs.

`DCMD_PROC_TIDSTATUS` has important enumeration behavior: if the requested thread no longer exists, QNX returns information for the next higher live thread ID. If there is no higher live thread, it returns `ESRCH`.

Correct enumeration is therefore:

```text
next = 1
loop:
    status.tid = next
    devctl(fd, DCMD_PROC_TIDSTATUS, &status)
    stop on error
    use status.tid, not the originally requested value
    next = status.tid + 1
```

The process thread count from `ProcfsInfo.num_threads` is a snapshot and is used only as a bounded loop limit. It can race with thread creation and exit.

## Thread states

Relevant `<sys/states.h>` values are:

| Value | State | sysinfo mapping |
|---:|---|---|
| 0 | `DEAD` | `Zombie` |
| 1 | `RUNNING` | `Run` |
| 2 | `READY` | `Run` |
| 3 | `STOPPED` | `Stop` |
| 4 | `SEND` | `Sleep` |
| 5 | `RECEIVE` | `Sleep` |
| 6 | `REPLY` | `Sleep` |
| 9 | `WAITPAGE` | `Sleep` |
| 11 | `SIGWAITINFO` | `Sleep` |
| 12 | `NANOSLEEP` | `Sleep` |
| 13 | `MUTEX` | `Sleep` |
| 14 | `CONDVAR` | `Sleep` |
| 15 | `JOIN` | `Sleep` |
| 17 | `SEM` | `Sleep` |
| other | other states | `Unknown(state)` |

QNX has no process-wide scheduling state separate from its threads. The process status exposed by sysinfo is derived from the first live thread returned by thread enumeration.

## `/proc/<pid>/vmstat` format

A process vmstat file contains lines like:

```text
as_stats.vm_region=29
as_stats.vm_map=22
as_stats.map_size=0x20f (2.058MB)
as_stats.map_phys=0x118 (1.093MB)
as_stats.map_shared=0x161 (1.378MB)
as_stats.map_private=0xae (696.000kB)
as_stats.rss=0x20f (2.058MB)
as_stats.anon_rsv=0xae (696.000kB)
as_stats.rlimit_data=0x15 (84.000kB)
```

The hexadecimal values for `map_size` and `rss` are page counts, not byte counts. The parenthesized text is a human-readable formatting of the same value. The parser must read the numeric token before whitespace and multiply by the system page size.

`rss` counts every mapped page, including duplicate mappings of the same physical page. It is the appropriate sysinfo resident-set value but should not be interpreted as unique physical memory ownership.

## `cmdline` and `exefile`

`/proc/<pid>/cmdline` is a sequence of NUL-terminated arguments. The parser removes only the final terminator entry; empty arguments inside the command line are preserved.

`/proc/<pid>/exefile` is a procfs text file containing the executable path, not a Linux-style symlink. The backend reads its bytes and trims a trailing NUL, using Unix `OsString` semantics so non-UTF-8 paths are not lost; it also tolerates platforms where the entry is implemented as a symlink.

The process name is derived from the executable basename when available, with the basename of argv zero as fallback. QNX does not provide a separate bounded process-name field in `ProcfsInfo`.

## CPU percentage

QNX reports cumulative CPU time in nanoseconds. The backend computes:

```text
cpu_usage = delta(utime + stime) / delta(CLOCK_MONOTONIC) * 100
```

This is a per-CPU-style percentage: one fully busy thread on one core approaches 100%, while a process using several cores can exceed 100%. The first refresh establishes the baseline and reports zero because no delta exists yet.

## Public `tasks()` caveat

On Linux, `Process::tasks()` contains system-wide task IDs that can also be looked up as processes. QNX cannot provide that representation because thread IDs are process-local.

On QNX, `tasks()` is still useful as a per-process thread ID set, but consumers must treat the IDs as relative to the containing process. Detailed priority, policy, and per-thread state display belongs in the qtop QNX pane, which can use `DCMD_PROC_TIDSTATUS` directly.

## Probe-dependent values

Do not hard-code final values for these items without target evidence:

- `__PROC_SUBCMD_PROCFS`;
- `sizeof(procfs_info)`;
- `sizeof(procfs_status)`;
- offsets of `start_time` and `sutime` in `procfs_status`;
- whether QNX 8.0 keeps `child` and `sibling` in `debug_process_t`;
- architecture-specific layout differences.

The x86_64 probe must run on QNX. The aarch64 values can be extracted from cross-compiled assembly when hardware is unavailable.

## References

- QNX 8.0 Programmer's Guide: controlling processes through `/proc`
- QNX 8.0 Programmer's Guide: `DCMD_PROC_TIDSTATUS` and thread information
- QNX 8.0 System Architecture: vmstat files and process memory counters
- QNX 8.0 System Analysis Toolkit guide: thread state numbers
- `docs/BUILD-PLAN.md`: traps, acceptance criteria, patch-series plan, and lane split
