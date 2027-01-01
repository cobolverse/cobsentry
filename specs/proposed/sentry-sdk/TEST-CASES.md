# Acceptance cases for sentry-sdk

These are proposed tests. Each implementation test must name its case. Run normal CI against synthetic fixtures on an isolated loopback listener. Never require production data, a hosted account, a live DSN or Internet access.

| ID | Test boundary and stimulus | Required result |
|---|---|---|
| TC-SENTRY-001 | Host initializes one record, then CAPTURE before INIT, unknown operation, STOP twice | 03, 02, 00, 00. Blank ID, zero HTTP and wait, host continues and RETURN-CODE is zero. |
| TC-SENTRY-002 | Missing and empty DSNs with invalid optional settings | INIT and CAPTURE give 01. No random bytes, clock queries, file writes, DNS, sockets or output. Repeated INIT gives 03. |
| TC-SENTRY-003 | Valid INIT, repeat INIT, change environment, CAPTURE, STOP then reinitialize | 00, 03, original snapshot used. STOP wipes private bytes. Next INIT reads new settings. |
| TC-SENTRY-004 | Alternate two clients with distinct projects, labels and rate limits | No cross-talk. Inputs and guard bytes unchanged after every call. Record is exactly 8372 bytes. |
| TC-SENTRY-005 | Public DSN with multiple prefix segments, explicit port, project 1 then 10 digits, loopback HTTP | Exact request path including prefix and trailing slash. Public key absent from URL. |
| TC-SENTRY-006 | Key lengths 31/32/33, uppercase or nonhex, project zero, leading zero, 11 digits, port 0/1/65535/65536 | Only canonical in-range settings accepted. Bad configuration gives 05 before lookup and allows a fresh INIT. |
| TC-SENTRY-007 | DSNs of 2048/2049 bytes, empty host, legacy password, extra @, query, fragment, encoded separator, dot segment, control, non-loopback HTTP | Accept the valid maximum. Reject every other case with 05. Never silently shorten a value. |
| TC-SENTRY-008 | Missing allowlist, valid lists of 1 and 32 names, 33 names, duplicates, whitespace, trailing comma, longest legal list and one byte more | Default permits COBOL_ERROR alone. Other valid lists replace the default. Reject malformed configuration atomically with 05. |
| TC-SENTRY-009 | Allowed codes of 1 and 64 bytes, blank, embedded whitespace, quote, slash, lowercase, digit first, unknown code and mismatched case | Only exact valid allowlisted codes delivered. Other inputs give 04 before allocating an ID. Host refuses 65-byte source values before MOVE. |
| TC-SENTRY-010 | Blank, error, warning and unsupported severity | First two serialize as error, warning stays warning. Unsupported gives 04 with no request. |
| TC-SENTRY-011 | Both valid flags from active COBOTEL, malformed delimiters, uppercase, zero IDs, blank or wrong width | Only valid contexts add trace_id and span_id. Both flags allow the event. No raw traceparent or fabricated parent. |
| TC-SENTRY-012 | Known random bytes including zero and all bits set, then short read and OS failure | UUID version and variant bits correct, IDs 32 lowercase hex without dashes. Failure gives 06 without submission. |
| TC-SENTRY-013 | Capture and send straddle midnight, then inject failure in each required clock before submission | Both UTC timestamps include milliseconds and the correct date. Failure gives 06, no fallback timestamp or request. |
| TC-SENTRY-014 | Independently parse the exact POST bytes | Exactly three JSON objects and three LF terminators, no CR or BOM. One event, matching IDs, correct item byte length and HTTP Content-Length. |
| TC-SENTRY-015 | Inject an encoder buffer equal to required bytes and then one byte smaller | Exact fit succeeds. Overflow returns 06 with no partial write or network connection. |
| TC-SENTRY-016 | Inspect HTTP request headers and event fields with unrelated sensitive-looking synthetic values in environment and neighboring memory | Protocol 7, matching SDK version, correct media type. Only approved fields. No unrelated values in body, header, console, files or diagnostics. |
| TC-SENTRY-017 | Trusted test TLS, self-signed untrusted cert, wrong hostname, redirect and configured ambient proxy | Trusted endpoint succeeds. TLS failures give 09. Redirect gives 08. Neither proxy nor redirect target gets a request. |
| TC-SENTRY-018 | 200, 201, 400, 401, 403, 500 and 503 with arbitrary bodies | 00 only for complete 200. Otherwise 08. Final HTTP and local event ID available. One send, no response text retained. |
| TC-SENTRY-019 | Timeout values 0/1/10000/10001, malformed decimal, delayed listener, refused connection, partial response or disconnect | Valid extremes accepted. Invalid configuration gives 05. Transport failure gives 09 within the configured deadline plus declared test tolerance. No automatic retry. |
| TC-SENTRY-020 | 429 with Retry-After seconds, future HTTP date, missing or invalid value | 07. Absent or invalid delay gives 60000 ms. Suppressed calls expose remaining time, blank ID and zero HTTP. At expiry the next capture can send. |
| TC-SENTRY-021 | 200 carrying multiple quota entries for unrelated categories, error, and all categories | Initial success preserved. Longest applicable delay wins. Unknown-only categories do not block the next event. |
| TC-SENTRY-022 | Quota of 0.0001 seconds, zero delay, very large value, malformed quota and 429 fallback | Round a positive fraction up to 1 ms. Zero permits the next call. No wrap. Saturate the exposed wait. Malformed entries cannot cancel a valid limit. |
| TC-SENTRY-023 | Interim headers, final backoff fields of 8192/8193 bytes and failed clock while arming a quota | Only final headers govern. Over-cap or post-response clock failure preserves the current HTTP result and blocks later valid captures with 06 until STOP. |
| TC-SENTRY-024 | Demo disabled, accepted, denied, invalid configuration and unexpected arguments | Exit 0, 0, 1, 1 and 2. Empty stdout and stderr. Bad arguments cause no initialization. |
| TC-SENTRY-025 | Clean cobpkg consumer with qualified COPY and both static archives | Builds without warnings. One active cobotel span and one reported event share the exact trace and active span IDs. The host can still end and flush the span. |
| TC-SENTRY-026 | Submit a synthetic event to an isolated compatible Sentry or Relay deployment with a test upstream | Independently observe the decoded event and match ID, code, level and optional trace context. Record exact server version and sanitized evidence. A mock HTTP 200 alone cannot prove this case. |
| TC-SENTRY-027 | Model at least 5000 seeded transitions across two records with controlled clocks, DSNs, inputs and responses | Every status, counter, request count and expiry agrees with an independent model. No stale ID after rejection or STOP. |
| TC-SENTRY-028 | Compare a synthetic request with the official Python sentry-sdk 2.78.0 loopback capture using project 42 | Verify POST to /api/42/envelope/, protocol 7 X-Sentry-Auth and identity encoding. Deserialize the COBOL envelope with the official SDK. Match the event ID twice, formatted label, level and both context IDs. Ignore optional Python-specific fields and JSON key order. |

## Reproduction

Record the seed, compiler and libcurl versions, target ABI, backend revision or image digest, command, workload and deadline tolerance. Pin time and random sources only in the test link. Keep real OS entropy and TLS validation in the production artifact. Run the compiler, Cutlass, property, golden, coverage, mutation, evaluator and architecture checks. Report the measured scope and every unverified case in IMPLEMENTATION.md before claiming compatibility.
