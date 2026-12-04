#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Konsulko Group
#
# Put NVIDIA's nv_tcu_demuxer and its license into nvidia/, from the Jetson
# Linux BSP. The files are not in git: the packages include them, so run this
# before a package build. The files must match nvidia/SHA256SUMS.
#
# Usage: nvidia/fetch.sh [BSP tarball]
# Without an argument, the script uses $TCUD_BSP_TARBALL, then a copy in
# $TCUD_CACHE (default ~/.cache/tcud), and downloads the BSP if there is none.
set -eu

BSP=Jetson_Linux_R39.2.2_aarch64.tbz2
URL=https://developer.download.nvidia.com/embedded/L4T/r39_Release_v2.2/release/$BSP
FILES="Linux_for_Tegra/tools/demuxer/nv_tcu_demuxer
Linux_for_Tegra/Tegra_Software_License_Agreement-Tegra-Linux.txt"

DIR=$(cd "$(dirname "$0")" && pwd)
cd "$DIR"

if sha256sum --quiet -c SHA256SUMS >/dev/null 2>&1; then
    echo "fetch: files in $DIR are already correct"
    exit 0
fi

TARBALL=${1:-${TCUD_BSP_TARBALL:-}}
if [ -z "$TARBALL" ]; then
    CACHE=${TCUD_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/tcud}
    TARBALL="$CACHE/$BSP"
    if [ ! -f "$TARBALL" ]; then
        mkdir -p "$CACHE"
        echo "fetch: downloading $URL (about 1.2 GB)"
        curl -fL --retry 3 -o "$TARBALL.part" "$URL"
        mv "$TARBALL.part" "$TARBALL"
    fi
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
echo "fetch: extracting from $TARBALL"
if command -v lbzip2 >/dev/null; then
    decompress="--use-compress-program=lbzip2"
else
    decompress="-j"
fi
# $FILES is one name per line: let it split.
# shellcheck disable=SC2086
tar -C "$WORK" "$decompress" -xf "$TARBALL" $FILES
for f in $FILES; do
    cp -p "$WORK/$f" "$DIR/"
done

if ! sha256sum -c SHA256SUMS; then
    echo "fetch: the files from $TARBALL do not match SHA256SUMS" >&2
    for f in $FILES; do
        rm -f "$DIR/$(basename "$f")"
    done
    exit 1
fi
