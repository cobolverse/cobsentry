      *> SPDX-License-Identifier: MIT
      *> app / sentry-sdk. One explicit symbolic diagnostic.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. SENTRYDEMO.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       COPY SENTRYREC.
       01 ARG-COUNT PIC 9(6).
       01 RESULT-CODE PIC 9 VALUE 0.
       PROCEDURE DIVISION.
           ACCEPT ARG-COUNT FROM ARGUMENT-NUMBER
           IF ARG-COUNT NOT = ZERO
               MOVE 2 TO RETURN-CODE
               GOBACK
           END-IF
           INITIALIZE SENTRY-REC
           MOVE "INIT" TO SENTRY-OP
           CALL "COBSENTRY" USING SENTRY-REC
           IF SENTRY-OK
               MOVE "CAPTURE" TO SENTRY-OP
               MOVE "COBOL_ERROR" TO SENTRY-CODE
               CALL "COBSENTRY" USING SENTRY-REC
           END-IF
           IF NOT SENTRY-OK AND NOT SENTRY-DISABLED
               MOVE 1 TO RESULT-CODE
           END-IF
           MOVE "STOP" TO SENTRY-OP
           CALL "COBSENTRY" USING SENTRY-REC
           MOVE RESULT-CODE TO RETURN-CODE
           GOBACK.
