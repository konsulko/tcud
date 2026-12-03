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
includes its distribution, for example `tcud_1.0.1_debian-13_amd64.deb`, because
the udev and systemd paths differ between distributions.

## Add or remove a distribution

Change the image list in two places: the `package` matrix in
`.github/workflows/ci.yml`, and `IMAGES` in `tests/build-packages.sh`. Update
the file table in `README.md`. To run the VM test on a new Fedora release,
change the `gadget` matrix; `tests/gadget/vm.sh` finds the cloud image for any
Fedora release number.

## Update nv_tcu_demuxer

The BSP release is in `nvidia/fetch.sh` (`BSP` and `URL`). For a new release:

1. Change `BSP` and `URL` in `nvidia/fetch.sh`.
2. Extract the two files from the new BSP tarball into `nvidia/`, and update
   `nvidia/SHA256SUMS`:

   ```
   tar -xjf Jetson_Linux_<release>_aarch64.tbz2 \
       Linux_for_Tegra/tools/demuxer/nv_tcu_demuxer \
       Linux_for_Tegra/Tegra_Software_License_Agreement-Tegra-Linux.txt
   cp Linux_for_Tegra/tools/demuxer/nv_tcu_demuxer \
       Linux_for_Tegra/Tegra_Software_License_Agreement-Tegra-Linux.txt nvidia/
   cd nvidia && sha256sum nv_tcu_demuxer Tegra_Software_License_Agreement-Tegra-Linux.txt > SHA256SUMS
   ```

3. Update the release in `nvidia/README.md`, the `Comment:` in
   `debian/copyright` and the License section of `README.md`. If the license
   text changed, copy it into the `NVIDIA-Driver-License` paragraph of
   `debian/copyright`.

The CI cache key includes `SHA256SUMS` and `fetch.sh`, so the next run
downloads the new BSP.
