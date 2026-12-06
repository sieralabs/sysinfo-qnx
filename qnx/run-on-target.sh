#!/usr/bin/env bash
# cargo runner: scp the binary to a private per-run directory on the QEMU
# target, ssh run it, propagate the exit code, and clean up the directory.
# Usage (from .cargo/config.toml runner): run-on-target.sh <binary> [args...]
set -euo pipefail
BIN="$1"
shift
TOKEN=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
OWNER=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
REMOTE_DIR="/data/tmp/sysinfo-runner-$TOKEN"
REMOTE="$REMOTE_DIR/program"
OWNER_FILE="$REMOTE_DIR/owner"

cleanup() {
    if ! ssh -q "${QNX_SSH_TARGET}" "test ! -d $REMOTE_DIR || { test x\$(cat $OWNER_FILE 2>/dev/null) = x$OWNER && rm -rf $REMOTE_DIR; }" >/dev/null 2>&1; then
        echo "warning: remote staging directory $REMOTE_DIR was not verifiably removed; inspect it manually" >&2
    fi
}

if ! ssh -q "${QNX_SSH_TARGET}" "mkdir -m 700 '$REMOTE_DIR' && printf %s '$OWNER' > '$OWNER_FILE'"; then
    if ssh -q "${QNX_SSH_TARGET}" "test x\$(cat $OWNER_FILE 2>/dev/null) = x$OWNER" >/dev/null 2>&1; then
        echo "warning: staging creation reply was lost, but ownership was verified" >&2
    else
        echo "error: ownership of remote staging directory $REMOTE_DIR was not confirmed; not removing it automatically" >&2
        exit 1
    fi
fi
trap cleanup EXIT
scp -q "$BIN" "${QNX_SSH_TARGET}:$REMOTE"
if [ "$#" -gt 0 ]; then
    printf -v ARGS ' %q' "$@"
else
    ARGS=
fi
set +e
ssh -q "${QNX_SSH_TARGET}" "chmod 700 '$REMOTE' && { trap 'test x\$(cat $OWNER_FILE 2>/dev/null) = x$OWNER && rm -rf $REMOTE_DIR' EXIT; '$REMOTE'$ARGS; }"
RC=$?
set -e
exit "$RC"
