      *> SPDX-License-Identifier: MIT
      *> tests / sentry-sdk. TC-SENTRY-026 and TC-SENTRY-028.
      *> Expose a synthetic event ID for upstream comparison.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. SENTRYWIRE.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       COPY SENTRYREC.
       PROCEDURE DIVISION.
           INITIALIZE SENTRY-REC
           MOVE "INIT" TO SENTRY-OP
           CALL "COBSENTRY" USING SENTRY-REC
           IF NOT SENTRY-OK
               MOVE 1 TO RETURN-CODE
               GOBACK
           END-IF
           MOVE "CAPTURE" TO SENTRY-OP
           MOVE "IO_ERROR" TO SENTRY-CODE
           MOVE "warning" TO SENTRY-LEVEL
           STRING "00-11111111111111111111111111111111-"
               "2222222222222222-01" INTO SENTRY-TRACEPARENT
           END-STRING
           CALL "COBSENTRY" USING SENTRY-REC
           IF NOT SENTRY-OK OR SENTRY-HTTP NOT = 200
               MOVE 1 TO RETURN-CODE
               GOBACK
           END-IF
           DISPLAY SENTRY-EVENT-ID
           MOVE "STOP" TO SENTRY-OP
           CALL "COBSENTRY" USING SENTRY-REC
           IF NOT SENTRY-OK MOVE 1 TO RETURN-CODE END-IF
           GOBACK.
