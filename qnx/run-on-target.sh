#!/usr/bin/env bash
# Cargo runner: copy a binary to the QEMU target, run it, stream output, and
# propagate the target exit status.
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
SSH_OPTS=(-q -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$QNX_SSH_KNOWN_HOSTS" -o LogLevel=ERROR -o ConnectTimeout=5)
if [ -f "$QNX_SSH_KEY" ]; then
    SSH_OPTS+=(-i "$QNX_SSH_KEY" -o IdentitiesOnly=yes)
fi
TARGET="$QNX_USER@$QNX_TARGET_IP"
REMOTE="$QNX_REMOTE_DIR/$NAME"

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT
if command -v ntox86_64-strip >/dev/null 2>&1; then
    ntox86_64-strip -o "$TMPDIR/$NAME" "$BIN" 2>/dev/null || cp "$BIN" "$TMPDIR/$NAME"
else
    cp "$BIN" "$TMPDIR/$NAME"
fi

ssh "${SSH_OPTS[@]}" "$TARGET" "mkdir -p '$QNX_REMOTE_DIR'"
scp "${SSH_OPTS[@]}" "$TMPDIR/$NAME" "$TARGET:$REMOTE"
ssh "${SSH_OPTS[@]}" "$TARGET" "chmod +x '$REMOTE'"
if [ "$#" -gt 0 ]; then
    printf -v ARGS ' %q' "$@"
else
    ARGS=
fi
ssh "${SSH_OPTS[@]}" "$TARGET" "'$REMOTE'$ARGS"
