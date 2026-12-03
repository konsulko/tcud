Name:           tcud
Version:        1.0.0
Release:        1%{?dist}
Summary:        Stable console paths for NVIDIA Jetson TOPO debug ports
License:        MIT
URL:            https://github.com/konsulko/tcud
Source0:        %{url}/archive/v%{version}/%{name}-%{version}.tar.gz
BuildArch:      noarch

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
a symlink for each console under /dev/topo/<serial>/. nv_tcu_demuxer is not
included; install it from Linux_for_Tegra/tools/demuxer/ in the Jetson Linux
BSP.

%prep
%autosetup

%build
%make_build LIBEXECDIR=%{_libexecdir}

%install
%make_install LIBEXECDIR=%{_libexecdir} UNITDIR=%{_unitdir} \
    UDEVRULESDIR=%{_udevrulesdir} SYSCONFDIR=%{_sysconfdir}

%check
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
%license LICENSE
%doc README.md docs/
%config(noreplace) %{_sysconfdir}/tcud.conf
%{_libexecdir}/tcud/
%{_unitdir}/tcud@.service
%{_udevrulesdir}/99-tcud.rules

%changelog
* Wed Dec 02 2026 Matt Porter <mporter@konsulko.com> - 1.0.0-1
- First release.
