# Installing `prplmesh-stock` on OpenWrt

[v6.3.2 · OpenWrt 25.12.5 · prplmesh-stock 6.3.2-r1 · prplMesh 6.3.0](release-6.3.2.md)

**[Install or upgrade from 6.3.1-r1 or 6.0.1-r7](release-6.3.2.md#upgrade).** The examples below document AX6S v1.0.0 and NanoPi R28S v1.1.0. Do not use their download or install commands for v6.3.2.

## Archive: v1.0.0 and v1.1.0

**[Russian version](install-ru.md)** · **[Release v1.0.0](https://github.com/krotname/openwrt-prplmesh-easymesh/releases/tag/v1.0.0)** · **[Reproducible build](revision-1.md)**

This guide installs the published package without replacing OpenWrt's existing
`wpad`, `hostapd` or `wpa_supplicant`. The package is disabled after
installation. Configure and validate it before the first start.

## 1. Compatibility gate

The v1.0.0 binary has been built and tested on this controller only:

| Item | Supported release binary |
|---|---|
| Router | Xiaomi/Redmi Router AX6S |
| OpenWrt target | `mediatek/mt7622` |
| Package architecture | `aarch64_cortex-a53` |
| Tested firmware | OpenWrt `25.12.5`, Linux `6.12.94` |
| Required AP control sockets | `/var/run/hostapd/wl0-ap0` and `/var/run/hostapd/wl1-ap0` |
| Default LAN bridge | `br-lan` |

OpenWrt 25.12 and newer use APK. OpenWrt 24.10 and older use OPKG, so the
published `.apk` cannot be installed there. Do not treat the presence of APK
on a development snapshot, or a matching CPU name on another router, as proof
of compatibility. Rebuild with the matching SDK and test the result instead.
See the official [OpenWrt APK guide](https://openwrt.org/docs/guide-user/additional-software/apk)
and [25.12 release notes](https://openwrt.org/releases/25.12/notes-25.12.0).

Use a wired management connection and keep physical recovery access while
performing the first start. Run these read-only checks:

```sh
ubus call system board
. /etc/os-release
printf 'release=%s target=%s\n' "$VERSION_ID" "$OPENWRT_BOARD"
apk --print-arch
uci show wireless
ls -l /var/run/hostapd/
uci -q get network.lan.device
```

Stop if the model, target, release or architecture differs. The current init
script also checks the two socket names shown in the table. If the LAN bridge,
wireless UCI sections or socket names differ, use the build recipe to make and
test a target-specific package; do not guess the mapping on a remote router.

## 2. Create and verify an off-device backup

Follow OpenWrt's official [backup and restore guide](https://openwrt.org/docs/guide-user/troubleshooting/backup_restore).
On the router:

```sh
umask 077
BACKUP="/tmp/backup-${HOSTNAME}-before-prplmesh-$(date +%Y%m%d-%H%M%S).tar.gz"
sysupgrade -b "$BACKUP"
tar -tzf "$BACKUP" >/dev/null
sha256sum "$BACKUP"
printf 'backup=%s\n' "$BACKUP"
```

Copy the printed path to another machine before continuing:

```sh
scp root@ROUTER_LAN_ADDRESS:/tmp/backup-ROUTER-before-prplmesh-TIMESTAMP.tar.gz .
tar -tzf backup-ROUTER-before-prplmesh-TIMESTAMP.tar.gz >/dev/null
sha256sum backup-ROUTER-before-prplmesh-TIMESTAMP.tar.gz
```

If a recent OpenSSH client cannot use the router's SCP server, repeat the copy
with `scp -O`, as noted in the OpenWrt guide. Compare the off-device SHA-256
with the value printed on the router. Do not continue if the archive cannot be
listed or the hashes differ. A backup left only under `/tmp` is not a recovery
copy.

## 3. Download and verify the package

The following commands pin the documented v1.0.0 artifact rather than an
unknown future `latest` release:

```sh
cd /tmp
wget -O prplmesh-stock-6.0.1-r1.apk \
  https://github.com/krotname/openwrt-prplmesh-easymesh/releases/download/v1.0.0/prplmesh-stock-6.0.1-r1.apk
wget -O SHA256SUMS \
  https://github.com/krotname/openwrt-prplmesh-easymesh/releases/download/v1.0.0/SHA256SUMS
sha256sum -c SHA256SUMS
```

Expected APK SHA-256 for v1.0.0:

```text
6d398614bac7c1c3a5ad42edaf0f9638ce9999e1ea9877e232e81b2bc0f99ddf
```

Do not use `--allow-untrusted` until the checksum reports `OK`.

## 4. Install, but do not start

Refresh only the configured package indexes and install the verified local
artifact. APK may obtain missing dependencies from the configured official
OpenWrt feeds:

```sh
cat /etc/apk/repositories.d/distfeeds.list
apk update
apk add --allow-untrusted ./prplmesh-stock-6.0.1-r1.apk
apk list -I 'prplmesh-stock'
uci -q get prplmesh.config.enabled
```

The last command must print `0`. If all dependencies are already installed and
an entirely offline installation is required, the tested alternative is:

```sh
apk --network=no --allow-untrusted add ./prplmesh-stock-6.0.1-r1.apk
```

Do not run `apk upgrade`; OpenWrt explicitly warns against blind package-wide
upgrades.

## 5. Map the local configuration

Inspect the real radio sections and hostapd sockets again, then edit
`/etc/config/prplmesh`:

```sh
uci show wireless
ubus list 'hostapd.*'
ls -l /var/run/hostapd/
vi /etc/config/prplmesh
```

Before enabling the service, verify all of the following:

- all three `REPLACE_WITH_SSID` values are replaced with the same intended
  SSID;
- `key_passphrase` and both BSS-profile `key` values are replaced with the
  intended passphrase;
- `backhaul_wire_iface` is the actual LAN bridge (`br-lan` in the tested
  build);
- `mandatory_interfaces` names the two real AP interfaces;
- each `wifi-device` section has the correct `hostap_iface`,
  `hostap_iface_steer_vaps`, `wireless_section` and `wireless_device` mapping;
- the 2.4/5 GHz profile uses the desired security policy and the 6 GHz profile
  uses SAE;
- `enabled` remains `0` while checking the file.

The public template deliberately contains no real SSID or passphrase. Do not
publish the configured file.

Run the local validation gate:

```sh
if grep -n 'REPLACE_WITH' /etc/config/prplmesh; then
    echo 'STOP: unresolved placeholders remain'
    exit 1
fi
test -S /var/run/hostapd/wl0-ap0
test -S /var/run/hostapd/wl1-ap0
uci -q show prplmesh
uci changes prplmesh
uci commit prplmesh
```

If either socket test fails, leave the service disabled. The packaged init
script will also refuse to start.

## 6. Controlled first start

Start only from the wired session:

```sh
uci set prplmesh.config.enabled='1'
uci commit prplmesh
/etc/init.d/prplmesh enable
/etc/init.d/prplmesh start
sleep 5
/etc/init.d/prplmesh status
ps w | grep -E '[i]eee1905_transport|[b]eerocks_(controller|agent)'
logread -e prplmesh | tail -n 100
```

Accept the deployment only if all of these are true:

- the wired management session and the normal LAN gateway remain reachable;
- `ieee1905_transport`, `beerocks_controller` and `beerocks_agent` remain
  running without a restart loop;
- the existing `wpad`/hostapd-managed APs remain up;
- each expected EasyMesh agent appears as a distinct active node;
- Ethernet, not a wireless repeater path, is reported for each wired agent;
- the exact SSID/security profile is correct on every intended band;
- unrelated wired clients and services on the shared LAN remain reachable.

These are deployment checks, not claims that 802.11r/FT, MLO or lossless
roaming is active. Test those features separately on every participating AP and
client.

## 7. Stop, remove or roll back

To stop the new service while retaining the package and configuration:

```sh
uci set prplmesh.config.enabled='0'
uci commit prplmesh
/etc/init.d/prplmesh stop
/etc/init.d/prplmesh disable
```

To uninstall it:

```sh
apk del prplmesh-stock
```

Check whether `/etc/config/prplmesh` was retained as a modified configuration
file. Delete it only if it is no longer needed. If the radios do not return to
their previous runtime state after stopping prplMesh, reload wireless from the
wired session:

```sh
wifi reload
```

The full `sysupgrade -r` restore path replaces system configuration and
requires a reboot. Use it only as a recovery operation, from the verified
off-device archive, following the official OpenWrt backup/restore procedure.

## Appendix A. NanoPi R28S controller-only (v1.1.0)

[Revision 4](revision-4.md) fixes wired topology replies in controller-only mode. The commands below remain pinned to v1.1.0 for reproducibility.

This appendix covers the FriendlyElec NanoPi R28S as a wired EasyMesh
controller for the existing Mercusys nodes. The AX6S sections above are
unchanged and still describe the v1.0.0 `aarch64_cortex-a53` artifact.
The R28S has no Wi-Fi of its own: it runs the controller, never the agent,
and never replaces `wpad`, `hostapd` or `wpa_supplicant` (there are none to
replace on this target).

### A.1. Compatibility gate

| Item | Supported release binary |
|---|---|
| Router | FriendlyElec NanoPi R28S (`friendlyelec,nanopi-r28s`) |
| OpenWrt target | `rockchip/armv8` |
| Package architecture | `aarch64_generic` |
| Firmware line | FriendlyWrt/OpenWrt `25.12.5` series |
| Required backhaul | wired `br-lan` |
| Required mode | `option management_mode 'Multi-AP-Controller'` |

Do not install the `aarch64_generic` binary on the AX6S or any other
router, architecture, OpenWrt release or development snapshot. Use a wired
management connection and keep physical recovery access. Run these
read-only checks first:

```sh
ubus call system board
. /etc/os-release
printf 'release=%s target=%s\n' "$VERSION_ID" "$OPENWRT_BOARD"
apk --print-arch
uci show network | grep -E 'device|ports'
ip link show br-lan
ls /var/run/hostapd/ 2>/dev/null || echo 'no hostapd (expected)'
```

Stop if the board name, target, release or architecture differs. The R28S
must show `aarch64` from `apk --print-arch` and an existing `br-lan`;
an empty or missing `/var/run/hostapd/` is the expected controller-only
state, not an error.

### A.2. Backup

Same off-device procedure as section 2, executed on the R28S, with the
archive copied to another machine and the SHA-256 compared before
continuing. A backup left only under `/tmp` is not a recovery copy.

### A.3. Download and verify

The following commands pin the documented v1.1.0 artifact (not `latest`):

```sh
cd /tmp
wget -O prplmesh-stock-6.0.1-r3-aarch64_generic.apk \
  https://github.com/krotname/openwrt-prplmesh-easymesh/releases/download/v1.1.0/prplmesh-stock-6.0.1-r3-aarch64_generic.apk
wget -O SHA256SUMS-aarch64_generic \
  https://github.com/krotname/openwrt-prplmesh-easymesh/releases/download/v1.1.0/SHA256SUMS-aarch64_generic
sha256sum -c SHA256SUMS-aarch64_generic
```

Expected APK SHA-256 for v1.1.0 (`aarch64_generic`):

```text
b902f819f02cfe9b10f59aef1c229ff5a66a5c2db315f7566da2af8841e76491
```

Do not use `--allow-untrusted` until the checksum reports `OK`.

### A.4. Install, but do not start

```sh
cat /etc/apk/repositories.d/distfeeds.list
apk update
apk add --allow-untrusted ./prplmesh-stock-6.0.1-r3-aarch64_generic.apk
apk list -I 'prplmesh-stock'
uci -q get prplmesh.config.enabled
```

The last command must print `0`. Fully offline alternative:

```sh
apk --network=no --allow-untrusted add ./prplmesh-stock-6.0.1-r3-aarch64_generic.apk
```

Do not run `apk upgrade`.

### A.5. Controller-only mapping

Edit `/etc/config/prplmesh` (controller-only: wired backhaul,
platform-manager-only agent, no hostapd sockets, no `mandatory_interfaces`):

```sh
uci set prplmesh.config.management_mode='Multi-AP-Controller'
uci set prplmesh.config.backhaul_wire_iface='br-lan'
uci delete prplmesh.config.mandatory_interfaces 2>/dev/null || true
vi /etc/config/prplmesh
```

Replace every `REPLACE_WITH_SSID`, `key_passphrase` and BSS-profile `key`
placeholder with the intended values, then run the validation gate:

```sh
if grep -n 'REPLACE_WITH' /etc/config/prplmesh; then
    echo 'STOP: unresolved placeholders remain'
    exit 1
fi
uci -q show prplmesh
uci changes prplmesh
uci commit prplmesh
```

There is intentionally no `test -S /var/run/hostapd/...` step here: the
R28S has no radios, and the init preflight requires only
`ieee1905_transport`, `beerocks_controller` and the `br-lan` backhaul.

### A.6. Controlled first start

Start only from the wired session:

```sh
uci set prplmesh.config.enabled='1'
uci commit prplmesh
/etc/init.d/prplmesh enable
/etc/init.d/prplmesh start
sleep 5
/etc/init.d/prplmesh status
ps w | grep -E '[i]eee1905_transport|[b]eerocks_(controller|agent)'
ls -l /tmp/beerocks/uds_controller
/opt/prplmesh/bin/beerocks_cli -c bml_nw_map_query
logread -e prplmesh | tail -n 100
```

Controller mode starts transport and controller. The local agent remains
stopped; no platform-manager socket is required. The BML query must connect
through the controller socket and return `BML_RET_OK`.

Accept the deployment only if all of the following are true:

- the wired management session and the normal LAN gateway remain reachable;
- `ieee1905_transport` and `beerocks_controller` remain running without a
  restart loop; `beerocks_agent` remains stopped;
- the existing LAN bridge, DHCP, VLANs/segmentation and management-only
  access are unchanged; previously reachable LAN/DIRECT services answer;
- each expected EasyMesh agent appears as a distinct active node with an
  Ethernet (not wireless repeater) backhaul path;
- the exact SSID/security profile is correct on every intended band of the
  member APs.

These are deployment checks, not claims that 802.11r/FT, MLO or lossless
roaming is active. Physical radio and roaming walk tests are separate and
are reported as not performed unless explicitly executed.

### A.7. Stop, remove or roll back

```sh
uci set prplmesh.config.enabled='0'
uci commit prplmesh
/etc/init.d/prplmesh stop
/etc/init.d/prplmesh disable
```

To uninstall: `apk del prplmesh-stock`. Only one EasyMesh controller may
be active per segment: while the R28S controller is enabled, the AX6S
controller must stay disabled (and vice versa during migration). For full
system recovery use the verified off-device archive with `sysupgrade -r`
as a reboot-required recovery operation.
