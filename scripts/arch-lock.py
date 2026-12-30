#!/usr/bin/env python3
"""Stage only reviewed Arch ARM/PiKVM archives for the offline pacman repository."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import sys


def read_lock(path):
    packages = {}
    for line in path.read_text().splitlines():
        name, version, repo, digest, filename = line.split()
        if (name in packages or repo not in {'core', 'extra', 'alarm', 'aur', 'pikvm'}
                or not re.fullmatch(r'[0-9a-f]{64}', digest)
                or not re.fullmatch(r'[a-zA-Z0-9+_.:-]+-(any|aarch64)\.pkg\.tar\.(xz|zst|gz)', filename)
                or filename.rsplit('-', 1)[0] != f'{name}-{version}'):
            raise ValueError(f'Invalid or duplicate entry in {path}: {line}')
        packages[name] = (version, repo, digest, filename)
    if not packages:
        raise ValueError(f'Empty lock: {path}')
    return packages


def check_manifests(directory, packages):
    # The archive lock is shared; an optional dependency may be needed by
    # only one board. Keep the unused-archive check over the whole union.
    selected = os.environ.get('BOARD', 'zero3')
    manifests = {directory / 'build-deps.lock': None, directory / 'toolbox.lock': None}
    if directory == Path('config'):
        for descriptor in sorted(Path('boards').glob('*/board.env')):
            manifests[descriptor.with_name('installed.lock')] = descriptor.parent.name
        if selected not in manifests.values():
            raise ValueError(f'Unknown board: {selected}')
    else:
        # During an explicit update only this target has a candidate lock.
        manifests[directory / 'installed.lock'] = selected
    used = set()
    for manifest, board in manifests.items():
        local = set()
        if board:
            versions = subprocess.check_output(['scripts/package-versions.sh'], text=True,
                                               env={**os.environ, 'BOARD': board})
            local = {row.split()[0] for row in versions.splitlines()}
        seen = set()
        for row in manifest.read_text().splitlines():
            name, version = row.split()
            if name in seen:
                raise ValueError(f'{manifest}: duplicate {name}')
            seen.add(name)
            if name in local:
                continue
            if name not in packages or packages[name][0] != version:
                raise ValueError(f'{manifest}: missing or inconsistent archive for {row}')
            used.add(name)
        if not seen or not local <= seen:
            raise ValueError(f'{manifest}: incomplete package list')
    if unused := packages.keys() - used:
        raise ValueError(f'Unexpected archives: {sorted(unused)}')


def checksum(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def fetch(url, path, digest=None):
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
            part = Path(tmp) / 'download'
            print(f'Downloading {url}', flush=True)
            subprocess.run(['curl', '-fsSL', '--retry', '3', '--connect-timeout', '20',
                            '--output', part, url], check=True)
            if digest and checksum(part) != digest:
                raise ValueError(f'SHA-256 mismatch: {url}')
            part.replace(path)
    elif path.is_symlink() or not path.is_file() or (digest and checksum(path) != digest):
        raise ValueError(f'Invalid cached package: {path}; remove it and retry')


def bundled_files(package):
    # The image builder verifies the detached signatures. Check the inputs
    # here as well, so check-locks/verify cannot pass on a warm cache alone.
    _, repo, digest, filename = package
    if repo == 'pikvm':
        if (os.environ.get('UPDATE_LOCK') == '1'
                or filename.rsplit('-', 3)[0] not in {'kvmd', 'janus-gateway-pikvm', 'ustreamer'}):
            return None
        directory = Path('vendor/pikvm')
    else:
        # Rolling Arch ARM mirrors drop old releases. Only use a saved pair
        # for the exact repository and filename selected by the lock.
        directory = Path('vendor/arch') / repo
    files = [directory / (filename + suffix) for suffix in ('', '.sig')]
    if repo != 'pikvm' and not any(os.path.lexists(path) for path in files):
        return None
    for path in files:
        if path.is_symlink() or not path.is_file() or not path.stat().st_size:
            raise ValueError(f'Missing or invalid bundled file: {path}')
    if checksum(files[0]) != digest:
        raise ValueError(f'SHA-256 mismatch: {files[0]}')
    return files


def stage(package):
    _, repo, digest, filename = package
    bundled = bundled_files(package)
    if bundled:
        files = bundled
    else:
        if repo == 'pikvm':
            base = os.environ['ARCH_PIKVM_REPO_URL'].rstrip('/')
            base += '/' + os.environ['ARCH_PIKVM_REPO_BOARD'] + '-aarch64'
        else:
            base = os.environ['ARCH_DIST_REPO_URL'].rstrip('/') + '/aarch64/' + repo
        files = []
        for suffix in ('', '.sig'):
            cached = Path('build/downloads/arch') / repo / (filename + suffix)
            fetch(f'{base}/{filename}{suffix}', cached, None if suffix else digest)
            files.append(cached)
    for cached in files:
        dest = Path('build/arch-context/repo') / repo / cached.name
        dest.parent.mkdir(parents=True, exist_ok=True)
        if bundled:
            shutil.copyfile(cached, dest)
        else:
            os.link(cached, dest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('lock', type=Path)
    parser.add_argument('--fetch', action='store_true')
    parser.add_argument('--check-manifests', action='store_true')
    args = parser.parse_args()
    packages = read_lock(args.lock)
    if args.check_manifests:
        check_manifests(args.lock.parent, packages)
        for package in packages.values():
            bundled_files(package)
    if args.fetch:
        ctx = Path('build/arch-context')
        if ctx.exists():
            shutil.rmtree(ctx)
        ctx.mkdir(parents=True)
        shutil.copyfile(args.lock, ctx / 'arch-packages.lock')
        with ThreadPoolExecutor(max_workers=6) as pool:
            list(pool.map(stage, packages.values()))
    print(f'{args.lock}: {len(packages)} locked packages')


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f'{error}\nCheck the lock and restore the exact archive and signature in '
                 'vendor/arch/<repo>/, vendor/pikvm/ or build/downloads/arch/<repo>/.')
