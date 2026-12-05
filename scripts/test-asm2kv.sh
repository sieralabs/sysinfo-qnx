#!/usr/bin/env bash
# Host-only smoke test for scripts/asm2kv.py using representative GCC assembly.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/sample.s" <<'ASM'
	.globl	v_PROCFS_STATUS_SIZE
	.align	3
	.type	v_PROCFS_STATUS_SIZE, %object
	.size	v_PROCFS_STATUS_SIZE, 8
v_PROCFS_STATUS_SIZE:
	.xword	272
	.globl	v_OFF_STATUS_SUTIME
	.align	3
v_OFF_STATUS_SUTIME:
	.xword	168
	.globl	v_OFF_ASINFO_START
	.align	3
v_OFF_ASINFO_START:
	.zero	8
ASM
python3 "$ROOT/scripts/asm2kv.py" "$TMP/sample.s" "$TMP/out.txt"
grep -qx 'PROCFS_STATUS_SIZE=272' "$TMP/out.txt"
grep -qx 'OFF_STATUS_SUTIME=168' "$TMP/out.txt"
grep -qx 'OFF_ASINFO_START=0' "$TMP/out.txt"
echo 'asm2kv smoke test passed'
