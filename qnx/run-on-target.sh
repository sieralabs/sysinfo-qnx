#!/usr/bin/env bash
# cargo runner: scp the binary to /data/tmp on the QEMU target, ssh run it, propagate the exit code.
# Usage (from .cargo/config.toml runner): run-on-target.sh <binary> [args...]
set -euo pipefail
BIN="$1"
shift
NAME=$(basename "$BIN")
REMOTE="/data/tmp/$NAME"
scp -q "$BIN" "${QNX_SSH_TARGET}:$REMOTE"
if [ "$#" -gt 0 ]; then
    printf -v ARGS ' %q' "$@"
else
    ARGS=
fi
ssh -q "${QNX_SSH_TARGET}" "'$REMOTE'$ARGS"
