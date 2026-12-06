#!/usr/bin/env bash
# Run the sysinfo test binaries on the QNX 8.0 QEMU target through the cargo
# runner. Requires QNX SDP, a running VM, and the runner configuration.
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DEST="$ROOT/build/sysinfo"
mkdir -p "$ROOT/evidence"
cd "$DEST"
LOG="$ROOT/evidence/test-x86_64.log"
set +e
cargo +nightly-2026-11-09 test --target x86_64-pc-qnx -Zbuild-std=std,panic_abort 2>&1 | tee "$LOG"
rc=${PIPESTATUS[0]}
set -e
echo "target test exit code: $rc" | tee -a "$LOG"
exit "$rc"
