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
OWNER_FILE="$QNX_REMOTE_DIR/.sysinfo-runner-$TOKEN.owner"

remote_dquote() {
    local escaped
    escaped=$(printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\$/\\$/g' -e 's/`/\\`/g')
    printf '"%s"' "$escaped"
}

remote_squote() {
    printf "'"
    printf '%s' "$1" | sed "s/'/'\\\\''/g"
    printf "'"
}

QNX_REMOTE_DIR_Q=$(remote_dquote "$QNX_REMOTE_DIR")
REMOTE_DIR_Q=$(remote_dquote "$REMOTE_DIR")
REMOTE_Q=$(remote_dquote "$REMOTE")
OWNER_FILE_Q=$(remote_dquote "$OWNER_FILE")
CLEANUP_BODY="if test -f $OWNER_FILE_Q; then if test x\$(cat $OWNER_FILE_Q 2>/dev/null) = x$OWNER; then rm -rf $REMOTE_DIR_Q; if test ! -d $REMOTE_DIR_Q; then rm -f $OWNER_FILE_Q; fi; fi; fi; test ! -d $REMOTE_DIR_Q && test ! -e $OWNER_FILE_Q"
TRAP_BODY_Q=$(remote_squote "$CLEANUP_BODY")

cleanup() {
    if ! ssh "${SSH_OPTS[@]}" "$TARGET" "$CLEANUP_BODY" >/dev/null 2>&1; then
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

SCP_OPTS=()
mkdir "$TMPDIR/scp-probe.d"
printf probe > "$TMPDIR/scp-probe.d/input"
if scp -O "$TMPDIR/scp-probe.d/input" "$TMPDIR/scp-probe.d/output" >/dev/null 2>&1; then
    SCP_OPTS=(-O)
fi
rm -rf "$TMPDIR/scp-probe.d"

if ! ssh "${SSH_OPTS[@]}" "$TARGET" "mkdir -p $QNX_REMOTE_DIR_Q && mkdir -m 700 $REMOTE_DIR_Q && printf %s '$OWNER' > $OWNER_FILE_Q"; then
    if ssh "${SSH_OPTS[@]}" "$TARGET" "test x\$(cat $OWNER_FILE_Q 2>/dev/null) = x$OWNER" >/dev/null 2>&1; then
        echo "warning: staging creation reply was lost, but ownership was verified" >&2
    else
        echo "error: ownership of remote staging directory $REMOTE_DIR was not confirmed; not removing it automatically" >&2
        exit 1
    fi
fi
trap 'rm -rf "$TMPDIR"; cleanup' EXIT
# Keep scp in shell-compatible mode when supported: SFTP mode treats remote shell quotes literally.
scp "${SCP_OPTS[@]}" "${SSH_OPTS[@]}" "$TMPDIR/$NAME" "$TARGET:$REMOTE_Q"
if [ "$#" -gt 0 ]; then
    printf -v ARGS ' %q' "$@"
else
    ARGS=
fi
set +e
ssh "${SSH_OPTS[@]}" "$TARGET" "chmod 700 $REMOTE_Q && { trap $TRAP_BODY_Q EXIT; $REMOTE_Q$ARGS; }"
RC=$?
set -e
exit "$RC"
