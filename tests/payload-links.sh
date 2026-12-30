#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
extract_root=$(mktemp -d)
trap 'rm -rf -- "$extract_root"' EXIT
mkdir -p "$extract_root/usr/sbin"
for script in scripts/verify-revision-{1,2}.sh; do
    check=$(sed -n '/^if find /,/^fi$/p' "$script")
    [[ -n "$check" ]]
    bash -ec "extract_root='$extract_root'; $check"
    for name in wpad hostapd wpa_supplicant wpad-basic; do
        link="$extract_root/usr/sbin/$name"
        if [[ "$name" == wpad-basic ]]; then touch "$link"; else ln -s /nonexistent "$link"; fi
        if bash -ec "extract_root='$extract_root'; $check" 2>"$extract_root/error"; then
            echo "Accepted forbidden entry $name in $script" >&2
            exit 1
        fi
        grep -q 'forbidden replacement' "$extract_root/error"
        unlink "$link"
    done
done
echo PAYLOAD_LINK_TESTS=PASS
