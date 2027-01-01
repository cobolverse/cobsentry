      *> SPDX-License-Identifier: MIT
      *> sdk / sentry-sdk. One caller-owned, synchronous client.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. COBSENTRY.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       COPY CSIOREC.
       COPY CSVALREC.
       01 TEMP-STATE.
          02 A PIC 9(5).
          02 B PIC 9(5).
          02 H PIC 9(5).
          02 I PIC 9(5).
          02 J PIC 9(5).
          02 K PIC 9(5).
          02 N PIC 9(5).
          02 P PIC 9(5).
          02 WS-CHAR PIC X.
          02 IS-IP PIC 9.
          02 SEGMENTS PIC 999.
          02 LABEL-START PIC 9(5).
          02 EVENT-TIME PIC X(24).
          02 EVENT-BODY PIC X(1024).
          02 EVENT-LENGTH PIC ZZZ9.
          02 LONGEST PIC 9(18).
          02 DELAY-MS PIC 9(18).
          02 FRACTION-N PIC 9(5).
          02 ROUND-UP PIC 9.
          02 HAS-LIMIT PIC 9.
          02 APPLIES PIC 9.
          02 DIGIT-IN PIC 9.
          02 NEXT-ENTRY PIC 9(5).
       LINKAGE SECTION.
       COPY SENTRYREC.
       01 CLIENT.
          02 LIFE PIC X.
             88 ENABLED-CLIENT VALUE "A".
             88 SILENT-CLIENT VALUE "D".
             88 BLOCKED-CLIENT VALUE "B".
          02 TARGET-URL PIC X(2048).
          02 PUBLIC-ID PIC X(32).
          02 BUDGET PIC 9(5).
          02 EXPIRES-AT PIC 9(18).
          02 CODE-COUNT PIC 99.
          02 KNOWN-CODE PIC X(64) OCCURS 32.
       PROCEDURE DIVISION USING SENTRY-REC.
       MAIN-LOGIC.
           SET ADDRESS OF CLIENT TO ADDRESS OF SENTRY-PRIVATE
           SET SENTRY-OK TO TRUE
           MOVE SPACES TO SENTRY-EVENT-ID
           MOVE ZERO TO SENTRY-HTTP SENTRY-WAIT-MS
           EVALUATE SENTRY-OP
             WHEN "INIT"
               IF ENABLED-CLIENT OR SILENT-CLIENT OR BLOCKED-CLIENT
                   SET SENTRY-BAD-STATE TO TRUE
               ELSE
                   INITIALIZE CLIENT
                   PERFORM CONFIGURE-CLIENT
                   IF SENTRY-BAD-CONFIG
                       MOVE SPACES TO SENTRY-PRIVATE
                   END-IF
               END-IF
             WHEN "CAPTURE"
               EVALUATE TRUE
                 WHEN SILENT-CLIENT SET SENTRY-DISABLED TO TRUE
                 WHEN ENABLED-CLIENT WHEN BLOCKED-CLIENT
                   PERFORM CAPTURE-EVENT
                 WHEN OTHER SET SENTRY-BAD-STATE TO TRUE
               END-EVALUATE
             WHEN "STOP" MOVE SPACES TO SENTRY-PRIVATE
             WHEN OTHER SET SENTRY-BAD-OP TO TRUE
           END-EVALUATE
           MOVE LOW-VALUES TO IO-REC VALIDATION TEMP-STATE
           MOVE ZERO TO RETURN-CODE
           GOBACK.
       READ-SETTING.
           MOVE "ENV" TO IO-ACTION
           CALL "SENTRYIO" USING IO-REC
           COMPUTE N = FUNCTION LENGTH(FUNCTION TRIM(IO-VALUE
             TRAILING)).
       CONFIGURE-CLIENT.
           SET SENTRY-BAD-CONFIG TO TRUE
           MOVE "SENTRY_DSN" TO IO-ENV
           PERFORM READ-SETTING
           IF NOT IO-OK OR N > 2048 EXIT PARAGRAPH END-IF
           IF N = ZERO
               SET SILENT-CLIENT TO TRUE
               SET SENTRY-DISABLED TO TRUE
               EXIT PARAGRAPH
           END-IF
           PERFORM PARSE-DSN
           IF TARGET-URL = SPACE EXIT PARAGRAPH END-IF
           MOVE "COBSENTRY_TIMEOUT_MS" TO IO-ENV
           PERFORM READ-SETTING
           IF NOT IO-OK OR N > 5 EXIT PARAGRAPH END-IF
           MOVE 1000 TO BUDGET
           IF N > 0
               IF IO-VALUE(1:1) = "0" OR IO-VALUE(1:N) NOT NUMERIC
                   EXIT PARAGRAPH
               END-IF
               COMPUTE BUDGET = FUNCTION NUMVAL(IO-VALUE(1:N))
               IF BUDGET > 10000 EXIT PARAGRAPH END-IF
           END-IF
           MOVE "COBSENTRY_ALLOWED_CODES" TO IO-ENV
           PERFORM READ-SETTING
           IF NOT IO-OK EXIT PARAGRAPH END-IF
           IF N = ZERO
               MOVE "COBOL_ERROR" TO IO-VALUE MOVE 11 TO N
           END-IF
           MOVE 1 TO A
           PERFORM VARYING I FROM 1 BY 1 UNTIL I > N + 1
               IF I <= N
                   IF IO-VALUE(I:1) = SPACE EXIT PARAGRAPH END-IF
                   IF IO-VALUE(I:1) NOT = "," EXIT PERFORM CYCLE
                   END-IF
               END-IF
               IF I = A OR I - A > 64 OR CODE-COUNT = 32
                   EXIT PARAGRAPH
               END-IF
               INITIALIZE VALIDATION
               MOVE IO-VALUE(A:I - A) TO V-CODE
               CALL "CSVALID" USING VALIDATION
               IF V-ALLOWED NOT = "Y" EXIT PARAGRAPH END-IF
               PERFORM VARYING J FROM 1 BY 1 UNTIL J > CODE-COUNT
                   IF KNOWN-CODE(J) = V-CODE EXIT PARAGRAPH END-IF
               END-PERFORM
               ADD 1 TO CODE-COUNT
               MOVE V-CODE TO KNOWN-CODE(CODE-COUNT)
               COMPUTE A = I + 1
           END-PERFORM
           SET ENABLED-CLIENT TO TRUE
           SET SENTRY-OK TO TRUE.
       PARSE-DSN.
           EVALUATE TRUE
             WHEN IO-VALUE(1:8) = "https://" MOVE 9 TO K
             WHEN IO-VALUE(1:7) = "http://" MOVE 8 TO K
             WHEN OTHER EXIT PARAGRAPH
           END-EVALUATE
           MOVE IO-VALUE(K:32) TO PUBLIC-ID
           PERFORM VARYING I FROM 1 BY 1 UNTIL I > 32
               EVALUATE PUBLIC-ID(I:1)
                 WHEN "0" THRU "9" WHEN "a" THRU "f" CONTINUE
                 WHEN OTHER EXIT PARAGRAPH
               END-EVALUATE
           END-PERFORM
           IF IO-VALUE(K + 32:1) NOT = "@" EXIT PARAGRAPH END-IF
           COMPUTE H = K + 33
           MOVE H TO P LABEL-START
           MOVE 1 TO IS-IP
           MOVE 0 TO SEGMENTS
           PERFORM UNTIL P > N
               MOVE IO-VALUE(P:1) TO WS-CHAR
               EVALUATE WS-CHAR
                 WHEN "." WHEN ":" WHEN "/"
                   IF P = LABEL-START OR P - LABEL-START > 63
                       EXIT PARAGRAPH
                   END-IF
                   IF IO-VALUE(P - 1:1) = "-" EXIT PARAGRAPH
                   END-IF
                   ADD 1 TO SEGMENTS
                   IF WS-CHAR NOT = "." EXIT PERFORM END-IF
                   COMPUTE LABEL-START = P + 1
                 WHEN "0" THRU "9" CONTINUE
                 WHEN "a" THRU "z" WHEN "A" THRU "Z" WHEN "-"
                   IF WS-CHAR = "-" AND P = LABEL-START EXIT PARAGRAPH
                   END-IF
                   MOVE 0 TO IS-IP
                 WHEN OTHER EXIT PARAGRAPH
               END-EVALUATE
               ADD 1 TO P
           END-PERFORM
           IF P > N OR P - H > 253 EXIT PARAGRAPH END-IF
           IF K = 8 AND IO-VALUE(H:P - H) NOT = "127.0.0.1"
               EXIT PARAGRAPH
           END-IF
           IF IS-IP = 0 AND SEGMENTS <= 4
               PERFORM CHECK-IP-ALIAS
               IF IS-IP = 1 EXIT PARAGRAPH END-IF
           END-IF
           IF IS-IP = 1
               IF SEGMENTS NOT = 4 EXIT PARAGRAPH END-IF
               MOVE H TO A I
               PERFORM UNTIL I > P
                   IF I = P OR IO-VALUE(I:1) = "."
                       IF I - A > 3 OR
                         (I - A > 1 AND IO-VALUE(A:1) = "0")
                           EXIT PARAGRAPH
                       END-IF
                       IF FUNCTION NUMVAL(IO-VALUE(A:I - A)) > 255
                           EXIT PARAGRAPH
                       END-IF
                       COMPUTE A = I + 1
                   END-IF
                   ADD 1 TO I
               END-PERFORM
           END-IF
           IF WS-CHAR = ":"
               ADD 1 TO P
               MOVE P TO A
               IF IO-VALUE(P:1) = "0" EXIT PARAGRAPH END-IF
               PERFORM UNTIL P > N OR IO-VALUE(P:1) = "/"
                   IF IO-VALUE(P:1) NOT NUMERIC EXIT PARAGRAPH
                   END-IF
                   ADD 1 TO P
               END-PERFORM
               IF P > N OR P = A OR P - A > 5 EXIT PARAGRAPH
               END-IF
               IF FUNCTION NUMVAL(IO-VALUE(A:P - A)) > 65535
                   EXIT PARAGRAPH
               END-IF
           END-IF
           ADD 1 TO P
           MOVE P TO A
           PERFORM UNTIL P > N
               EVALUATE IO-VALUE(P:1)
                 WHEN "/"
                   IF P = A EXIT PARAGRAPH END-IF
                   IF IO-VALUE(A:P - A) = "." OR ".."
                       EXIT PARAGRAPH
                   END-IF
                   COMPUTE A = P + 1
                 WHEN "a" THRU "z" WHEN "A" THRU "Z"
                 WHEN "0" THRU "9" WHEN "-" WHEN "."
                 WHEN "_" WHEN "~" CONTINUE
                 WHEN OTHER EXIT PARAGRAPH
               END-EVALUATE
               ADD 1 TO P
           END-PERFORM
           IF P = A OR P - A > 10 EXIT PARAGRAPH END-IF
           IF IO-VALUE(A:1) = "0" OR IO-VALUE(A:P - A)
             NOT NUMERIC EXIT PARAGRAPH END-IF
           STRING IO-VALUE(1:K - 1) IO-VALUE(H:A - H) "api/"
             IO-VALUE(A:P - A) "/envelope/" INTO TARGET-URL
             ON OVERFLOW MOVE SPACES TO TARGET-URL
           END-STRING.
       CHECK-IP-ALIAS.
      *> libcurl treats some hexadecimal DNS labels as IPv4.
           MOVE H TO I
           PERFORM UNTIL I >= P
               MOVE 0 TO J
               IF IO-VALUE(I:2) = "0x" OR "0X"
                   ADD 2 TO I
                   IF I >= P OR IO-VALUE(I:1) = "."
                       EXIT PARAGRAPH
                   END-IF
                   MOVE 1 TO J
               END-IF
               PERFORM UNTIL I >= P OR IO-VALUE(I:1) = "."
                   EVALUATE IO-VALUE(I:1)
                     WHEN "0" THRU "9" CONTINUE
                     WHEN "a" THRU "f" WHEN "A" THRU "F"
                       IF J = 0 EXIT PARAGRAPH END-IF
                     WHEN OTHER EXIT PARAGRAPH
                   END-EVALUATE
                   ADD 1 TO I
               END-PERFORM
               ADD 1 TO I
           END-PERFORM
           MOVE 1 TO IS-IP.
       CAPTURE-EVENT.
           MOVE SENTRY-CODE TO V-CODE
           MOVE SENTRY-LEVEL TO V-LEVEL
           MOVE SENTRY-TRACEPARENT TO V-PARENT
           CALL "CSVALID" USING VALIDATION
           SET SENTRY-BAD-INPUT TO TRUE
           IF V-ALLOWED NOT = "Y" EXIT PARAGRAPH END-IF
           PERFORM VARYING I FROM 1 BY 1 UNTIL I > CODE-COUNT
               IF V-CODE = KNOWN-CODE(I) EXIT PERFORM END-IF
           END-PERFORM
           IF I > CODE-COUNT EXIT PARAGRAPH END-IF
           SET SENTRY-LOCAL-ERROR TO TRUE
           IF BLOCKED-CLIENT EXIT PARAGRAPH END-IF
           PERFORM GET-TICK
           IF NOT IO-OK EXIT PARAGRAPH END-IF
           IF EXPIRES-AT > IO-TICK
               COMPUTE SENTRY-WAIT-MS = FUNCTION MIN(999999999,
                 EXPIRES-AT - IO-TICK)
               SET SENTRY-LIMITED TO TRUE EXIT PARAGRAPH
           END-IF
           MOVE "REAL" TO IO-ACTION
           CALL "SENTRYIO" USING IO-REC
           IF NOT IO-OK EXIT PARAGRAPH END-IF
           MOVE IO-UTC TO EVENT-TIME
           MOVE "RANDOM" TO IO-ACTION
           CALL "SENTRYIO" USING IO-REC
           IF NOT IO-OK EXIT PARAGRAPH END-IF
           IF V-LEVEL = SPACE MOVE "error" TO V-LEVEL END-IF
           MOVE 1 TO P
           STRING '{"event_id":"' IO-ID '","timestamp":"'
             EVENT-TIME '","platform":"other","level":"'
             FUNCTION TRIM(V-LEVEL) '","logentry":{"formatted":"'
             FUNCTION TRIM(V-CODE) '"}' INTO EVENT-BODY POINTER P
             ON OVERFLOW EXIT PARAGRAPH
           END-STRING
           IF V-TRACE = "Y"
               STRING ',"contexts":{"trace":{"trace_id":"'
                 V-PARENT(4:32) '","span_id":"' V-PARENT(37:16)
                 '"}}' INTO EVENT-BODY POINTER P
                 ON OVERFLOW EXIT PARAGRAPH
               END-STRING
           END-IF
           STRING "}" INTO EVENT-BODY POINTER P
             ON OVERFLOW EXIT PARAGRAPH
           END-STRING
           SUBTRACT 1 FROM P
           MOVE P TO EVENT-LENGTH
           MOVE TARGET-URL TO IO-URL
           MOVE PUBLIC-ID TO IO-PUBLIC
           MOVE BUDGET TO IO-TIMEOUT
           MOVE "REAL" TO IO-ACTION
           CALL "SENTRYIO" USING IO-REC
           IF NOT IO-OK EXIT PARAGRAPH END-IF
           MOVE 1 TO J
           STRING '{"event_id":"' IO-ID '","sent_at":"' IO-UTC
             '"}' X"0A" '{"type":"event","length":'
             FUNCTION TRIM(EVENT-LENGTH) '}' X"0A"
             EVENT-BODY(1:P) X"0A" INTO IO-BODY POINTER J
             ON OVERFLOW EXIT PARAGRAPH
           END-STRING
           COMPUTE IO-LENGTH = J - 1
           MOVE "POST" TO IO-ACTION
           CALL "SENTRYIO" USING IO-REC
           IF IO-RC < 0 EXIT PARAGRAPH END-IF
           MOVE IO-ID TO SENTRY-EVENT-ID
           MOVE IO-STATUS TO SENTRY-HTTP
           EVALUATE TRUE
             WHEN NOT IO-OK SET SENTRY-UNCONFIRMED TO TRUE
             WHEN IO-STATUS = 200 SET SENTRY-OK TO TRUE
             WHEN IO-STATUS = 429 SET SENTRY-LIMITED TO TRUE
             WHEN OTHER SET SENTRY-REJECTED TO TRUE
           END-EVALUATE
           PERFORM CHECK-LIMITS.
       GET-TICK.
           MOVE "MONO" TO IO-ACTION
           CALL "SENTRYIO" USING IO-REC.
       CHECK-LIMITS.
           IF IO-USED < ZERO SET BLOCKED-CLIENT TO TRUE
               EXIT PARAGRAPH
           END-IF
           MOVE 0 TO LONGEST HAS-LIMIT
           MOVE 1 TO A
           PERFORM UNTIL A > IO-USED
               MOVE A TO NEXT-ENTRY
               PERFORM UNTIL NEXT-ENTRY > IO-USED
                   IF IO-LIMITS(NEXT-ENTRY:1) = "," EXIT PERFORM
                   END-IF
                   ADD 1 TO NEXT-ENTRY
               END-PERFORM
               MOVE NEXT-ENTRY TO B
               PERFORM READ-QUOTA
               COMPUTE A = NEXT-ENTRY + 1
           END-PERFORM
           IF HAS-LIMIT = 0 AND IO-STATUS = 429
               IF IO-RETRY IS NUMERIC
                   MOVE IO-RETRY TO LONGEST
               ELSE
                   MOVE 60000 TO LONGEST
               END-IF
           END-IF
           IF LONGEST = ZERO EXIT PARAGRAPH END-IF
           PERFORM GET-TICK
           IF NOT IO-OK SET BLOCKED-CLIENT TO TRUE
               EXIT PARAGRAPH
           END-IF
           COMPUTE EXPIRES-AT = IO-TICK + LONGEST
             ON SIZE ERROR MOVE ALL "9" TO EXPIRES-AT
           END-COMPUTE
           COMPUTE SENTRY-WAIT-MS = FUNCTION MIN(999999999,
             EXPIRES-AT - IO-TICK).
       READ-QUOTA.
           PERFORM UNTIL A >= B
               IF IO-LIMITS(A:1) NOT = SPACE AND X"09"
                   EXIT PERFORM
               END-IF
               ADD 1 TO A
           END-PERFORM
           IF A >= B EXIT PARAGRAPH END-IF
           IF IO-LIMITS(A:1) NOT NUMERIC EXIT PARAGRAPH END-IF
           MOVE 0 TO DELAY-MS FRACTION-N ROUND-UP
           MOVE A TO I
           PERFORM UNTIL I >= B
               MOVE IO-LIMITS(I:1) TO WS-CHAR
               EVALUATE TRUE
                 WHEN WS-CHAR = ":" EXIT PERFORM
                 WHEN WS-CHAR = "." AND FRACTION-N = 0
                   MOVE 1 TO FRACTION-N
                 WHEN WS-CHAR IS NUMERIC
                   MOVE WS-CHAR TO DIGIT-IN
                   IF FRACTION-N < 4
                       COMPUTE DELAY-MS = DELAY-MS * 10 + DIGIT-IN
                         ON SIZE ERROR MOVE ALL "9" TO DELAY-MS
                       END-COMPUTE
                   ELSE
                       IF DIGIT-IN > 0 MOVE 1 TO ROUND-UP END-IF
                   END-IF
                   IF FRACTION-N > 0 ADD 1 TO FRACTION-N END-IF
                 WHEN OTHER EXIT PARAGRAPH
               END-EVALUATE
               ADD 1 TO I
           END-PERFORM
           IF I >= B OR FRACTION-N = 1 EXIT PARAGRAPH END-IF
           IF FRACTION-N = 0 MOVE 1 TO FRACTION-N END-IF
           PERFORM UNTIL FRACTION-N >= 4
               MULTIPLY 10 BY DELAY-MS
                 ON SIZE ERROR MOVE ALL "9" TO DELAY-MS
               END-MULTIPLY
               ADD 1 TO FRACTION-N
           END-PERFORM
           ADD ROUND-UP TO DELAY-MS
             ON SIZE ERROR MOVE ALL "9" TO DELAY-MS
           END-ADD
           ADD 1 TO I
           MOVE I TO J
           MOVE 0 TO APPLIES
           PERFORM UNTIL I >= B
               IF IO-LIMITS(I:1) = ";" OR ":"
                   IF I - J = 5 AND IO-LIMITS(J:5) = "error"
                       MOVE 1 TO APPLIES
                   END-IF
                   IF IO-LIMITS(I:1) = ":" EXIT PERFORM END-IF
                   COMPUTE J = I + 1
               END-IF
               ADD 1 TO I
           END-PERFORM
           IF I >= B EXIT PARAGRAPH END-IF
           IF IO-LIMITS(I - 1:1) = ":" MOVE 1 TO APPLIES END-IF
           IF APPLIES = 1
               MOVE 1 TO HAS-LIMIT
               COMPUTE LONGEST = FUNCTION MAX(DELAY-MS, LONGEST)
           END-IF.
