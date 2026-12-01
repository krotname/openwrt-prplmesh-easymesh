#!/usr/bin/env bash
# Revision-3 reproducible build: prepare (network allowed) + compile.
#
# Split for systemd transient-unit isolation on the build host:
#   prepare : extract SDK, feeds update/install, defconfig, downloads.
#             Runs with network enabled.
#   compile : package compile only. Runs inside a systemd unit with
#             PrivateNetwork=yes (loopback stays up, external blocked).
#   all     : prepare then compile (for builders that isolate externally).
#
# The build itself is fully unprivileged: no sudo, no packet-filter rules, no unshare,
# no su. The caller provides namespace isolation; the self-check below refuses
# reachable external egress when PRPLMESH_REQUIRE_ISOLATION=1.
set -euo pipefail

# FORCE=1 is exported so that every make invocation below — including the
# ones spawned internally by ./scripts/feeds (a command-line VAR=val does not
# reach those fresh top-level makes, but an exported variable does) — runs
# non-interactively. It does not replace the real ncurses development headers,
# which the builder must have installed (OpenWrt 25.12.5 still checks them).
export FORCE=1

usage() {
    echo "Usage: $0 OPENWRT_SDK_ARCHIVE WORK_DIR [JOBS [PHASE]]" >&2
    echo "  PHASE: prepare | compile | all (default all)" >&2
    exit 2
}

[[ $# -ge 2 && $# -le 4 ]] || usage

sdk_archive=$1
work_dir=$2
jobs=${3:-2}
phase=${4:-all}

mediatek_sha256=0bd25a391256dbe9ad1f9c6f313364b1f9eddcc0e280c829d644034981ad8306
rockchip_sha256=59194a023968398af64bfa7d8bc3eac322641f6dc9cdbade28a4d9dd41866eba
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
package_dir="$repo_root/package/prplmesh-stock"

[[ -f "$sdk_archive" ]] || { echo "SDK archive not found: $sdk_archive" >&2; exit 1; }
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo "JOBS must be a positive integer" >&2; exit 1; }
case "$phase" in
    prepare|compile|all) ;;
    *) echo "Unknown PHASE: $phase" >&2; exit 2 ;;
esac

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

locate_sdk() {
    mapfile -t sdk_roots < <(find "$work_dir" -mindepth 1 -maxdepth 1 -type d -print)
    [[ ${#sdk_roots[@]} -eq 1 ]] || {
        echo "Unexpected SDK layout in $work_dir" >&2
        exit 1
    }
    printf '%s' "${sdk_roots[0]}"
}

selfcheck() {
    # Loopback must work (fakeroot daemon uses TCP to 127.0.0.1);
    # external egress must be blocked when isolation is required.
    python3 - "$@" <<'PY'
import socket, sys

require_isolation = sys.argv[1] == "1" if len(sys.argv) > 1 else False

# Loopback: bind + connect to 127.0.0.1 (no external traffic).
srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(("127.0.0.1", 0))
srv.listen(1)
port = srv.getsockname()[1]
cli = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
cli.settimeout(5)
try:
    cli.connect(("127.0.0.1", port))
    conn, _ = srv.accept()
    conn.close()
    print("LOOPBACK=working")
except Exception as e:
    print(f"LOOPBACK=failed: {e}")
    sys.exit(1)
finally:
    cli.close()
    srv.close()

# External: short TCP attempt to a public IP (numeric, no DNS needed).
external_blocked = True
for ip, port in (("8.8.8.8", 53), ("1.1.1.1", 443)):
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.settimeout(3)
    try:
        s.connect((ip, port))
        external_blocked = False
        print(f"EXTERNAL_NETWORK=reachable via {ip}:{port}")
        s.close()
        break
    except Exception:
        continue
    finally:
        s.close()
if external_blocked:
    print("EXTERNAL_NETWORK=blocked")

print(f"BUILD_UID={__import__('os').getuid()}")
if require_isolation and not external_blocked:
    print("Isolation required but external network is reachable", file=sys.stderr)
    sys.exit(1)
PY
}

run_prepare() {
    [[ ! -e "$work_dir" ]] || { echo "WORK_DIR already exists: $work_dir" >&2; exit 1; }
    mkdir -p "$work_dir"
    zstd -dc -- "$sdk_archive" | tar -xf - -C "$work_dir"
    sdk=$(locate_sdk)

    cd "$sdk"
    ./scripts/feeds update base
    for dependency in libjson-c libnl libubox openssl ubus uci; do
        ./scripts/feeds install -p base "$dependency"
    done
    cp -a -- "$package_dir" package/prplmesh-stock

    # Exported FORCE=1 (see top of file) lets every make run non-interactively.
    # Package compile (defconfig + non-interactive build) does not need ncurses;
    # networking stays enabled for this phase (feeds + downloads).
    make FORCE=1 defconfig
    sed -i -e '/^CONFIG_PACKAGE_prplmesh-stock=/d' \
        -e '/^# CONFIG_PACKAGE_prplmesh-stock is not set$/d' .config
    printf 'CONFIG_PACKAGE_prplmesh-stock=m\n' >> .config
    # SDK defaults must not select the complete package/kernel closure.
    for option in ALL ALL_NONSHARED ALL_KMODS; do
        sed -i -e "/^CONFIG_${option}=/d" \
            -e "/^# CONFIG_${option} is not set$/d" .config
        printf '# CONFIG_%s is not set\n' "$option" >> .config
    done
    # prplMesh links only against the C libraries. The SDK default .config
    # also selects Lua bindings (libubox-lua, libuci-lua, libubus-lua) and
    # OpenSSL engine offloads (libopenssl-afalg, libopenssl-devcrypto), and
    # OpenWrt builds whole package directories: a selected binding or engine
    # variant pulls package/utils/lua respectively package/feeds/base/
    # cryptodev-linux into the compile closure, requiring their sources
    # during the network-isolated compile. Deselect them: nothing in the
    # prplMesh dependency closure needs Lua or hardware crypto engines.
    for deselect_pkg in lua lua-examples luac liblua libubox-lua libuci-lua libubus-lua libopenssl-afalg libopenssl-devcrypto; do
        sed -i -e "/^CONFIG_PACKAGE_${deselect_pkg}=/d" \
            -e "/^# CONFIG_PACKAGE_${deselect_pkg} is not set$/d" .config
        printf '# CONFIG_PACKAGE_%s is not set\n' "$deselect_pkg" >> .config
    done
    make FORCE=1 defconfig
    grep -qxF 'CONFIG_PACKAGE_prplmesh-stock=m' .config
    for option in ALL ALL_NONSHARED ALL_KMODS; do
        if grep -q "^CONFIG_${option}=y$" .config; then
            echo "Unexpectedly selected SDK closure: $option" >&2; exit 1
        fi
    done
    for deselect_pkg in lua lua-examples luac liblua libubox-lua libuci-lua libubus-lua libopenssl-afalg libopenssl-devcrypto; do
        if grep -q "^CONFIG_PACKAGE_${deselect_pkg}=[ym]$" .config; then
            echo "Unexpectedly selected package: $deselect_pkg" >&2
            exit 1
        fi
    done

    make FORCE=1 package/libjson-c/download \
        package/libnl/download \
        package/libubox/download \
        package/openssl/download \
        package/ubus/download \
        package/uci/download \
        package/prplmesh-stock/download

    # OpenWrt builds whole package directories: the uci/ubus/libubox directory
    # rules reference liblua (via their -lua binding subpackages) even when
    # those bindings are deselected above, so package/utils/lua still enters
    # the compile closure and its source must be present before isolation.
    make FORCE=1 package/lua/download

    # Pre-fetch the implicit compile chain (toolchain + kernel headers) while
    # the network is still available.
    make FORCE=1 package/toolchain/download \
        package/kernel/linux/download

    printf 'PREPARE_DONE work_dir=%s arch=%s\n' "$work_dir" "$expected_arch"
}

run_compile() {
    [[ -d "$work_dir" ]] || { echo "WORK_DIR missing, run prepare first: $work_dir" >&2; exit 1; }
    sdk=$(locate_sdk)
    cd "$sdk"

    require="${PRPLMESH_REQUIRE_ISOLATION:-0}"
    selfcheck "$require"

    make FORCE=1 -j"$jobs" package/prplmesh-stock/compile

    mapfile -t artifacts < <(find bin/packages -type f \
        -name 'prplmesh-stock-6.0.1-r3.apk' -print | sort)
    [[ ${#artifacts[@]} -eq 1 ]] || {
        echo "Expected one Revision 3 APK, got ${#artifacts[@]}" >&2
        exit 1
    }

    if [[ "$require" == 1 ]]; then
        printf 'BUILD_NETWORK=external-egress-blocked-selfcheck-passed\n'
    else
        printf 'BUILD_NETWORK=isolation-not-required\n'
    fi
    printf 'EXPECTED_ARCH=%s\n' "$expected_arch"
    printf 'ARTIFACT=%s\n' "${artifacts[0]}"
    sha256sum "${artifacts[0]}"
}

case "$phase" in
    prepare) run_prepare ;;
    compile) run_compile ;;
    all) run_prepare; run_compile ;;
esac
