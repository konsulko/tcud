# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Konsulko Group
NAME          = tcud
VERSION       = $(shell sed -n 's/^Version:[[:space:]]*//p' fedora/$(NAME).spec)

PREFIX       ?= /usr
SYSCONFDIR   ?= /etc
LIBEXECDIR   ?= $(PREFIX)/libexec
UNITDIR      ?= $(shell pkg-config --variable=systemdsystemunitdir systemd 2>/dev/null || echo $(PREFIX)/lib/systemd/system)
UDEVRULESDIR ?= $(shell pkg-config --variable=udevdir udev 2>/dev/null || echo $(PREFIX)/lib/udev)/rules.d
DOCDIR       ?= $(PREFIX)/share/doc/$(NAME)

all: src/tcud@.service

src/tcud@.service: src/tcud@.service.in
	sed -e 's|@LIBEXECDIR@|$(LIBEXECDIR)|g' $< > $@

# NVIDIA's binary and license are not in git. Get them before a package build.
fetch:
	nvidia/fetch.sh

install: all
	install -D -m 0755 src/tcud $(DESTDIR)$(LIBEXECDIR)/tcud/tcud
	install -D -m 0755 nvidia/nv_tcu_demuxer $(DESTDIR)$(LIBEXECDIR)/tcud/nv_tcu_demuxer
	install -D -m 0644 src/tcud@.service $(DESTDIR)$(UNITDIR)/tcud@.service
	install -D -m 0644 src/99-tcud.rules $(DESTDIR)$(UDEVRULESDIR)/99-tcud.rules
	install -D -m 0644 src/tcud.conf $(DESTDIR)$(SYSCONFDIR)/tcud.conf

check: all
	shellcheck nvidia/fetch.sh src/tcud tests/*.sh tests/fake-demuxer tests/gadget/*.sh debian/postinst debian/prerm debian/postrm
	tests/run-helper-tests.sh

# Set a new version in both packaging files: make release-prep NEW=1.0.1
release-prep:
	@test -n "$(NEW)" || { echo "usage: make release-prep NEW=x.y.z" >&2; exit 1; }
	sed -i -e 's/^Version:\([[:space:]]*\).*/Version:\1$(NEW)/' \
	       -e 's/^Release:\([[:space:]]*\).*/Release:\11%{?dist}/' \
	       -e '/^%changelog/a * '"$$(LC_ALL=C date '+%a %b %d %Y')"' Matt Porter <mporter@konsulko.com> - $(NEW)-1\n- Release $(NEW).\n' \
	       fedora/$(NAME).spec
	{ printf '%s (%s) unstable; urgency=medium\n\n  * Release %s.\n\n -- Matt Porter <mporter@konsulko.com>  %s\n\n' \
	       $(NAME) $(NEW) $(NEW) "$$(LC_ALL=C date -R)"; cat debian/changelog; } > debian/changelog.new
	mv debian/changelog.new debian/changelog
	@echo "Version set to $(NEW). Commit, then tag v$(NEW)."

dist:
	git archive --format=tar.gz --prefix=$(NAME)-$(VERSION)/ -o $(NAME)-$(VERSION).tar.gz HEAD

clean:
	rm -f src/tcud@.service $(NAME)-*.tar.gz

.PHONY: all fetch install check release-prep dist clean
