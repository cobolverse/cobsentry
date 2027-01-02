# Local Sentry protocol verification

This optional Linux x86-64 test needs a compiled SDK, GnuCOBOL 3.2,
libcurl development files, Python 3.12 with venv, iproute2, util-linux
with `unshare --keep-caps` and permission to create user and network
namespaces. The dependencies below are test-only. Download the
[Relay 26.12.2 Linux binary](https://github.com/getsentry/relay/releases/tag/26.12.2)
and [official Python SDK](https://pypi.org/project/sentry-sdk/2.78.0/)
during setup. The actual run uses loopback only.

From the checkout root, use an empty build/interop directory.

```bash
set -e
make build
mkdir -p build/interop
curl -fsSL https://github.com/getsentry/relay/releases/download/26.12.2/relay-Linux-x86_64 \
    -o build/interop/relay
echo 'bcbf3e9bb75e555fea3ce3c1aa6873a4485ccccc7b9fa45b482fdb64a374034c  build/interop/relay' | sha256sum -c -
chmod 700 build/interop/relay
for version in 2.78.0 3.1.0; do
    envdir="$PWD/build/interop/py$version"
    python3 -m venv "$envdir"
    "$envdir/bin/python" -m pip install "sentry-sdk==$version" certifi==2026.11.20 urllib3==2.8.0
    PATH="$envdir/bin:$PATH" tests/interop/run.sh build/interop/relay
done
```

The runner creates a fresh network namespace containing only loopback.
It checks that isolation before sending any event. The synthetic project
key is unrelated to any account. No service, real DSN or external event
is needed. Do not use a production key.

* **TC-SENTRY-028** compares the real Python HTTP transport and COBOL
  client against one receiver on port 4321. The checks cover path,
  authentication, identity encoding, one event item, envelope and payload
  IDs, code, level and the supplied trace pair. The default demo also
  verifies the absence of correlation. Python's compression setting here is
  experimental and pinned to the two tested versions.
* **TC-SENTRY-026** starts the hash-checked Relay proxy on port 3000 and
  observes its forwarded requests at the receiver on 4321. The official
  Python envelope decoder verifies both forwarded events. A successful
  response without a matching upstream request fails this check.

## Observed results

With GnuCOBOL 3.2, both Python versions and Relay 26.12.2 passed.
The correlated IO_ERROR warning and the uncorrelated COBOL_ERROR demo
measured 373 and 276 bytes directly, then 564 and 467 bytes after
forwarding. These sizes are observations. The host's returned event ID
matched both ID fields and its synthetic trace and span IDs survived
forwarding. The silent demo exposed no ID to the caller, so the receiver
compared the two wire IDs. This establishes local protocol behavior only.
It does not verify remote TLS, issue creation or managed processing.
