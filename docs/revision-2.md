# Revision 2 package and reproducible recipe

Revision 2 keeps prplMesh 6.0.1 for stock OpenWrt UCI/nl80211 and adds
controller-only support for the NanoPi R28S while preserving the Xiaomi/Redmi
AX6S controller+agent path.

## Targets

| Target | OpenWrt SDK | Package arch | Role |
|---|---|---|---|
| Xiaomi/Redmi AX6S (`mediatek/mt7622`) | `openwrt-sdk-25.12.5-mediatek-mt7622_gcc-14.3.0_musl.Linux-x86_64.tar.zst` | `aarch64_cortex-a53` | Controller+agent with local radios (`wl0-ap0,wl1-ap0`) |
| FriendlyElec NanoPi R28S (`rockchip/armv8`) | `openwrt-sdk-25.12.5-rockchip-armv8_gcc-14.3.0_musl.Linux-x86_64.tar.zst` | `aarch64_generic` | Controller-only, wired backhaul `br-lan`, no local radios |

SDK hashes:

```text
mediatek/mt7622: 0bd25a391256dbe9ad1f9c6f313364b1f9eddcc0e280c829d644034981ad8306
rockchip/armv8: 59194a023968398af64bfa7d8bc3eac322641f6dc9cdbade28a4d9dd41866eba
```

The service stays disabled after installation and the shipped configuration
still contains only placeholders. The package still does not install or
replace `wpad`, `hostapd` or `wpa_supplicant`.

Controller-only mode is selected with
`option management_mode 'Multi-AP-Controller'` and a wired
`option backhaul_wire_iface 'br-lan'`. In this mode the init preflight checks
`ieee1905_transport` + `beerocks_controller` + `beerocks_agent` and the
backhaul interface, but requires no hostapd sockets and no
`mandatory_interfaces`. `start_service` starts all three processes: with no
radio interfaces and `Multi-AP-Controller` mode the agent runs the platform
manager only (patch `120-controller-only-platform.patch`), without backhaul
and radio slave threads, so the local controller can reach it over BML. Any
other `management_mode` keeps the previous controller+agent preflight (agent
binary, `mandatory_interfaces` and hostapd sockets).

## Build

On a Linux builder with Bash, Git, GNU Make, `zstd` and the normal
OpenWrt SDK prerequisites installed (including the ncurses development
headers — the SDK `feeds install` step runs a host prerequisite check that
`FORCE=1` does not bypass in OpenWrt 25.12.5):

```sh
./scripts/build-revision-2.sh openwrt-sdk-25.12.5-mediatek-mt7622_gcc-14.3.0_musl.Linux-x86_64.tar.zst build-output-mediatek 2 all
./scripts/build-revision-2.sh openwrt-sdk-25.12.5-rockchip-armv8_gcc-14.3.0_musl.Linux-x86_64.tar.zst build-output-rockchip 2 all
```

Each script checks its SDK hash, obtains the exact feed revisions pinned by the
SDK and downloads all source archives, including the implicit toolchain and
kernel chain. The build is split into `prepare` (network allowed) and
`compile` phases: `prepare` extracts the SDK, installs feeds, writes the
defconfig and pre-fetches every download; `compile` runs only
`package/prplmesh-stock/compile` after a loopback/external self-check
(`LOOPBACK=working`, `EXTERNAL_NETWORK=blocked`, non-zero `BUILD_UID`, and a
hard failure when `PRPLMESH_REQUIRE_ISOLATION=1` with reachable egress).
`FORCE=1` is
exported so every `make` invocation — including the ones spawned internally
by `./scripts/feeds` — inherits it; it does not replace the real ncurses
development headers above.
The package recipe separately verifies the prplMesh archive, hostapd archive,
unmodified `wpa_ctrl.c` and patched `wpa_ctrl.c` hashes.

### Isolated build on Black (systemd transient units, no firewall)

On `adler-black-u2` the prepare and compile phases run each in their own
systemd transient unit under `User=krt`, fully unprivileged inside. The only
privileged operation is `sudo -n systemd-run` asking the system manager to
create the namespace. No `iptables`/`nft`/`ufw`, `sysctl`, AppArmor, `unshare`,
`su`/`sudo` inside the build, and no host firewall changes.

```sh
TASK=/tmp/prpl-r28s-<id>
mkdir -p "$TASK/src"
git archive HEAD | tar -x -C "$TASK/src"
./scripts/r28s-isolated-build.sh --id <id> --arch rockchip --task-root "$TASK" --jobs 8
./scripts/r28s-isolated-build.sh --id <id> --arch mediatek --task-root "$TASK" --jobs 8
```

The wrapper uses the reviewed unit class (`PrivateTmp`, `ProtectHome`,
`ProtectSystem=strict`, `NoNewPrivileges`, empty `CapabilityBoundingSet`,
`PrivateDevices`, `BindPaths`/`ReadWritePaths` on the task root,
`BindReadOnlyPaths` on the shared SDK, `WorkingDirectory` in the task root)
plus `PrivateNetwork=yes` for compile only. Compile exports
`PRPLMESH_REQUIRE_ISOLATION=1`, so reachable external egress fails the phase
instead of producing a suspect artifact. The prepare phase additionally
deselects the SDK-default Lua family (`lua`, `lua-examples`, `luac`,
`liblua`, `libubox-lua`, `libuci-lua`, `libubus-lua`) and the OpenSSL engine
offloads (`libopenssl-afalg`, `libopenssl-devcrypto`): OpenWrt builds whole
package directories, so a selected binding or engine variant would pull
`package/utils/lua` respectively `package/feeds/base/cryptodev-linux`
into the compile closure while the network is isolated. The deselect keeps
the runtime set minimal (prplMesh links only against the C libraries), and
prepare still pre-downloads the lua source because the uci/ubus directory
rules reference `liblua` at build time even with the bindings deselected.

## Verify

Collect both APKs, generate per-arch checksums and payload manifests, and
verify each artifact (APK integrity, name, version `6.0.1-r2`, expected
architecture, exact disabled template configuration, required payload,
absence of replacement Wi-Fi daemons and every extracted-file hash):

```sh
./scripts/collect-dist.sh /tmp/prpl-r28s-<id> /tmp/prpl-r28s-<id>/dist
```

which internally runs, per architecture:

```sh
./scripts/verify-revision-2.sh <sdk-dir> <apk> SHA256SUMS-<arch> <apk>.files.sha256 <arch>
```

## Install

Follow the English and Russian installation guides. The AX6S path is unchanged.
The NanoPi R28S path requires the `rockchip/armv8` (`aarch64_generic`)
artifact, `apk --print-arch` reporting `aarch64`, a wired management
connection, an off-device backup, SHA-256 verification, controller-only
mapping (`Multi-AP-Controller`, `br-lan`, no `mandatory_interfaces`, no radio
sections required), controlled first start, acceptance checks and rollback.
Do not install either binary on another router, architecture, OpenWrt release
or development snapshot. Physical radio/roaming walk tests are separate from
protocol/topology acceptance and must be reported separately when not performed.
