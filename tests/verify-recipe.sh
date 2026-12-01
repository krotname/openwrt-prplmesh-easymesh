#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
package_dir="$repo_root/package/prplmesh-stock"

grep -qxF 'PKG_VERSION:=6.0.1' "$package_dir/Makefile"
grep -qxF 'PKG_RELEASE:=2' "$package_dir/Makefile"
grep -qxF 'PKG_HASH:=68602c7bdf521de1797c0e58e66bb45cf105726dfd5a75d8429038012e19a702' \
    "$package_dir/Makefile"
grep -qxF 'HOSTAPD_SOURCE_VERSION:=ca266cc24d8705eb1a2a0857ad326e48b1408b20' \
    "$package_dir/Makefile"
grep -qxF 'HOSTAPD_MIRROR_HASH:=59ac677093f524ff98588abd9f33805a336a6e929d6814222f0d784c854f2343' \
    "$package_dir/Makefile"

mapfile -t project_patches < <(find "$package_dir/patches" -maxdepth 1 \
    -type f -name '*.patch' -printf '%f\n' | sort)
[[ ${#project_patches[@]} -eq 3 ]]
[[ ${project_patches[0]} == 100-stock-platform.patch ]]
[[ ${project_patches[1]} == 110-stock-wifi-hardening.patch ]]
[[ ${project_patches[2]} == 120-controller-only-platform.patch ]]

controller_patch="$package_dir/patches/120-controller-only-platform.patch"
grep -q 'platform_only' "$controller_patch"
grep -q 'BPL_MGMT_MODE_MULTIAP_CONTROLLER' "$controller_patch"
grep -q 'running platform manager only' "$controller_patch"
grep -q 'BackhaulManager' "$controller_patch"
grep -q 'start_agent_thread' "$controller_patch"

config="$package_dir/files/prplmesh.config"
grep -q "option enabled '0'" "$config"
[[ $(grep -c "option ssid 'REPLACE_WITH_SSID'" "$config") -eq 3 ]]
[[ $(grep -c "option key 'REPLACE_WITH_A_STRONG_PASSWORD'" "$config") -eq 2 ]]
[[ $(grep -c "option key_passphrase 'REPLACE_WITH_A_STRONG_PASSWORD'" "$config") -eq 1 ]]

init_script="$package_dir/files/prplmesh.init"
grep -q 'prplmesh.config.mandatory_interfaces' "$init_script"
grep -q "controller_only" "$init_script"
grep -q "prplmesh.config.management_mode" "$init_script"
grep -q "prplmesh.config.backhaul_wire_iface" "$init_script"
if grep -Eq '/var/run/hostapd/wl[01]-ap0' "$init_script"; then
	echo 'Init script hardcodes target interfaces instead of reading UCI' >&2
	exit 1
fi

# The path is computed from the checked-out repository root.
# shellcheck disable=SC1090
source "$init_script"
uci() {
	if [[ "${1:-}" == "-q" && "${2:-}" == "get" ]]; then
		case "${3:-}" in
			prplmesh.config.management_mode) printf '%s\n' "$TEST_MGMT_MODE" ;;
			prplmesh.config.mandatory_interfaces) printf '%s\n' 'wl0-ap0,wl1-ap0' ;;
			prplmesh.config.backhaul_wire_iface) printf '%s\n' 'br-lan' ;;
			prplmesh.config.enabled) printf '%s\n' '1' ;;
			*) return 1 ;;
		esac
	else
		return 1
	fi
}
prplmesh_executable_exists() {
	[[ "${1:-}" != "${TEST_MISSING_EXE:-}" ]]
}
checked_interfaces=''
hostapd_socket_exists() {
	checked_interfaces="${checked_interfaces:+$checked_interfaces,}$1"
}
backhaul_iface_exists() {
	[[ "${1:-}" == "br-lan" ]]
}

# AX6S agent mode: both hostapd sockets required.
TEST_MGMT_MODE='Multi-AP-Controller-and-Agent'
TEST_MISSING_EXE=''
checked_interfaces=''
preflight
[[ "$checked_interfaces" == 'wl0-ap0,wl1-ap0' ]]

# NanoPi controller-only: no hostapd sockets, backhaul only, but the agent
# binary is still required (it hosts the platform manager for BML).
TEST_MGMT_MODE='Multi-AP-Controller'
TEST_MISSING_EXE=''
checked_interfaces=''
preflight
[[ -z "$checked_interfaces" ]]

# Controller-only without the agent binary must fail preflight.
TEST_MGMT_MODE='Multi-AP-Controller'
TEST_MISSING_EXE='beerocks_agent'
checked_interfaces=''
if preflight; then
	echo 'Controller-only preflight must require beerocks_agent' >&2
	exit 1
fi
TEST_MISSING_EXE=''

registered_instances=''
procd_open_instance() {
	registered_instances="${registered_instances:+$registered_instances,}$1"
}
procd_set_param() { :; }
procd_close_instance() { :; }
logger() { :; }

# The agent process is registered in both modes: on controller-only it hosts
# the platform manager instead of radio slaves.
TEST_MGMT_MODE='Multi-AP-Controller-and-Agent'
registered_instances=''
start_service
[[ "$registered_instances" == 'transport,controller,agent' ]]
TEST_MGMT_MODE='Multi-AP-Controller'
registered_instances=''
start_service
[[ "$registered_instances" == 'transport,controller,agent' ]]

if grep -ERInq \
    '([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}|([0-9]{1,3}\.){3}[0-9]{1,3}' \
    "$package_dir"; then
    echo 'Recipe contains a concrete MAC or IPv4 address' >&2
    exit 1
fi

build_script="$repo_root/scripts/build-revision-2.sh"
if grep -q 'unshare -Un' "$build_script"; then
    echo 'Build script must not use unshare namespaces' >&2
    exit 1
fi
# Systemd transient-unit isolation: prepare/compile split, no firewall.
grep -q 'prepare|compile|all' "$build_script"
grep -q 'PRPLMESH_REQUIRE_ISOLATION' "$build_script"
grep -q 'libubox-lua' "$build_script"
grep -q 'libuci-lua' "$build_script"
grep -q 'libubus-lua' "$build_script"
grep -q 'libopenssl-devcrypto' "$build_script"
grep -q 'package/lua/download' "$build_script"
collect_script="$repo_root/scripts/collect-dist.sh"
[[ -x "$collect_script" ]]
grep -q 'verify-revision-2.sh' "$collect_script"
grep -q 'SHA256SUMS' "$collect_script"
grep -q 'files.sha256' "$collect_script"
if grep -Eq '^[[:space:]]*sudo([[:space:]]|$)' "$collect_script"; then
    echo 'Collect script must stay unprivileged (no sudo)' >&2
    exit 1
fi
grep -q 'LOOPBACK=working' "$build_script"
grep -q 'EXTERNAL_NETWORK=blocked' "$build_script"
grep -q 'export FORCE=1' "$build_script"
[[ ! -e "$repo_root/scripts/netguard-iptables.sh" ]] || {
    echo 'netguard-iptables.sh must be removed (unsafe firewall approach)' >&2
    exit 1
}
if grep -Eq 'iptables|ip6tables|uid-owner|PRPLMESH_NETGUARD' "$build_script"; then
    echo 'Build script must not reference firewall guards' >&2
    exit 1
fi
wrapper="$repo_root/scripts/r28s-isolated-build.sh"
[[ -x "$wrapper" ]]
grep -q 'systemd-run' "$wrapper"
grep -q 'PrivateNetwork=yes' "$wrapper"
grep -q 'PrivateTmp=yes' "$wrapper"
grep -q 'ProtectHome=yes' "$wrapper"
grep -q 'ProtectSystem=strict' "$wrapper"
grep -q 'NoNewPrivileges=yes' "$wrapper"
grep -q 'CapabilityBoundingSet=' "$wrapper"
grep -q 'PrivateDevices=yes' "$wrapper"
grep -q -- '--uid=krt' "$wrapper"
grep -q 'BindReadOnlyPaths=' "$wrapper"
grep -q 'PRPLMESH_REQUIRE_ISOLATION=1' "$wrapper"
if grep -Eq '^[[:space:]]*sudo([[:space:]]|$)' "$build_script"; then
    echo 'Build script must stay unprivileged (no sudo)' >&2
    exit 1
fi
if grep -Eq '(^|[[:space:]])su([[:space:]]|$)' "$build_script"; then
    echo 'Build script must stay unprivileged (no su)' >&2
    exit 1
fi
if grep -Eq '(^|[[:space:];])unshare([[:space:]]|$)' "$build_script"; then
    echo 'Build script must not use unshare namespaces' >&2
    exit 1
fi

(cd "$repo_root" && sha256sum -c SOURCE-SHA256SUMS.txt)
printf 'REVISION_2_RECIPE=PASS\n'
