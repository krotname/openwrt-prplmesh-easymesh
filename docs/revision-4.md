# Revision 4. Wired topology in controller-only mode

The controller-only role has no local agent to answer a directed IEEE 1905
Topology Query. Revision 4 adds the controller-side answer for a query sent to
the local AL MAC. The reply goes to the requesting unicast MAC and echoes the
message identifier. It describes one logical wired interface and the Multi-AP
controller service. It announces profile 1 only when the query contains a
profile TLV. Unknown link media remain unknown.

The combined controller/agent and agent roles retain the existing responder.
The package defaults to disabled. This release keeps the
[Revision 3 build inputs and architecture mapping](revision-3.md), including
the two OpenWrt 25.12.5 SDKs. The package release is 6.0.1-r4.

## Verification

Run `bash tests/verify-recipe.sh` and `shellcheck scripts/*.sh tests/*.sh`.
The test suite includes parser fixtures for missing fields, incorrect
services and duplicate TLVs.

The optional integration test runs inside a rootless Linux user and network
namespace. It requires a disposable instance of the stock transport and
controller configured for wired controller-only operation. Give the private
bridge `br-lan` and its sole veth member `eth1` address `02:11:00:00:00:01`,
and the opposite end `pm-peer` address `02:11:00:00:00:02`. Use a private
sysfs mount, no uplink and no physical interfaces. Start the transport and
controller on that bridge. Run `python3 tests/wired-topology.py 512` in the
same namespace. The test refuses a physical NIC or an unexpected peer.
For a negative control on revision 3, add `--baseline`.

On native arm64 the revision 3 control answered 64/64 search requests and
0/64 topology queries. Revision 4 answered 512/512 of each, including profile
and non-profile requests, with no duplicates. Queries to the multicast
address or another device received no topology reply. The veth pair returned
the unknown media type. Synthetic WSC traffic exercised five M1/M2 exchanges.
These tests do not establish pairing, roaming or radio configuration with
any particular physical access point.
