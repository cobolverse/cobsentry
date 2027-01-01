      *> SPDX-License-Identifier: MIT
      *> copybooks / sentry-sdk. Bounded platform scratch.
       01 IO-REC.
          05 IO-ACTION PIC X(8).
          05 IO-RC PIC S9(9) COMP-5.
             88 IO-OK VALUE 0.
          05 IO-ENV PIC X(32).
          05 IO-VALUE PIC X(2079).
          05 IO-ID PIC X(32).
          05 IO-UTC PIC X(24).
          05 IO-TICK PIC 9(18).
          05 IO-URL PIC X(2048).
          05 IO-PUBLIC PIC X(32).
          05 FILLER PIC X(3).
          05 IO-TIMEOUT PIC S9(9) COMP-5.
          05 IO-BODY PIC X(4096).
          05 IO-LENGTH PIC S9(9) COMP-5.
          05 IO-STATUS PIC S9(9) COMP-5.
      *> 8192 retained bytes plus separators between field lines.
          05 IO-LIMITS PIC X(16384).
          05 IO-USED PIC S9(9) COMP-5.
          05 IO-RETRY PIC X(18).
