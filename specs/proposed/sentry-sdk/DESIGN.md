# Design for the COBSENTRY client

## Caller interface

Proposed `src/copy/SENTRYREC.cpy`, fixed-format and free-format compatible, passed by reference to the single public subprogram. Every status has a condition name. The program must not reference its caller's other records.

~~~cobol
       *> SPDX-License-Identifier: MIT
       *> copybooks / sentry-sdk. One private client per DSN.
       01  SENTRY-REC.
           05 SENTRY-OP              PIC X(8).
           05 SENTRY-CODE            PIC X(64).
           05 SENTRY-LEVEL           PIC X(7).
           05 SENTRY-TRACEPARENT     PIC X(55).
           05 SENTRY-STATUS          PIC X(2).
              88 SENTRY-OK           VALUE "00".
              88 SENTRY-DISABLED     VALUE "01".
              88 SENTRY-BAD-OP       VALUE "02".
              88 SENTRY-BAD-STATE    VALUE "03".
              88 SENTRY-BAD-INPUT    VALUE "04".
              88 SENTRY-BAD-CONFIG   VALUE "05".
              88 SENTRY-LOCAL-ERROR  VALUE "06".
              88 SENTRY-LIMITED      VALUE "07".
              88 SENTRY-REJECTED     VALUE "08".
              88 SENTRY-UNCONFIRMED  VALUE "09".
           05 SENTRY-EVENT-ID        PIC X(32).
           05 SENTRY-HTTP            PIC 999.
           05 SENTRY-WAIT-MS         PIC 9(9).
           05 SENTRY-PRIVATE         PIC X(8192).
~~~

One record occupies 8372 bytes. The 8192 private bytes hold a fresh, disabled, active or clock-failed state marker, the normalized target, public key, label table, timeout and rate-limit deadline. Validate the complete layout size at build time and bracket it with test sentinels. No pointers, handles or durable secrets belong in the public ABI. Prevent stale output on every path, including unrecognized operations. Clear all session bytes on STOP and failed INIT. Clear transient storage after use.

## Manifest changes for the implementation PR

The proposal leaves the template and its checks in place. The approved implementation should replace the sample in one reviewable major change. Start from the initialized `cobsentry` project. Make the following changes in `project.yaml` with the owner's explicit protected-path approval.

| Component | Path | Kind | Allowed dependencies |
|---|---|---|---|
| copybooks | src/copy | copybook | none |
| lib | src/lib | subprogram | copybooks |
| native | adapters/linux | tool | none |
| platform | src/platform | subprogram | copybooks, native |
| sdk | src/sdk | subprogram | copybooks, lib, platform |
| app | src/app | main | copybooks, sdk |
| tests | tests | test | copybooks, lib, native, platform, sdk, app |

* Keep `no_cycles`, the copybook leaf rule, the lib-to-app restriction and all existing forbidden library statements. Apply `no_go_to` to lib, platform, sdk and app.
* Replace the entry point with `SENTRYDEMO` in app, binary `build/cobsentry-example`. Replace the two template interfaces with experimental `COBSENTRY` of kind call, record `src/copy/SENTRYREC.cpy`, and experimental `cobsentry-example` of kind cli. Both target `specs/implemented/sentry-sdk/SPEC.md` upon implementation.
* Keep fixed format, warnings as errors, 5000 property cases, the 95% mutation threshold for `src/lib` and 90% cobcov line minimum. Register actual compiler, native toolchain and test prerequisites. Replace the template unit, property, CLI, mutation and five agent evaluation exercises with client cases. Preserve full validation, including the evaluation recursion regression.
* An implementation requires protected review of the manifest, architecture checks, obsolete evaluation replacement, CI dependencies and release payload. Include negative tests for undeclared native edges, missing or extra exports, dynamic calls and archive mismatches. Update the devcontainer, setup script, release artifacts and documentation together. Do not weaken branch protection, security scans or required checks.

## Components and data flow

1. `SENTRYDEMO` and application hosts own one record. The demo follows the exact [example contract](SPEC.md). `COBSENTRY` coordinates the state machine, checks timing and invokes literal subprogram names. The caller alone decides whether a telemetry failure affects the job.
2. Pure COBOL subprograms in lib handle the allowlist, DSN grammar, name and severity checks, context extraction, envelope lengths, header semantics and backoff decisions. Keep portable behavior under mutation testing. Use decimal display arithmetic, fixed tables and byte comparisons suitable for GnuCOBOL and cobol2rust. Do not use floating point for delays. For fractional seconds, read three decimal digits and round up once if any later digit is nonzero. Check overflow before multiplication or addition.
3. Construct the payload first. Its only variable text is vetted ASCII, generated hex, or a UTC timestamp. Use bounded COBOL `STRING` operations with explicit cursors and overflow branches. Measure payload bytes before building the item header. Prepare the final envelope in a separate 4096-byte buffer. Serialize integer lengths without leading zeros. The transport sends the actual number of bytes, never the padded record. Each submitted envelope has one event ID, generated independently of any trace.
4. `SENTRYIO` is the only COBOL program that calls native bindings. Proposed ABI names are `CSENV`, `CSRANDOM`, `CSCLOCK` and `CSPOST`. Use fixed-length request and response records, check C integer widths and reject truncated results. Match declared exports against the actual static archive. No raw pointer supplied by the application crosses into C.
5. The Linux adapter provides only bounded environment reads, 16 bytes from `getrandom`, realtime UTC clock conversion, monotonic milliseconds and one libcurl request. Check every libcurl option. Use asynchronous DNS support, TLS peer and host verification, a direct connection, HTTP(S) protocol restriction and no redirect following. Never pass the original DSN as the request URL. Keep the authorization header out of URLs, progress output, verbose logging, callbacks exposed to the application and error reports. Erase the temporary header and release handles on every path.
6. Have the native callback discard response chunks without allocating a body buffer. Collect only the final response status and the two backoff headers. Bound retained backoff header values to 8192 bytes in total. Separate interim responses from final headers. When quota headers cannot be safely retained, block subsequent sends until STOP and preserve the observed final HTTP status. Treat the condition as local error 06 on later valid captures. Do not treat a partial transfer as a confirmed 200.
7. Associate the active limit with the normalized DSN in the caller record. Require a long-lived client per DSN. A CAPTURE never waits out a quota. A host that recreates clients on each error would lose backoff state and is unsupported. No state is shared across distinct records or persisted across a process restart.

## Dependencies and distribution

Propose Linux, GnuCOBOL 3.2, a C compiler, binutils and libcurl 7.85 or later with TLS and asynchronous DNS. Use GNU C17 for GnuCOBOL's generated C. Reuse the template's Python, PyYAML, jsonschema, Cutlass, ShellCheck, cobcov and cobol2rust tooling. The product should require no scripting runtime. Capture the system packages, licenses and verified test versions in implementation evidence. Pin any additional validation tooling or container images before adoption and review them with the owner.

`make build` should produce `build/libcobsentry.a` and the example. Document an explicit static call link using `-static -K COBSENTRY -I src/copy` plus the archive and `-lcurl`. Supply the public copybook through a revision-locked cobpkg consumer test. Keep the native link explicit. Use distinct private names so both archives can link in one GnuCOBOL host.

## Alternatives and risks

The [cobotel architecture](https://github.com/cobolverse/cobotel/blob/3be41ca374bfdeff85d13c68c62469bed817aae3/docs/ARCHITECTURE.md) demonstrates the caller-owned state and Linux boundary. Share its conventions and optional active traceparent value. Sentry uses a different envelope, authentication scheme, acknowledgement and backoff policy. An OTLP exporter cannot substitute for this wire protocol. Any future shared binding needs independent review and compatibility tests.

A synchronous call has visible latency. This version targets explicit error paths in controlled jobs. A queue, signal handler or automatic crash uploader would add thread, durability and shutdown risks. The narrow allowlist bounds both data exposure and grouping cardinality. It does not prevent an operator from intentionally approving an inappropriate identifier. Treat configuration review as part of deployment.

## Questions for review

* Are explicit symbolic error and warning events sufficient for the first jobs?
* Is the public-only DSN subset adequate for the intended hosted and self-managed endpoints?
* Can the owner approve the major retirement of the template interfaces, native dependencies, protected implementation changes and isolated interoperability tooling?
