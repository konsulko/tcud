#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Konsulko Group
# End-to-end test of the udev rule, the unit and the helper, with no hardware.
# dummy_hcd and a configfs gadget make two fake TOPOs: the same USB IDs,
# strings and interface layout as a real TOPO (HID at interface 0, then four
# CDC-ACM functions, so the TCU tty is interface 01).
#
# dummy_hcd does not bind the fourth ACM function, so a fake TOPO has three
# ttys where a real one has four. The rule matches interface 01 only, so this
# does not change the test.
#
# Run as root on a test machine or VM with the package installed. The test
# changes /etc/tcud.conf and restores it at the end.
#
# Usage: run.sh [path-to-nv_tcu_demuxer]
# Without an argument, the test uses tests/fake-demuxer.
set -u

TOP=$(cd "$(dirname "$0")/../.." && pwd)
DEMUXER=${1:-$TOP/tests/fake-demuxer}
CONF=/etc/tcud.conf
G=/sys/kernel/config/usb_gadget
SA=TOPOTEST0001
SB=TOPOTEST0002

pass=0
fail=0
ok()  { pass=$((pass + 1)); echo "ok   $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

# shellcheck source=tests/gadget/lib.sh
. "$TOP/tests/gadget/lib.sh"


cleanup() {
    stop_readers
    remove_gadget topo-a
    remove_gadget topo-b
    if [ -f "$CONF.gadget-test" ]; then
        mv "$CONF.gadget-test" "$CONF"
    fi
}
trap cleanup EXIT

if [ "$(id -u)" -ne 0 ]; then
    echo "run as root" >&2
    exit 2
fi

modprobe libcomposite
modprobe dummy_hcd num=2
mountpoint -q /sys/kernel/config || mount -t configfs none /sys/kernel/config
remove_gadget topo-a
remove_gadget topo-b

cp "$CONF" "$CONF.gadget-test"
write_conf() {
    printf 'demuxer=%s\n' "$DEMUXER" > "$CONF"
    printf '%s\n' "$@" >> "$CONF"
}
write_conf "$SB=t264"

make_gadget topo-a "$SA"
start_readers topo-a
make_gadget topo-b "$SB"
start_readers topo-b

echo "# plug in TOPO A"
plug topo-a 0
wait_for 10 'TA=$(tcu_tty $SA)'
check "TOPO A has a TCU tty" '[ -n "${TA:-}" ]'
check "TCU tty is interface 01" 'udevadm info -q property -n /dev/$TA | grep -q ID_USB_INTERFACE_NUM=01'
check "udev wants the unit" 'udevadm info -q property -n /dev/$TA | grep -q "SYSTEMD_WANTS=tcud@$TA.service"'
wait_for 15 '[ -L /dev/topo/by-id/$SA/ccplex ]'
check "A ccplex link" '[ -L /dev/topo/by-id/$SA/ccplex ]'
check "A unit active" '[ "$(unit_state $TA)" = active ]'
# A real demuxer gives real ptys: check that the dialout group can use them.
if [ -c "/dev/topo/by-id/$SA/ccplex" ]; then
    check "A ccplex is dialout 0660" '[ "$(stat -L -c %G:%a /dev/topo/by-id/$SA/ccplex)" = dialout:660 ]'
fi
check "A mode t234 by default" 'journalctl -b -u tcud@$TA.service | grep -q "$SA on /dev/$TA: mode=t234 (built-in default)"'
n=0
for t in /sys/class/tty/ttyACM*; do
    udevadm info -q property -n "/dev/$(basename "$t")" | grep -q "ID_SERIAL_SHORT=$SA" && n=$((n + 1))
done
echo "info TOPO A has $n ACM ttys (a real TOPO has 4)"
check "only one unit for A" '[ "$(systemctl list-units --plain --no-legend "tcud@*" | grep -c .)" -eq 1 ]'

echo "# plug in TOPO B (t264 by serial line)"
plug topo-b 1
wait_for 10 'TB=$(tcu_tty $SB)'
wait_for 15 '[ -L /dev/topo/by-id/$SB/ccplex ]'
check "B ccplex link" '[ -L /dev/topo/by-id/$SB/ccplex ]'
check "B mode from its serial line" 'journalctl -b -u tcud@$TB.service | grep -q "mode=t264 ($SB= line)"'
check "A still there" '[ -L /dev/topo/by-id/$SA/ccplex ]'

echo "# change event"
udevadm trigger --action=change "/sys/class/tty/$TA"
udevadm settle
sleep 2
check "A active after change" '[ "$(unit_state $TA)" = active ]'
check "A link after change" '[ -L /dev/topo/by-id/$SA/ccplex ]'

echo "# restart"
since=$(date '+%Y-%m-%d %H:%M:%S')
systemctl restart "tcud@$TA.service"
wait_for 15 '[ "$(unit_state $TA)" = active ] && [ -L /dev/topo/by-id/$SA/ccplex ]'
check "A active after restart" '[ "$(unit_state $TA)" = active ]'
check "restart needs no SIGKILL" '! journalctl -u tcud@$TA.service --since "$since" | grep -q SIGKILL'
check "restart leaves no stale lock" '! journalctl -u tcud@$TA.service --since "$since" | grep -q "stale lock"'

echo "# demuxer killed"
main=$(systemctl show -P MainPID "tcud@$TA.service")
child=$(pgrep -P "$main" | head -n 1)
check "A demuxer found" '[ -n "$child" ]'
kill -KILL "$child"
wait_for 15 '[ "$(systemctl show -P NRestarts tcud@$TA.service)" -ge 1 ] && [ "$(unit_state $TA)" = active ] && [ -L /dev/topo/by-id/$SA/ccplex ]'
check "A restarted" '[ "$(systemctl show -P NRestarts tcud@$TA.service)" -ge 1 ]'
check "A link after restart" '[ -L /dev/topo/by-id/$SA/ccplex ]'

echo "# unplug TOPO A"
unplug topo-a
wait_for 15 '[ ! -e /dev/topo/by-id/$SA ]'
check "A directory gone" '[ ! -e /dev/topo/by-id/$SA ]'
check "A unit inactive" '[ "$(unit_state $TA)" = inactive ]'
check "B still there" '[ -L /dev/topo/by-id/$SB/ccplex ]'

echo "# config edit and replug: A to t264"
write_conf "$SB=t264" "mode=t264"
plug topo-a 0
wait_for 10 'TA=$(tcu_tty $SA)'
wait_for 15 '[ -L /dev/topo/by-id/$SA/ccplex ]'
check "A back after replug" '[ -L /dev/topo/by-id/$SA/ccplex ]'
check "A mode from mode= line" 'journalctl -b -u tcud@$TA.service | grep -q "$SA on /dev/$TA: mode=t264 (mode= line)"'

echo "# mode=off"
unplug topo-a
wait_for 15 '[ ! -e /dev/topo/by-id/$SA ]'
write_conf "$SB=t264" "$SA=off"
plug topo-a 0
wait_for 10 'TA=$(tcu_tty $SA)'
wait_for 15 'journalctl -b -u tcud@$TA.service | grep -q "mode=off for $SA"'
sleep 3
check "A off logged" 'journalctl -b -u tcud@$TA.service | grep -q "mode=off for $SA"'
check "A no directory" '[ ! -e /dev/topo/by-id/$SA ]'
check "A unit not failed" '[ "$(unit_state $TA)" != failed ]'
check "A no restarts" '[ "$(systemctl show -P NRestarts tcud@$TA.service)" -eq 0 ]'

echo "# unplug both"
unplug topo-a
unplug topo-b
wait_for 15 '[ ! -e /dev/topo ]'
check "/dev/topo gone" '[ ! -e /dev/topo ]'
if [ -e /dev/topo ]; then
    ls -laR /dev/topo
fi
check "no units left" '[ -z "$(systemctl list-units --plain --no-legend --state=active "tcud@*")" ]'

systemctl list-units --no-pager --all --plain --no-legend 'tcud@*'

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
