#!/usr/bin/env bash
# Cargo runner: copy a binary into a private per-run directory on the QEMU
# target, run it, stream output, propagate the exit status, and clean up.
set -euo pipefail

if [ "$#" -lt 1 ]; then
    echo "usage: run-on-target.sh BINARY [ARGS...]" >&2
    exit 2
fi

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck disable=SC1090
. "$SCRIPT_DIR/env.sh"

BIN="$1"
shift
NAME=$(basename "$BIN")
SSH_OPTS=(-q -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$QNX_SSH_KNOWN_HOSTS" -o LogLevel=ERROR -o ConnectTimeout=5)
if [ -f "$QNX_SSH_KEY" ]; then
    SSH_OPTS+=(-i "$QNX_SSH_KEY" -o IdentitiesOnly=yes)
fi
TARGET="${QNX_SSH_TARGET:-$QNX_USER@$QNX_TARGET_IP}"
TOKEN=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
OWNER=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
REMOTE_DIR="$QNX_REMOTE_DIR/sysinfo-runner-$TOKEN"
REMOTE="$REMOTE_DIR/program"
OWNER_FILE="$REMOTE_DIR/owner"

cleanup() {
    if ! ssh "${SSH_OPTS[@]}" "$TARGET" "test ! -d $REMOTE_DIR || { test x\$(cat $OWNER_FILE 2>/dev/null) = x$OWNER && rm -rf $REMOTE_DIR; }" >/dev/null 2>&1; then
        echo "warning: remote staging directory $REMOTE_DIR was not verifiably removed; inspect it manually" >&2
    fi
}

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT
if command -v ntox86_64-strip >/dev/null 2>&1; then
    ntox86_64-strip -o "$TMPDIR/$NAME" "$BIN" 2>/dev/null || cp "$BIN" "$TMPDIR/$NAME"
else
    cp "$BIN" "$TMPDIR/$NAME"
fi

if ! ssh "${SSH_OPTS[@]}" "$TARGET" "mkdir -p '$QNX_REMOTE_DIR' && mkdir -m 700 '$REMOTE_DIR' && printf %s '$OWNER' > '$OWNER_FILE'"; then
    if ssh "${SSH_OPTS[@]}" "$TARGET" "test x\$(cat $OWNER_FILE 2>/dev/null) = x$OWNER" >/dev/null 2>&1; then
        echo "warning: staging creation reply was lost, but ownership was verified" >&2
    else
        echo "error: ownership of remote staging directory $REMOTE_DIR was not confirmed; not removing it automatically" >&2
        exit 1
    fi
fi
trap 'rm -rf "$TMPDIR"; cleanup' EXIT
scp "${SSH_OPTS[@]}" "$TMPDIR/$NAME" "$TARGET:$REMOTE"
if [ "$#" -gt 0 ]; then
    printf -v ARGS ' %q' "$@"
else
    ARGS=
fi
set +e
ssh "${SSH_OPTS[@]}" "$TARGET" "chmod 700 '$REMOTE' && { trap 'test x\$(cat $OWNER_FILE 2>/dev/null) = x$OWNER && rm -rf $REMOTE_DIR' EXIT; '$REMOTE'$ARGS; }"
RC=$?
set -e
exit "$RC"
