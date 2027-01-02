# SPDX-License-Identifier: MIT
"""Exercise the actual SDK archive and compare exact local wire observations."""
from datetime import datetime
from email.utils import formatdate
import json
import time

from host import CODE, DSN, KEY, PARENT, PREFIX, Result, command, run
from listener import listener

init, capture, stop, switch = map(command, ['INIT', 'CAPTURE', 'STOP', 'SWITCH'])
# TC-SENTRY-001, TC-SENTRY-002
assert run([capture, command('?'), stop, stop]) == list(map(Result, [3, 2, 0, 0]))
for disabled in (None, ''):
    assert run([init, init, capture, stop], disabled, 'none',
               COBSENTRY_ALLOWED_CODES='bad', COBSENTRY_TIMEOUT_MS='bad') == list(
                   map(Result, [1, 3, 1, 0]))

# TC-SENTRY-003, TC-SENTRY-004, TC-SENTRY-005
with listener(429) as (dsn, first), listener() as (other, second):
    dsn = dsn[:-2] + 'my.sub/~job_a-b/1'
    other = other[:-2] + '1234567890'
    results = run([init, init, switch, command('INIT', client=2), capture,
                   command('CAPTURE', 'JOB', client=2), capture, stop, init, capture],
                  dsn, CS_DSN2=other, COBSENTRY_ALLOWED_CODES='JOB,' + CODE)
    assert [r.status for r in results] == [0, 3, 0, 7, 0, 7, 0, 0, 0], results
    assert [x[0] for x in first] == ['/my.sub/~job_a-b/api/1/envelope/']
    assert [x[0] for x in second] == ['/api/1234567890/envelope/'] * 2
    assert b'JOB' in second[0][-1] and CODE.encode() in second[1][-1]

# TC-SENTRY-006, TC-SENTRY-007, TC-SENTRY-008
longest = PREFIX + '/' + 'a'*(2048-len(PREFIX)-3) + '/1'
assert len(longest) == 2048
for dsn in [longest, PREFIX + ':65535/1', DSN, 'https://' + KEY + '@a-b.example/1']:
    assert run([init], dsn) == [Result(0)]
for dsn in ([DSN.replace(KEY, x) for x in (KEY[:-1], KEY+'b', KEY.upper(), 'g'*32,
                                          KEY+':legacy', KEY+'@')] +
            [PREFIX + s for s in ('/0', '/01', '/1 ', '/1/', '/1?', '/1#', '/1\n',
                                  '/11/../1', '/./1', '/%2f/1', '//1', '/12345678901',
                                  ':0/1', ':65536/1', ':01/1', '/test\\a/1')] +
            [longest+'1', DSN.replace('127.0.0.1', ''), DSN.replace('127.0.0.1', 'localhost')]):
    assert run([init, switch, init], dsn, CS_DSN2=DSN) == [Result(5), Result(0)], dsn
labels = ','.join(f'A{i:063d}' for i in range(32))
assert len(labels) == 2079
for host in ['0x7f000001', '0x7f.0.0.1', '0X7F.0x0.0.0x1', '0177.0.0.1', '127.1']:
    assert run([init], 'https://' + KEY + '@' + host + '/1') == [Result(5)]
assert run([init], 'https://' + KEY + '@0xabc.example/1') == [Result(0)]
for setting in ['A', labels]:
    assert run([init], COBSENTRY_ALLOWED_CODES=setting) == [Result(0)]
for bad in ['A,A', 'A, B', 'A,', 'A ', 'A'*65, labels+'Z',
            ','.join(f'A{i}' for i in range(33))]:
    assert run([init], COBSENTRY_ALLOWED_CODES=bad) == [Result(5)]
# TC-SENTRY-009, TC-SENTRY-010
try:
    command('CAPTURE', 'A'*65)
except ValueError:
    pass
else:
    raise AssertionError('caller must not truncate')
invalid = ['', 'A B', 'A"', 'A/', 'lower', '1', 'X', 'Cobol_error']
assert run([init] + [command('CAPTURE', x) for x in invalid] +
           [command('CAPTURE', level='info')], mode='none') == (
               [Result(0)] + [Result(4)]*(len(invalid)+1))
assert run([init, capture], mode='none', COBSENTRY_ALLOWED_CODES='A')[-1] == Result(4)

# TC-SENTRY-011, TC-SENTRY-014, TC-SENTRY-016
parents = [PARENT, PARENT[:-1]+'0', PARENT.replace('-', '.'), PARENT.upper(), '',
           PARENT[:3] + '0'*32 + PARENT[35:], PARENT[:36] + '0'*16 + PARENT[52:],
           PARENT[:-1], PARENT[:35]+'_'+PARENT[36:], PARENT[:-1]+'2']
allowed = ['Z', 'A'*64, 'AA_90-']
with listener() as (dsn, seen):
    rows = run([init] + [command('CAPTURE', allowed[i%3], ['', 'error', 'warning'][i%3], p)
                         for i, p in enumerate(parents)], dsn,
               COBSENTRY_ALLOWED_CODES=','.join(allowed), SECRET_TEST='unrelated-value')
    assert len(seen) == len(parents) and len(set(r.event for r in rows)) == len(rows)
    for i, (path, headers, body) in enumerate(seen):
        assert path == '/api/42/envelope/' and KEY not in path
        assert headers['X-Sentry-Auth'] == ('Sentry sentry_version=7, sentry_key=' +
                                          KEY + ', sentry_client=cobsentry/1.0.0')
        assert headers['Content-Type'] == 'application/x-sentry-envelope'
        assert headers['User-Agent'] == 'cobsentry/1.0.0'
        assert not headers['Content-Encoding'] and len(body) == int(headers['Content-Length'])
        assert 'unrelated-value' not in str(headers) and b'unrelated-value' not in body
        assert b'\r' not in body and not body.startswith(b'\xef\xbb\xbf')
        header, item, payload, empty = body.split(b'\n')
        assert not empty
        envelope, event = json.loads(header), json.loads(payload)
        assert json.loads(item) == {'type': 'event', 'length': len(payload)}
        assert set(envelope) == {'event_id', 'sent_at'}
        for stamp in (envelope['sent_at'], event['timestamp']):
            assert len(stamp) == 24
            datetime.strptime(stamp, '%Y-%m-%dT%H:%M:%S.%fZ')
        assert rows[i+1] == Result(0, 200, 0, envelope['event_id'])
        expected = dict(event_id=envelope['event_id'], level=['error', 'error', 'warning'][i%3],
                        platform='other', timestamp=event['timestamp'],
                        logentry={'formatted': allowed[i%3]})
        if i < 2:
            expected['contexts'] = {'trace': {'trace_id': PARENT[3:35], 'span_id': PARENT[36:52]}}
        assert event == expected, event

# TC-SENTRY-012, TC-SENTRY-013
for mode, value in [('zeros', '0'*12+'40008000'+'0'*12), ('ones', 'f'*12+'4fff'+'b'+'f'*15)]:
    assert run([init, capture], mode=mode)[1] == Result(0, 200, 0, value)
for fault in ['fail', 'short', 'mono', 'first', 'second']:
    assert run([init, capture], mode=fault)[1] == Result(6)

# TC-SENTRY-017 (TLS cases in tls.py), TC-SENTRY-018, TC-SENTRY-019
with listener() as (trap, redirected), listener(307, {'Location': trap}) as (dsn, original):
    result = run([init, capture], dsn, http_proxy=trap, no_proxy='')[1]
    assert result[:2] == (8, 307) and not redirected and len(original) == 1
for status in (200, 201, 400, 401, 403, 500, 503, None):
    with listener(status) as (dsn, seen):
        r = run([init, capture], dsn)[1]
        assert r[:3] == (0 if status == 200 else 8 if status else 9, status or 0, 0)
        assert r.event and len(seen) == 1
for value in ['0', '1', '10000', '10001', '+1', '01', '2.5', '-1']:
    expected_status = 0 if value in ['1', '10000'] else 5
    assert run([init], COBSENTRY_TIMEOUT_MS=value) == [Result(expected_status)]
with listener(headers={'Content-Length': '300'}) as (dsn, seen):
    assert run([init, capture], dsn)[1][:2] == (9, 200)
assert run([init, capture], dsn)[1][:2] == (9, 0)
with listener(delay=0.4) as (dsn, seen):
    start = time.monotonic()
    assert run([init, capture], dsn, COBSENTRY_TIMEOUT_MS='50')[1].status == 9
    assert time.monotonic() - start < 0.35 and len(seen) == 1

# TC-SENTRY-020, TC-SENTRY-021, TC-SENTRY-022, TC-SENTRY-023
limits = 'X-Sentry-Rate-Limits'
for headers, wait in [({}, 60000), ({'Retry-After': 'invalid'}, 60000),
                      ({'Retry-After': '01 Jan 2020'}, 60000),
                      ({'Retry-After': '01 Jan 2030'}, 60000),
                      ({'Retry-After': 'Sun, 31 Feb 2030 00:00:00 GMT'}, 60000),
                      ({'Retry-After': '4'}, 4000), ({limits: '9:error'}, 60000),
                      ({limits: '0.:error:scope', 'Retry-After': '8'}, 8000),
                      ({limits: '0.0001:error:project'}, 1),
                      ({limits: '9'*29+'::project'}, 999999999)]:
    with listener(429, headers) as (dsn, seen):
        r = run([init, capture, capture], dsn)
        assert r[1][:3] == (7, 429, wait), r
        if wait > 1:
            assert not r[2].event and r[2].status == 7 and r[2].http == 0
            assert 0 < r[2].wait <= wait and len(seen) == 1
with listener(429, {'Retry-After': formatdate(time.time()+90, usegmt=True)}) as (dsn, seen):
    assert 87000 <= run([init, capture], dsn)[1].wait <= 90000
for limit, wait in [('9:span:org, 1::org, 2.25:span;error:key, broken', 2250),
                    (['1::'+'x'*4093, '2::'+'x'*4093], 2000),
                    (['1::'+'x'*4093, '2::'+'x'*4094], -1),
                    ('2 :default; error :project', 2000), ('0::key', 0), ('10:unknown:org', 0), ('X'*8192, 0), ('X'*8193, -1)]:
    with listener(200, {limits: limit}, interim=True) as (dsn, seen):
        rows = run([init, capture, capture], dsn)
        assert rows[1][:3] == (0, 200, max(wait, 0)), rows
        assert rows[2].status == (7 if wait > 0 else 6 if wait < 0 else 0)
        assert len(seen) == (1 if wait else 2)
assert [r.status for r in run([init, capture, capture, stop, init], mode='arm')] == [0, 7, 6, 0, 0]
# TC-SENTRY-024
demo = 'cobsentry-example'
run([], None, app=demo)
run([], 'invalid', app=demo, rc=1)
with listener() as (dsn, seen):
    run([], dsn, app=demo, args=['unexpected'], rc=2)
    run([], dsn, app=demo)
    assert len(seen) == 1
with listener(403) as (dsn, seen):
    run([], dsn, app=demo, rc=1)
    assert len(seen) == 1
print('golden lifecycle, configuration, wire, quotas, deadlines and demo passed')
