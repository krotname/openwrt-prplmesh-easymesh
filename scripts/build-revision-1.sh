#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo "Usage: $0 OPENWRT_SDK_ARCHIVE WORK_DIR [JOBS] [build|prepare]" >&2
    exit 2
}

[[ $# -ge 2 && $# -le 4 ]] || usage

sdk_archive=$1
work_dir=$2
jobs=${3:-2}
mode=${4:-build}
[[ "$mode" == build || "$mode" == prepare ]] || usage
sdk_sha256=0bd25a391256dbe9ad1f9c6f313364b1f9eddcc0e280c829d644034981ad8306
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
package_dir="$repo_root/package/prplmesh-stock"

python3 -c 'import yaml.constructor' || {
    echo "Python 3 with PyYAML is required by the prplMesh TLVF generator" >&2
    exit 1
}

[[ -f "$sdk_archive" ]] || { echo "SDK archive not found: $sdk_archive" >&2; exit 1; }
[[ ! -e "$work_dir" ]] || { echo "WORK_DIR already exists: $work_dir" >&2; exit 1; }
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS must be a positive integer" >&2; exit 1; }

sdk_archive=$(readlink -f "$sdk_archive")
work_dir=$(readlink -m "$work_dir")
printf '%s  %s\n' "$sdk_sha256" "$sdk_archive" | sha256sum -c -

mkdir -p "$work_dir"
zstd -dc -- "$sdk_archive" | tar -xf - -C "$work_dir"
mapfile -t sdk_roots < <(find "$work_dir" -mindepth 1 -maxdepth 1 -type d -print)
[[ ${#sdk_roots[@]} -eq 1 ]] || { echo "Unexpected SDK archive layout" >&2; exit 1; }
sdk=${sdk_roots[0]}

cd "$sdk"
./scripts/feeds update base
for dependency in libjson-c libnl libubox lua openssl ubus uci zlib cryptodev-linux; do
    ./scripts/feeds install -p base "$dependency"
done
cp -a -- "$package_dir" package/prplmesh-stock

cat > .config <<'CONFIG'
# CONFIG_ALL is not set
# CONFIG_ALL_NONSHARED is not set
# CONFIG_ALL_KMODS is not set
# CONFIG_SIGNED_PACKAGES is not set
CONFIG_TARGET_mediatek=y
CONFIG_TARGET_mediatek_mt7622=y
CONFIG_PACKAGE_prplmesh-stock=m
CONFIG
make defconfig
grep -qxF 'CONFIG_PACKAGE_prplmesh-stock=m' .config

make package/libjson-c/download \
     package/libnl/download \
     package/libubox/download \
     package/lua/download \
     package/zlib/download \
     package/cryptodev-linux/download \
     package/openssl/download \
     package/ubus/download \
     package/uci/download \
     package/prplmesh-stock/download

if [[ "$mode" == prepare ]]; then
    printf 'PREPARED_SDK=%s\n' "$sdk"
    echo 'Run make -j<JOBS> package/prplmesh-stock/compile inside a container with --network=none.'
    exit 0
fi

command -v unshare >/dev/null
unshare -n make -j"$jobs" package/prplmesh-stock/compile

mapfile -t artifacts < <(find bin/packages -type f \
    -name 'prplmesh-stock-6.0.1-r2.apk' -print | sort)
[[ ${#artifacts[@]} -eq 1 ]] || {
    echo "Expected one current-recipe APK, got ${#artifacts[@]}" >&2
    exit 1
}

printf 'BUILD_NETWORK=disabled-during-compile\n'
printf 'ARTIFACT=%s\n' "${artifacts[0]}"
sha256sum "${artifacts[0]}"
