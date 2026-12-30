# Revision 5. Retired bridge ports

Package 6.0.1-r5 uses the same SDKs, default configuration and upstream
sources as [revision 4](revision-4.md). No radio or LED settings change.

A bridge port can disappear before the transport processes RTM_DELLINK.
The bridge monitor now reads the deleted port name from IFLA_IFNAME
regardless of attribute order. It still resolves the bridge by index and
uses the live port index for additions. Without a usable name it retains
the original index lookup.

If a port goes down without a usable removal event, the forwarder skips
its closed socket before looking up the device. This avoids repeated
kernel module requests for missing devices on Linux. Ports can come back
up normally. An unresolved index cannot be used as a wildcard destination.

An AF_UNSPEC deletion marks the device down even after its index is
gone. An AF_BRIDGE detach alone does not imply device deletion. The
transport remembers the bound index and reopens a stale socket if the
bridge is recreated under the same name. A failed rebind skips forwarding
on that interface. Binding to index zero is forbidden.

Run `bash tests/verify-recipe.sh` with a C++17 compiler and Linux headers.
The regression test compiles the patched event and forwarding blocks with
synthetic link messages and instrumented lookups. It exercises removal,
reconnection, successful and failed rebinds, malformed attributes, unicast selection, loop prevention and
100,000 forwarding iterations. Test bridge churn in a disposable network
namespace only. After deployment check both wired agents, client traffic
and the rate of new configuration searches after onboarding.
