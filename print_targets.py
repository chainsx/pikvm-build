#!/usr/bin/env python3
"""Enumerate registered boards, not upstream's unrelated Pi targets."""
from pathlib import Path

for descriptor in sorted(Path('boards').glob('*/board.env')):
    print(descriptor.parent.name)
