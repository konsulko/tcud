# Troubleshooting

Find the unit for the TOPO. The instance name is the tty of the TOPO console
interface:

```
systemctl list-units 'tcud@*'
journalctl -u 'tcud@*' -b
```

## No unit starts

- Make sure that the host sees the TOPO: `lsusb -d 0955:7045`.
- Make sure that udev tags the console tty. Only interface 01 starts a unit:

  ```
  udevadm info /dev/ttyACM0 | grep -E 'ID_USB_INTERFACE_NUM|SYSTEMD_WANTS'
  ```

- If you installed the package with the TOPO plugged in and the post-install
  trigger did not start the unit, unplug the TOPO and plug it in again.

## The unit is active but there are no links

The journal tells you why:

- `nv_tcu_demuxer is not installed`: the `demuxer=` path in `/etc/tcud.conf`
  is wrong, or the package copy is gone. Fix the path, or reinstall tcud.
- `mode=off for <serial>`: the config turns this TOPO off.

## The unit restarts again and again

- `unknown mode`: fix the value in the config file.
- `possibly locked by other uart_muxer instance`: another `nv_tcu_demuxer`
  has the tty. Stop the other copy.
- `cannot execute binary file` or `Exec format error`: the kernel has no
  IA32 emulation, which `nv_tcu_demuxer` needs.

## A console shows no output

Make sure that the mode is correct for the board: `t234` for an AGX Orin and
`t264` for an AGX Thor. See [configuration.md](configuration.md).

If a console shows garbage, or nothing, after the TOPO was plugged in, find
out if ModemManager probed the tty:

```
journalctl -u ModemManager | grep ttyACM
```

tcud tells ModemManager to ignore the TOPO ttys. Make sure that
`udevadm info /dev/ttyACM0` shows `ID_MM_DEVICE_IGNORE=1`. If the property is
missing, run `sudo udevadm control --reload`, then unplug and plug in the
TOPO again.
