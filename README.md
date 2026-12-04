# tcud

Stable console paths for the NVIDIA TOPO debug port on the Jetson AGX Orin and
AGX Thor developer kits.

The TOPO (Tegra On-Platform Operator) has four USB serial ports. The console
port is the one on USB interface 01. It carries the
[Tegra Combined UART](https://docs.nvidia.com/jetson/archives/r39.2/DeveloperGuide/AT/JetsonLinuxDevelopmentTools/TegraCombinedUART.html)
(TCU), which combines all the SoC consoles (CCPLEX, BPMP, TZ and others) in
one stream. NVIDIA's
[`nv_tcu_demuxer`](https://docs.nvidia.com/jetson/archives/r39.2/DeveloperGuide/AT/JetsonLinuxDevelopmentTools/TegraCombinedUART.html#nv-tcu-demuxer-utility)
splits that stream into one pty per console. The pty numbers follow
allocation order, so `/dev/pts/16` can be CCPLEX today and something else
tomorrow. See
[Board Automation](https://docs.nvidia.com/jetson/archives/r39.2/DeveloperGuide/AT/BoardAutomation.html)
in the Jetson Linux developer guide for the TOPO.

tcud adds a udev rule and a systemd template unit. When you plug in a TOPO,
systemd starts `nv_tcu_demuxer` for it, and tcud makes a symlink for each
console:

```
/dev/topo/by-id/TOPOFC76E13B/ccplex -> /dev/pts/11
/dev/topo/by-id/TOPOFC76E13B/bpmp   -> /dev/pts/7
/dev/topo/by-id/TOPOFC76E13B/tz     -> /dev/pts/10
...
```

The directory name is the USB serial number of the TOPO, so several TOPOs on
one host each get their own directory. When you unplug the TOPO, the demuxer
stops and the directory goes away.

tcud is not an NVIDIA product. The packages include NVIDIA's
`nv_tcu_demuxer`, without change, under the NVIDIA license (see
[License](#license)).

## Requirements

- An x86-64 Linux host with systemd and udev.
- IA32 emulation in the kernel: `nv_tcu_demuxer` is a static 32-bit x86
  program. The standard Debian, Ubuntu and Fedora kernels have it.

## Install tcud

Download the package for your distribution from the
[releases page](https://github.com/konsulko/tcud/releases):

| Distribution | File |
|---|---|
| Debian 12 | `tcud_1.2.1_debian-12_amd64.deb` |
| Debian 13 | `tcud_1.2.1_debian-13_amd64.deb` |
| Ubuntu 22.04 | `tcud_1.2.1_ubuntu-22.04_amd64.deb` |
| Ubuntu 24.04 | `tcud_1.2.1_ubuntu-24.04_amd64.deb` |
| Ubuntu 26.04 | `tcud_1.2.1_ubuntu-26.04_amd64.deb` |
| Fedora 44 | `tcud-1.2.1-1.fc44.x86_64.rpm` |
| Fedora 45 | `tcud-1.2.1-1.fc45.x86_64.rpm` |

The packages differ only in the udev and systemd paths of each distribution.
Install the file:

```
sudo apt install ./tcud_1.2.1_debian-13_amd64.deb    # Debian, Ubuntu
sudo dnf install ./tcud-1.2.1-1.fc45.x86_64.rpm      # Fedora
```

The package installs `nv_tcu_demuxer` in `/usr/libexec/tcud/`. To use a
different copy, for example from a newer Jetson Linux BSP, set `demuxer=` in
`/etc/tcud.conf`.

The package starts tcud for each TOPO that is already plugged in. For a TOPO
that you plug in later, it starts automatically.

## Configure

`nv_tcu_demuxer` needs the SoC family of the board. Its default is T234 (AGX
Orin), and an AGX Thor needs `-m T264`. tcud uses the same default, so you
only configure the TOPOs of AGX Thor boards. Edit `/etc/tcud.conf`:

```
# The TOPO of an AGX Thor.
TOPOA735A12B=t264
```

If most of your boards are AGX Thor, set `mode=t264` and add a line with
`=t234` for each AGX Orin TOPO.

tcud can't detect the board type, because an Orin TOPO and a Thor TOPO have
the same USB descriptors. tcud reads the file each time a TOPO is plugged in,
so after an edit, unplug the TOPO and plug it in again.

See [docs/configuration.md](docs/configuration.md) for all the keys.

## Use

The consoles belong to the `dialout` group, like the TOPO ttys. If your user
is not in that group, add it and log in again:

```
sudo usermod -aG dialout "$USER"
```

Point your serial tool at the link:

```
picocom -b 115200 /dev/topo/by-id/TOPOFC76E13B/ccplex
```

In a labgrid environment, use the link as a raw serial port:

```yaml
RawSerialPort:
  port: /dev/topo/by-id/TOPOFC76E13B/ccplex
  speed: 115200
```

## Check that it works

```
systemctl list-units 'tcud@*'
journalctl -u 'tcud@*' -b
ls -l /dev/topo/by-id/*/
```

The journal shows the serial, the mode and each link. If something is wrong,
see [docs/troubleshooting.md](docs/troubleshooting.md).

## Upgrade and remove

Install a newer package over the old one. To remove tcud:

```
sudo apt purge tcud      # Debian, Ubuntu
sudo dnf remove tcud     # Fedora
```

Removal stops the running instances.

## Build and test

```
make check                  # helper tests and shellcheck, no root and no hardware
tests/build-packages.sh     # get nv_tcu_demuxer, then build and test the
                            # packages in containers (podman)
tests/gadget/vm.sh debian-13 out/debian-13/tcud_1.2.1_amd64.deb
                            # udev and systemd test with fake TOPOs in a VM
```

See [docs/testing.md](docs/testing.md) and [docs/releasing.md](docs/releasing.md).

## License

tcud is MIT. See [LICENSE](LICENSE). Copyright (c) 2026 Konsulko Group.

The packages also include `nv_tcu_demuxer` from the Jetson Linux R39.2.2 BSP,
without change, and its license, `Tegra_Software_License_Agreement-Tegra-Linux.txt`.
That license, not MIT, applies to `nv_tcu_demuxer`, so the packages are
non-free. The two files are not in git: the build gets them from the BSP (see
[nvidia/README.md](nvidia/README.md)).

Author: Matt Porter <mporter@konsulko.com>
