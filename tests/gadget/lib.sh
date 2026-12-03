# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Konsulko Group
# Shared functions for the gadget tests. Set G to the configfs gadget root
# before calling them.
# shellcheck shell=sh

# wait_for <seconds> <shell test>
wait_for() {
    n=$(($1 * 10))
    while [ "$n" -gt 0 ]; do
        eval "$2" && return 0
        sleep 0.1
        n=$((n - 1))
    done
    return 1
}

make_gadget() { # <name> <serial>
    d=$G/$1
    mkdir -p "$d"
    echo 0x0955 > "$d/idVendor"
    echo 0x7045 > "$d/idProduct"
    echo 0x0001 > "$d/bcdDevice"
    echo 0xEF > "$d/bDeviceClass"
    echo 0x02 > "$d/bDeviceSubClass"
    echo 0x01 > "$d/bDeviceProtocol"
    mkdir -p "$d/strings/0x409" "$d/configs/c.1"
    echo NVIDIA > "$d/strings/0x409/manufacturer"
    echo "Tegra On-Platform Operator" > "$d/strings/0x409/product"
    echo "$2" > "$d/strings/0x409/serialnumber"
    mkdir -p "$d/functions/hid.usb0"
    echo 0 > "$d/functions/hid.usb0/protocol"
    echo 0 > "$d/functions/hid.usb0/subclass"
    echo 64 > "$d/functions/hid.usb0/report_length"
    # Vendor page, 64-byte input and output reports.
    printf '\006\000\377\011\001\241\001\025\000\046\377\000\165\010\225\100\011\001\201\002\225\100\011\001\221\002\300' \
        > "$d/functions/hid.usb0/report_desc"
    ln -s "$d/functions/hid.usb0" "$d/configs/c.1/"
    for i in 0 1 2 3; do
        mkdir -p "$d/functions/acm.usb$i"
        ln -s "$d/functions/acm.usb$i" "$d/configs/c.1/"
    done
}

remove_gadget() { # <name>
    d=$G/$1
    [ -d "$d" ] || return 0
    echo "" > "$d/UDC" 2>/dev/null || true
    rm -f "$d"/configs/c.1/hid.usb0 "$d"/configs/c.1/acm.usb*
    rmdir "$d"/configs/c.1/strings/* "$d"/configs/c.1 \
          "$d"/functions/* "$d"/strings/0x409 "$d" 2>/dev/null || true
}

# A real TOPO reads what the host sends. Do the same on the gadget side of each
# ACM port, or the demuxer can block on close until the tty drains (30 s).
GADGET_READERS=""
start_readers() { # <name>
    for f in "$G/$1"/functions/acm.*; do
        cat "/dev/ttyGS$(cat "$f/port_num")" > /dev/null 2>&1 &
        GADGET_READERS="$GADGET_READERS $!"
    done
}
stop_readers() {
    for p in $GADGET_READERS; do
        kill "$p" 2>/dev/null
    done
    GADGET_READERS=""
}

plug()   { echo "dummy_udc.$2" > "$G/$1/UDC"; }
unplug() { echo "" > "$G/$1/UDC"; }

# The TCU tty of the TOPO with this serial, from the udev database.
tcu_tty() {
    for t in /sys/class/tty/ttyACM*; do
        [ -e "$t" ] || continue
        n=$(basename "$t")
        p=$(udevadm info -q property -n "/dev/$n" 2>/dev/null)
        case "$p" in
            *"ID_SERIAL_SHORT=$1"*"ID_USB_INTERFACE_NUM=01"*|*"ID_USB_INTERFACE_NUM=01"*"ID_SERIAL_SHORT=$1"*)
                echo "$n"; return 0 ;;
        esac
    done
    return 1
}

unit_state() { systemctl show -P ActiveState "tcud@$1.service"; }
