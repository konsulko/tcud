#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Konsulko Group
# Plug and unplug one fake TOPO many times. After each unplug, the unit must
# end inactive (not failed) and the links must be gone. A failed stop prints
# the helper trace: a test-only drop-in runs the helper under "sh -x".
#
# Run as root, like run.sh. Usage: stress.sh [nv_tcu_demuxer] [count] [step]
# Before each unplug the demuxer runs for (pass mod 10) * step seconds.
# STRESS_TRACE=0 runs the helper without the trace, which changes the timing.
set -u

TOP=$(cd "$(dirname "$0")/../.." && pwd)
DEMUXER=${1:-$TOP/tests/fake-demuxer}
COUNT=${2:-30}
STEP=${3:-0.1}
CONF=/etc/tcud.conf
G=/sys/kernel/config/usb_gadget
S=TOPOSTRESS01
DROPIN=/run/systemd/system/tcud@.service.d/stress-trace.conf

# shellcheck source=tests/gadget/lib.sh
. "$TOP/tests/gadget/lib.sh"

cleanup() {
    stop_readers
    remove_gadget topo-s
    [ -f "$CONF.stress" ] && mv "$CONF.stress" "$CONF"
    rm -f "$DROPIN"
    systemctl daemon-reload
}
trap cleanup EXIT

modprobe libcomposite
modprobe dummy_hcd num=2
mountpoint -q /sys/kernel/config || mount -t configfs none /sys/kernel/config

cp "$CONF" "$CONF.stress"
printf 'demuxer=%s\n' "$DEMUXER" > "$CONF"
mkdir -p "$(dirname "$DROPIN")"
unit=$(systemctl show -P FragmentPath tcud@ttyACM0.service)
exec_start=$(sed -n 's/^ExecStart=//p' "$unit")
if [ "${STRESS_TRACE:-1}" = 1 ]; then
    printf '[Service]\nExecStart=\nExecStart=/bin/sh -x %s\n' "$exec_start" > "$DROPIN"
fi
systemctl daemon-reload

make_gadget topo-s "$S"
start_readers topo-s
fails=0
i=1
while [ "$i" -le "$COUNT" ]; do
    since=$(date '+%Y-%m-%d %H:%M:%S')
    plug topo-s 0
    if ! wait_for 10 'T=$(tcu_tty $S)' || ! wait_for 15 '[ -L /dev/topo/by-id/$S/ccplex ]'; then
        echo "run $i: no links after plug"
        fails=$((fails + 1))
        unplug topo-s
        i=$((i + 1))
        continue
    fi
    # Let the demuxer run for a moment, a different time on each pass.
    sleep "$(awk "BEGIN { print ($i % 10) * $STEP }")"
    unplug topo-s
    wait_for 15 '[ "$(unit_state $T)" != active ] && [ "$(unit_state $T)" != deactivating ]'
    state=$(unit_state "$T")
    result=$(systemctl show -P Result "tcud@$T.service")
    if [ "$state" != inactive ] || [ -e "/dev/topo/by-id/$S" ]; then
        fails=$((fails + 1))
        echo "FAIL run $i: state=$state result=$result links=$(find "/dev/topo/by-id/$S" -mindepth 1 2>/dev/null | wc -l)"
        journalctl --no-pager -u "tcud@$T.service" --since "$since" \
            | grep -v -e ' -> ' -e 'ln -sfn' -e "^.*printf '%s\\\\n' /dev/pts" | tail -n 40
        systemctl reset-failed "tcud@$T.service" 2>/dev/null
        rm -rf "/dev/topo/by-id/$S"
    else
        echo "ok   run $i: $result"
    fi
    i=$((i + 1))
done

echo
echo "$COUNT runs, $fails failed"
[ "$fails" -eq 0 ]
