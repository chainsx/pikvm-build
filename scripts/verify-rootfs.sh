#!/usr/bin/env bash
# Run against the built image, not the host's running kernel or VPU.
set -Eeuo pipefail
export LC_ALL=C
cd /usr/share/pikvm/build
cmp SHA256SUMS /expected
cmp arch-packages.lock /expected-arch
[[ ! -e /locked ]]
[[ -z $(find /var/lib/pacman/sync -mindepth 1 -print -quit) ]]
if grep -Fq /locked/ /etc/pacman.d/{mirrorlist,pikvm}; then exit 1; fi
# shellcheck source=config/versions.env
source versions.env
while read -r name version; do
  [[ $(pacman -Q "$name") == "$name $version" ]]
  pacman -Qkk "$name"
done < packages.txt
source /verify-board.sh
# Check the configured credentials without printing passwords or hashes.
if [[ -v ROOT_PASSWD && -v WEBUI_ADMIN_PASSWD && -v IPMI_ADMIN_PASSWD ]]; then
  python3 - <<'PYTHON'
import ctypes
import os
from kvmd.apps.htpasswd import KvmdHtpasswdFile

with open('/etc/shadow') as shadow:
    root = next(row for row in shadow if row.startswith('root:')).split(':')[1].encode()
crypt = ctypes.CDLL('libcrypt.so.2').crypt
crypt.restype = ctypes.c_char_p
assert root and crypt(os.environb[b'ROOT_PASSWD'], root) == root, 'root password mismatch'
users = KvmdHtpasswdFile('/etc/kvmd/htpasswd')
assert users.check_password('admin', os.environ['WEBUI_ADMIN_PASSWD']), 'Web password mismatch'
with open('/etc/kvmd/ipmipasswd') as ipmi:
    assert 'admin:' + os.environ['IPMI_ADMIN_PASSWD'] in ipmi.read().splitlines(), 'IPMI password mismatch'
print('Root, Web and IPMI credentials verified')
PYTHON
fi
# Only scan the exported filesystem; do not follow links into /proc or /sys.
[[ ${SOURCE_DISTRO:?} =~ ^[a-zA-Z0-9-]+$ ]]
find / -xdev \( -iname "*$SOURCE_DISTRO*" -o -ilname "*$SOURCE_DISTRO*" \) -print > /tmp/branding
find / -xdev -type f -exec bash -c 'grep -ailF -- "$SOURCE_DISTRO" "$@" || [[ $? == 1 ]]' _ {} + >> /tmp/branding
if [[ -s /tmp/branding ]]; then cat /tmp/branding >&2; exit 1; fi
