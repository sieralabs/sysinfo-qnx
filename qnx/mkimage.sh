#!/usr/bin/env bash
# Build, start, stop, or configure the QNX 8.0 QEMU x86_64 target.
set -euo pipefail

ACTION="${1:-}"
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck disable=SC1090
. "$SCRIPT_DIR/env.sh"

ARCH="${QNX_TARGET_ARCH:-x86_64}"
SSH_KEY="${SSH_KEY:-${QNX_SSH_KEY:-$HOME/.ssh/id_ed25519}}"
SSH_OPTS=(-o BatchMode=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$QNX_SSH_KNOWN_HOSTS" -o LogLevel=ERROR -o ConnectTimeout=5)
if [ -f "$SSH_KEY" ]; then
    SSH_OPTS+=(-i "$SSH_KEY" -o IdentitiesOnly=yes)
fi

usage() {
    sed -n '2,4p' "$0"
    echo "usage: $0 net|build|start|stop|status" >&2
}

case "$ACTION" in
net)
    [ "$(id -u)" = 0 ] || { echo "run as root: sudo $0 net" >&2; exit 1; }
    command -v dnsmasq >/dev/null || apt-get install -y -q dnsmasq-base
    user="${SUDO_USER:-${2:-}}"
    [ -z "$user" ] || adduser "$user" kvm >/dev/null 2>&1 || true
    "$QNX_SDP/host/common/mkqnximage/qemu/net.sh" /usr/lib/qemu/qemu-bridge-helper /etc/qemu/bridge.conf nat >/dev/null 2>&1 || true
    if ! pgrep -f 'dnsmasq --interface=br0' >/dev/null; then
        dnsmasq --interface=br0 --bind-interfaces --except-interface=lo --dhcp-range=172.31.1.2,172.31.1.254
    fi
    ip -4 addr show br0 | grep -q '172\.31\.1\.1' && echo "br0 ready"
    ;;
build)
    command -v mkqnximage >/dev/null || { echo "mkqnximage not found; source qnx/env.sh after installing QNX SDP 8.0" >&2; exit 1; }
    [ -f "$SSH_KEY.pub" ] || ssh-keygen -q -t ed25519 -N '' -f "$SSH_KEY"
    mkdir -p "$QNX_VM_DIR"
    cd "$QNX_VM_DIR"
    if [ ! -d local ]; then
        mkqnximage --noprompt --type=qemu --arch="$ARCH" --ip="$QNX_TARGET_IP" \
            --hostname="sysinfo-qnx-$ARCH" --ssh-ident="$SSH_KEY.pub" \
            --data-size=5000 --data-inodes=40000 --ram=2G --cpu=4
    fi
    # SDP 8.0's OpenSSH 10 sshd also needs sshd-auth; some mkqnximage builds do
    # not copy it into the generated image.
    if [ -f local/snippets/ifs_files.custom ] && ! grep -q sshd-auth local/snippets/ifs_files.custom; then
        printf '\n%s\n' '[perms=555] /usr/libexec/sshd-auth=usr/libexec/sshd-auth' >> local/snippets/ifs_files.custom
    fi
    MKQNXIMAGE_NOPROMPT=1 mkqnximage --noprompt --build
    ssh-keygen -R "$QNX_TARGET_IP" -f "$QNX_SSH_KNOWN_HOSTS" >/dev/null 2>&1 || true
    ;;
start)
    command -v mkqnximage >/dev/null || { echo "mkqnximage not found" >&2; exit 1; }
    cd "$QNX_VM_DIR"
    if ! pgrep -f "qemu-system-.*$QNX_VM_DIR" >/dev/null 2>&1; then
        MKQNXIMAGE_NOPROMPT=1 setsid nohup mkqnximage --run=-h >"$QNX_VM_DIR/run.log" 2>&1 </dev/null &
    fi
    for _ in $(seq 1 90); do
        if ssh "${SSH_OPTS[@]}" "$QNX_USER@$QNX_TARGET_IP" true >/dev/null 2>&1; then
            ssh "${SSH_OPTS[@]}" "$QNX_USER@$QNX_TARGET_IP" uname -a
            exit 0
        fi
        sleep 1
    done
    echo "QNX target did not answer ssh; see $QNX_VM_DIR/output/qemu.out or $QNX_VM_DIR/run.log" >&2
    exit 1
    ;;
stop)
    cd "$QNX_VM_DIR" 2>/dev/null && mkqnximage --stop || true
    ;;
status)
    ssh "${SSH_OPTS[@]}" "$QNX_USER@$QNX_TARGET_IP" uname -a
    ;;
*)
    usage
    exit 2
    ;;
esac
