#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Konsulko Group
# Build the package in a container for each distribution, lint it, install it,
# check the installed unit and rule, and remove it. The packages go to
# out/<distribution>/. Needs podman or docker.
# Set TCUD_BSP_TARBALL to use a Jetson Linux BSP tarball that you already have.
#
# Usage: tests/build-packages.sh [image ...]
set -eu

TOP=$(cd "$(dirname "$0")/.." && pwd)
ENGINE=${ENGINE:-$(command -v podman || command -v docker)}
IMAGES=${*:-debian:12 debian:13 ubuntu:22.04 ubuntu:24.04 ubuntu:26.04 fedora:44 fedora:45}

# Rootless podman maps root in the container to the user, so the files are
# already ours. Docker needs a chown.
owner=""
case "$ENGINE" in
    *docker) owner="-e HOST_UID=$(id -u) -e HOST_GID=$(id -g)" ;;
esac

# The packages include NVIDIA's binary. Get it first: from $TCUD_BSP_TARBALL,
# the cache or a download (see nvidia/fetch.sh).
"$TOP/nvidia/fetch.sh"

rc=0
for image in $IMAGES; do
    tag=$(printf '%s' "$image" | tr ':/' '--')
    mkdir -p "$TOP/out/$tag"
    echo "=== $image"
    # $owner is empty or two options: let it split.
    # shellcheck disable=SC2086
    if "$ENGINE" run --rm -v "$TOP:/src:ro,z" -v "$TOP/out/$tag:/out:z" \
           $owner "$image" sh /src/tests/container-build.sh > "$TOP/out/$tag/build.log" 2>&1; then
        echo "    pass: $(cd "$TOP/out/$tag" && find . -name '*.deb' -o -name '*.rpm' | tr '\n' ' ')"
    else
        echo "    FAIL: see out/$tag/build.log"
        tail -n 20 "$TOP/out/$tag/build.log" | sed 's/^/    /'
        rc=1
    fi
done
exit $rc
