"""Exercise the actual early returns before indexing the report's TLVF list."""
from pathlib import Path
import subprocess
import tempfile

patch = Path(__file__).resolve().parents[1] / "package/prplmesh-stock/patches/160-client-report.patch"
hunks = patch.read_text().split("\n@@ ")[1:]
assert len(hunks) == 3
for hunk in (hunks[0], hunks[2]):
    assert "+#ifdef ENABLE_NBAPI" in hunk and "+#endif" in hunk
source = r"""
#include <cassert>
struct Report {
    int code, size, reads=0;
    int result_code(){return code;}
    int association_frame_length(){return size;}
    void association_frame(){++reads;}
};
namespace wfa_map {struct tlvClientCapabilityReport {enum {SUCCESS=0};};}
int warnings=0;
struct Log {void operator<<(const char*){++warnings;}};
#define LOG(x) Log()
bool handle(Report *client_capability_report_tlv) {
GUARD
    client_capability_report_tlv->association_frame();
    return true;
}
int main(){
    for(int i=0;i<50000;++i){
        Report empty{0,0}, failure{1,0}, valid{0,1+i%65535};
        assert(handle(&empty) && !empty.reads);
        assert(handle(&failure) && !failure.reads);
        assert(handle(&valid) && valid.reads==1);
    }
    assert(warnings==50000);
}
"""
with tempfile.TemporaryDirectory() as tmp:
    exe = Path(tmp) / "client"
    for original in (True, False):
        guard = "\n".join(line[1:] for line in hunks[1].splitlines()[1:]
                          if line.startswith((" ", "-" if original else "+")))
        guard = guard.split("    std::string re_assoc_frame =", 1)[0]
        subprocess.run(["g++", "-std=c++17", "-Wall", "-Wextra", "-Werror",
                        "-x", "c++", "-", "-o", str(exe)], input=source.replace("GUARD", guard),
                       text=True, check=True)
        result = subprocess.run([str(exe)], cwd=tmp, capture_output=True)
        if original:
            assert result.returncode != 0 and b"!empty.reads" in result.stderr
        else:
            result.check_returncode()
print("CLIENT_REPORT=PASS")
