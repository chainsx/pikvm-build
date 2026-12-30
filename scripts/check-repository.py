#!/usr/bin/env python3
"""Check the worktree (including new files), not downloaded build caches."""
import os
from pathlib import Path
import re
import subprocess
import sys


common = Path("platforms/rockchip/common.conf")
setting = re.search(rb"^SOURCE_DISTRO=([a-zA-Z0-9-]+)$", common.read_bytes(), re.M)
if not setting:
    sys.exit("Expected SOURCE_DISTRO in the Rockchip configuration")
distro = setting[1].lower()
paths = subprocess.check_output(["git", "ls-files", "-coz", "--exclude-standard"])
failed = False
for name in paths.split(b"\0"):
    if not name or not os.path.lexists(name):
        continue
    data = os.readlink(name) if os.path.islink(name) else Path(os.fsdecode(name)).read_bytes()
    if name == bytes(common):
        data = data.replace(setting[0], b"", 1)
    if distro in name.lower() or distro in data.lower():
        print(f"Unexpected source distribution name in {os.fsdecode(name)}", file=sys.stderr)
        failed = True
sys.exit(int(failed))
