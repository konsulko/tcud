#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Konsulko Group
# Runs inside a distribution container, called by tests/build-packages.sh and
# by the GitHub workflow. The source is at $SRC (read-only) and the packages go
# to $OUT.
set -eux
export LC_ALL=C.UTF-8
SRC=${SRC:-/src}
OUT=${OUT:-/out}
mkdir -p "$OUT"

rm -rf /build
cp -a "$SRC" /build
cd /build
rm -rf out

if command -v apt-get >/dev/null; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -q
    apt-get install -q -y --no-install-recommends build-essential devscripts \
        equivs lintian
    mk-build-deps --install --remove \
        --tool 'apt-get -q -y --no-install-recommends' debian/control
    dpkg-buildpackage -us -uc -b
    deb=$(ls ../tcud_*_amd64.deb)
    lintian --fail-on error,warning "$deb"
    apt-get install -q -y "./$deb"
    pkg_remove="apt-get purge -q -y tcud"
    cp "$deb" "$OUT/"
elif command -v dnf >/dev/null; then
    dnf -q -y install rpm-build rpmlint make systemd-rpm-macros systemd \
        systemd-udev git-core tar gzip
    version=$(sed -n 's/^Version:[[:space:]]*//p' fedora/tcud.spec)
    mkdir -p ~/rpmbuild/SOURCES
    tar --transform "s|^\./|tcud-$version/|" \
        --exclude=./.git --exclude=./out \
        -czf ~/rpmbuild/SOURCES/tcud-"$version".tar.gz .
    rpmbuild -ba fedora/tcud.spec
    rpm=$(ls ~/rpmbuild/RPMS/x86_64/tcud-*.rpm)
    rpmlint -r fedora/tcud.rpmlintrc \
        fedora/tcud.spec "$rpm"
    dnf -q -y install "$rpm"
    pkg_remove="dnf -q -y remove tcud"
    cp "$rpm" ~/rpmbuild/SRPMS/*.src.rpm "$OUT/"
else
    echo "unknown distribution" >&2
    exit 1
fi

# The installed files. The packaging must not modify NVIDIA's binary.
test -x /usr/libexec/tcud/tcud
grep ' nv_tcu_demuxer$' /build/nvidia/SHA256SUMS | sed 's|  |  /usr/libexec/tcud/|' | sha256sum -c
unit=$(find /usr/lib/systemd/system /lib/systemd/system -name 'tcud@.service' 2>/dev/null | head -n 1)
rules=$(find /usr/lib/udev/rules.d /lib/udev/rules.d -name '99-tcud.rules' 2>/dev/null | head -n 1)
test -n "$unit"
test -n "$rules"
test -f /etc/tcud.conf
grep -q 'ExecStart=/usr/libexec/tcud/tcud /dev/%i' "$unit"

# systemd checks the unit as an instance.
cp "$unit" /tmp/tcud@ttyACM0.service
systemd-analyze verify /tmp/tcud@ttyACM0.service 2>&1 | tee /tmp/verify.log
if grep -v -e 'RestartSteps' -e 'RestartMaxDelaySec' /tmp/verify.log | grep -q .; then
    echo "systemd-analyze verify reported problems" >&2
    exit 1
fi

# udevadm verify is in systemd 254 and later.
if udevadm verify --help >/dev/null 2>&1; then
    udevadm verify "$rules"
fi

$pkg_remove
test ! -e /usr/libexec/tcud/tcud
test ! -e /usr/libexec/tcud/nv_tcu_demuxer
if [ -n "${HOST_UID:-}" ]; then
    chown "$HOST_UID:${HOST_GID:-$HOST_UID}" "$OUT"/*
fi
