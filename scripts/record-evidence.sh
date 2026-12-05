#!/usr/bin/env bash
# Capture side-by-side truth checks from QNX system tools and sysinfo/qtop.
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck disable=SC1090
. "$ROOT/qnx/env.sh"
mkdir -p "$ROOT/evidence"
TARGET="$QNX_USER@$QNX_TARGET_IP"
SSH=(ssh -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "$TARGET")
OUT="$ROOT/evidence/truth-checks.txt"
{
    echo '# uname -a'
    "${SSH[@]}" uname -a
    echo
    echo '# pidin info'
    "${SSH[@]}" pidin info
    echo
    echo '# hogs -% 1 (five samples)'
    "${SSH[@]}" 'hogs -% 1 5' || true
    echo
    echo '# df -h'
    "${SSH[@]}" df -h
    echo
    echo '# ifconfig'
    "${SSH[@]}" ifconfig || true
    echo
    echo '# qtop --once'
    "${SSH[@]}" /data/tmp/qtop --once || true
} | tee "$OUT"
