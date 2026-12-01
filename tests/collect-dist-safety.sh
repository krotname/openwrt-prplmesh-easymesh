#!/usr/bin/env bash
set -euo pipefail
repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
python3 - "$repo_root/scripts/collect-dist.sh" <<'PY'
from pathlib import Path
import subprocess
import sys
import tempfile

collector = sys.argv[1]
with tempfile.TemporaryDirectory(prefix="prpl-collect-", dir="/tmp") as temp:
    base = Path(temp)
    # Every destructive regression input points only inside this disposable fixture.
    for kind in ("existing", "task-root", "symlink", "outside"):
        root = base / kind
        root.mkdir()
        if kind == "existing":
            target = root / "dist"
            target.mkdir()
            argument = target
        elif kind == "task-root":
            target = argument = root
        else:
            target = base / (kind + "-target")
            target.mkdir()
            argument = target
            if kind == "symlink":
                argument = root / "dist"
                argument.symlink_to(target, target_is_directory=True)
        sentinel = target / "must-survive"
        sentinel.write_text("existing user file\n")
        result = subprocess.run(["bash", collector, str(root), str(argument)],
                                text=True, capture_output=True, check=False)
        assert result.returncode != 0, f"Unsafe destination accepted: {kind}"
        assert sentinel.is_file(), f"Existing data deleted: {kind}"
        assert sentinel.read_text() == "existing user file\n"
print("COLLECT_DIST_SAFETY=PASS")
PY
