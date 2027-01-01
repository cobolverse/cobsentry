# SPDX-License-Identifier: MIT
"""TC-SENTRY-017. Inject a one-run CA in a test binary only."""
import os
from pathlib import Path
import ssl
import subprocess
import tempfile

from host import ROOT, command, run
from listener import listener

for host in ['127.0.0.1', '127.0.0.2']:
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run([os.environ.get('OPENSSL', 'openssl'), 'req', '-x509', '-newkey',
                        'rsa:2048', '-nodes', '-days', '1', '-keyout', 'test.key',
                        '-out', 'test.crt', '-subj', '/CN=local-test.invalid',
                        '-addext', f'subjectAltName=IP:{host}'], cwd=tmp,
                       check=True, stderr=subprocess.PIPE)
        cert = Path(tmp) / 'test.crt'
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(cert, Path(tmp) / 'test.key')
        with listener(tls=context, headers={'Content-Length': '20'}) as (dsn, seen):
            calls = [command('INIT'), command('CAPTURE')]
            assert run(calls, dsn)[1][:2] == (9, 0) and not seen
            trusted = run(calls, dsn, binary=ROOT / 'build/tlsdrive', CS_TRUST=str(cert))
            if host == '127.0.0.1':
                assert trusted[1][:2] == (0, 200) and len(seen) == 1
            else:
                assert trusted[1][:2] == (9, 0) and not seen
print('TLS trusted, untrusted and hostname mismatch checked')
