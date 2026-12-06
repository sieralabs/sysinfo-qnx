![sysinfo for QNX 8.0](docs/banner.png)

<div align="center">

<h1>sysinfo for QNX 8.0</h1>

<p><strong>A QNX 8.0 backend for the Rust <code>sysinfo</code> crate — Processes, Memory, CPU, Disks, Networks — sent upstream.</strong></p>

<p>
  <a href="https://github.com/GuillaumeGomez/sysinfo/pull/1841"><img src="https://img.shields.io/badge/Upstream_PR-%231841-2ea043?style=for-the-badge&logo=github&logoColor=white" alt="Upstream PR #1841" /></a>
  <a href="https://github.com/sieralabs/sysinfo-qnx"><img src="https://img.shields.io/badge/Hackathon-QNX_Global_2026-0ea5e9?style=for-the-badge&logo=blackberry&logoColor=white" alt="QNX Global Hackathon 2026" /></a>
</p>

<p>
  <a href="https://www.rust-lang.org/"><img src="https://img.shields.io/badge/Rust-nightly--2026--11--09-dea584?style=flat-square&logo=rust&logoColor=white" alt="Rust nightly-2026-11-09" /></a>
  <a href="https://github.com/GuillaumeGomez/sysinfo"><img src="https://img.shields.io/badge/sysinfo-0.40.5-3178C6?style=flat-square" alt="sysinfo 0.40.5" /></a>
  <a href="https://blackberry.qnx.com/"><img src="https://img.shields.io/badge/QNX-8.0-0ea5e9?style=flat-square" alt="QNX 8.0" /></a>
  <a href="https://doc.rust-lang.org/nightly/rustc/platform-support.html"><img src="https://img.shields.io/badge/Targets-x86_64--pc--qnx_%7C_aarch64--unknown--qnx-8b5cf6?style=flat-square" alt="Targets x86_64-pc-qnx and aarch64-unknown-qnx" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2ea043?style=flat-square" alt="License: MIT" /></a>
</p>

<p>
  <a href="#why">Why</a> ·
  <a href="#what">What</a> ·
  <a href="#build--test">Build &amp; Test</a> ·
  <a href="#qtop-demo">qtop Demo</a> ·
  <a href="#hackathon">Hackathon</a> ·
  <a href="#links">Links</a>
</p>

</div>

---

`sysinfo` has 265.7 million downloads and 2,386 crates depend on it. Its supported-OS list is Android, FreeBSD, NetBSD, iOS, Linux, macOS, Raspberry Pi and Windows. **QNX is missing.** On QNX today, every Rust program that asks "how much CPU, memory, disk, network, which processes?" gets nothing back. This port fixes that once, upstream, in idiomatic Rust.

| Port Spec              | Value                                                                                                              |
| :--------------------- | :----------------------------------------------------------------------------------------------------------------- |
| **Upstream base**      | `GuillaumeGomez/sysinfo` @ `2dc5b474` (2026-12-05) · crate `0.40.5` · MIT                                          |
| **Upstream PR**        | [#1841 — Add QNX 8.0 support](https://github.com/GuillaumeGomez/sysinfo/pull/1841) (from `0xcuy/sysinfo`, `qnx-support`) |
| **Toolchain**          | `nightly-2026-11-09` + `rust-src` + `-Zbuild-std` · linker `qcc` · `libc 0.2.191`                                  |
| **Targets**            | `x86_64-pc-qnx` · `aarch64-unknown-qnx`                                                                            |
| **QNX interfaces**     | `/proc` + `devctl()` · system page · `procnto` per-CPU idle threads · `statvfs` · `getifaddrs`                    |
| **Demo**               | `qtop` — a mini top/telemetry CLI on sysinfo, running on QNX 8.0 in QEMU                                           |

> [!NOTE]
> The QNX target OS value in Rust is `nto` (Neutrino), not `qnx` — every `cfg` in this port uses `target_os = "nto"`. Using `"qnx"` trips `-D warnings` (`unexpected_cfgs`) on every other target and the backend would never be selected.

---

## Why

- **A real gap, not a demo feature.** `sysinfo` is the standard Rust crate for system information. QNX runs cars, medical devices, robots and industrial controllers — all of which need exactly what `sysinfo` provides. Until this port, none of them could use it.
- **One port, every QNX Rust program benefits.** Landing it upstream means the next QNX Rust developer gets processes, memory, CPU, disks and networks for free, instead of re-implementing FFI bindings by hand.
- **Idiomatic Rust, verified against C.** The backend re-implements the `DCMD_PROC_*` interfaces as Rust `const fn` over `#[repr(C)]` structs, verified against a C probe — no `unsafe` shortcuts, no vendored C.

---

## What

- **`src/unix/qnx/` backend for sysinfo** — Processes, Memory, CPU, OS / Hostname / Uptime, Disks via `statvfs`, Networks via `getifaddrs`.
- **QNX interfaces** — `/proc` with `devctl()`, the system page, and the per-CPU idle threads of `procnto`.
- **Patch series** — `patches/0001` through `patches/0005`, applied on top of the pinned upstream SHA. Regenerate them with `scripts/refresh-patches.sh`.
- **Demo CLI `qtop`** — a mini top/telemetry CLI using sysinfo, running on QNX 8.0 in QEMU. Refreshes every 1s, 80 columns, `--once` for a single snapshot.
- **Docs** — [`docs/BUILD-PLAN.md`](docs/BUILD-PLAN.md) (the complete agent-ready build plan), [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md), [`docs/CODELAB.md`](docs/CODELAB.md), [`docs/QNX-NOTES.md`](docs/QNX-NOTES.md).

---

## Build & Test

```bash
# 1. Fetch upstream sysinfo at the pinned SHA and apply the patch series
./scripts/fetch-upstream.sh
#    → clones GuillaumeGomez/sysinfo @ 2dc5b474 into build/sysinfo
#    → applies patches/*.patch as commits (build/ is disposable, git-ignored)

# 2. Check the QNX targets (needs nightly-2026-11-09 + rust-src, see rust-toolchain.toml)
cargo check --target x86_64-pc-qnx --all-features
cargo check --target aarch64-unknown-qnx --all-features

# 3. Check every other target the way upstream CI does (catches unexpected_cfgs)
RUSTFLAGS="-D warnings" cargo check --all-features
```

The host check (`scripts/fetch-upstream.sh` + QNX `cargo check`) also runs in CI as `host-check` on every PR.

---

## qtop Demo

`qtop` is a QNX system monitor demo built on sysinfo. It runs on QNX 8.0 in QEMU.

```bash
# Build qtop (after ./scripts/fetch-upstream.sh)
cargo build --release --target x86_64-pc-qnx -p qtop

# On the QNX target
qtop            # live view, refreshes every 1s
qtop --once     # single snapshot
qtop --help     # usage
```

It shows processes, CPU, memory, disks and networks — the same `System`, `Disks` and `Networks` API every `sysinfo` user already knows.

---

## Hackathon

**QNX Global Hackathon (BlackBerry)** — category **Open-Source Contribution & Ports**.

|                    |                                                        |
| :----------------- | :----------------------------------------------------- |
| **Submission**     | This repo (`sieralabs/sysinfo-qnx`) + demo video       |
| **Deadline**       | 15 Dec 2026, 2:00 PM EST (**16 Dec 2026, 02:00 WIB**) |
| **Submit target**  | 14 Dec 2026                                            |
| **Prizes**         | $50,000 pool (Grand $10,000 · per-category $4,000)     |

---

## Links

| Surface          | URL                                                                                       | Purpose                                                     |
| :--------------- | :---------------------------------------------------------------------------------------- | :---------------------------------------------------------- |
| **Upstream PR**  | [GuillaumeGomez/sysinfo#1841](https://github.com/GuillaumeGomez/sysinfo/pull/1841)         | The QNX 8.0 support contribution, under upstream review     |
| **This repo**    | [sieralabs/sysinfo-qnx](https://github.com/sieralabs/sysinfo-qnx)                          | Hackathon submission: patches, `qtop`, docs, QNX build files |
| **Upstream**     | [GuillaumeGomez/sysinfo](https://github.com/GuillaumeGomez/sysinfo)                        | The `sysinfo` crate this port targets                       |
| **Build plan**   | [docs/BUILD-PLAN.md](docs/BUILD-PLAN.md)                                                   | Complete agent-ready build plan                             |
| **SIERA Labs**   | [sieralabs.com](https://sieralabs.com)                                                      | The lab behind this port                                    |

---

## License

MIT (same as upstream sysinfo). See [LICENSE](LICENSE).
