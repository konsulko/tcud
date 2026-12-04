#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Konsulko Group
# Tests for tcud that need no root, no systemd and no TOPO.
# Stubs for udevadm and systemd-notify go first on PATH, and a fake demuxer
# prints a pty map.
set -u

TOP=$(cd "$(dirname "$0")/.." && pwd)
HELPER="$TOP/src/tcud"
FAKE="$TOP/tests/fake-demuxer"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/bin"
cat > "$WORK/bin/udevadm" <<'STUB'
#!/bin/sh
printf '%s\n' "${FAKE_SERIAL-}"
STUB
cat > "$WORK/bin/systemd-notify" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "$NOTIFY_LOG"
STUB
chmod +x "$WORK/bin/udevadm" "$WORK/bin/systemd-notify"

PATH="$WORK/bin:$PATH"
NOTIFY_LOG="$WORK/notify.log"
FAKE_DEMUXER_ARGS="$WORK/demuxer.args"
FAKE_DEMUXER_PID="$WORK/demuxer.pid"
TCUD_CONF="$WORK/conf"
TCUD_LINKROOT="$WORK/topo"
RUNTIME_DIRECTORY="$WORK/run"
FAKE_SERIAL=TOPOFC76E13B
mkdir -p "$WORK/dev"
TTYDEV="$WORK/dev/ttyACM0"
: > "$TTYDEV"
export PATH NOTIFY_LOG FAKE_DEMUXER_ARGS FAKE_DEMUXER_PID TCUD_CONF \
       TCUD_LINKROOT RUNTIME_DIRECTORY FAKE_SERIAL

pass=0
fail=0
ok()  { pass=$((pass + 1)); echo "ok   $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

reset() {
    rm -rf "$WORK/topo" "$WORK/run" "$NOTIFY_LOG" "$FAKE_DEMUXER_ARGS" "$FAKE_DEMUXER_PID"
    printf 'demuxer=%s\n' "$FAKE" > "$TCUD_CONF"
    FAKE_SERIAL=TOPOFC76E13B
    unset FAKE_DEMUXER_EXIT
}

# Start the helper in the background and wait until it reports ready.
start() {
    "$HELPER" "$TTYDEV" > "$WORK/out" 2>&1 &
    HPID=$!
    i=0
    while [ $i -lt 50 ] && ! grep -q -- --ready "$NOTIFY_LOG" 2>/dev/null; do
        sleep 0.1
        i=$((i + 1))
    done
}

# Wait for the helper to exit, for at most 10 s, so that a defect makes a test
# fail rather than hang.
reap() {
    n=0
    while [ "$n" -lt 100 ] && kill -0 "$HPID" 2>/dev/null; do
        sleep 0.1
        n=$((n + 1))
    done
    if kill -0 "$HPID" 2>/dev/null; then
        echo "     helper still running after 10 s; killing it"
        kill -s KILL "$HPID"
    fi
    wait "$HPID"
    RC=$?
}

stop() {
    kill -s TERM "$HPID"
    reap
}

# Run the helper to its end.
run() {
    "$HELPER" "$@" > "$WORK/out" 2>&1
    RC=$?
}

D="$WORK/topo/by-id/TOPOFC76E13B"

echo "# default mode and symlink tree"
reset
start
check "default mode is T234" 'grep -q -- "-m T234 -d $TTYDEV" "$FAKE_DEMUXER_ARGS"'
check "ccplex-0 link" '[ "$(readlink "$D/ccplex-0")" = /dev/pts/16 ]'
check "ccplex alias" '[ "$(readlink "$D/ccplex")" = /dev/pts/16 ]'
check "tz alias" '[ "$(readlink "$D/tz")" = /dev/pts/17 ]'
check "bpmp link" '[ "$(readlink "$D/bpmp")" = /dev/pts/6 ]'
check "ready status names the directory" 'grep -q "consoles in $D" "$NOTIFY_LOG"'
check "fifo in RUNTIME_DIRECTORY" '[ -p "$WORK/run/map.fifo" ]'
stop
check "stop exits 0" '[ "$RC" -eq 0 ]'
check "stop removes the link root" '[ ! -e "$WORK/topo" ]'
check "stop removes the fifo" '[ ! -e "$WORK/run/map.fifo" ]'
check "stop kills the demuxer" '! kill -0 "$(cat "$FAKE_DEMUXER_PID")" 2>/dev/null'

echo "# stop helper and demuxer together, as systemd does (KillMode=control-group)"
reset
grp_fail=0
run=0
while [ "$run" -lt 20 ]; do
    rm -f "$NOTIFY_LOG" "$FAKE_DEMUXER_PID"
    start
    kill -s TERM "$HPID" "$(cat "$FAKE_DEMUXER_PID")"
    reap
    if [ "$RC" -ne 0 ] || [ -e "$WORK/topo" ]; then
        grp_fail=$((grp_fail + 1))
        echo "     run $run: status $RC, link root $(ls "$WORK/topo" 2>/dev/null)"
    fi
    run=$((run + 1))
done
check "joint stop exits 0 and cleans up (20 runs)" '[ "$grp_fail" -eq 0 ]'

echo "# mode= sets the default"
reset
printf 'mode=t264\n' >> "$TCUD_CONF"
start
check "mode=t264 gives T264" 'grep -q -- "-m T264" "$FAKE_DEMUXER_ARGS"'
check "log names the source" 'grep -q "mode=t264 (mode= line)" "$WORK/out"'
stop

echo "# a serial line overrides mode=, in any order"
reset
printf 'TOPOFC76E13B = T264  # this Thor\nmode=t234\n' >> "$TCUD_CONF"
start
check "serial line wins" 'grep -q -- "-m T264" "$FAKE_DEMUXER_ARGS"'
check "log names the serial line" 'grep -q "(TOPOFC76E13B= line)" "$WORK/out"'
stop

echo "# a line for another serial does not apply"
reset
printf 'mode=t264\nTOPOFF7BD901=t234\n' >> "$TCUD_CONF"
start
check "other serial ignored" 'grep -q -- "-m T264" "$FAKE_DEMUXER_ARGS"'
stop

echo "# CRLF line ends"
reset
printf 'mode=t264\r\n' >> "$TCUD_CONF"
start
check "CRLF config parsed" 'grep -q -- "-m T264" "$FAKE_DEMUXER_ARGS"'
stop

echo "# mode=off"
reset
printf 'TOPOFC76E13B=off\n' >> "$TCUD_CONF"
run "$TTYDEV"
check "off exits 0" '[ "$RC" -eq 0 ]'
check "off reports ready" 'grep -q -- "--ready" "$NOTIFY_LOG"'
check "off does not run the demuxer" '[ ! -e "$FAKE_DEMUXER_ARGS" ]'

echo "# unknown mode"
reset
printf 'mode=t999\n' >> "$TCUD_CONF"
run "$TTYDEV"
check "unknown mode exits 1" '[ "$RC" -eq 1 ]'
check "unknown mode names the value" 'grep -q "unknown mode .t999." "$WORK/out"'

echo "# demuxer missing"
reset
printf 'demuxer=%s\n' "$WORK/none" > "$TCUD_CONF"
run "$TTYDEV"
check "missing demuxer exits 0" '[ "$RC" -eq 0 ]'
check "missing demuxer reports ready" 'grep -q -- "--ready" "$NOTIFY_LOG"'
check "missing demuxer is logged" 'grep -q "is not installed" "$WORK/out"'

echo "# demuxer found on PATH"
reset
: > "$TCUD_CONF"
ln -sf "$FAKE" "$WORK/bin/nv_tcu_demuxer"
start
check "demuxer from PATH runs" '[ -L "$D/ccplex" ]'
stop
rm -f "$WORK/bin/nv_tcu_demuxer"

echo "# copy next to the helper wins over PATH"
reset
: > "$TCUD_CONF"
mkdir -p "$WORK/libexec"
cp "$HELPER" "$WORK/libexec/tcud"
ln -sf "$FAKE" "$WORK/libexec/nv_tcu_demuxer"
printf '#!/bin/sh\nexit 1\n' > "$WORK/bin/nv_tcu_demuxer"
chmod +x "$WORK/bin/nv_tcu_demuxer"
SAVED_HELPER=$HELPER
HELPER="$WORK/libexec/tcud"
start
check "copy next to the helper runs" '[ -L "$D/ccplex" ]'
stop
HELPER=$SAVED_HELPER
rm -rf "$WORK/libexec" "$WORK/bin/nv_tcu_demuxer"

echo "# no serial: fall back to the tty name"
reset
FAKE_SERIAL=""
start
check "tty name directory" '[ -L "$WORK/topo/by-id/ttyACM0/ccplex" ]'
stop

echo "# unusable serial: fall back to the tty name"
reset
FAKE_SERIAL="../../etc"
start
check "no path escape" '[ -L "$WORK/topo/by-id/ttyACM0/ccplex" ]'
stop

echo "# two TOPOs share the link root"
reset
mkdir -p "$WORK/topo/by-id/TOPOFF7BD901"
start
stop
check "other TOPO directory stays" '[ -d "$WORK/topo/by-id/TOPOFF7BD901" ]'
check "own directory goes" '[ ! -e "$D" ]'

echo "# demuxer failure"
reset
FAKE_DEMUXER_EXIT=3
export FAKE_DEMUXER_EXIT
run "$TTYDEV"
check "helper exits with the demuxer status" '[ "$RC" -eq 3 ]'
check "failure removes the links" '[ ! -e "$WORK/topo" ]'
unset FAKE_DEMUXER_EXIT

echo "# demuxer exits after an unplug"
reset
FAKE_DEMUXER_EXIT=255
export FAKE_DEMUXER_EXIT
run "$WORK/dev/ttyACM9"
check "unplug exit is 0" '[ "$RC" -eq 0 ]'
check "unplug is logged" 'grep -q "the TOPO was unplugged" "$WORK/out"'
check "unplug removes the links" '[ ! -e "$WORK/topo" ]'
unset FAKE_DEMUXER_EXIT

echo "# bad arguments"
reset
run
check "no device exits 1" '[ "$RC" -eq 1 ]'

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
