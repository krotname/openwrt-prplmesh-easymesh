# Revision 7 · v1.2.1

OpenWrt 25.12.5, prplMesh 6.0.1-r7. The two targets have different packages.

| Hardware | Package architecture |
| --- | --- |
| NanoPi R28S | aarch64_generic |
| Xiaomi AX6S | aarch64_cortex-a53 |

Use the [release files](https://github.com/krotname/openwrt-prplmesh-easymesh/releases/tag/v1.2.1)
and the matching SHA256SUMS file. On a fresh NanoPi with external recovery access:

```sh
arch=aarch64_generic
url=https://github.com/krotname/openwrt-prplmesh-easymesh/releases/download/v1.2.1
pkg=prplmesh-stock-6.0.1-r7-$arch.apk
wget "$url/$pkg" && wget "$url/SHA256SUMS-$arch" &&
sha256sum -c "SHA256SUMS-$arch" &&
apk --no-network --allow-untrusted --simulate add "./$pkg"
```

Check the plan and release digest before installing with the same command without
`--simulate`. The default configuration is disabled. Keep the active UCI settings
on upgrades. Arrange independent recovery before interrupting a live controller.
Earlier installation examples pin historical files. Use matching checksums and
do not mix revisions.

The standalone controller answers wired topology queries. When a tracked bridge
loses its socket and a link-up notification is missed, forwarding probes locally
on demand. A failed attempt waits 1, 2, 4, 8, 16, 32 and then 60 seconds. A link-up
event can recover immediately. Retired member ports are never polled. A successful
bind refreshes the bridge address and resets the delay. This does not change the
firmware, LED or discovery timers of third-party access points.

Run `bash tests/verify-recipe.sh` and ShellCheck before building both SDK targets.
The compatibility verifier dispatches current MediaTek APKs to the full verifier.
Both verification paths reject files and symbolic links named like replacement
Wi-Fi daemons. The digest inventory covers regular files.

Optional SSID policy entries are skipped before the controller reserves a TLV child.
The stock build also skips unavailable data-model writes and treats normal BML
station visits as debug events.

A successful client capability report with no association frame generates a
warning. The controller preserves prior capabilities and skips the empty list.
Association events still trigger client queries without a management data model.
