# nv_tcu_demuxer

The packages include NVIDIA's `nv_tcu_demuxer` and its license from the
Jetson Linux R39.2.2 BSP. These two files are not in git and are not MIT.
`fetch.sh` gets them from the BSP before a package build:

- `nv_tcu_demuxer`, from `Linux_for_Tegra/tools/demuxer/`
- `Tegra_Software_License_Agreement-Tegra-Linux.txt`, from `Linux_for_Tegra/`

```
nvidia/fetch.sh                          # download the BSP (about 1.2 GB)
nvidia/fetch.sh /path/to/Jetson_Linux_R39.2.2_aarch64.tbz2
```

`SHA256SUMS` holds the checksum of each file. `fetch.sh` fails if a file does
not match, and the package builds check the files again. Do not change, strip
or rebuild `nv_tcu_demuxer`: the license permits distribution of the binary
only without modification, together with the license text.

The R39.2.0 and R39.2.1 BSPs have the same two files.
