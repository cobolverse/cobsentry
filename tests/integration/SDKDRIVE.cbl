      *> SPDX-License-Identifier: MIT
      *> TC-SENTRY-004 check the caller boundary on every operation.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. SDKDRIVE.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01 CLIENTS.
          02 HOLDER OCCURS 2.
             03 MARK-A PIC X VALUE "!".
             03 RAW-SESSION PIC X(8372).
             03 MARK-B PIC X VALUE "#".
       01 CMD-LINE.
          02 SESSION-N PIC 9.
          02 VERB-IN PIC X(8).
          02 NAME-IN PIC X(64).
          02 LEVEL-IN PIC X(7).
          02 TRACE-IN PIC X(55).
       01 ABI-SIZE PIC 9999 VALUE 8372.
       01 SETTING PIC X(2049).
       LINKAGE SECTION.
       COPY SENTRYREC.
       PROCEDURE DIVISION.
           PERFORM VARYING SESSION-N FROM 1 BY 1 UNTIL SESSION-N > 2
               SET ADDRESS OF SENTRY-REC TO
                 ADDRESS OF RAW-SESSION(SESSION-N)
               INITIALIZE SENTRY-REC
           END-PERFORM
           PERFORM FOREVER
               ACCEPT CMD-LINE
               IF VERB-IN = SPACES EXIT PERFORM END-IF
               IF VERB-IN = "SWITCH"
                   ACCEPT SETTING FROM ENVIRONMENT "CS_DSN2"
                   SET ENVIRONMENT "SENTRY_DSN" TO SETTING
                   EXIT PERFORM CYCLE
               END-IF
               SET ADDRESS OF SENTRY-REC TO
                 ADDRESS OF RAW-SESSION(SESSION-N)
               MOVE VERB-IN TO SENTRY-OP
               MOVE NAME-IN TO SENTRY-CODE
               MOVE LEVEL-IN TO SENTRY-LEVEL
               MOVE TRACE-IN TO SENTRY-TRACEPARENT
               CALL "COBSENTRY" USING SENTRY-REC
               IF RETURN-CODE NOT = ZERO
                 OR FUNCTION LENGTH(SENTRY-REC) NOT = ABI-SIZE
                 OR SENTRY-OP NOT = VERB-IN
                 OR SENTRY-CODE NOT = NAME-IN
                 OR SENTRY-LEVEL NOT = LEVEL-IN
                 OR SENTRY-TRACEPARENT NOT = TRACE-IN
                 OR MARK-A(SESSION-N) NOT = "!"
                 OR MARK-B(SESSION-N) NOT = "#"
                 OR ((VERB-IN = "STOP" OR SENTRY-BAD-CONFIG)
                 AND SENTRY-PRIVATE NOT = SPACES)
                   MOVE 1 TO RETURN-CODE
                   GOBACK
               END-IF
               DISPLAY SENTRY-STATUS " " SENTRY-HTTP " "
                 SENTRY-WAIT-MS " " SENTRY-EVENT-ID
           END-PERFORM
           MOVE 0 TO RETURN-CODE
           GOBACK.
