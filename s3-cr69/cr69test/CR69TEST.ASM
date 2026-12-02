; CR69TEST - S3 Vision964/968, Trio32/64/64V+/64V2: is the CR69 display start kept
; when CR31 and CR51 are written after it?
;
; The Trio32/64 data book describes CR69 (Extended System Control 3) bits 3-0 as display
; start address bits 19-16. When they are not 0 they replace the older bits 19-16 in
; CR31 bits 5-4 and CR51 bits 1-0, and CR69 is a register of its own: writing CR31 or
; CR51 does not change it. This program writes the registers directly, so it does not
; depend on how the video BIOS sets the display start.
;
; Test 1 (text mode): write CR69 = 01h, clear CR31 bits 5-4 and CR51 bits 1-0, read
;   CR69 back. It must still be 01h. Everything is put back afterwards.
; Test 2 (VBE mode 101h, 640x480x256, if the BIOS has it): page 0 (lines 0-479) is blue
;   with a yellow bar at the top, page 1 (lines 480-959) red with a white bar at the
;   top. The display start is then set to line 480 (12C00h) the same way as in test 1,
;   and the VBE window moved back to 0, as a program does when it draws the next frame.
;   Right: the whole screen red, white bar at the top. Wrong: mostly blue.
;
; INT 10h is used only for the mode sets and the VBE window (4F01h, 4F02h, 4F05h).
; Exit code: 0 test 1 passed, 1 test 1 failed, 2 not a chip with CR69.
;
; nasm -f bin -o CR69TEST.COM CR69TEST.ASM

        cpu     386
        org     100h

CRTC    equ     3D4h

start:
        mov     dx,msg_title
        call    puts

        ; Unlock the S3 registers, keeping the old lock values.
        mov     al,38h
        call    crtc_rd
        mov     [old38],al
        mov     al,39h
        call    crtc_rd
        mov     [old39],al
        mov     ax,4838h
        call    crtc_wr
        mov     ax,0A539h
        call    crtc_wr

        mov     al,30h                  ; chip ID
        call    crtc_rd
        mov     [chipid],al
        mov     dx,msg_chip
        call    puts
        mov     al,[chipid]
        call    puthex
        mov     dx,msg_crlf
        call    puts
        cmp     byte [chipid],0D0h      ; Vision964 and later have CR69
        jae     .chip_ok
        mov     dx,msg_nochip
        call    puts
        mov     byte [result],2
        jmp     done

.chip_ok:
        ; ---- Test 1 ----
        call    save_regs
        mov     ax,0169h                ; CR69 = 01h
        call    crtc_wr
        call    clear_old_bits          ; CR31 bits 5-4, CR51 bits 1-0 = 0
        mov     al,69h
        call    crtc_rd
        mov     [read69],al
        call    restore_regs

        cmp     byte [read69],01h
        je      .t1_pass
        mov     byte [result],1
.t1_pass:
        call    print_t1

        ; ---- Test 2 ----
        mov     ax,4F01h                ; mode 101h information
        mov     cx,0101h
        push    ds
        pop     es
        mov     di,modeinfo
        int     10h
        cmp     ax,004Fh
        jne     .no_vbe
        mov     ax,[modeinfo+4]         ; window granularity, KB
        or      ax,ax
        jz      .no_vbe
        mov     bx,ax
        mov     ax,64
        xor     dx,dx
        div     bx
        mov     [step],ax               ; window units per 64 KB
        mov     ax,[modeinfo+8]         ; window A segment
        or      ax,ax
        jnz     .seg_ok
        mov     ax,0A000h
.seg_ok:
        mov     [winseg],ax

        mov     dx,msg_t2key
        call    puts
        xor     ax,ax
        int     16h

        mov     ax,4F02h
        mov     bx,0101h
        int     10h
        cmp     ax,004Fh
        jne     .no_vbe_mode

        call    fill_pages

        ; Display start = line 480 = 307200 bytes = 12C00h doublewords, set the
        ; way the data book describes: CR0C/CR0D, CR69, then the old bits cleared.
        mov     ax,2C0Ch
        call    crtc_wr
        mov     ax,000Dh
        call    crtc_wr
        mov     ax,0169h
        call    crtc_wr
        call    clear_old_bits

        ; Then move the window back to the start of video memory, as a program does
        ; when it starts drawing the next frame. The display start must not change.
        mov     ax,4F05h
        xor     bx,bx
        xor     dx,dx
        int     10h

        xor     ax,ax                   ; look, then any key
        int     16h

        call    restore_regs            ; CR69 back to its old value before the mode set
        mov     ax,0003h
        int     10h
        mov     dx,msg_title
        call    puts
        call    print_t1                ; the mode set cleared the screen
        mov     dx,msg_t2done
        call    puts
        jmp     done

.no_vbe_mode:
        mov     ax,0003h
        int     10h
.no_vbe:
        mov     dx,msg_novbe
        call    puts

done:
        mov     ah,[old38]
        mov     al,38h
        call    crtc_wr
        mov     ah,[old39]
        mov     al,39h
        call    crtc_wr
        mov     al,[result]
        mov     ah,4Ch
        int     21h

; Fill 614400 bytes: page 0 blue (1) with 16 yellow (14) lines on top, page 1 red (4)
; with 16 white (15) lines on top.
fill_pages:
        xor     esi,esi                 ; byte offset in video memory
        xor     bp,bp                   ; 64 KB chunk
.chunk:
        mov     ax,bp
        mul     word [step]
        mov     dx,ax
        mov     ax,4F05h
        xor     bx,bx                   ; window A
        int     10h
        mov     es,[winseg]
        xor     di,di
.byte:
        cmp     esi,614400
        jae     .done
        mov     al,1
        cmp     esi,307200
        jb      .page0
        mov     al,4
        cmp     esi,307200+16*640
        jae     .put
        mov     al,15
        jmp     .put
.page0:
        cmp     esi,16*640
        jae     .put
        mov     al,14
.put:
        stosb
        inc     esi
        or      di,di
        jnz     .byte
        inc     bp
        jmp     .chunk
.done:
        ret

print_t1:
        mov     dx,msg_t1
        call    puts
        mov     al,[read69]
        call    puthex
        mov     dx,msg_pass
        cmp     byte [read69],01h
        je      .out
        mov     dx,msg_fail
.out:
        call    puts
        ret

save_regs:
        mov     al,0Ch
        call    crtc_rd
        mov     [old0c],al
        mov     al,0Dh
        call    crtc_rd
        mov     [old0d],al
        mov     al,31h
        call    crtc_rd
        mov     [old31],al
        mov     al,51h
        call    crtc_rd
        mov     [old51],al
        mov     al,69h
        call    crtc_rd
        mov     [old69],al
        ret

restore_regs:
        mov     ah,[old31]
        mov     al,31h
        call    crtc_wr
        mov     ah,[old51]
        mov     al,51h
        call    crtc_wr
        mov     ah,[old69]
        mov     al,69h
        call    crtc_wr
        mov     ah,[old0c]
        mov     al,0Ch
        call    crtc_wr
        mov     ah,[old0d]
        mov     al,0Dh
        call    crtc_wr
        ret

clear_old_bits:
        mov     al,31h
        call    crtc_rd
        and     al,~30h
        mov     ah,al
        mov     al,31h
        call    crtc_wr
        mov     al,51h
        call    crtc_rd
        and     al,~03h
        mov     ah,al
        mov     al,51h
        call    crtc_wr
        ret

; AL = index -> AL = value
crtc_rd:
        push    dx
        mov     dx,CRTC
        out     dx,al
        inc     dx
        in      al,dx
        pop     dx
        ret

; AL = index, AH = value
crtc_wr:
        push    dx
        mov     dx,CRTC
        out     dx,ax
        pop     dx
        ret

; DS:DX = '$'-terminated string
puts:
        push    ax
        mov     ah,09h
        int     21h
        pop     ax
        ret

; AL as two hex digits and 'h'
puthex:
        push    ax
        push    dx
        mov     ah,al
        shr     al,4
        call    .digit
        mov     al,ah
        and     al,0Fh
        call    .digit
        mov     dl,'h'
        mov     ah,02h
        int     21h
        pop     dx
        pop     ax
        ret
.digit:
        push    ax
        add     al,'0'
        cmp     al,'9'
        jbe     .out
        add     al,7
.out:
        mov     dl,al
        mov     ah,02h
        int     21h
        pop     ax
        ret

msg_title   db  'CR69TEST - S3 CR69 display start, kept after CR31/CR51 writes?',13,10,'$'
msg_chip    db  'Chip ID (CR30): $'
msg_nochip  db  'Not a Vision964/968 or Trio: no CR69. Nothing tested.',13,10,'$'
msg_t1      db  'Test 1: CR69 = 01h, then CR31 bits 5-4 and CR51 bits 1-0 cleared;',13,10
            db  '        CR69 reads back $'
msg_pass    db  ': PASS',13,10,'$'
msg_fail    db  ': FAIL (01h expected)',13,10,'$'
msg_t2key   db  'Test 2: mode 101h, display start set to line 480 through CR69,',13,10
            db  '        then the VBE window moved to 0.',13,10
            db  '        Right: all red, white bar at the top. Wrong: mostly blue.',13,10
            db  '        Press a key to start, and a key again to leave.',13,10,'$'
msg_t2done  db  'Test 2 done: the result is what the screen showed.',13,10,'$'
msg_novbe   db  'Test 2 skipped: no VBE mode 101h.',13,10,'$'
msg_crlf    db  13,10,'$'

result  db      0
old38   db      0
old39   db      0
chipid  db      0
read69  db      0
old0c   db      0
old0d   db      0
old31   db      0
old51   db      0
old69   db      0
step    dw      1
winseg  dw      0A000h
modeinfo times 256 db 0
