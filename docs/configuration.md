# Configuration

The file is `/etc/tcud.conf`. Each line is `key=value`. Spaces are
ignored, and `#` starts a comment. tcud reads the file each time a TOPO
is plugged in. After an edit, unplug the TOPO and plug it in again, or restart
its unit (`systemctl restart tcud@ttyACM0.service`).

| Key | Value | Meaning |
|-----|-------|---------|
| `mode` | `t234`, `t264` or `off` | Default mode for every TOPO on this host. Without this key, the mode is `t234`. |
| `<serial>` | `t234`, `t264` or `off` | Mode for the TOPO with this USB serial. Overrides `mode`, in any line order. |
| `demuxer` | path | Path of `nv_tcu_demuxer`. Without this key, tcud uses the copy in `/usr/libexec/tcud/`, then looks on `PATH`. |
| `group` | group name | Group that can read and write the consoles. Default `dialout`, the group of the TOPO ttys. |

The modes:

- `t234`: Jetson AGX Orin (`nv_tcu_demuxer -m T234`). This is also the
  default of
  [`nv_tcu_demuxer`](https://docs.nvidia.com/jetson/archives/r39.2/DeveloperGuide/AT/JetsonLinuxDevelopmentTools/TegraCombinedUART.html#nv-tcu-demuxer-utility).
- `t264`: Jetson AGX Thor (`nv_tcu_demuxer -m T264`).
- `off`: do not start the demuxer for this TOPO. Use this when another tool
  needs the raw TCU tty.

To get the serial of a TOPO:

```
udevadm info -q property --property=ID_SERIAL_SHORT --value -n /dev/ttyACM0
```

The journal also shows the serial and the mode for each TOPO:

```
tcud: TOPOFC76E13B on /dev/ttyACM0: mode=t234 (built-in default)
```

## Link names

tcud makes one link for each line of the map that `nv_tcu_demuxer`
prints. It changes the label to lower case, and changes other characters to
`-`. Thus `CCPLEX: 0` gives `ccplex-0`. A label that ends in index 0 also gets
a link without the index, so `/dev/topo/by-id/<serial>/ccplex` is the Linux console
on both T234 and T264.

A TOPO that reports no USB serial gets a directory with the tty name, for
example `/dev/topo/by-id/ttyACM0/`.
