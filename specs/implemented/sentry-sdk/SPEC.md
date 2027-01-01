---
id: sentry-sdk
title: Send a bounded COBOL error event to a Sentry envelope endpoint
status: implemented
owner: "@iladin"
approved_by: "@iladin"
interfaces: [COBSENTRY, cobsentry-example]
---

# Report a batch failure from GnuCOBOL

## Problem

A batch job detects a failure and needs an issue in Sentry without exposing the business record. The application already knows the failure category. It can supply a reviewed symbolic code and, when available, the active cobotel trace context. Reporting must leave the job in control of its own exit status.

## Calling contract

Use GnuCOBOL 3.2 on Linux. Initialize `SENTRY-REC` once, set `SENTRY-OP` and `CALL "COBSENTRY" USING SENTRY-REC` by reference. The [copybook and design](DESIGN.md) define field widths. Pass space-padded ASCII. Check original byte lengths before moving values into fixed fields. Reject an overlong code at the caller and omit a context of the wrong length. Never copy live storage or share it between threads. Use one session per DSN per process, on one execution thread. After a fork, abandon inherited state and initialize fresh storage in the child.

Every call preserves the input fields, sets all outputs and returns zero through `RETURN-CODE`. A caller that relies on its previous return code saves and restores it. Test the named status conditions. The SDK never exits the host and never prints, logs, writes files or examines application storage outside the record.

| Operation | Behavior |
|---|---|
| `INIT` | On fresh or stopped storage, snapshot configuration. Return 00 if ready or 01 if disabled. Invalid configuration returns 05 and leaves fresh storage. Repeating INIT on a live or disabled session returns 03 without replacing it. |
| `CAPTURE` | Before INIT or after STOP return 03. Disabled returns 01 with no validation, randomness, clock, DNS or network activity. Otherwise validate code and level first, check backoff, then encode and send at most one event synchronously. The result table defines the outcome. |
| `STOP` | Clear private storage and return 00 even if already stopped or never initialized. Send nothing. |
| Other | Return 02 regardless of session state. Keep the session intact. |

Reset `SENTRY-EVENT-ID` to spaces and `SENTRY-HTTP` and `SENTRY-WAIT-MS` to zero on entry. Expose the locally generated event ID only for a submission attempted by the transport, including attempts with uncertain outcomes. Set HTTP to the final response status if received. Set WAIT-MS to the remaining delay rounded up to milliseconds when CAPTURE observes or installs a limit, saturating at 999999999. These outputs describe the current call only.

| Status | Meaning |
|---|---|
| 00 | Successful INIT or STOP, or HTTP 200 acknowledging submission. Processing or issue creation can still fail downstream. |
| 01 | Disabled. |
| 02 | Unknown operation. |
| 03 | Wrong session state. |
| 04 | Disallowed diagnostic code or invalid level. No submission. |
| 05 | Invalid active configuration. |
| 06 | Local clock, entropy, encoding or resource failure before submission. |
| 07 | HTTP 429 or suppression by an active backoff. Suppression makes no request and generates no ID. |
| 08 | Any other HTTP status, including redirects and other 2xx replies. |
| 09 | Transport failure, including TLS validation failure, disconnect and deadline expiry. Delivery may be uncertain. |

### Privacy and configuration

`SENTRY_DSN` comes from trusted deployment configuration. Missing or empty means disabled before any other work. Read only the following settings. Empty optional values use their defaults. Reject overlength or malformed active values before narrowing them. A public ingestion key permits event submission. Protect it from disclosure even though it grants no read access.

| Setting | Allowed values |
|---|---|
| `SENTRY_DSN` | At most 2048 bytes. `https://PUBLIC@HOST[:PORT][/PREFIX]/PROJECT` or literal IPv4 loopback `http://PUBLIC@127.0.0.1[:PORT][/PREFIX]/PROJECT`. Preserve an explicit port and every prefix segment. |
| `COBSENTRY_ALLOWED_CODES` | Comma-separated list of 1–32 distinct static codes, no whitespace, at most 2079 bytes. Default `COBOL_ERROR` alone. |
| `COBSENTRY_TIMEOUT_MS` | Canonical decimal integer 1–10000. Default 1000. One total request budget including name resolution, connect, TLS, upload and response. |

Support a conservative [Sentry DSN](https://develop.sentry.dev/sdk/foundations/transport/authentication/) subset. PUBLIC is 32 lowercase hex characters. PROJECT is a positive decimal string of 1–10 digits with no leading zero. HOST is an ASCII DNS name of up to 253 bytes with 1–63 byte labels made of letters, digits or internal hyphens, or canonical dotted-decimal IPv4. PORT is canonical decimal 1–65535. Each optional prefix segment matches `[A-Za-z0-9._~-]+` except `.` and `..`. Reject passwords, legacy DSN secrets, additional userinfo, percent escapes, empty segments, trailing slash, backslashes, whitespace, controls, queries and fragments. A DSN with a non-loopback HTTP origin fails before DNS. The application must never construct a DSN from inbound requests.

Accept `SENTRY-CODE` only on exact allowlist membership. Each code must match `[A-Z][A-Z0-9_-]{0,63}` after removing right padding. Set `SENTRY-LEVEL` to `error` or `warning`, with spaces meaning `error`. Use symbolic constants such as `LEDGER_WRITE_FAILED`. Never derive a code from input data. Free-form messages, source text, arguments, headers, hostnames, user details, arbitrary tags, secrets and record contents must be absent. Ignore unrelated environment settings. This narrow payload follows Sentry's [client-side data scrubbing guidance](https://develop.sentry.dev/sdk/foundations/data-scrubbing/).

An optional `SENTRY-TRACEPARENT` may contain the **active** `OTEL-TRACEPARENT` from cobotel. Accept precisely `00-`, 32 nonzero-as-a-group lowercase hex digits, a hyphen, 16 nonzero-as-a-group lowercase hex digits, a hyphen, and `00` or `01`. Omit correlation for blank or malformed values, without suppressing the diagnostic. Either sampling flag allows an error event. Copy only the trace and active span IDs to [contexts.trace](https://develop.sentry.dev/sdk/foundations/envelopes/event-payloads/contexts/). Do not create a transaction, invent a parent or mutate the trace.

### Wire format

Use [Sentry envelopes](https://develop.sentry.dev/sdk/foundations/envelopes/) with [one event item](https://develop.sentry.dev/sdk/foundations/envelopes/envelope-items/). POST to the DSN origin followed by the optional prefix and `/api/PROJECT/envelope/`. Strip the key from the URL. Set the following headers, using the package's actual semantic version in both places.

~~~text
Content-Type: application/x-sentry-envelope
User-Agent: cobsentry/1.0.0
X-Sentry-Auth: Sentry sentry_version=7, sentry_key=PUBLIC, sentry_client=cobsentry/1.0.0
~~~

Use a single uncompressed body of at most 4096 bytes, with a known Content-Length. Emit these three compact UTF-8 JSON objects in order, each terminated by one LF. No BOM, CR or additional bytes. Object key order is immaterial.

1. The envelope header has `event_id` and `sent_at`. Use UTC RFC 3339 with exactly three fractional digits and `Z`. Read sent_at immediately before transmission.
2. The item header has `type` equal to `event` and integer `length` equal to the exact byte count of the third object excluding its LF.
3. The [event payload](https://develop.sentry.dev/sdk/foundations/envelopes/event-payloads/) has the same `event_id`, `timestamp` at capture in the same UTC format, `platform` set to [`other`](https://getsentry.github.io/relay/relay_event_schema/protocol/struct.Event.html), `level`, [`logentry.formatted`](https://develop.sentry.dev/sdk/foundations/envelopes/event-payloads/message/) containing exactly the approved code and, only when correlated, `contexts.trace` with `trace_id` and `span_id`. These are nested objects. Emit no other attributes.

Generate a fresh UUIDv4 for each attempted event using OS randomness. Set the version and variant bits and encode as 32 lowercase hexadecimal characters without dashes. No fallback to time, counters, trace IDs or weaker random sources. On encoding overflow, return 06 and write no bytes.

### Delivery and backoff

Use verified HTTPS by default, enforce hostname checks, disable redirects and ambient proxies, and never send the key to a second origin. Disable netrc, cookies, compression and debug output. Ignore and discard response bodies. A truncated response gives 09. Use final headers only. If retained quota header values together exceed 8192 bytes, preserve the completed HTTP outcome and block later valid captures with 06 until STOP. Never log server diagnostics. Honor the deadline with a monotonic clock. Do not automatically retry, sleep, enqueue for later delivery or send during shutdown. Follow the [transport guidance](https://develop.sentry.dev/sdk/foundations/transport/) and the following [rate-limit policy](https://develop.sentry.dev/sdk/foundations/transport/rate-limiting/).

* Inspect `X-Sentry-Rate-Limits` on every final response, including 200. Split comma-separated limits and their colon-separated fields. Accept nonnegative decimal seconds including fractions, rounding up to milliseconds. Apply entries with an empty category field or `error` in the semicolon-separated category list. Ignore unknown categories, malformed entries and additional dimensions. Both supported levels belong to the error category. Keep the latest applicable expiration.
* On 429 without a usable applicable entry, use a valid nonnegative `Retry-After` delay or HTTP date relative to the receipt time. Fall back to 60 seconds if absent or invalid. A 429 always reports 07. A limit accompanying 200 does not change that call's success.
* Track the deadline in private client state using elapsed time. Do not shorten an existing limit or wrap on numeric overflow. Saturate an unrepresentable expiration at the largest internal timestamp. Suppress CAPTURE while the deadline is in the future. At expiry the next valid capture may proceed. If the monotonic clock cannot be read, fail closed with 06 before sending. Use a new reading after the response when arming a limit. If that reading fails, block subsequent attempts with 06 until STOP, preserving the actual HTTP outcome of the completed call.

## Example and compatibility

`build/cobsentry-example` takes no arguments. Initialize a session and, if active, capture `COBOL_ERROR` at level error with no correlation and then STOP. Clean up after failures. Exit 0 on success or disabled, 1 on configuration or submission failure and 2 on unexpected arguments before INIT. Do not print any output.

The implementation would retire the stable template-only `LUHNCHK` and `cardchk` interfaces at a proposed 1.0.0 major boundary, subject to explicit human approval. Both new interfaces start experimental. The new client has no runtime dependency on cobotel, Cobserve or a local collector.

## Non-goals

No crash interception, automatic instrumentation, stack extraction, exception objects, attachments, breadcrumbs, session tracking, traces, offline spool, background workers or general Sentry SDK parity. No test or example sends an event to an external account by default.
