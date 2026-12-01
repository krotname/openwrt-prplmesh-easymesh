#!/usr/bin/env bash
# Host-side wrapper for NanoPi R28S / AX6S revision-3 builds on Black.
#
# Runs prepare (network allowed) and compile (PrivateNetwork=yes) each in its
# own systemd transient unit under User=krt, fully unprivileged inside.
# The ONLY privileged operation is `sudo -n systemd-run` which asks the
# system manager to create the namespace; the build processes themselves run
# as UID krt with NoNewPrivileges and an empty CapabilityBoundingSet.
# No firewall, sysctl, AppArmor, tmux, or production-node changes.
#
# Task layout on Black:
#   /tmp/<task-root>/src          repo checkout (this file lives in scripts/)
#   /tmp/<task-root>/build-*      per-arch WORK_DIR created by prepare
#   /tmp/prpl-r2-11c335d/sdk     shared read-only SDK archives
#
# Example (Black, as krt):
#   TASK=/tmp/prpl-r28s-6b8a42ea
#   mkdir -p "$TASK" && git archive HEAD | tar -x -C "$TASK/src"  # or git clone
#   scripts/r28s-isolated-build.sh --id 6b8a42ea --arch rockchip \
#       --task-root "$TASK" --jobs 8
set -euo pipefail

id=""
arch=""
task_root=""
jobs="8"
sdk_dir="/tmp/prpl-r2-11c335d/sdk"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --id) id=${2:-}; shift 2 ;;
        --arch) arch=${2:-}; shift 2 ;;
        --task-root) task_root=${2:-}; shift 2 ;;
        --jobs) jobs=${2:-}; shift 2 ;;
        --sdk-dir) sdk_dir=${2:-}; shift 2 ;;
        *) echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
done

[[ -n "$id" && -n "$arch" && -n "$task_root" ]] || {
    echo "Usage: $0 --id ID --arch rockchip|mediatek --task-root /tmp/<root> [--jobs N]" >&2
    exit 2
}
case "$arch" in
    rockchip|mediatek) ;;
    *) echo "Unknown --arch: $arch" >&2; exit 2 ;;
esac
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo "Bad --jobs: $jobs" >&2; exit 1; }
[[ "$id" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$ ]] || { echo "Bad --id" >&2; exit 1; }

[[ "$(hostname)" == "adler-black-u2" ]] || {
    echo "Refusing: expected host adler-black-u2, got $(hostname)" >&2
    exit 1
}
task_root=$(readlink -e -- "$task_root")
sdk_dir=$(readlink -e -- "$sdk_dir")
# systemd parses BindPaths as whitespace-separated paths with colon options.
# Resolve first, so /tmp/../home or a symlink cannot expose a protected home.
for path in "$task_root" "$sdk_dir"; do
    [[ "$path" =~ ^/tmp/[A-Za-z0-9_./-]+$ ]] || {
        echo "Build paths must resolve to safe paths below /tmp" >&2; exit 1;
    }
done
[[ -d "$task_root/src/scripts" ]] || { echo "Missing $task_root/src/scripts" >&2; exit 1; }
[[ "$(stat -c %U "$task_root")" == "krt" ]] || { echo "task-root must be owned by krt" >&2; exit 1; }

if [[ "$arch" == "rockchip" ]]; then
    sdk_archive="$sdk_dir/openwrt-sdk-25.12.5-rockchip-armv8_gcc-14.3.0_musl.Linux-x86_64.tar.zst"
    work_dir="$task_root/build-rockchip"
else
    sdk_archive="$sdk_dir/openwrt-sdk-25.12.5-mediatek-mt7622_gcc-14.3.0_musl.Linux-x86_64.tar.zst"
    work_dir="$task_root/build-mediatek"
fi
[[ -f "$sdk_archive" ]] || { echo "SDK archive not found: $sdk_archive" >&2; exit 1; }
sdk_archive=$(readlink -e -- "$sdk_archive")
[[ "$sdk_archive" == "$sdk_dir/"* ]] || { echo "SDK archive escapes sdk-dir" >&2; exit 1; }

build_script="$task_root/src/scripts/build-revision-2.sh"
[[ -x "$build_script" ]] || { echo "Build script not executable: $build_script" >&2; exit 1; }
build_script=$(readlink -e -- "$build_script")
[[ "$build_script" == "$task_root/"* ]] || { echo "Build script escapes task-root" >&2; exit 1; }

base_props=(
    "--uid=krt" "--gid=krt"
    "-p" "PrivateTmp=yes"
    "-p" "ProtectHome=yes"
    "-p" "ProtectSystem=strict"
    "-p" "NoNewPrivileges=yes"
    "-p" "CapabilityBoundingSet="
    "-p" "PrivateDevices=yes"
    "-p" "RuntimeMaxSec=7200"
    "-p" "CPUQuota=400%"
    "-p" "MemoryMax=12G"
    "-p" "TasksMax=512"
    "-p" "BindPaths=$task_root"
    "-p" "ReadWritePaths=$task_root"
    "-p" "BindReadOnlyPaths=$sdk_dir"
    "-p" "InaccessiblePaths=-/run/docker.sock -/run/containerd -/run/podman -/run/user"
    "-p" "WorkingDirectory=$task_root/src"
)

run_unit() {
    local unit=$1
    shift
    local extra=()
    while [[ $# -gt 0 && "$1" == "-p" ]]; do
        extra+=("$1" "$2")
        shift 2
    done
    echo "=== systemd-run $unit ==="
    sudo -n systemd-run --wait --collect --unit="$unit" \
        "${base_props[@]}" "${extra[@]}" \
        "$@"
}

run_unit "prpl-r28s-$id-$arch-prepare" \
    /bin/bash "$build_script" "$sdk_archive" "$work_dir" "$jobs" prepare

run_unit "prpl-r28s-$id-$arch-compile" \
    "-p" "PrivateNetwork=yes" \
    /usr/bin/env PRPLMESH_REQUIRE_ISOLATION=1 \
    /bin/bash "$build_script" "$sdk_archive" "$work_dir" "$jobs" compile

echo "ISOLATED_BUILD_DONE arch=$arch work_dir=$work_dir"
