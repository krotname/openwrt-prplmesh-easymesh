# Revision 2: a controller without a local Wi-Fi agent

The current source recipe builds `prplmesh-stock 6.0.1-r2`. It adds BML access
to a standalone controller and makes the service respect `management_mode`.
`Multi-AP-Controller` starts the IEEE 1905 transport and controller only; it
does not require or start a local agent or use the router's hostapd sockets.
The default combined mode and the agent's existing AX6S radio preflight remain.

When the platform manager is unavailable, BML now connects to the controller's
existing local Unix socket. It accepts standalone mode only after that socket
connection succeeds. Agent/platform operations still require the local agent;
this change does not add a TCP listener or remote authentication bypass.

## Build and installation limits

Use the SDK archive and prerequisites documented in [Revision 1](revision-1.md).
The host Python 3 must also provide PyYAML (`python3-yaml` on Debian).
The existing helper name is retained; on this revision it builds the r2 APK:

```sh
bash scripts/build-revision-1.sh OPENWRT_SDK_ARCHIVE NEW_WORK_DIR 2
```

The helper disables the SDK's select-everything defaults and downloads the
transitive Lua, zlib and cryptodev sources before compiling without a network.
When network isolation is supplied by the container runtime, pass `prepare`
as the fourth argument, then run `make -j2 package/prplmesh-stock/compile` in
the printed SDK directory in a second container with `--network=none`.
Both containers should run as an unprivileged user with bounded resources;
mount only the public build directory, without host credentials or services.

The target remains OpenWrt 25.12.5 `aarch64_cortex-a53`. The v1.0.0 release
asset is the original r1 package. An r2 build is not a universal NanoPi image:
a separate `aarch64_generic` payload needs matching userspace libraries and
ABI checks. Keep the device's existing UCI configuration and init script when
preparing such a payload. Do not start a local mesh agent on a radio assigned
to an independent DIRECT network.

## Verification

`bash tests/verify-recipe.sh` verifies the pinned sources and checks actual
init-script behavior without starting procd. The controller-only test runs
without an agent binary or hostapd; invalid modes and missing prerequisites
must leave every process stopped. Shell scripts are checked by the existing
CI job, with its runner and limits unchanged.

Runtime acceptance also requires a controller-only installation with no
platform-manager socket: BML must connect and return the discovered topology,
the agent must stay stopped, and the independent Wi-Fi and routed traffic
must continue working. A running controller process alone is insufficient.
