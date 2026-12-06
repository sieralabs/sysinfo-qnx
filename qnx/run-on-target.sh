#!/usr/bin/env bash
# cargo runner: scp the binary to a private per-run directory on the QEMU
# target, ssh run it, propagate the exit code, and clean up the directory.
# Usage (from .cargo/config.toml runner): run-on-target.sh <binary> [args...]
set -euo pipefail
BIN="$1"
shift
NAME=$(basename "$BIN")
TOKEN=$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')
REMOTE_DIR="/data/tmp/sysinfo-runner-$TOKEN"
REMOTE="$REMOTE_DIR/$NAME"

cleanup() {
    if ! ssh -q "${QNX_SSH_TARGET}" "rm -rf '$REMOTE_DIR'" >/dev/null 2>&1; then
        echo "warning: failed to remove remote staging directory $REMOTE_DIR" >&2
    fi
}

ssh -q "${QNX_SSH_TARGET}" "mkdir -m 700 '$REMOTE_DIR'"
trap cleanup EXIT
scp -q "$BIN" "${QNX_SSH_TARGET}:$REMOTE"
if [ "$#" -gt 0 ]; then
    printf -v ARGS ' %q' "$@"
else
    ARGS=
fi
set +e
ssh -q "${QNX_SSH_TARGET}" "chmod 700 '$REMOTE' && '$REMOTE'$ARGS"
RC=$?
set -e
exit "$RC"
