# Testing

There are three levels of test. The first two need no hardware and no root.

## 1. Helper tests

```
make check
```

`tests/run-helper-tests.sh` runs `tcud` against stubs for
`udevadm` and `systemd-notify` and a fake `nv_tcu_demuxer` that prints a pty
map. It checks the symlink tree, the mode lookup (default, `mode=`,
`<serial>=`, CRLF line ends), `mode=off`, a missing demuxer, a bad mode, a
TOPO with no serial, a demuxer failure and the cleanup on stop. `make check`
also runs shellcheck.

## 2. Packages

```
tests/build-packages.sh                 # all distributions
tests/build-packages.sh debian:13       # one distribution
```

The script first runs `nvidia/fetch.sh` to get `nv_tcu_demuxer`. Set
`TCUD_BSP_TARBALL` to a BSP tarball that you already have, to skip the
download. Then, for each distribution, in a podman or docker container, the script builds the
package, runs lintian or rpmlint, installs the package, checks the installed
unit with `systemd-analyze verify` and the rule with `udevadm verify` (systemd
254 and later), and removes the package. The packages go to `out/`.

## 3. Fake TOPO

```
tests/gadget/vm.sh debian-13 out/debian-13/tcud_1.1.0_amd64.deb
tests/gadget/vm.sh fedora-45 out/fedora-45/tcud-1.1.0-1.fc45.x86_64.rpm
```

`tests/gadget/run.sh` uses `dummy_hcd` and a USB gadget to make two fake TOPOs
with the IDs, strings and interface layout of a real TOPO. Thus the real udev
rule and the real systemd unit run, with no hardware. The test checks:

- one unit per TOPO, and only for the TCU interface (01)
- a directory per USB serial, and the mode from the config
- a udev change event does not stop the demuxer
- systemd restarts a killed demuxer
- unplug removes the links, and replug reads the edited config again
- `mode=off` does not start the demuxer and does not cause restarts

`run.sh` needs root, loads kernel modules and changes
`/etc/tcud.conf`. `vm.sh` runs it in a throwaway QEMU VM from a
stock cloud image, so the host stays clean. It needs KVM, `qemu-system-x86_64`,
`qemu-img`, `xorriso` and `curl`.

By default the test uses the fake demuxer. To run the real one, give its path
as the third argument, for example the copy in `nvidia/`:

```
tests/gadget/vm.sh debian-13 <package> nvidia/nv_tcu_demuxer
```

## 4. Real hardware

Plug a TOPO into a host with the package and `nv_tcu_demuxer` installed, and
check:

```
ls -l /dev/topo/by-id/*/
picocom -b 115200 /dev/topo/by-id/<serial>/ccplex
```

Plug in two TOPOs at the same time to check that each gets its own
directory.

## CI

`.github/workflows/ci.yml` runs levels 1 to 3 for each push and pull request.
For a `v*` tag, it also attaches the packages to a GitHub release.
