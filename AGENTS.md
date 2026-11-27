# Project source layout

- Keep maintained design HDL under `rtl/` in the appropriate functional subdirectory.
- Keep testbenches under `sim/`; maintained test input data under `sim/data/`.
- Keep Vivado IP configurations under `ip/<module>/<module>.xci` (or `.xcix`).
- Create IP with `k7_create_ip <vlnv> <module>` after sourcing
  `scripts/configure_layout.tcl` in the open project. Do not use the default
  `build/k7_clean.srcs/sources_1/ip` location.
- Keep constraints under `constraints/`, initialization/coefficients under `data/`,
  and reusable Tcl/PowerShell/batch scripts under `scripts/`.
- `build/` and `temp/` contain disposable output only. Never put the only copy
  of a maintained source/configuration there. IP generated HDL is output, not RTL.
- Source `scripts/configure_layout.tcl` after adding files or IP. It registers
  canonical sources and checks their locations. Keep the rebuild flow usable.
- Do not relocate sources by merely moving files: update the active project and
  verify references. Preserve IP user parameters and existing user changes.
- Per the user's explicit preference, `scripts/` and `reports/` remain local and
  must not be tracked or uploaded to Git. Keep their working files on disk.
  Do not claim a clone includes these local helper/rebuild scripts.
