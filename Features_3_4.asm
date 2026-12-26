; ROUND TABLE MYSTERY
; Feature 3 - Day voting, elimination and the graveyard
; Feature 4 - Night results, rounds and win checks
;
; Use these five blocks with the Features 1 and 2 file in EMU8086.
; Paste each block at the location in its heading. Keep one END MAIN.
; The shared file supplies the macros, seat arrays and mouse routines.

; ===== BLOCK 1 - Variables and messages =====
; Paste at the end of .DATA, just before .CODE.
; If Feature 5 already declares SUSPICION, keep only one declaration.

; ===== FEATURE 3 - voting =====
VOTES       DB 8 DUP(0)      ; VOTES[i] counts votes received by i
VOTED_FOR   DB 8 DUP(0FFH)   ; VOTED_FOR[i] is the seat chosen by i
MAX_VOTES   DB 0
TIE         DB 0             ; 1 if the highest vote count is shared
ELIMINATED  DB 0FFH          ; 0FFH means nobody was voted out
GRAVEYARD   DB 8 DUP(0)      ; Store eliminated seat indexes
GRAVE_TOP   DW 0             ; Next free index, also the number out

; Feature 5 updates these byte scores. Keep just one SUSPICION array.
SUSPICION   DB 8 DUP(0)
MAX_SUSP    DW 0             ; Compare scores from 0 to 255 as words

; ===== FEATURE 4 - rounds =====
ROUND_NO    DW 0
P_COUNT     DB 0             ; Living Poisoners
G_COUNT     DB 0             ; All other living players
WINNER      DB 0             ; 0 = continue, 1 = guest team, 2 = Poisoners
NIGHT_OUT   DB 0FFH          ; Actual victim after the Doctor acts

; ===== Messages for Features 3 and 4 =====
G_DAY       DB "DAY VOTING$"
G_DAY_END   DB "VOTING RESULT$"
G_OUT       DB "SEAT 0 WAS VOTED OUT$"
G_USER_OUT  DB "YOU WERE VOTED OUT$"
G_TIE       DB "TIE - NOBODY LEAVES$"
G_NO_VOTE   DB "NO VOTES - NOBODY LEAVES$"
G_GRAVE     DB "GRAVEYARD  $"
G_WATCH     DB "SPECTATOR$"
G_TALLY     DB "VOTES $"
G_EMPTY     DB "                                      $"
G_OUT_BODY  DB "OUT $"
SHOW_VOTES  DB 0             ; 1 only when showing the day's result
G_ROUND     DB "ROUND $"
G_END       DB "GAME OVER$"
G_GOOD_WIN  DB "GUESTS AND ALLIES WIN$"
G_BAD_WIN   DB "POISONERS WIN$"

; ===== BLOCK 2 - Start a game =====
; In MENU_PLAY, replace the three calls between CALL PICK_TABLE and
; JMP MENU_TOP with these three calls. Keep both surrounding lines.

    CALL RESET_MATCH        ; Once per game
    CALL SETUP_GAME
    CALL ROUND_ENGINE       ; Repeat nights and days until a team wins

; ===== BLOCK 3 - Refresh the round, graveyard and votes =====
; In SHOW_LINES, insert this block just before the final RET.
; Keep that RET immediately after LINES_DONE.

    ; Also show the round and graveyard after a right click.
    CMP ROUND_NO,0
    JE LINES_DONE
    CALL SHOW_STATUS
LINES_DONE:

; ===== BLOCK 4 - Mark eliminated seats =====
; In DRAW_SEAT, replace the three lines from printChr 79 through
; sayAt ROW_S, COL_S, G_BODY. Keep MOV AX, SI after SEAT_NUMBER.

    ; Feature 3. A gray seat and OUT replace the player's figure.
    DEC COL_S
    CMP ALIVE[SI],0
    JE SEAT_OUT
    printChr 79
    sayAt ROW_S, COL_S, G_BODY
    JMP SEAT_NUMBER
SEAT_OUT:
    CALL GRAY_SEAT
    sayAt ROW_S,COL_S,G_OUT_BODY
SEAT_NUMBER:

; ===== BLOCK 5 - Procedures for Features 3 and 4 =====
; Replace the old NIGHT_RESULT PROC through NIGHT_RESULT ENDP
; with everything below. The revised NIGHT_RESULT is included here.
; Leave the original END MAIN at the very end of the combined file.

; ==============================================================
; FEATURE 4 - follow this procedure to trace one complete round
; ==============================================================

ROUND_ENGINE PROC
NEXT_ROUND:
    INC ROUND_NO
    MOV SHOW_VOTES,0        ; Hide yesterday's votes

    ; Night
    CALL NIGHT_ACTIONS      ; Feature 2 chooses the targets
    CALL NIGHT_RESULT
    CALL CHECK_WIN
    CMP WINNER,0
    JNE MATCH_OVER          ; Skip voting if the night ended the game

    ; Day
    CALL DAY_VOTING
    CALL VOTE_RESULT
    CALL CHECK_WIN
    CALL SHOW_DAY_RESULT
    CMP WINNER,0
    JE NEXT_ROUND

MATCH_OVER:
    setTop G_END
    CMP WINNER,1
    JE GUEST_WIN
    say G_BAD_WIN,G_MENU
    JMP MATCH_WAIT

GUEST_WIN:
    say G_GOOD_WIN,G_MENU
MATCH_WAIT:
    CALL WAIT_CLICK
    RET
ROUND_ENGINE ENDP

; Start a new game. SETUP_GAME handles roles and living seats.
RESET_MATCH PROC
    MOV ROUND_NO,0
    MOV GRAVE_TOP,0
    MOV WINNER,0
    MOV P_COUNT,0
    MOV G_COUNT,0
    MOV NIGHT_OUT,0FFH
    MOV ELIMINATED,0FFH
    MOV TIE,0
    MOV MAX_VOTES,0
    MOV SHOW_VOTES,0
    CALL CLEAR_VOTES
    RET
RESET_MATCH ENDP

; A saved seat never enters the graveyard.
NIGHT_RESULT PROC
    setTop G_OVER
    MOV NIGHT_OUT,0FFH
    MOV AL,KILL_T
    CMP AL,0FFH
    JE NRES_SAFE            ; No target
    CMP AL,SAVE_T
    JE NRES_SAFE            ; Doctor picked the same seat

    MOV NIGHT_OUT,AL
    CALL ELIMINATE
    CMP NIGHT_OUT,0
    JE NRES_USER

    MOV AL,NIGHT_OUT
    INC AL                  ; Index 0 is seat 1
    ADD AL,30H              ; Convert the seat number to ASCII
    MOV G_DEAD[5],AL
    say G_DEAD,G_GOON
    JMP NRES_WAIT

NRES_USER:
    say G_YOUDEAD,G_GOON
    JMP NRES_WAIT
NRES_SAFE:
    say G_SAFE,G_GOON
NRES_WAIT:
    CALL WAIT_CLICK
    RET
NIGHT_RESULT ENDP

; Count only living players. The Doctor and Detective count with Guests.
CHECK_WIN PROC
    MOV P_COUNT,0
    MOV G_COUNT,0
    MOV WINNER,0
    MOV SI,0
    MOV CX,0
    MOV CL,SEATS

WIN_SCAN:
    CMP ALIVE[SI],0
    JE WIN_NEXT
    CMP ROLES[SI],1
    JE COUNT_POISON

    INC G_COUNT
    JMP WIN_NEXT
COUNT_POISON:
    INC P_COUNT
WIN_NEXT:
    INC SI
    LOOP WIN_SCAN

    CMP P_COUNT,0
    JE NO_POISON
    MOV AL,P_COUNT
    CMP AL,G_COUNT
    JGE POISON_WIN          ; P >= G, both counts are at most 8
    RET                     ; WINNER is still 0

NO_POISON:
    MOV WINNER,1
    RET
POISON_WIN:
    MOV WINNER,2
    RET
CHECK_WIN ENDP

; ==============================================================
; FEATURE 3 - collect votes, find the highest count and eliminate
; ==============================================================

DAY_VOTING PROC
    setTop G_DAY
    CALL CLEAR_VOTES

    ; Human voter
    CMP ALIVE[0],0
    JE BOT_VOTING           ; A spectator cannot vote
    CALL USER_PICK
    MOV AL,TARGET           ; Already a number, no ASCII conversion
    MOV VOTED_FOR[0],AL
    MOV AH,0
    MOV SI,AX
    INC VOTES[SI]

    ; Bot voters
BOT_VOTING:
    MOV SI,1
    MOV CX,0
    MOV CL,SEATS
    DEC CX                  ; Exclude the human once

CHECK_BOT:
    CMP ALIVE[SI],0
    JE NEXT_BOT
    PUSH CX                 ; Save the outer loop count
    PUSH SI                 ; Save the current voter
    CALL BOT_VOTE           ; AL holds the chosen seat
    POP SI
    POP CX

    CMP AL,0FFH
    JE NEXT_BOT
    MOV VOTED_FOR[SI],AL
    MOV AH,0
    MOV DI,AX
    INC VOTES[DI]           ; One vote for the chosen seat

NEXT_BOT:
    INC SI
    LOOP CHECK_BOT
    RET
DAY_VOTING ENDP

CLEAR_VOTES PROC
    MOV CX,8
    MOV SI,0
RESET_VOTES:
    MOV VOTES[SI],0
    MOV VOTED_FOR[SI],0FFH
    INC SI
    LOOP RESET_VOTES
    RET
CLEAR_VOTES ENDP

; SI is the voter. DI is the suspect. Return the choice in AL.
BOT_VOTE PROC
    MOV MAX_SUSP,0
    MOV CAND_N,0
    MOV DI,0
    MOV CX,0
    MOV CL,SEATS

CHECK_PLAYER:
    CMP ALIVE[DI],0
    JE NEXT_PLAYER
    CMP SI,DI
    JE NEXT_PLAYER          ; Skip myself

    CMP ROLES[SI],1
    JNE CHECK_DETECTIVE
    CMP ROLES[DI],1
    JE NEXT_PLAYER          ; A Poisoner skips other Poisoners
    JMP CHECK_SUSPICION

CHECK_DETECTIVE:
    CMP ROLES[SI],3
    JNE CHECK_SUSPICION
    CMP FINDS[DI],1
    JNE CHECK_SUSPICION
    MOV AX,DI               ; A known living Poisoner takes priority
    RET

CHECK_SUSPICION:
    MOV AL,SUSPICION[DI]
    MOV AH,0                ; AX now holds a positive score or zero
    CMP AX,MAX_SUSP
    JL NEXT_PLAYER
    JE ADD_CANDIDATE        ; Equal score, keep both

    MOV MAX_SUSP,AX         ; Higher score, start a new list
    MOV CAND_N,0

ADD_CANDIDATE:
    MOV BX,0
    MOV BL,CAND_N
    MOV AX,DI
    MOV CAND[BX],AL
    INC CAND_N

NEXT_PLAYER:
    INC DI
    LOOP CHECK_PLAYER
    CALL PICK_CAND          ; Feature 2 picks from the tied leaders
    RET
BOT_VOTE ENDP

; Only a unique highest vote count eliminates a player.
VOTE_RESULT PROC
    MOV MAX_VOTES,0
    MOV TIE,0
    MOV ELIMINATED,0FFH
    MOV CX,0
    MOV CL,SEATS
    MOV SI,0

COUNT_VOTES:
    CMP ALIVE[SI],0
    JE NEXT_SEAT
    MOV AL,VOTES[SI]
    CMP AL,0
    JE NEXT_SEAT

    CMP AL,MAX_VOTES
    JL NEXT_SEAT
    JE SAME_VOTES

    MOV MAX_VOTES,AL        ; New highest count
    MOV AX,SI
    MOV ELIMINATED,AL       ; Remember the seat with this count
    MOV TIE,0               ; An earlier tie no longer matters
    JMP NEXT_SEAT

SAME_VOTES:
    MOV TIE,1
NEXT_SEAT:
    INC SI
    LOOP COUNT_VOTES

    CMP TIE,1
    JE NO_ELIMINATION
    CMP MAX_VOTES,0
    JE NO_ELIMINATION
    MOV AL,ELIMINATED
    CALL ELIMINATE
    RET

NO_ELIMINATION:
    MOV ELIMINATED,0FFH
    RET
VOTE_RESULT ENDP

; Both phases pass the seat in AL. Only living seats can be removed.
ELIMINATE PROC
    MOV AH,0
    MOV SI,AX
    MOV BX,0
    MOV BL,SEATS
    CMP SI,BX
    JGE ELIM_END            ; Also rejects 0FFH, which is 255
    CMP ALIVE[SI],0
    JE ELIM_END

    MOV ALIVE[SI],0
    MOV BX,GRAVE_TOP
    MOV GRAVEYARD[BX],AL    ; Push the seat onto the graveyard
    INC GRAVE_TOP
    CALL DRAW_SEAT
ELIM_END:
    RET
ELIMINATE ENDP

; ==============================================================
; DISPLAY - use the project's existing drawing and text helpers
; ==============================================================

SHOW_DAY_RESULT PROC
    MOV SHOW_VOTES,1
    setTop G_DAY_END
    CMP MAX_VOTES,0
    JE DAY_EMPTY
    CMP TIE,1
    JE DAY_TIED
    CMP ELIMINATED,0
    JE DAY_USER

    MOV AL,ELIMINATED
    INC AL
    ADD AL,30H
    MOV G_OUT[5],AL         ; Replace the 0 in SEAT 0
    say G_OUT,G_GOON
    JMP DAY_WAIT

DAY_USER:
    say G_USER_OUT,G_GOON
    JMP DAY_WAIT
DAY_TIED:
    say G_TIE,G_GOON
    JMP DAY_WAIT
DAY_EMPTY:
    say G_NO_VOTE,G_GOON
DAY_WAIT:
    CALL WAIT_CLICK
    RET
SHOW_DAY_RESULT ENDP

SHOW_STATUS PROC
    PUSH SI
    PUSH CX
    sayAt 0,27,G_ROUND
    CALL PRINT_ROUND
    CALL SHOW_GRAVEYARD
    CMP ALIVE[0],0
    JNE STATUS_TALLY
    sayAt 1,29,G_WATCH
STATUS_TALLY:
    CALL SHOW_TALLY
    POP CX
    POP SI
    RET
SHOW_STATUS ENDP

; Read from newest to oldest. Keep GRAVE_TOP unchanged.
SHOW_GRAVEYARD PROC
    sayAt 1,0,G_GRAVE
    MOV SI,GRAVE_TOP
    CMP SI,0
    JE GRAVE_EMPTY

GRAVE_NEXT:
    DEC SI
    MOV AL,GRAVEYARD[SI]
    CALL PRINT_SEAT
    printChr ' '
    CMP SI,0
    JNE GRAVE_NEXT
    RET
GRAVE_EMPTY:
    printChr '-'
    RET
SHOW_GRAVEYARD ENDP

; Each vote count fits in one digit because there are at most 8 players.
SHOW_TALLY PROC
    sayAt 24,0,G_EMPTY
    CMP SHOW_VOTES,0
    JE TALLY_END
    sayAt 24,0,G_TALLY
    MOV CX,0
    MOV CL,SEATS
    MOV SI,0
TALLY_SEAT:
    MOV AX,SI
    CALL PRINT_SEAT
    printChr ':'
    MOV DL,VOTES[SI]
    ADD DL,30H
    MOV AH,02H
    INT 21H
    printChr ' '
    INC SI
    LOOP TALLY_SEAT
TALLY_END:
    RET
SHOW_TALLY ENDP

; A number can have multiple digits. Save the remainders, then print.
PRINT_ROUND PROC
    MOV AX,ROUND_NO
    MOV SI,10
    MOV CX,0
ROUND_DIVIDE:
    MOV DX,0
    DIV SI
    PUSH DX
    INC CX
    CMP AX,0
    JNE ROUND_DIVIDE
ROUND_PRINT:
    POP DX
    ADD DL,30H
    MOV AH,02H
    INT 21H
    LOOP ROUND_PRINT
    RET
PRINT_ROUND ENDP

; Replace the head with a gray bar, one text row above the seat.
; Each character cell is 8 pixels wide and 8 pixels tall.
GRAY_SEAT PROC
    MOV BL,8
    MOV AL,COL_S
    MUL BL
    MOV RECT_X,AX
    MOV AL,ROW_S
    DEC AL
    MUL BL
    MOV RECT_Y,AX
    MOV RECT_W,24
    MOV RECT_H,8
    MOV RECT_C,8            ; Gray
    CALL DRAW_RECT
    RET
GRAY_SEAT ENDP
