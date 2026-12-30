"""Exercise the actual changed blocks, without the SDK or a privileged network."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
patch = root / "package/prplmesh-stock/patches/140-retired-bridge-ports.patch"
postimage = "\n".join(line[1:] for line in patch.read_text().splitlines()
                      if line.startswith((" ", "+")) and not line.startswith("+++"))
monitor = postimage[postimage.index("// By the time"):postimage.index("        break;\n    }")]
forward = postimage[postimage.index("if (forward_to_network_interfaces"):]
deleted = postimage[postimage.index("// Feed a real"):postimage.index("uint32_t iface_index = ifi->ifi_index;", postimage.index("// Feed a real"))]
fixture = r"""
#include <cassert>
#include <cstring>
#include <cstdint>
#include <linux/rtnetlink.h>
#include <net/if.h>
#include <map>
#include <string>

static int lookups, changes;
static std::string last;
static bool added;
static char *resolve(unsigned i, char *p) {
    return i == 1 ? strcpy(p, "br-test") : i == 2 ? strcpy(p, "live") : nullptr;
}
static void notify_state_changed(std::string bridge, std::string name, bool add) {
    assert(bridge == "br-test");
    ++changes;
    last = name;
    added = add;
}
static int downs;
static void notify_state_changed(std::string name, bool active) {
    assert(name == "gone" && !active);
    ++downs;
}
#define if_indextoname resolve
void event(int type, unsigned index, bool name_first, size_t namesize, size_t mastersize, int family = -1) {
    alignas(nlmsghdr) unsigned char data[128]{};
    auto msg_hdr = reinterpret_cast<nlmsghdr *>(data);
    msg_hdr->nlmsg_type = type;
    auto ifi = static_cast<ifinfomsg *>(NLMSG_DATA(msg_hdr));
    ifi->ifi_index = index;
    int length = 0;
    auto append = [&](unsigned key, const void *p, size_t n) {
        auto a = reinterpret_cast<rtattr *>(data + NLMSG_LENGTH(sizeof(*ifi)) + length);
        a->rta_type = key;
        a->rta_len = RTA_LENGTH(n);
        memcpy(RTA_DATA(a), p, n);
        length += RTA_ALIGN(a->rta_len);
    };
    unsigned master = 1;
    const char name[20] = "gone";
    if (name_first) append(IFLA_IFNAME, name, namesize);
    append(IFLA_MASTER, &master, mastersize);
    if (!name_first) append(IFLA_IFNAME, name, namesize);
    if (family >= 0) {
        msg_hdr->nlmsg_len = NLMSG_LENGTH(sizeof(*ifi)) + length;
        ifi->ifi_family = family;
        do {
            @DELETED@
        } while(false);
        return;
    }
    @MONITOR@
}
#define if_nametoindex lookup
static unsigned lookup(const char *s) {
    ++lookups;
    assert(strcmp(s, "retired") != 0);
    return !strcmp(s,"bridge") ? 1 : !strcmp(s,"live") ? 2 : 0;
}
struct CmduRxMessage { enum { IF_TYPE_NET = 1 }; };
struct Port { bool fd, is_bridge; std::string ifname; unsigned bound_index; unsigned char addr[6]{}; };
static int closures, activations;
static bool fail;
static void deactivate_interface(Port &p) { p.fd = false; ++closures; }
static bool get_interface_mac_addr(unsigned i, unsigned char *) { assert(i == 1); return true; }
static void activate_interface(Port &p) {
    ++activations;
    if (!fail) { p.bound_index = 1; p.fd = true; }
}
unsigned send(bool forward_to_bridge, bool forward_to_network_interfaces,
              unsigned src = 0, unsigned dst = 0, unsigned bridge_index = 1) {
    struct { unsigned src_if_type, src_if_index, dst_if_index; } packet{1,src,dst};
    std::map<int, Port> network_interfaces_ = {
        {0,{false,false,"retired",4}}, {1,{true,true,"bridge",bridge_index}},
        {2,{true,false,"vanished",3}}, {3,{true,false,"live",2}}};
    unsigned mask = 0;
    @FORWARD@
                    assert(if_index != 0);
                    mask |= if_index;
                }
            }
        }
    return mask;
}
int main() {
    for (bool first : {false,true}) {
        downs = 0;
        event(RTM_DELLINK, 3, first, 5, 4, AF_UNSPEC);
        event(RTM_DELLINK, 3, first, 5, 4, AF_BRIDGE);
        event(RTM_NEWLINK, 3, first, 5, 4, AF_UNSPEC);
        for (size_t n : {0,1,4,6,17}) event(RTM_DELLINK, 3, first, n, 4, AF_UNSPEC);
        assert(downs == 1);
        changes = 0;
        event(RTM_DELLINK, 3, first, 5, 4);
        assert(changes == 1 && last == "gone" && !added);
        event(RTM_NEWLINK, 2, first, 5, 4);
        assert(changes == 2 && last == "live" && added);
        event(RTM_DELLINK, 2, first, 0, 4);
        assert(changes == 3 && last == "live" && !added);
        for (size_t n : {0,1,4,6,17}) event(RTM_DELLINK, 3, first, n, 4);
        event(RTM_NEWLINK, 3, first, 5, 4);
        event(RTM_DELLINK, 3, first, 5, 2);
        assert(changes == 3);
    }
    assert(send(true,false) == 1 && lookups == 1);
    assert(send(false,true) == 2);
    assert(send(true,true,2) == 1);
    assert(send(true,true,0,2) == 2);
    assert(send(false,true,2) == 0);
    closures = 0;
    assert(send(true,false,0,1,18) == 1 && closures == 1 && activations == 1);
    fail = true;
    assert(send(true,true,0,0,18) == 2 && closures == 3 && activations == 2);
    fail = false;
    lookups = 0;
    for (int i=0; i<100000; ++i) assert(send(true,true) == 3);
    assert(lookups == 300000);
}
"""
source = fixture.replace("@MONITOR@", monitor).replace("@DELETED@", deleted).replace("@FORWARD@", forward.split("LOG(DEBUG)")[0])
with tempfile.TemporaryDirectory() as directory:
    binary = Path(directory) / "ports"
    subprocess.run(["c++", "-std=c++17", "-Wall", "-Werror", "-x", "c++", "-",
                    "-o", binary], input=source, text=True, check=True)
    subprocess.run([binary], check=True)
print("RETIRED_PORT_TESTS=PASS")
