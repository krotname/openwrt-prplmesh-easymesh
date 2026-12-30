#!/usr/bin/env bash
set -euo pipefail

[[ $# -eq 5 ]] || {
    echo "Usage: $0 SDK_DIR APK SHA256SUMS PAYLOAD_MANIFEST EXPECTED_ARCH" >&2
    exit 2
}

sdk=$(readlink -f "$1")
apk_file=$(readlink -f "$2")
checksum_file=$(readlink -f "$3")
payload_manifest=$(readlink -f "$4")
expected_arch="$5"
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
apk_tool="$sdk/staging_dir/host/bin/apk"

[[ -x "$apk_tool" ]] || { echo "OpenWrt apk tool not found: $apk_tool" >&2; exit 1; }
[[ -f "$checksum_file" && -f "$payload_manifest" ]] || {
    echo "Release manifests are missing" >&2
    exit 1
}
case "$expected_arch" in
    aarch64_cortex-a53|aarch64_generic) ;;
    *) echo "Unsupported EXPECTED_ARCH: $expected_arch" >&2; exit 1 ;;
esac

expected_apk_sha256=$(awk '{print $1}' "$checksum_file")
actual_apk_sha256=$(sha256sum "$apk_file")
actual_apk_sha256=${actual_apk_sha256%% *}
[[ "$actual_apk_sha256" == "$expected_apk_sha256" ]] || {
    echo "APK hash mismatch for $apk_file" >&2
    exit 1
}
"$apk_tool" --network=no --allow-untrusted verify "$apk_file"

metadata=$("$apk_tool" adbdump "$apk_file")
grep -q '^  name: prplmesh-stock$' <<<"$metadata"
grep -q '^  version: 6\.3\.1-r1$' <<<"$metadata"
grep -q "^  arch: $expected_arch$" <<<"$metadata"

extract_root=$(mktemp -d)
trap 'rm -rf -- "$extract_root"' EXIT
"$apk_tool" --network=no --allow-untrusted extract \
    --destination "$extract_root" "$apk_file" >/dev/null

cmp -s "$repo_root/package/prplmesh-stock/files/prplmesh.config" \
    "$extract_root/etc/config/prplmesh"
cmp -s "$repo_root/package/prplmesh-stock/files/prplmesh.init" \
    "$extract_root/etc/init.d/prplmesh"
grep -q "option enabled '0'" "$extract_root/etc/config/prplmesh"
grep -q "option ssid 'REPLACE_WITH_SSID'" "$extract_root/etc/config/prplmesh"
grep -q "option key_passphrase 'REPLACE_WITH_A_STRONG_PASSWORD'" \
    "$extract_root/etc/config/prplmesh"

required=(
    opt/prplmesh/bin/beerocks_agent
    opt/prplmesh/bin/beerocks_controller
    opt/prplmesh/bin/beerocks_cli
    opt/prplmesh/bin/beerocks_fronthaul
    opt/prplmesh/bin/ieee1905_transport
    usr/lib/libbpl.so.6.3.0
    usr/lib/libbwl.so.6.3.0
)
for path in "${required[@]}"; do
    [[ -f "$extract_root/$path" ]] || { echo "Missing payload: $path" >&2; exit 1; }
done
# CMake sets VERSION to the upstream release, SOVERSION to its major.
for lib in libbpl libbwl; do
    soname="$lib.so.6"
    [[ $(readlink "$extract_root/usr/lib/$soname") == "$soname.3.0" ]]
    dynamic=$(LC_ALL=C readelf -d "$extract_root/usr/lib/$soname.3.0")
    grep -F "(SONAME)" <<<"$dynamic" | grep -F "[$soname]" >/dev/null
done
readelf -h "$extract_root/opt/prplmesh/bin/beerocks_controller" |
    grep -q 'Machine:.*AArch64'

for name in beerocks_agent.conf beerocks_controller.conf framework_logging.conf; do
    [[ -f "$extract_root/etc/prplmesh/$name" ]]
    [[ $(stat -c '%a' "$extract_root/etc/prplmesh/$name") == 600 ]]
    [[ -L "$extract_root/opt/prplmesh/config/$name" ]]
    [[ $(readlink "$extract_root/opt/prplmesh/config/$name") == "/etc/prplmesh/$name" ]]
done
[[ -f "$extract_root/opt/prplmesh/config/version" ]]
[[ ! -L "$extract_root/opt/prplmesh/config/version" ]]

if find "$extract_root" \( -type f -o -type l \) -printf '%P\n' |
    grep -E '(^|/)(wpad|hostapd|wpa_supplicant)([^/]*)$' >/dev/null; then
    echo "Package contains a forbidden replacement Wi-Fi daemon" >&2
    exit 1
fi

(cd "$extract_root" && find . -type f -print0 | LC_ALL=C sort -z |
    xargs -0 sha256sum) | diff -u "$payload_manifest" -

printf 'PRPLMESH_6_3_1_VERIFY=PASS arch=%s\n' "$expected_arch"
