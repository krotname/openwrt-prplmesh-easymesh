#!/usr/bin/env bash
set -euo pipefail
repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
# Execute both phases through the real wrapper, without sudo or an SDK build.
python3 - "$repo_root/scripts/r28s-isolated-build.sh" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

wrapper = sys.argv[1]
with tempfile.TemporaryDirectory(prefix="prpl-wrapper-", dir="/tmp") as temp:
    root = Path(temp)
    tools = root / "tools"
    tools.mkdir()
    sdk = root / "sdk"
    sdk.mkdir()
    archive = sdk / "openwrt-sdk-25.12.5-rockchip-armv8_gcc-14.3.0_musl.Linux-x86_64.tar.zst"
    archive.touch()
    scripts = root / "src" / "scripts"
    scripts.mkdir(parents=True)
    result = root / "result"
    unit_log = root / "units"

    def executable(path, content):
        path.write_text(content)
        path.chmod(0o755)

    # These identity shims belong only to the fixture; no real privileged unit runs.
    executable(tools / "hostname", "#!/bin/sh\nprintf 'adler-black-u2\\n'\n")
    executable(tools / "stat", "#!/bin/sh\nprintf 'krt\\n'\n")
    executable(tools / "sudo", '#!/bin/sh\n[ "$1" = -n ] || exit 91\nshift\n[ "$1" = systemd-run ] || exit 92\nexec "$@"\n')
    executable(tools / "systemd-run", '''#!/usr/bin/env python3
import json, os, subprocess, sys
args = sys.argv[1:]
props = []
while args:
    if args[0] == "-p":
        props.append(args[1])
        args = args[2:]
    elif args[0].startswith("--"):
        args = args[1:]
    else:
        break
assert "ProtectHome=yes" in props and "NoNewPrivileges=yes" in props
assert "CapabilityBoundingSet=" in props
if args[-1] == "compile":
    assert "PrivateNetwork=yes" in props
with open(os.environ["PRPL_TEST_UNITS"], "a") as f:
    f.write(json.dumps({"argv": args, "props": props}) + "\\n")
sys.exit(subprocess.run(args, check=False).returncode)
''')
    executable(scripts / "build-revision-2.sh", '''#!/bin/bash
set -eu
printf '%s|%s|%s|%s\\n' "$4" "${PRPLMESH_REQUIRE_ISOLATION:-unset}" "$3" "$2" >> "$PRPL_TEST_RESULT"
''')
    env = dict(os.environ, PATH=str(tools) + ":" + os.environ["PATH"],
               PRPL_TEST_RESULT=str(result), PRPL_TEST_UNITS=str(unit_log))
    env.pop("PRPLMESH_REQUIRE_ISOLATION", None)

    def run(task_root=root, build_id="regression", expect_ok=True):
        completed = subprocess.run(["bash", wrapper, "--id", build_id,
                                    "--arch", "rockchip", "--task-root", str(task_root),
                                    "--sdk-dir", str(sdk), "--jobs", "2"],
                                   env=env, text=True, capture_output=True, check=False)
        if expect_ok and completed.returncode:
            raise AssertionError(completed.stderr)
        if not expect_ok and completed.returncode == 0:
            raise AssertionError("Unsafe input was accepted")

    run()
    assert result.read_text().splitlines() == [
        f"prepare|unset|2|{root}/build-rockchip",
        f"compile|1|2|{root}/build-rockchip"]
    units = [json.loads(line) for line in unit_log.read_text().splitlines()]
    assert len(units) == 2
    # Traversal, symlink escape, systemd property splitting and unsafe unit IDs.
    run("/tmp/../etc", expect_ok=False)
    escape = root / "escape"
    escape.symlink_to("/etc", target_is_directory=True)
    run(escape, expect_ok=False)
    spaced = root / "unsafe path"
    spaced.mkdir()
    run(spaced, expect_ok=False)
    run(build_id="bad/id", expect_ok=False)
    archive.unlink()
    outside_archive = root / "outside-sdk"
    outside_archive.touch()
    archive.symlink_to(outside_archive)
    run(expect_ok=False)
    assert len(unit_log.read_text().splitlines()) == 2
print("ISOLATED_BUILD_WRAPPER=PASS")
PY
