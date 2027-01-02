# SPDX-License-Identifier: MIT
"""TC-SENTRY-027. Compare both records against an independent state model."""
import os
import random
import re
from host import CODE, DSN, PARENT, Result, command, run

seed = 847205
rng = random.Random(seed)
steps = int(os.environ.get('PROP_CASES', '5000'))
clients = [False] * 2
expiry = [0] * 2
tick = attempts = 0
commands, expected = [], []
codes = [CODE, 'Z', 'AA-0_9', 'A'*64]
labels = codes*4 + ['x', '', '1A', 'A B', 'B', 'A'*63+'!']
levels = ['', 'error', 'warning', 'ERROR', '']
outcomes = [(7, 429), (0, 200), (9, 0), (8, 403)]
fixed_id = '0'*12 + '40008000' + '0'*12
for _ in range(steps):
    n = rng.randrange(2)
    op = rng.choice(['CAPTURE']*15 + ['?', 'INIT', 'INIT', 'STOP'])
    code, level = rng.choice(labels), rng.choice(levels)
    commands.append(command(op, code, level, rng.choice([PARENT, '']), n+1))
    if op == 'INIT':
        value = Result(3 if clients[n] else 0)
        clients[n] = True
    elif op == 'STOP':
        clients[n] = False
        expiry[n] = 0
        value = Result(0)
    elif op != 'CAPTURE':
        value = Result(2)
    elif not clients[n]:
        value = Result(3)
    elif (not re.fullmatch('[A-Z][A-Z0-9_-]{0,63}', code)
          or code not in codes or level not in ['', 'error', 'warning']):
        value = Result(4)
    else:
        tick += 1
        if tick < expiry[n]:
            value = Result(7, 0, expiry[n] - tick)
        else:
            attempts += 1
            status, http = outcomes[attempts % 4]
            if http == 429:
                tick += 1
                expiry[n] = tick + 5
            value = Result(status, http, max(0, expiry[n] - tick), fixed_id)
    expected.append(value)

actual = run(commands, DSN, mode='model', COBSENTRY_ALLOWED_CODES=','.join(codes))
for i, (got, want) in enumerate(zip(actual, expected, strict=True)):
    assert got == want, (i, commands[i], got, want)
assert sum(bool(r.event) for r in actual) == attempts
print(f'model seed={seed}, transitions={steps}, submissions={attempts}')
