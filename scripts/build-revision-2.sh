#!/usr/bin/env bash
set -euo pipefail

# FORCE=1 is exported so that every make invocation below — including the ones
# spawned internally by ./scripts/feeds (a command-line VAR=val does not reach
# those fresh top-level makes, but an exported variable does) — runs
# non-interactively. It does not replace the real ncurses development headers,
# which the builder must have installed (OpenWrt 25.12.5 still checks them).
export FORCE=1

usage() {
    echo "Usage: $0 OPENWRT_SDK_ARCHIVE WORK_DIR [JOBS]" >&2
    exit 2
}

[[ $# -ge 2 && $# -le 3 ]] || usage

sdk_archive=$1
work_dir=$2
jobs=${3:-2}
mediatek_sha256=0bd25a391256dbe9ad1f9c6f313364b1f9eddcc0e280c829d644034981ad8306
rockchip_sha256=59194a023968398af64bfa7d8bc3eac322641f6dc9cdbade28a4d9dd41866eba
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
package_dir="$repo_root/package/prplmesh-stock"

[[ -f "$sdk_archive" ]] || { echo "SDK archive not found: $sdk_archive" >&2; exit 1; }
[[ ! -e "$work_dir" ]] || { echo "WORK_DIR already exists: $work_dir" >&2; exit 1; }
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS must be a positive integer" >&2; exit 1; }

case "$sdk_archive" in
    *mediatek-mt7622*)
        sdk_sha256="$mediatek_sha256"
        expected_arch="aarch64_cortex-a53"
        ;;
    *rockchip-armv8*)
        sdk_sha256="$rockchip_sha256"
        expected_arch="aarch64_generic"
        ;;
    *)
        echo "Unsupported SDK archive name: $sdk_archive" >&2
        exit 1
        ;;
esac

sdk_archive=$(readlink -f "$sdk_archive")
work_dir=$(readlink -m "$work_dir")
actual_sdk_sha256=$(sha256sum "$sdk_archive")
actual_sdk_sha256=${actual_sdk_sha256%% *}
[[ "$actual_sdk_sha256" == "$sdk_sha256" ]] || {
    echo "SDK hash mismatch for $sdk_archive" >&2
    echo "expected $sdk_sha256" >&2
    echo "actual   $actual_sdk_sha256" >&2
    exit 1
}

mkdir -p "$work_dir"
zstd -dc -- "$sdk_archive" | tar -xf - -C "$work_dir"
mapfile -t sdk_roots < <(find "$work_dir" -mindepth 1 -maxdepth 1 -type d -print)
[[ ${#sdk_roots[@]} -eq 1 ]] || { echo "Unexpected SDK archive layout" >&2; exit 1; }
sdk=${sdk_roots[0]}

cd "$sdk"
./scripts/feeds update base
for dependency in libjson-c libnl libubox openssl ubus uci; do
    ./scripts/feeds install -p base "$dependency"
done
cp -a -- "$package_dir" package/prplmesh-stock

# Exported FORCE=1 (see top of file) lets every make run non-interactively.
# Package compile (defconfig + non-interactive build) does not need ncurses;
# networking is disabled for compilation via an unprivileged user+network
# namespace below (plain -n requires privilege; -Un works for non-root).
make FORCE=1 defconfig
sed -i -e '/^CONFIG_PACKAGE_prplmesh-stock=/d' \
       -e '/^# CONFIG_PACKAGE_prplmesh-stock is not set$/d' .config
printf 'CONFIG_PACKAGE_prplmesh-stock=m\n' >> .config
make FORCE=1 defconfig
grep -qxF 'CONFIG_PACKAGE_prplmesh-stock=m' .config

make FORCE=1 package/libjson-c/download \
     package/libnl/download \
     package/libubox/download \
     package/openssl/download \
     package/ubus/download \
     package/uci/download \
     package/prplmesh-stock/download

# Pre-fetch the implicit compile chain (toolchain + kernel headers) while the
# network is still available: package/prplmesh-stock/compile builds them first
# and would otherwise try to download inside the network-disabled namespace.
make FORCE=1 package/toolchain/download \
     package/kernel/linux/download

command -v sudo >/dev/null
command -v iptables >/dev/null
# Compile phase must run with external egress already blocked (see
# scripts/netguard-iptables.sh): the SDK's own fakeroot daemon talks TCP to
# 127.0.0.1, so a network namespace with the loopback down breaks packaging,
# and this builder drops all capabilities inside unprivileged user namespaces
# (loopback cannot be brought up there). The caller installs the temporary
# per-UID iptables guard and exports PRPLMESH_NETGUARD=iptables; the compile
# itself stays fully unprivileged.
[[ "${PRPLMESH_NETGUARD:-}" == "iptables" ]] || {
    echo 'Network guard not active: run scripts/netguard-iptables.sh on first' >&2
    exit 1
}
sudo -n iptables -C OUTPUT -m owner --uid-owner "$(id -un)" ! -o lo -j REJECT \
    >/dev/null 2>&1 || {
    echo 'Expected iptables netguard rule is missing' >&2
    exit 1
}
make FORCE=1 -j"$jobs" package/prplmesh-stock/compile

mapfile -t artifacts < <(find bin/packages -type f \
    -name 'prplmesh-stock-6.0.1-r2.apk' -print | sort)
[[ ${#artifacts[@]} -eq 1 ]] || {
    echo "Expected one Revision 2 APK, got ${#artifacts[@]}" >&2
    exit 1
}

printf 'BUILD_NETWORK=disabled-during-compile\n'
printf 'EXPECTED_ARCH=%s\n' "$expected_arch"
printf 'ARTIFACT=%s\n' "${artifacts[0]}"
sha256sum "${artifacts[0]}"
