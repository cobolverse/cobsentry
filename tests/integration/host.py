# SPDX-License-Identifier: MIT
"""Run the actual static host in an empty directory with synthetic data."""
from pathlib import Path
import os
import re
import subprocess
import tempfile
from typing import NamedTuple

ROOT = Path(__file__).resolve().parents[2]
KEY = 'a' * 32
PREFIX = 'http://' + KEY + '@127.0.0.1'
DSN = PREFIX + ':1/42'
CODE = 'COBOL_ERROR'
PARENT = '00-' + '0123456789abcdef' * 2 + '-' + 'f' * 16 + '-01'


def command(op, code=CODE, level='', parent='', client=1):
    if len(code.encode('ascii')) > 64:
        raise ValueError('code too long')
    if len(parent) != 55:
        parent = ''
    return f'{client}{op:<8}{code:<64}{level:<7}{parent:<55}\n'


class Result(NamedTuple):
    status: int
    http: int = 0
    wait: int = 0
    event: str = ''


def run(commands, dsn=DSN, mode='', app=None, rc=0, args=(), binary=None, **settings):
    env = {k: v for k, v in os.environ.items()
           if not k.startswith(('SENTRY_', 'COBSENTRY_', 'CS_'))}
    if dsn is not None:
        env['SENTRY_DSN'] = dsn
    if mode:
        env['CS_MODE'] = mode
    env.update(settings)
    exe = app or ('faultdrive' if mode else 'sdkdrive')
    with tempfile.TemporaryDirectory() as cwd:
        p = subprocess.run([binary or ROOT / 'build' / exe, *args], cwd=cwd, env=env,
                           input=''.join(commands), text=True, timeout=10,
                           capture_output=True)
        assert not list(Path(cwd).iterdir())
    assert p.returncode == rc and not p.stderr, (exe, p.returncode, p.stderr)
    if app:
        assert not p.stdout
        return []
    output = []
    for row in p.stdout.splitlines():
        assert re.fullmatch(r'\d\d \d{3} \d{9} (?: {32}|[a-f0-9]{12}4[a-f0-9]{3}[89ab][a-f0-9]{15})', row), row
        status, http, wait, event = row.split(' ', 3)
        output.append(Result(int(status), int(http), int(wait), event.strip()))
    assert len(output) == sum(c[1:9].strip() != 'SWITCH' for c in commands)
    return output
