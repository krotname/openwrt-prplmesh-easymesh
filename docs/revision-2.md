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
only `ieee1905_transport` + `beerocks_controller` and the backhaul interface,
and `start_service` does not start `beerocks_agent` and does not require
hostapd sockets or `mandatory_interfaces`. Any other `management_mode` keeps
the previous controller+agent preflight (agent binary, `mandatory_interfaces`
and hostapd sockets).

## Build

On a Linux builder with Bash, Git, GNU Make, `zstd`, `sudo`/`iptables` (for the
temporary per-UID egress guard) and the normal
OpenWrt SDK prerequisites installed (including the ncurses development
headers — the SDK `feeds install` step runs a host prerequisite check that
`FORCE=1` does not bypass in OpenWrt 25.12.5):

```sh
./scripts/build-revision-2.sh openwrt-sdk-25.12.5-mediatek-mt7622_gcc-14.3.0_musl.Linux-x86_64.tar.zst build-output-mediatek 2
./scripts/build-revision-2.sh openwrt-sdk-25.12.5-rockchip-armv8_gcc-14.3.0_musl.Linux-x86_64.tar.zst build-output-rockchip 2
```

Each script checks its SDK hash, obtains the exact feed revisions pinned by the
SDK and downloads all source archives, including the implicit toolchain and
kernel chain. The compile phase then runs with external egress blocked by a
temporary per-UID firewall guard (`scripts/netguard-iptables.sh on`,
loopback stays allowed: the SDK's own fakeroot daemon needs TCP to
127.0.0.1, and this class of builder drops all capabilities inside
unprivileged user namespaces, so a network namespace with the loopback down
cannot package). The build script refuses to compile unless the guard is
active (`PRPLMESH_NETGUARD=iptables` plus a live rule check); the compile
itself stays fully unprivileged. `FORCE=1` is
exported so every `make` invocation — including the ones spawned internally
by `./scripts/feeds` — inherits it; it does not replace the real ncurses
development headers above.
The package recipe separately verifies the prplMesh archive, hostapd archive,
unmodified `wpa_ctrl.c` and patched `wpa_ctrl.c` hashes.

## Verify

```sh
./scripts/verify-revision-2.sh build-output-mediatek/openwrt-sdk-* prplmesh-stock-6.0.1-r2.apk SHA256SUMS-mediatek prplmesh-stock-6.0.1-r2-mediatek.files.sha256 aarch64_cortex-a53
./scripts/verify-revision-2.sh build-output-rockchip/openwrt-sdk-* prplmesh-stock-6.0.1-r2.apk SHA256SUMS-rockchip prplmesh-stock-6.0.1-r2-rockchip.files.sha256 aarch64_generic
```

Verification checks the release SHA-256, APK integrity, package name, version
`6.0.1-r2`, expected architecture, exact disabled template configuration,
required payload, absence of replacement Wi-Fi daemons and every extracted-file
hash.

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
