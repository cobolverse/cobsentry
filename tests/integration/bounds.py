# SPDX-License-Identifier: MIT
"""TC-SENTRY-015. Rebuild both users of IO-REC with injected output limits."""
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from host import Result, command, run

book = Path('src/copy/CSIOREC.cpy').read_text()
for size in (276, 275):
    with TemporaryDirectory(dir='build') as folder:
        path = Path(folder)
        (path / 'CSIOREC.cpy').write_text(
            book.replace('IO-BODY PIC X(4096)', f'IO-BODY PIC X({size})'))
        binary = path / 'drive'
        subprocess.run(['cobc', '-x', '-static', '-Wall', '-Werror', '-I', path, '-I',
                        'src/copy', '-o', binary, 'tests/integration/SDKDRIVE.cbl',
                        'src/sdk/COBSENTRY.cbl', 'src/platform/SENTRYIO.cbl',
                        'build/CSVALID.o', 'build/io.o', 'build/faults.o',
                        '-Q', '-Wl,--wrap=CSPOST,--wrap=CSCLOCK,--wrap=getrandom',
                        '-lcurl'], check=True)
        rows = run([command('INIT'), command('CAPTURE')], mode='zeros' if size == 276
                   else 'overflow', binary=binary.resolve())
        if size == 276:
            assert rows[1][:2] == (0, 200)
        else:
            assert rows[1] == Result(6)
print('bounded output checked at 276 and 275 bytes')
