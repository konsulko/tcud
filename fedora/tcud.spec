# nv_tcu_demuxer is NVIDIA's binary. The license permits distribution only
# without modification, so do not strip it or split out its debug info.
%global debug_package %{nil}
%global __strip /bin/true
%global _build_id_links none

Name:           tcud
Version:        1.2.2
Release:        1%{?dist}
Summary:        Stable console paths for NVIDIA Jetson TOPO debug ports
License:        MIT AND LicenseRef-NVIDIA-Driver-License
URL:            https://github.com/konsulko/tcud
Source0:        %{url}/archive/v%{version}/%{name}-%{version}.tar.gz
# nv_tcu_demuxer is a static 32-bit x86 binary that runs on x86-64 hosts.
ExclusiveArch:  x86_64

BuildRequires:  make
BuildRequires:  systemd-rpm-macros
Requires:       systemd
Requires:       systemd-udev

%description
The TOPO (Tegra On-Platform Operator) on the Jetson AGX Orin and AGX Thor
developer kits sends all the SoC consoles on one USB serial port. NVIDIA's
nv_tcu_demuxer splits that stream into one pty per console, but the pty
numbers change from run to run.

This package starts nv_tcu_demuxer for each TOPO that is plugged in and makes
a symlink for each console under /dev/topo/<serial>/.

The package includes nv_tcu_demuxer from the Jetson Linux BSP, without change,
under the NVIDIA license. The other files are MIT.

%prep
%autosetup

%build
%make_build LIBEXECDIR=%{_libexecdir}

%install
%make_install LIBEXECDIR=%{_libexecdir} UNITDIR=%{_unitdir} \
    UDEVRULESDIR=%{_udevrulesdir} SYSCONFDIR=%{_sysconfdir}

%check
(cd nvidia && sha256sum -c SHA256SUMS)
tests/run-helper-tests.sh

%post
systemctl daemon-reload >/dev/null 2>&1 || :
udevadm control --reload-rules >/dev/null 2>&1 || :
udevadm trigger --action=add --subsystem-match=tty \
    --property-match=ID_VENDOR_ID=0955 >/dev/null 2>&1 || :

%preun
if [ $1 -eq 0 ]; then
    systemctl stop 'tcud@*.service' >/dev/null 2>&1 || :
fi

%postun
systemctl daemon-reload >/dev/null 2>&1 || :
udevadm control --reload-rules >/dev/null 2>&1 || :

%files
%license LICENSE nvidia/Tegra_Software_License_Agreement-Tegra-Linux.txt
%doc README.md docs/
%config(noreplace) %{_sysconfdir}/tcud.conf
%{_libexecdir}/tcud/
%{_unitdir}/tcud@.service
%{_udevrulesdir}/99-tcud.rules

%changelog
* Wed Dec 09 2026 Matt Porter <mporter@konsulko.com> - 1.2.2-1
- Make ModemManager ignore the TOPO ttys. Its AT probe at plug-in
  changed the line settings and made the console stream garbage.

* Fri Dec 04 2026 Matt Porter <mporter@konsulko.com> - 1.2.1-1
- Get nv_tcu_demuxer from the Jetson Linux R39.2.2 BSP. The binary and
  its license are the same as in R39.2.1.

* Fri Dec 04 2026 Matt Porter <mporter@konsulko.com> - 1.2.0-1
- Move the console links to /dev/topo/by-id/<serial>/.
- Explain the nv_tcu_demuxer default (T234) in the README and
  docs/configuration.md, and link the NVIDIA documentation.

* Thu Dec 03 2026 Matt Porter <mporter@konsulko.com> - 1.1.0-1
- Include nv_tcu_demuxer from the Jetson Linux R39.2.1 BSP, without change,
  under the NVIDIA license. The package is now x86_64 only.
- Use the included nv_tcu_demuxer unless demuxer= is set in /etc/tcud.conf.
  A copy on PATH is used only when the included one is missing.

* Wed Dec 02 2026 Matt Porter <mporter@konsulko.com> - 1.0.0-1
- First release.
