"""Run both sides of the controller patch against a single-child TLVF builder."""
from pathlib import Path
import subprocess
import tempfile

patch = next((Path(__file__).resolve().parents[1] / "package/prplmesh-stock/patches").glob("150-*"))
lines = patch.read_text().split("--- a/controller/", 2)[1].splitlines()[3:]
source = r"""
#include <cassert>
#include <vector>
#include <memory>
struct Log {template<class T> Log &operator<<(T) {return *this;}};
#define LOG(x) Log()
namespace WSC { enum class eWscVendorExtHiddenSsid {UNSET, ENABLED, DISABLED}; }
using S = WSC::eWscVendorExtHiddenSsid;
namespace beerocks::net::network_utils {constexpr int ZERO_MAC=0;}
struct Conf { S hidden_ssid; int bss_index=1, bssid=0; };
struct Entry {
    int id=0,mac=0,ssid_advertisement=-1;
    int &bss_index(){return id;}
    int &bssid(){return mac;}
    Entry &bss_infos(){return *this;}
};
struct Radio {
    int uid=0;
    int &ruid(){return uid;}
    bool pending=false;
    std::vector<int> bits;
    Entry item;
    Entry *create_bsss(){ if(pending)return nullptr; pending=true; return &item; }
    bool add_bsss(Entry *e){ assert(pending); pending=false; bits.push_back(e->ssid_advertisement); return true; }
};
namespace wfa_map {
struct tlvBssAdvancedConfiguration {
    Radio radio;
    Radio *create_radios(){return &radio;}
    bool add_radios(Radio *r){return !r->pending;}
};
}
struct Tx {
    wfa_map::tlvBssAdvancedConfiguration tlv;
    bool fail=false;
    int attempts=0;
    template<class T>T *addClass(){++attempts;return fail ? nullptr : &tlv;}
};
bool build(Tx &cmdu_tx, std::vector<Conf> bss_info_confs, int ruid=1)
@BLOCK@
int main(){
    Tx mixed;
    bool ok=build(mixed,{{S::UNSET},{S::ENABLED},{S::UNSET},{S::DISABLED}});
    if (!ok) return 42;
    assert((mixed.tlv.radio.bits==std::vector<int>{0,1}));
    Tx empty;
    assert(build(empty,{}) && build(empty,{{S::UNSET},{S::UNSET}}) && !empty.attempts);
    Tx full;
    full.fail=true;
    assert(!build(full,{{S::DISABLED}}));
    for(int i=0;i<50000;++i){
        Tx tx;
        assert(build(tx,{{S::DISABLED},{S::UNSET}}));
        assert(tx.attempts==1 && !tx.tlv.radio.pending);
    }
}
"""
with tempfile.TemporaryDirectory() as tmp:
    exe = Path(tmp) / "bss"
    for sign, expected in (("-", 42), ("+", 0)):
        block = "\n".join(s[1:] for s in lines if s.startswith((" ", sign)))
        subprocess.run(["c++", "-std=c++17", "-Wall", "-Werror", "-x", "c++", "-", "-o", exe],
                       input=source.replace("@BLOCK@", block), text=True, check=True)
        assert subprocess.run([exe]).returncode == expected
print("BSS_OPTIONAL_FIELDS=PASS")
