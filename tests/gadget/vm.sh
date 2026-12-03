#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Konsulko Group
# Run tests/gadget/run.sh in a throwaway QEMU VM, so the test host needs no
# root and gets no package or kernel module. The VM boots a stock cloud image,
# installs the package, runs the gadget test and powers off. The repo and the
# package go in on the cloud-init ISO.
#
# Usage: tests/gadget/vm.sh <debian-13|fedora-NN> <package> [nv_tcu_demuxer]
# Set TEST=stress.sh to run the replug stress test instead of run.sh, and
# TEST_ARGS to give it more arguments.
# Needs qemu-system-x86_64, qemu-img, xorriso and curl. Images are cached in
# ${XDG_CACHE_HOME:-~/.cache}/tcud.
set -eu

TOP=$(cd "$(dirname "$0")/../.." && pwd)
DISTRO=${1:?distro}
PKG=$(realpath "${2:?package}")
REAL=${3:-}
CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/tcud
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

case "$DISTRO" in
    debian-13)
        URL=https://cloud.debian.org/images/cloud/trixie/latest/debian-13-generic-amd64.qcow2
        INSTALL="apt-get install -y /mnt/seed/pkg/$(basename "$PKG")"
        PREP=":"
        ;;
    fedora-*)
        release=${DISTRO#fedora-}
        dir=https://dl.fedoraproject.org/pub/fedora/linux/releases/$release/Cloud/x86_64/images
        file=$(curl -fsSL "$dir/" | grep -o "Fedora-Cloud-Base-Generic-$release-[0-9.]*x86_64.qcow2" | sort -u | tail -n 1)
        [ -n "$file" ] || { echo "no Fedora $release cloud image in $dir" >&2; exit 2; }
        URL=$dir/$file
        INSTALL="dnf -y install /mnt/seed/pkg/$(basename "$PKG")"
        # dummy_hcd is in kernel-modules-extra on Fedora.
        PREP='dnf -y install "kernel-modules-extra-$(uname -r)"'
        ;;
    *)
        echo "unknown distro $DISTRO" >&2
        exit 2
        ;;
esac

mkdir -p "$CACHE"
BASE="$CACHE/$(basename "$URL")"
[ -f "$BASE" ] || curl -fL -o "$BASE" "$URL"
qemu-img create -q -f qcow2 -F qcow2 -b "$BASE" "$WORK/disk.qcow2" 8G

mkdir -p "$WORK/seed/pkg" "$WORK/seed/src"
cp "$PKG" "$WORK/seed/pkg/"
tar -C "$TOP" --exclude=./.git --exclude=./out -cf - . | tar -xf - -C "$WORK/seed/src"
ARG=""
if [ -n "$REAL" ]; then
    cp "$REAL" "$WORK/seed/pkg/nv_tcu_demuxer"
    ARG=/opt/nv_tcu_demuxer
fi

cat > "$WORK/seed/meta-data" <<META
instance-id: gadget-test
local-hostname: gadget-test
META
cat > "$WORK/seed/user-data" <<USER
#cloud-config
runcmd:
  - |
    exec > /dev/ttyS1 2>&1
    set -x
    mkdir -p /mnt/seed
    mount -o ro LABEL=CIDATA /mnt/seed || mount -o ro /dev/sr0 /mnt/seed
    cp -a /mnt/seed/src /opt/src
    if [ -f /mnt/seed/pkg/nv_tcu_demuxer ]; then
        install -m 0755 /mnt/seed/pkg/nv_tcu_demuxer /opt/nv_tcu_demuxer
    fi
    $PREP
    $INSTALL
    set +x
    echo "=== GADGET TEST START"
    STRESS_TRACE=${STRESS_TRACE:-1} /opt/src/tests/gadget/${TEST:-run.sh} ${ARG:-/opt/src/tests/fake-demuxer} ${TEST_ARGS:-}
    echo "=== GADGET TEST EXIT \$?"
    journalctl -b -u 'tcud@*' --no-pager
    poweroff
USER
xorriso -as mkisofs -quiet -V CIDATA -J -R -o "$WORK/seed.iso" "$WORK/seed"

LOG="$TOP/out/gadget-$DISTRO.log"
mkdir -p "$TOP/out"
: > "$LOG"
timeout 900 qemu-system-x86_64 -enable-kvm -m 2048 -smp 2 -cpu host \
    -nographic -no-reboot \
    -drive file="$WORK/disk.qcow2",if=virtio \
    -cdrom "$WORK/seed.iso" \
    -nic user,model=virtio \
    -serial file:"$WORK/console.log" -serial file:"$LOG" \
    -monitor none > /dev/null 2>&1 || true

sed -n '/=== GADGET TEST START/,$p' "$LOG"
grep -q '=== GADGET TEST EXIT 0' "$LOG"
