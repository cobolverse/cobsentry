#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# TC-SENTRY-026 and TC-SENTRY-028. Local opt-in test after make build.
set -euo pipefail
umask 077
relay=$(realpath "${1:?pass the path to the Relay 26.12.2 Linux x86_64 binary}")
cd "$(dirname "$0")/../.."
export COB_CFLAGS="${COB_CFLAGS:-} -std=gnu17"
cobc -x -Wall -Werror -static -K COBSENTRY -I src/copy \
    -o build/sentrywire tests/interop/SENTRYWIRE.cbl build/libcobsentry.a -lcurl
# Keep the current UID. Abort before starting any client if isolation fails.
exec unshare -Ucn --keep-caps bash -ceu '
    ip link set dev lo up
    test "$(ip -o link show | wc -l)" = 1
    exec python3 -I tests/interop/verify.py "$1"
' -- "$relay"
