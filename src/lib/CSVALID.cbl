      *> SPDX-License-Identifier: MIT
      *> lib / sentry-sdk. Symbolic labels and trace correlation.
       IDENTIFICATION DIVISION.
       PROGRAM-ID. CSVALID.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01 J PIC 999.
       01 K PIC 999.
       01 GLYPH PIC X.
       LINKAGE SECTION.
       COPY CSVALREC.
       PROCEDURE DIVISION USING VALIDATION.
       MAIN-LOGIC.
           PERFORM VALIDATE-INPUT
           GOBACK.
       VALIDATE-INPUT.
           MOVE "N" TO V-ALLOWED
           IF V-LEVEL = SPACE OR "error" OR "warning"
               IF V-CODE(1:1) >= "A" AND V-CODE(1:1) <= "Z"
                   MOVE "Y" TO V-ALLOWED
                   PERFORM CHECK-CODE
               END-IF
           END-IF
           PERFORM CHECK-CONTEXT.
       CHECK-CODE.
           MOVE 1 TO K
           PERFORM VARYING J FROM 2 BY 1 UNTIL J > 64
               IF V-CODE(J:1) NOT = SPACE MOVE J TO K END-IF
           END-PERFORM
           MOVE 1 TO J
           PERFORM UNTIL J >= K
               ADD 1 TO J
               MOVE V-CODE(J:1) TO GLYPH
               EVALUATE TRUE
                 WHEN GLYPH >= "0" AND GLYPH <= "9"
                 WHEN GLYPH >= "A" AND GLYPH <= "Z"
                 WHEN GLYPH = "-" OR "_"
                   CONTINUE
                 WHEN OTHER
                   MOVE "N" TO V-ALLOWED
               END-EVALUATE
           END-PERFORM.
       CHECK-CONTEXT.
           IF V-PARENT(1:3) NOT = "00-"
              OR V-PARENT(36:1) NOT = "-"
              OR (V-PARENT(53:3) NOT = "-00" AND "-01")
              OR V-PARENT(4:32) = "00000000000000000000000000000000"
              OR V-PARENT(37:16) = "0000000000000000"
               MOVE "N" TO V-TRACE
           ELSE
               MOVE "Y" TO V-TRACE
               PERFORM CHECK-HEX
           END-IF.
       CHECK-HEX.
           PERFORM VARYING J FROM 4 BY 1 UNTIL J > 52
               MOVE V-PARENT(J:1) TO GLYPH
               EVALUATE TRUE
                 WHEN J = 36
                 WHEN GLYPH >= "0" AND GLYPH <= "9"
                 WHEN GLYPH >= "a" AND GLYPH <= "f"
                   CONTINUE
                 WHEN OTHER
                   MOVE "N" TO V-TRACE
               END-EVALUATE
           END-PERFORM.
