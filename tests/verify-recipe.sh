#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
package_dir="$repo_root/package/prplmesh-stock"

grep -qxF 'UPSTREAM_VERSION:=6.3.0' "$package_dir/Makefile"
grep -qF -- "-DPRPLMESH_VERSION=\$(UPSTREAM_VERSION)" "$package_dir/Makefile"
grep -qxF 'PKG_VERSION:=6.3.2' "$package_dir/Makefile"
grep -qxF 'PKG_RELEASE:=1' "$package_dir/Makefile"
grep -qxF 'PKG_HASH:=40503800c34b0836e290922bcf74530093c7e997e59e4f1792c1acbd523d7d54' \
    "$package_dir/Makefile"
grep -qxF 'HOSTAPD_SOURCE_VERSION:=ca266cc24d8705eb1a2a0857ad326e48b1408b20' \
    "$package_dir/Makefile"
grep -qxF 'HOSTAPD_MIRROR_HASH:=59ac677093f524ff98588abd9f33805a336a6e929d6814222f0d784c854f2343' \
    "$package_dir/Makefile"

mapfile -t project_patches < <(find "$package_dir/patches" -maxdepth 1 \
    -type f -name '*.patch' -printf '%f\n' | sort)
[[ ${#project_patches[@]} -eq 8 ]]
[[ ${project_patches[0]} == 100-stock-platform.patch ]]
[[ ${project_patches[1]} == 110-stock-wifi-hardening.patch ]]
[[ ${project_patches[2]} == 120-standalone-controller-bml.patch ]]
[[ ${project_patches[3]} == 130-standalone-wired-topology.patch ]]
[[ ${project_patches[4]} == 140-retired-bridge-ports.patch ]]

[[ ${project_patches[5]} == 150-controller-optional-fields.patch ]]
[[ ${project_patches[6]} == 160-client-report.patch ]]
[[ ${project_patches[7]} == 190-skip-self-on-stale-pid.patch ]]
python3 "$script_dir/stale-pid.py"
python3 "$script_dir/client-report.py"
python3 "$script_dir/bss-fields.py"
config="$package_dir/files/prplmesh.config"
grep -q "option enabled '0'" "$config"
[[ $(grep -c "option ssid 'REPLACE_WITH_SSID'" "$config") -eq 3 ]]
[[ $(grep -c "option key 'REPLACE_WITH_A_STRONG_PASSWORD'" "$config") -eq 2 ]]
[[ $(grep -c "option key_passphrase 'REPLACE_WITH_A_STRONG_PASSWORD'" "$config") -eq 1 ]]

if grep -ERInq \
    '([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}|([0-9]{1,3}\.){3}[0-9]{1,3}' \
    "$package_dir"; then
    echo 'Recipe contains a concrete MAC or IPv4 address' >&2
    exit 1
fi

(cd "$repo_root" && sha256sum -c SOURCE-SHA256SUMS.txt)
for builder in "$repo_root"/scripts/build-revision-*.sh; do
    grep -qF 'prplmesh-stock-6.3.2-r1.apk' "$builder"
done
grep -qF 'version: 6.3.2-r1' "$repo_root/scripts/verify-revision-1.sh"
bash "$script_dir/payload-links.sh"
bash "$script_dir/controller-mode.sh"
bash "$script_dir/isolated-build-wrapper.sh"
bash "$script_dir/collect-dist-safety.sh"
bash "$script_dir/config-migration.sh"
bash "$script_dir/wired-topology.sh"
python3 "$script_dir/retired-ports.py"
printf 'PRPLMESH_6_3_2_RECIPE=PASS\n'
