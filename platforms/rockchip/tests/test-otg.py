"""Run the installed startup profile without touching any real USB controller."""
import os
from pathlib import Path
import runpy
import shlex
import sys
from unittest.mock import Mock

from kvmd import env
from kvmd.apps import otg


# Use the service's actual command and PiKVM's actual parser/descriptors.
# Only the kernel-facing operations and the sleep are simulated.
unit = Path('/usr/lib/systemd/system/kvmd-otg.service.d/otg-start.conf')
command = next(line for line in unit.read_text().splitlines() if line.startswith('ExecStart=/'))
sys.argv = shlex.split(command.removeprefix('ExecStart='))
assert sys.argv[0] == '/usr/lib/pikvm/otg-start'
env.SYSFS_PREFIX = '/tmp/test-otg'
otg.usb.find_udc = lambda _: 'dummy'
otg._mkdir = otg._chown = Mock()
otg._symlink = Mock()
otg.time = Mock()
writes = {}
otg._write = otg._write_bytes = writes.__setitem__
runpy.run_path(sys.argv[0], run_name='__main__')

path = otg.usb.get_gadget_path
assert writes[path('UDC')] == 'dummy'
for n in range(3):
    assert writes[path('functions', f'hid.usb{n}', 'report_desc')]
assert writes[path('functions', 'mass_storage.usb0', 'lun.0', 'inquiry_string')]
assert otg._symlink.call_count == 4
assert not {os.path.basename(p) for p in writes} & {'function_name', 'wakeup_on_write', 'inquiry_string_cdrom'}
otg.time.sleep.assert_called_once_with(0.1)
print('Verified simulated OTG startup: three HID functions, MSD, UDC bind and delay')
