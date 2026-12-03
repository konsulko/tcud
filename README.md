# tcud

Stable console paths for the NVIDIA TOPO debug port on the Jetson AGX Orin and
AGX Thor developer kits.

The TOPO (Tegra On-Platform Operator) sends all the SoC consoles (CCPLEX,
BPMP, TZ and others) on one USB serial port. NVIDIA's `nv_tcu_demuxer` splits
that stream into one pty per console. The pty numbers follow allocation order,
so `/dev/pts/16` can be CCPLEX today and something else tomorrow. See the
[Jetson Linux developer guide](https://docs.nvidia.com/jetson/archives/r39.2/DeveloperGuide/AT/BoardAutomation.html)
for the TOPO.

tcud adds a udev rule and a systemd template unit. When you plug in a TOPO,
systemd starts `nv_tcu_demuxer` for it, and tcud makes a symlink for each
console:

```
/dev/topo/TOPOFC76E13B/ccplex -> /dev/pts/11
/dev/topo/TOPOFC76E13B/bpmp   -> /dev/pts/7
/dev/topo/TOPOFC76E13B/tz     -> /dev/pts/10
...
```

The directory name is the USB serial number of the TOPO, so several TOPOs on
one host each get their own directory. When you unplug the TOPO, the demuxer
stops and the directory goes away.

tcud is not an NVIDIA product, and it does not include `nv_tcu_demuxer`.

## Requirements

- An x86-64 Linux host with systemd and udev.
- IA32 emulation in the kernel: `nv_tcu_demuxer` is a static 32-bit x86
  program. The standard Debian, Ubuntu and Fedora kernels have it.
- `nv_tcu_demuxer` from the Jetson Linux BSP (see below).

## Install nv_tcu_demuxer

NVIDIA ships `nv_tcu_demuxer` in the Jetson Linux BSP (the "Driver Package"),
at `Linux_for_Tegra/tools/demuxer/nv_tcu_demuxer`. Download the BSP for your
Jetson Linux release from the
[Jetson Linux page](https://developer.nvidia.com/embedded/jetson-linux), for
example R39.2.0:

```
wget https://developer.download.nvidia.com/embedded/L4T/r39_Release_v2.0/release/Jetson_Linux_R39.2.0_aarch64.tbz2
tar -xjf Jetson_Linux_R39.2.0_aarch64.tbz2 Linux_for_Tegra/tools/demuxer/nv_tcu_demuxer
sudo install -m 0755 Linux_for_Tegra/tools/demuxer/nv_tcu_demuxer /usr/local/bin/
```

The archive is large (about 1.2 GB). The `aarch64` in its name is the Jetson
architecture; `nv_tcu_demuxer` itself runs on the x86-64 host. If you already
have a `Linux_for_Tegra` tree for flashing, the file is there.

To keep it somewhere else, set `demuxer=` in `/etc/tcud.conf`.

## Install tcud

Download the package for your distribution from the
[releases page](https://github.com/konsulko/tcud/releases):

| Distribution | File |
|---|---|
| Debian 12 | `tcud_1.0.0_debian-12_all.deb` |
| Debian 13 | `tcud_1.0.0_debian-13_all.deb` |
| Ubuntu 22.04 | `tcud_1.0.0_ubuntu-22.04_all.deb` |
| Ubuntu 24.04 | `tcud_1.0.0_ubuntu-24.04_all.deb` |
| Ubuntu 26.04 | `tcud_1.0.0_ubuntu-26.04_all.deb` |
| Fedora 44 | `tcud-1.0.0-1.fc44.noarch.rpm` |
| Fedora 45 | `tcud-1.0.0-1.fc45.noarch.rpm` |

The packages differ only in the udev and systemd paths of each distribution.
Install the file:

```
sudo apt install ./tcud_1.0.0_debian-13_all.deb      # Debian, Ubuntu
sudo dnf install ./tcud-1.0.0-1.fc45.noarch.rpm      # Fedora
```

The package starts tcud for each TOPO that is already plugged in. For a TOPO
that you plug in later, it starts automatically.

## Configure

Edit `/etc/tcud.conf`. The default mode is `t234` (AGX Orin). For an AGX
Thor, set `t264`:

```
# Every TOPO on this host is a Thor.
mode=t264

# This one TOPO is an Orin.
TOPOFC76E13B=t234
```

The USB descriptors of an Orin TOPO and a Thor TOPO are the same, so there is
no reliable way to detect the board type. The only differences are implied
data that the TOPO reports over HID, such as its GPIO list. Thus the mode
comes from this file. tcud reads the file each time a TOPO is plugged in, so
after an edit, unplug the TOPO and plug it in again.

See [docs/configuration.md](docs/configuration.md) for all the keys.

## Use

The consoles belong to the `dialout` group, like the TOPO ttys. If your user
is not in that group, add it and log in again:

```
sudo usermod -aG dialout "$USER"
```

Point your serial tool at the link:

```
picocom -b 115200 /dev/topo/TOPOFC76E13B/ccplex
```

In a labgrid environment, use the link as a raw serial port:

```yaml
RawSerialPort:
  port: /dev/topo/TOPOFC76E13B/ccplex
  speed: 115200
```

## Check that it works

```
systemctl list-units 'tcud@*'
journalctl -u 'tcud@*' -b
ls -l /dev/topo/*/
```

The journal shows the serial, the mode and each link. If something is wrong,
see [docs/troubleshooting.md](docs/troubleshooting.md).

## Upgrade and remove

Install a newer package over the old one. To remove tcud:

```
sudo apt purge tcud      # Debian, Ubuntu
sudo dnf remove tcud     # Fedora
```

Removal stops the running instances. It does not remove `nv_tcu_demuxer`.

## Build and test

```
make check                  # helper tests and shellcheck, no root and no hardware
tests/build-packages.sh     # build and test the packages in containers (podman)
tests/gadget/vm.sh debian-13 out/debian-13/tcud_1.0.0_all.deb
                            # udev and systemd test with fake TOPOs in a VM
```

See [docs/testing.md](docs/testing.md) and [docs/releasing.md](docs/releasing.md).

## License

MIT. See [LICENSE](LICENSE). Copyright (c) 2026 Konsulko Group.

Author: Matt Porter <mporter@konsulko.com>
