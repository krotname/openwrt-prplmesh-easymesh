# Revision 3: standalone-controller rebuild with dual-arch artifacts

Revision 3 rebuilds `prplmesh-stock 6.0.1-r3` from the merged `origin/main`
(standalone-controller BML fix) without the competing platform-only agent
workaround. The controller-only behavior is unchanged from Revision 2:

- `Multi-AP-Controller` starts IEEE 1905 transport and controller only, with
  no local `beerocks_agent` and no hostapd dependency.
- BML connects to the running local controller UDS when no platform manager
  is present, and fails honestly for agent/platform-only APIs.
- Combined and agent modes keep the existing radio preflight.

What changed since Revision 2:

- Removed `package/prplmesh-stock/patches/120-controller-only-platform.patch`.
- Kept `120-standalone-controller-bml.patch` from `origin/main`.
- `PKG_RELEASE` 2 to 3, `PRPLMESH_REVISION` to `stock-openwrt-public-3`.
- Dual-arch reproducible build (`mediatek/mt7622`, `aarch64_cortex-a53`;
  `rockchip/armv8`, `aarch64_generic`) via `scripts/build-revision-2.sh`
  prepare/compile split under systemd transient units.
- Install guides reference the `6.0.1-r3` APK names.

Verification is `bash tests/verify-recipe.sh` plus
`bash tests/controller-mode.sh`, patch fuzz check, shellcheck, and the
per-arch `collect-dist.sh` / `verify-revision-2.sh` artifact checks (now
expecting `6.0.1-r3`).

Build helpers now pass compile arguments directly, reject paths escaping the
isolated task directory, and report the network self-check explicitly. SDK
defaults for building every package and kernel module are disabled.
`collect-dist.sh` accepts only a new direct child of the task root and retains
existing files. Its safety regression test runs in the recipe checks.
# Configuration updates

Runtime `.conf` files live in `/etc/prplmesh`, where APK preserves local
changes. Their historical paths under `/opt/prplmesh/config` are symbolic
links. The pre-install hook migrates regular files from older packages
without replacing existing `/etc` settings. The build `version` file stays
in `/opt` and updates with the package. A real R28S reinstall reproduced
loss of a harmless custom comment before this fix; migration and native
reinstall acceptance cover the correction.
