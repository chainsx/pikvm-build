"""Run the installed serial getty on a PTY, without logging in or using a UART."""
import os
from pathlib import Path
import pty
import select
import shlex
import signal
import termios
import time


unit = Path('/usr/lib/systemd/system/serial-getty@ttyS2.service.d/uart2.conf')
command = next(line for line in unit.read_text().splitlines() if line.startswith('ExecStart=-/'))
argv = shlex.split(command.removeprefix('ExecStart=-'))
assert argv[0] == '/usr/bin/agetty' and '--autologin' not in argv
# login(1) can close and reopen the terminal. Keep a slave descriptor in
# the parent so that a read during this handoff does not race with EIO.
master, slave = pty.openpty()
pid = os.fork()
if not pid:
    os.close(master)
    os.login_tty(slave)
    os.execv(argv[0], argv)


def expect(prompt):
    output = b''
    deadline = time.monotonic() + 5
    while prompt not in output:
        remaining = deadline - time.monotonic()
        if remaining <= 0 or not select.select([master], [], [], remaining)[0]:
            raise TimeoutError(f'Missing {prompt!r}: {output!r}')
        output += os.read(master, 4096)


try:
    expect(b'login:')
    _, _, flags, _, rx, tx, _ = termios.tcgetattr(master)
    assert rx == tx == termios.B1500000
    assert flags & termios.CLOCAL and not flags & (termios.CRTSCTS | termios.PARENB | termios.CSTOPB)
    os.write(master, b'root\r')
    expect(b'Password:')
    print('Verified ttyS2 getty: 1500000 baud, login prompt, CR input and password prompt on PTY')
finally:
    os.kill(pid, signal.SIGKILL)
    os.close(slave)
    os.close(master)
    os.waitpid(pid, 0)
