#!/usr/bin/env bash
set -euo pipefail
repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
python3 - "$repo_root" <<'PY'
import os
import pathlib
import subprocess
import sys
import tempfile

repo = pathlib.Path(sys.argv[1])
makefile = (repo / 'package/prplmesh-stock/Makefile').read_text()
script = makefile.split('define Package/prplmesh-stock/preinst\n', 1)[1].split('\nendef', 1)[0].replace('$$', '$')
names = ('beerocks_agent.conf', 'beerocks_controller.conf', 'framework_logging.conf')
with tempfile.TemporaryDirectory(prefix='prpl-config-test-') as tmp:
    root = pathlib.Path(tmp) / 'root'
    root.mkdir()
    env = {**os.environ, 'IPKG_INSTROOT': str(root)}
    def run():
        return subprocess.run(['/bin/sh', '-eu'], input=script, text=True, env=env, capture_output=True)
    assert run().returncode == 0, 'Fresh installation failed'
    old = root / 'opt/prplmesh/config'
    old.mkdir(parents=True)
    target = root / 'etc/prplmesh'
    for name in names:
        (old / name).write_text('custom-' + name + '\n')
    (old / 'version').write_text('old-build\n')
    assert run().returncode == 0, 'Legacy migration failed'
    for name in names:
        assert (target / name).read_bytes() == (old / name).read_bytes(), name
        assert (target / name).stat().st_mode & 0o777 == 0o600, name
    assert not (target / 'version').exists(), 'Build version must not be migrated'
    (target / names[0]).write_text('already-configured\n')
    (old / names[0]).write_text('obsolete-legacy\n')
    assert run().returncode == 0
    assert (target / names[0]).read_text() == 'already-configured\n', 'Existing /etc configuration replaced'
    (target / names[1]).unlink()
    outside = pathlib.Path(tmp) / 'outside'
    outside.write_text('must-survive\n')
    (target / names[1]).symlink_to(outside)
    assert run().returncode != 0, 'Symlink destination accepted'
    assert outside.read_text() == 'must-survive\n'
print('CONFIG_MIGRATION=PASS')
PY
