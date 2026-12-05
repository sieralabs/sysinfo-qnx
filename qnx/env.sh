#!/bin/sh
# Source the QNX SDP 8.0 environment, then export the VM directory and SSH target.
# Fill in QNX_VM_DIR and SSH target on Day 1 (see docs/BUILD-PLAN.md).
. ~/qnx800/qnxsdp-env.sh
export QNX_VM_DIR="${QNX_VM_DIR:-$HOME/qnx-vm}"
export QNX_SSH_TARGET="${QNX_SSH_TARGET:-root@127.0.0.1}"
