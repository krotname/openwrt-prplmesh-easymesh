#!/usr/bin/env bash
# Temporary per-UID egress guard for the offline compile phase.
#
# The OpenWrt package build needs a working loopback (its own fakeroot daemon
# talks TCP to 127.0.0.1), so a network namespace with the loopback down is
# unusable, and this host drops all capabilities inside unprivileged user
# namespaces (no way to bring `lo` up there). Instead this helper installs a
# narrowly scoped firewall rule: REJECT all externally-routed OUTPUT traffic
# from the invoking UID, loopback traffic stays allowed, and the compile
# itself keeps running fully unprivileged.
#
# Usage (operator, needs passwordless sudo for iptables only):
#   scripts/netguard-iptables.sh on      # install the rule
#   scripts/netguard-iptables.sh status  # show whether the rule is present
#   scripts/netguard-iptables.sh off     # remove the rule
#
# The build wrapper is expected to schedule automatic removal as well, so a
# lost operator session cannot leave the rule behind.
set -euo pipefail

RULE_SPEC=(OUTPUT -m owner --uid-owner "$(id -un)" ! -o lo -j REJECT)
RULE6_SPEC=(OUTPUT -m owner --uid-owner "$(id -un)" ! -o lo -j REJECT)

have_ip6tables() {
    command -v ip6tables >/dev/null 2>&1
}

rule_present() {
    sudo -n iptables -C "${RULE_SPEC[@]}" >/dev/null 2>&1
}

rule6_present() {
    have_ip6tables && sudo -n ip6tables -C "${RULE6_SPEC[@]}" >/dev/null 2>&1
}

cmd_on() {
    if rule_present; then
        echo 'netguard: IPv4 rule already present'
    else
        sudo -n iptables -I "${RULE_SPEC[@]}"
        echo 'netguard: IPv4 rule installed'
    fi
    if have_ip6tables; then
        if rule6_present; then
            echo 'netguard: IPv6 rule already present'
        else
            sudo -n ip6tables -I "${RULE6_SPEC[@]}" \
                || echo 'netguard: IPv6 rule skipped (ip6tables refused)'
        fi
    else
        echo 'netguard: ip6tables absent, IPv6 rule skipped'
    fi
}

cmd_off() {
    if rule_present; then
        sudo -n iptables -D "${RULE_SPEC[@]}"
        echo 'netguard: IPv4 rule removed'
    else
        echo 'netguard: IPv4 rule already absent'
    fi
    if have_ip6tables; then
        if rule6_present; then
            sudo -n ip6tables -D "${RULE6_SPEC[@]}"
            echo 'netguard: IPv6 rule removed'
        else
            echo 'netguard: IPv6 rule already absent'
        fi
    fi
}

cmd_status() {
    if rule_present; then
        echo 'netguard: IPv4 ACTIVE'
    else
        echo 'netguard: IPv4 absent'
    fi
    if have_ip6tables; then
        if rule6_present; then
            echo 'netguard: IPv6 ACTIVE'
        else
            echo 'netguard: IPv6 absent'
        fi
    fi
}

case "${1:-}" in
    on) cmd_on ;;
    off) cmd_off ;;
    status) cmd_status ;;
    *) echo "Usage: $0 on|off|status" >&2; exit 2 ;;
esac
