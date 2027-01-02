# Cobsentry

Cobsentry is an experimental GnuCOBOL SDK for sending privacy-limited error events in Sentry envelopes. It runs on Linux and sends directly to Sentry, Relay or the optional Cobserve Sentry receiver. Cobotel is not required.

## Build and test

Install GnuCOBOL 3.2, a C compiler, libcurl development headers, Python with PyYAML and jsonschema, Make and ShellCheck. Then run:

```sh
make setup
make build
make test
make validate
FULL=1 make validate
```

The build produces `build/libcobsentry.a` and `build/cobsentry-example`. With `SENTRY_DSN` unset, the example performs no network operation and exits successfully. The independent [Relay and official Python SDK interoperability tests](tests/interop/README.md) need additional test-only tools and run in an isolated loopback namespace.

## Use from COBOL

Copy `SENTRYREC.cpy`, initialize a separate record for each client, and call `COBSENTRY` with operations `INIT`, `CAPTURE` and `STOP`. Set a reviewed symbolic code and a level for capture. Check the copybook's named status conditions after every call. For example, the checked-in host can be linked with:

```sh
cobc -x -static -K COBSENTRY -Wall -Werror -I src/copy \
  -o build/check-example src/app/SENTRYDEMO.cbl build/libcobsentry.a -lcurl
```

See the [interface and examples](specs/implemented/sentry-sdk/DESIGN.md) and [behavioral contract](specs/implemented/sentry-sdk/SPEC.md) for field widths, status meanings and lifecycle rules.

Set `SENTRY_DSN` from trusted deployment configuration. An unset or empty DSN disables capture. `COBSENTRY_ALLOWED_CODES` selects reviewed static identifiers and defaults to `COBOL_ERROR`. `COBSENTRY_TIMEOUT_MS` sets the total request timeout and defaults to 1000. The public ingestion key allows event submission, so keep the DSN out of source control and logs. Only verified HTTPS or literal loopback HTTP is supported.

The SDK accepts reviewed symbolic diagnostic names rather than arbitrary messages or application records. Optional trace context can link an event to an existing trace. Sending is synchronous and bounded. There is no automatic crash capture, stack collection, attachment support, background queue or durable spool in this release. Do not use untrusted values as diagnostic codes or construct DSNs from incoming requests.

[Cobserve](https://github.com/cobolverse/cobserve) provides a separately configured Sentry-compatible receiver and Events view. Both projects are experimental and should be evaluated against their documented operational and security limits before use with sensitive systems.
