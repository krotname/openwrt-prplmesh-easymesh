#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
# Source the actual rc.common functions without starting procd or any network service.
# shellcheck source=/dev/null
source "$repo_root/package/prplmesh-stock/files/prplmesh.init"
export PRPLMESH_DIR="$scratch"
mkdir "$scratch/bin"
for executable in ieee1905_transport beerocks_controller; do
    printf '#!/bin/sh\nexit 0\n' > "$scratch/bin/$executable"
    chmod +x "$scratch/bin/$executable"
done

configured_enabled=1
configured_mode=Multi-AP-Controller
uci() {
    case "${*: -1}" in
        prplmesh.config.enabled) printf '%s\n' "$configured_enabled" ;;
        prplmesh.config.management_mode) printf '%s\n' "$configured_mode" ;;
        *) return 1 ;;
    esac
}
logger() { :; }
registered=()
register_process() { registered+=("$1"); }

# No agent executable or local hostapd is needed by a wired controller.
start_service
[[ ${registered[*]} == 'transport controller' ]]

registered=()
configured_enabled=0
start_service
[[ ${#registered[@]} -eq 0 ]]

configured_enabled=1
for configured_mode in Multi-AP-Agent Multi-AP-Controller-and-Agent unknown; do
    if start_service; then
        echo "Unsafe mode accepted without agent prerequisites: $configured_mode" >&2
        exit 1
    fi
    [[ ${#registered[@]} -eq 0 ]]
done

configured_mode=Multi-AP-Controller
rm -- "$scratch/bin/beerocks_controller"
if start_service; then
    echo 'Controller started without its executable' >&2
    exit 1
fi
[[ ${#registered[@]} -eq 0 ]]
printf 'CONTROLLER_MODE=PASS\n'
