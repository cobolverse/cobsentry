      *> SPDX-License-Identifier: MIT
      *> platform / sentry-sdk. Only entry to Linux primitives.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. SENTRYIO.
       DATA DIVISION.
       LINKAGE SECTION.
       COPY CSIOREC.
       PROCEDURE DIVISION USING IO-REC.
           EVALUATE IO-ACTION
             WHEN "ENV"
               CALL "CSENV" USING IO-ENV IO-VALUE
                 RETURNING IO-RC
             WHEN "RANDOM"
               CALL "CSRANDOM" USING IO-ID RETURNING IO-RC
             WHEN "REAL" WHEN "MONO"
               CALL "CSCLOCK" USING IO-ACTION IO-UTC IO-TICK
                 RETURNING IO-RC
             WHEN "POST"
               CALL "CSPOST" USING IO-URL IO-PUBLIC IO-TIMEOUT
                 IO-BODY IO-LENGTH IO-STATUS IO-LIMITS
                 IO-USED IO-RETRY RETURNING IO-RC
             WHEN OTHER
               MOVE -1 TO IO-RC
           END-EVALUATE
           GOBACK.
