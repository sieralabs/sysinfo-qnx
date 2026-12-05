#!/bin/sh
# cargo runner: scp the binary to /data/tmp on the QEMU target, ssh run it, propagate the exit code.
# Usage (from .cargo/config.toml runner): run-on-target.sh <binary> [args...]
set -e
BIN="$1"; shift
scp -q "$BIN" "${QNX_SSH_TARGET}:/data/tmp/$(basename "$BIN")"
ssh -q "${QNX_SSH_TARGET}" "/data/tmp/$(basename "$BIN") $*"
