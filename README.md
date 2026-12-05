# sysinfo for QNX 8.0

A QNX 8.0 backend for the Rust [`sysinfo`](https://github.com/GuillaumeGomez/sysinfo) crate — Processes, Memory, CPU, Disks, Networks — sent upstream as a pull request.

## Why

`sysinfo` has 265.7 million downloads and 2,386 crates depend on it. Its supported-OS list is Android, FreeBSD, NetBSD, iOS, Linux, macOS, Raspberry Pi and Windows. **QNX is missing.** On QNX today, every Rust program that asks "how much CPU, memory, disk, network, which processes?" gets nothing back. This port fixes that once, upstream, in idiomatic Rust.

## What

- A `src/unix/qnx/` backend for sysinfo (Processes, Memory, CPU, OS/Hostname/Uptime, Disks via `statvfs`, Networks via `getifaddrs`).
- QNX interfaces: `/proc` with `devctl()`, the system page, and the per-CPU idle threads of `procnto`.
- Toolchain: `nightly-2026-11-09` + `rust-src` + `-Zbuild-std`, targets `x86_64-pc-qnx` / `aarch64-unknown-qnx`, linker `qcc`, libc `0.2.191`.
- Demo CLI `qtop`: a mini top/telemetry CLI using sysinfo, running on QNX 8.0 in QEMU.

## Build plan

The complete agent-ready build plan is in [`docs/BUILD-PLAN.md`](docs/BUILD-PLAN.md): the three technical traps (verified), the full repo structure, the module table, the complete FFI layer spec, the day-by-day plan, the acceptance criteria, the upstream PR plan, and the agent split.

## Hackathon

QNX Global Hackathon (BlackBerry), category **Open-Source Contribution & Ports**. Deadline: 15 Dec 2026, 2:00 PM EST (16 Dec 2026, 02:00 WIB). We submit on 14 Dec.

## License

MIT (same as upstream sysinfo).
