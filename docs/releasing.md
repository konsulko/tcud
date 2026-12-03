# Releasing

A release is a `v<version>` tag on `main`. CI builds and tests the packages
for each distribution and attaches them to a GitHub release.

1. Set the version in both packaging files:

   ```
   make release-prep NEW=1.0.1
   ```

   This sets `Version:` in `fedora/tcud.spec` and adds a changelog entry there
   and in `debian/changelog`. Edit the two entries if the release needs more
   than "Release 1.0.1".

2. Commit, push to `main`, and wait for CI to pass.

3. Tag and push the tag:

   ```
   git tag -s v1.0.1 -m "tcud 1.0.1"
   git push origin v1.0.1
   ```

CI checks that the tag, the spec and `debian/changelog` give the same
version, then runs the lint, package and VM jobs. If all pass, the release job
makes the GitHub release with one package per distribution. Each `.deb` name
includes its distribution, for example `tcud_1.0.1_debian-13_all.deb`, because
the udev and systemd paths differ between distributions.

## Add or remove a distribution

Change the image list in two places: the `package` matrix in
`.github/workflows/ci.yml`, and `IMAGES` in `tests/build-packages.sh`. Update
the file table in `README.md`. To run the VM test on a new Fedora release,
change the `gadget` matrix; `tests/gadget/vm.sh` finds the cloud image for any
Fedora release number.
