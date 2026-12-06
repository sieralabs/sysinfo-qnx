#!/usr/bin/env bash
# Capture side-by-side truth checks from QNX system tools and sysinfo/qtop.
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck disable=SC1090
. "$ROOT/qnx/env.sh"
mkdir -p "$ROOT/evidence"
TARGET="$QNX_USER@$QNX_TARGET_IP"
SSH=(ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$QNX_SSH_KNOWN_HOSTS" -o LogLevel=ERROR)
if [ -f "$QNX_SSH_KEY" ]; then
    SSH+=(-i "$QNX_SSH_KEY" -o IdentitiesOnly=yes)
fi
SSH+=("$TARGET")
OUT="$ROOT/evidence/truth-checks.txt"
{
    echo '# uname -a'
    "${SSH[@]}" uname -a
    echo
    echo '# pidin info'
    "${SSH[@]}" pidin info
    echo
    echo '# hogs -s 1 -i 5'
    "${SSH[@]}" 'hogs -s 1 -i 5' || true
    echo
    echo '# df -h'
    "${SSH[@]}" df -h
    echo
    echo '# ifconfig'
    "${SSH[@]}" ifconfig || true
    echo
    echo '# qtop --once'
    printf -v QTOP_REMOTE '%q' "$QNX_REMOTE_DIR/qtop"
    "${SSH[@]}" "$QTOP_REMOTE --once"
} | tee "$OUT"
