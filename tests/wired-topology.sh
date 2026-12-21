#!/usr/bin/env bash
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
patch="$here/../package/prplmesh-stock/patches/130-standalone-wired-topology.patch"
for invariant in \
    'management_mode != BPL_MGMT_MODE_MULTIAP_CONTROLLER' \
    'dst_mac != al_mac' \
    'cmdu_tx.create(cmdu_rx.getMessageId(),' \
    'tlvDeviceInformation' 'eSupportedService::MULTI_AP_CONTROLLER' \
    'send_cmdu_to_broker(cmdu_tx, src_mac, al_mac)'; do
    grep -qF "$invariant" "$patch"
done
python3 -B "$here/wired-topology.py" --self-test
