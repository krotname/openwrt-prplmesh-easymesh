"""Exercise both versions of the kill_pid guard without sending real signals."""
from pathlib import Path
import subprocess
import tempfile

patch = Path(__file__).resolve().parents[1] / "package/prplmesh-stock/patches/190-skip-self-on-stale-pid.patch"
diff = patch.read_text(encoding="utf-8")
assert "+++ b/common/beerocks/bcl/source/beerocks_os_utils.cpp" in diff
assert "void os_utils::kill_pid(" in diff
source = r"""
#include <cassert>
constexpr int getpid() { return 1234; }
bool should_signal(bool running, int recorded_pid) {
    auto is_pid_running = [&](int, int, int *out) {
        if (running) *out = recorded_pid;
        return running;
    };
    int path = 0, file_name = 0, pid_out;
    GUARD
        return true;
    }
    return false;
}
int main() {
    for (int pid = 1; pid <= 50000; ++pid) {
        assert(!should_signal(false, pid));
        assert(should_signal(true, pid) == (ORIGINAL || pid != getpid()));
    }
}
"""
with tempfile.TemporaryDirectory() as tmp:
    exe = Path(tmp) / "pid-guard"
    for prefix, original in (("-", "true"), ("+", "false")):
        guard, = (line[1:] for line in diff.splitlines()
                  if line.startswith(prefix) and "if (is_pid_running(" in line)
        code = source.replace("GUARD", guard).replace("ORIGINAL", original)
        subprocess.run(["g++", "-std=c++17", "-Wall", "-Wextra", "-Werror",
                        "-x", "c++", "-", "-o", str(exe)], input=code, text=True, check=True)
        subprocess.run([str(exe)], cwd=tmp, check=True)
print("STALE_PID=PASS")
