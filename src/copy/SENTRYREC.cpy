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
