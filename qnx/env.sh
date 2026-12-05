#!/bin/sh
# Source the QNX SDP 8.0 environment and export the QEMU target settings.
# Override QNX_SDP, QNX_VM_DIR, QNX_TARGET_IP, or QNX_USER for non-default setups.
QNX_SDP="${QNX_SDP:-$HOME/qnx800}"
if [ -f "$QNX_SDP/qnxsdp-env.sh" ]; then
    # shellcheck disable=SC1090
    . "$QNX_SDP/qnxsdp-env.sh"
fi
export QNX_SDP
export QNX_VM_DIR="${QNX_VM_DIR:-$HOME/qnx-vm-x86_64}"
export QNX_TARGET_IP="${QNX_TARGET_IP:-172.31.1.11}"
export QNX_USER="${QNX_USER:-root}"
export QNX_SSH_KEY="${QNX_SSH_KEY:-$HOME/.ssh/id_ed25519}"
export QNX_SSH_KNOWN_HOSTS="${QNX_SSH_KNOWN_HOSTS:-$HOME/.ssh/qnx-sysinfo-known-hosts}"
export QNX_REMOTE_DIR="${QNX_REMOTE_DIR:-/data/tmp}"
