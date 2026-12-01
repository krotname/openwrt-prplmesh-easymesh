#!/usr/bin/env bash
# Collect both revision-3 APKs from per-arch build trees, generate release
# checksums and payload manifests, and run scripts/verify-revision-2.sh.
#
# Runs fully unprivileged; intended to execute inside the same reviewed
# systemd transient-unit class as the build phases (no network use: the apk
# tool is invoked with --network=no).
#
# Usage: scripts/collect-dist.sh TASK_ROOT DIST_DIR
#   TASK_ROOT contains build-rockchip/ and build-mediatek/ (WORK_DIRs created
#   by scripts/build-revision-2.sh prepare) and src/ (this repository).
#   DIST_DIR must be a new direct child of TASK_ROOT; existing files are retained.
set -euo pipefail

[[ $# -eq 2 ]] || {
    echo "Usage: $0 TASK_ROOT DIST_DIR" >&2
    exit 2
}

task_root=$(readlink -e "$1")
dist=$(readlink -m "$2")
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
verify_script="$repo_root/scripts/verify-revision-2.sh"

[[ -d "$task_root" ]] || { echo "TASK_ROOT missing: $task_root" >&2; exit 1; }
[[ -f "$verify_script" ]] || { echo "Verify script missing: $verify_script" >&2; exit 1; }

[[ "${dist%/*}" == "$task_root" && "$dist" != "$task_root" ]] || {
    echo "DIST_DIR must be a new direct child of TASK_ROOT" >&2; exit 1;
}
[[ ! -e "$dist" && ! -L "$2" ]] || {
    echo "DIST_DIR already exists; choose a new directory" >&2; exit 1;
}
# Atomic creation also refuses a destination created concurrently.
mkdir -- "$dist"

for spec in "rockchip:aarch64_generic" "mediatek:aarch64_cortex-a53"; do
    arch_dir=${spec%%:*}
    exp_arch=${spec##*:}
    mapfile -t sdk_roots < <(find "$task_root/build-$arch_dir" \
        -mindepth 1 -maxdepth 1 -type d -print)
    [[ ${#sdk_roots[@]} -eq 1 ]] || {
        echo "Unexpected SDK layout in $task_root/build-$arch_dir" >&2
        exit 1
    }
    sdk=${sdk_roots[0]}
    apk_src="$sdk/bin/packages/$exp_arch/base/prplmesh-stock-6.0.1-r3.apk"
    [[ -f "$apk_src" ]] || { echo "APK missing: $apk_src" >&2; exit 1; }
    apk_dst="$dist/prplmesh-stock-6.0.1-r3-$exp_arch.apk"
    cp -- "$apk_src" "$apk_dst"
    (cd "$dist" && sha256sum "${apk_dst##*/}" > "SHA256SUMS-$exp_arch")

    extract_root=$(mktemp -d)
    "$sdk/staging_dir/host/bin/apk" --network=no --allow-untrusted extract \
        --destination "$extract_root" "$apk_dst" >/dev/null
    (cd "$extract_root" && find . -type f -print0 | LC_ALL=C sort -z |
        xargs -0 sha256sum) > "$dist/prplmesh-stock-6.0.1-r3-$exp_arch.files.sha256"
    rm -rf -- "$extract_root"

    bash "$verify_script" "$sdk" "$apk_dst" \
        "$dist/SHA256SUMS-$exp_arch" \
        "$dist/prplmesh-stock-6.0.1-r3-$exp_arch.files.sha256" \
        "$exp_arch"
done

(cd "$dist" && cat SHA256SUMS-* > SHA256SUMS && sha256sum -c SHA256SUMS)
ls -la "$dist"
printf 'COLLECT_DIST_DONE dist=%s\n' "$dist"
