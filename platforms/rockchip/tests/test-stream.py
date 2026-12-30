"""Check the service-local patches in the actual target rootfs, without a VPU."""
import asyncio
from contextlib import asynccontextmanager, suppress
import importlib.util
from pathlib import Path
import re
import sys
from types import SimpleNamespace
from unittest.mock import patch

import yaml


prefix = Path('/usr/lib/pikvm/lowlatency')
for service, files in [('kvmd', ['health.py']), ('kvmd-media', ['server.py']),
                       ('kvmd-nginx', ['stream.js', 'stream_media.js', 'stream_janus.js', 'mouse.js'])]:
    unit = Path(f'/usr/lib/systemd/system/{service}.service.d/lowlatency.conf')
    mounts = re.findall(r'^BindReadOnlyPaths=(.*):(.*)$', unit.read_text(), re.M)
    assert [src for src, _ in mounts] == [str(prefix / name) for name in files]
    for src, dest in mounts:
        assert Path(dest).is_file() and Path(src).name == Path(dest).name


def overlay(package, name):
    spec = importlib.util.spec_from_file_location(f'kvmd.apps.{package}.test_{name}', prefix / f'{name}.py')
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


async def verify():
    health = overlay('kvmd.info', 'health').HealthInfoSubmanager([], False, 1)
    assert await health._HealthInfoSubmanager__get_throttling() is None
    media = overlay('media', 'server')
    client = media._Client
    slow = client(None, SimpleNamespace(is_diff=lambda: True), None)
    fast = client(None, slow.src, None)
    jpeg = client(None, SimpleNamespace(is_diff=lambda: False), None)
    key, delta = {'key': True}, {'key': False}
    for frame in [key, delta, delta]:
        assert not await slow.put_frame(frame)
        assert not await jpeg.put_frame(frame)
    for _ in range(2):
        assert await slow.put_frame(delta) and slow._queue.empty()
        assert not await fast.put_frame(delta) and await fast.get_frame() is delta
    assert not await slow.put_frame(key) and await slow.get_frame() is key
    assert not await jpeg.put_frame(key) and await jpeg.get_frame() is key
    assert jpeg._queue.empty()

    # The first and subsequent clients must wake an idle media loop
    # without waiting for a one-second polling interval.
    opened = asyncio.Event()
    release = asyncio.Event()

    @asynccontextmanager
    async def reading():
        async def read_frame(_):
            opened.set()
            await release.wait()
            return key
        yield read_frame

    server = media.MediaServer(SimpleNamespace(reading=reading), None)
    src = server._MediaServer__media['video']['h264']
    src.is_diff = lambda: True
    task = asyncio.create_task(server._MediaServer__streamer(src))
    try:
        with patch.object(media.aiotools, 'create_deadly_task', lambda _, coro: asyncio.create_task(coro)):
            for ws in (1, 2):
                await asyncio.sleep(0)
                assert not src.ready.is_set()
                assert server._MediaServer__start_stream(ws, 'video', 'h264')
                sender = src.clients[ws].sender
                assert server._MediaServer__start_stream(ws, 'video', 'h264')
                assert sender is src.clients[ws].sender
                await asyncio.wait_for(opened.wait(), 0.5)
                server._on_ws_removed(ws)
                release.set()
                await asyncio.sleep(0)
                release.clear()
                opened.clear()
                assert not src.clients and sender.cancelled()
    finally:
        task.cancel()
        with suppress(asyncio.CancelledError):
            await task


asyncio.run(verify())
stream = yaml.safe_load(Path('/usr/lib/kvmd/main.yaml').read_text())['kvmd']['streamer']
assert stream['h264_boost'] and stream['desired_fps']['default'] == 60
assert '--dv-timings' in stream['cmd'] and '--buffers=5' in stream['cmd']
print('Verified streaming overlays, queue recovery and capture options')
