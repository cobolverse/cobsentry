#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# TC-SENTRY-025. Two static SDKs, qualified copybooks, fresh lock and cache.
set -euo pipefail
root=$PWD
otel=$(realpath "$1")
pkg=$(realpath "$2")
rev=$(git rev-parse HEAD)
other=$(git -C "$otel" rev-parse HEAD)
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
cd "$dir"
export COBPKG_HOME=$dir/cache COB_CFLAGS="-pipe -std=gnu17"
cat > cobpkg.toml <<MANIFEST
[package]
name = "consumer"
version = "1.0.0"
format = "fixed"
[dependencies]
cobsentry = { git = "$root", rev = "$rev" }
cobotel = { git = "$otel", rev = "$other" }
MANIFEST
python3 "$pkg" fetch
python3 "$pkg" fetch --locked
grep -q "$rev" cobpkg.lock
grep -q "$other" cobpkg.lock
cat > host.cbl <<'COBOL'
       IDENTIFICATION DIVISION.
       PROGRAM-ID. PAIRED.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       COPY OTELREC OF COBOTEL.
       COPY SENTRYREC OF COBSENTRY.
       PROCEDURE DIVISION.
           INITIALIZE OTEL-REC SENTRY-REC
           MOVE "INIT" TO OTEL-OP SENTRY-OP
           PERFORM TRACE-CALL
           PERFORM REPORT-CALL
           MOVE "START" TO OTEL-OP
           MOVE "JOB" TO OTEL-NAME
           PERFORM TRACE-CALL
           MOVE OTEL-TRACEPARENT TO SENTRY-TRACEPARENT
           MOVE "COBOL_ERROR" TO SENTRY-CODE
           MOVE "CAPTURE" TO SENTRY-OP
           PERFORM REPORT-CALL
           DISPLAY SENTRY-EVENT-ID
           MOVE "STOP" TO SENTRY-OP
           PERFORM REPORT-CALL
           MOVE "END" TO OTEL-OP
           PERFORM TRACE-CALL
           MOVE "FLUSH" TO OTEL-OP
           PERFORM TRACE-CALL
           MOVE "STOP" TO OTEL-OP
           PERFORM TRACE-CALL
           MOVE 0 TO RETURN-CODE
           GOBACK.
       TRACE-CALL.
           CALL "COBOTEL" USING OTEL-REC
           IF NOT OTEL-OK MOVE 1 TO RETURN-CODE GOBACK END-IF.
       REPORT-CALL.
           CALL "COBSENTRY" USING SENTRY-REC
           IF NOT SENTRY-OK MOVE 2 TO RETURN-CODE GOBACK END-IF.
COBOL
cobc -x -static -K COBSENTRY -K COBOTEL -Wall -Werror -I .cobpkg/include \
    -o paired host.cbl "$root/build/libcobsentry.a" "$otel/build/libcobotel.a" -lcurl
PYTHONPATH="$root/tests/integration" python3 - <<'PY'
import json
import subprocess
from listener import listener

with listener() as (dsn, seen):
    child = subprocess.run(['./paired'], check=True, capture_output=True, text=True,
                           env={'SENTRY_DSN': dsn, 'OTEL_TRACES_EXPORTER': 'console'})
    assert len(seen) == 1
    event = json.loads(seen[0][-1].splitlines()[2])
    assert child.stdout.strip() == event['event_id']
    span, = json.loads(child.stderr)['resourceSpans'][0]['scopeSpans'][0]['spans']
    assert event['contexts']['trace'] == {'trace_id': span['traceId'], 'span_id': span['spanId']}
print('qualified consumer matched trace and active span')
PY
