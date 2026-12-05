; SR15TEST - S3 Trio32/64/64V+: does SR15 bit 4 (DCLK / 2) halve the frame rate,
; and does it leave it alone in the clock-doubled 8-bit mode (SR18 bit 7)?
;
; The Trio32/64 and Trio64V+ data books describe SR15 bit 4 as "Divide DCLK by 2". In
; color mode 8 (CR67 bits 7-4 = 0001b, two 8-bit pixels per VCLK), SR15 bit 4 (or bit 6)
; and SR18 bit 7 must be set: DCLK / 2 is then VCLK, and the undivided DCLK clocks the
; pixels out, so the pixel rate stays at DCLK.
;
; Part 1 (text mode 3, registers only). The frame rate is measured four times, by
; counting vertical retraces (3DAh bit 3) over 36 BIOS timer ticks (about 2 s):
;   A  MISC clock select 01b (28.322 MHz), as mode 3 leaves it      about 70 Hz
;   B  MISC clock select 11b, DCLK PLL programmed to 28.34 MHz        about 70 Hz
;   C  B with SR15 bit 4 set (DCLK / 2)                               about 35 Hz
;   D  C with CR67 bits 7-4 = 0001b and SR18 bit 7 set (mode 8)       about 70 Hz
; Everything is put back afterwards. C must be half of B, D the same as B.
;
; Part 2 (SR15TEST /V): the frame rate of VBE modes 10Dh, 10Eh, 10Fh, 101h and 107h, each
; set through INT 10h 4F02h if the BIOS has it. No register is read or written.
;
; INT 10h is used only for mode sets (00h, 4F01h, 4F02h).
; Exit code: 0 C and D as expected, 1 not, 2 not an S3 chip with SR15.
;
; nasm -f bin -o SR15TEST.COM SR15TEST.ASM

        cpu     386
        org     100h

CRTC    equ     3D4h
SEQ     equ     3C4h
TICKS   equ     36                      ; BIOS timer ticks per measurement

start:
        mov     ax,0003h
        int     10h
        mov     dx,msg_title
        call    puts

        mov     si,81h                  ; /V on the command line: part 2
.arg:   lodsb
        cmp     al,0Dh
        je      .arg_done
        and     al,0DFh
        cmp     al,'V'
        jne     .arg
        mov     byte [vbe],1
.arg_done:

        ; Unlock the S3 registers, keeping the old lock values.
        mov     al,38h
        call    crtc_rd
        mov     [old38],al
        mov     al,39h
        call    crtc_rd
        mov     [old39],al
        mov     dx,SEQ
        mov     al,08h
        out     dx,al
        inc     dx
        in      al,dx
        mov     [oldsr8],al
        mov     ax,4838h
        call    crtc_wr
        mov     ax,0A539h
        call    crtc_wr
        mov     ax,0608h                ; SR08 = 06h unlocks SR09-SR18
        call    seq_wr

        mov     al,30h                  ; chip ID
        call    crtc_rd
        mov     [chipid],al
        mov     al,2Eh                  ; device ID low
        call    crtc_rd
        mov     [devid],al
        mov     dx,msg_chip
        call    puts
        mov     al,[chipid]
        call    puthex
        mov     dx,msg_dev
        call    puts
        mov     al,[devid]
        call    puthex
        mov     dx,msg_crlf
        call    puts
        cmp     byte [chipid],0E1h      ; Trio32/64/64V+/64V2
        je      .chip_ok
        mov     dx,msg_nochip
        call    puts
        mov     byte [result],2
        jmp     done

.chip_ok:
        call    part1
        cmp     byte [vbe],0
        je      .report
        call    part2
        mov     dx,msg_title            ; the mode sets cleared the screen
        call    puts
.report:
        call    report1
        cmp     byte [vbe],0
        je      done
        call    report2

done:
        mov     ax,[old38]              ; AL = CR38 value
        mov     ah,al
        mov     al,38h
        call    crtc_wr
        mov     ah,[old39]
        mov     al,39h
        call    crtc_wr
        mov     ah,[oldsr8]
        mov     al,08h
        call    seq_wr
        mov     ah,4Ch
        mov     al,[result]
        int     21h

; ---- Part 1 ----
part1:
        mov     dx,3CCh                 ; save MISC, SR12, SR13, SR15, SR18, CR67
        in      al,dx
        mov     [misc],al
        mov     al,12h
        call    seq_rd
        mov     [sr12],al
        mov     al,13h
        call    seq_rd
        mov     [sr13],al
        mov     al,15h
        call    seq_rd
        mov     [sr15],al
        mov     al,18h
        call    seq_rd
        mov     [sr18],al
        mov     al,67h
        call    crtc_rd
        mov     [cr67],al

        ; A: as mode 3 left it.
        call    measure
        mov     [hz_a],ax

        ; B: the DCLK PLL at 28.34 MHz = 14.318 MHz * 95 / 6 / 2^3 (VCO 226.7 MHz).
        mov     ax,6412h                ; SR12: N2 = 3, N1 = 6 - 2
        call    seq_wr
        mov     ax,5D13h                ; SR13: M = 95 - 2
        call    seq_wr
        mov     ah,[sr15]
        and     ah,0CFh                 ; DCLK / 2 off
        mov     [sr15b],ah
        or      ah,20h                  ; load the PLL values now
        mov     al,15h
        call    seq_wr
        mov     ah,[sr15b]
        mov     al,15h
        call    seq_wr
        mov     al,[misc]
        or      al,0Ch                  ; clock select 11b: the DCLK PLL
        mov     dx,3C2h
        out     dx,al
        call    measure
        mov     [hz_b],ax

        ; C: SR15 bit 4, DCLK / 2.
        mov     ah,[sr15b]
        or      ah,10h
        mov     al,15h
        call    seq_wr
        call    measure
        mov     [hz_c],ax

        ; D: color mode 8 with SR18 bit 7, two pixels per VCLK.
        mov     ah,[cr67]
        and     ah,0Fh
        or      ah,10h
        mov     al,67h
        call    crtc_wr
        mov     ah,[sr18]
        or      ah,80h
        mov     al,18h
        call    seq_wr
        call    measure
        mov     [hz_d],ax

        ; Put everything back.
        mov     ah,[sr18]
        mov     al,18h
        call    seq_wr
        mov     ah,[cr67]
        mov     al,67h
        call    crtc_wr
        mov     ah,[sr12]
        mov     al,12h
        call    seq_wr
        mov     ah,[sr13]
        mov     al,13h
        call    seq_wr
        mov     ah,[sr15b]
        or      ah,20h
        mov     al,15h
        call    seq_wr
        mov     ah,[sr15]
        mov     al,15h
        call    seq_wr
        mov     al,[misc]
        mov     dx,3C2h
        out     dx,al

        ret

report1:
        mov     dx,msg_a
        mov     ax,[hz_a]
        call    put_hz
        mov     dx,msg_b
        mov     ax,[hz_b]
        call    put_hz
        mov     dx,msg_c
        mov     ax,[hz_c]
        call    put_hz
        mov     dx,msg_d
        mov     ax,[hz_d]
        call    put_hz

        ; C must be B / 2 and D must be B, each within 3 %.
        mov     ax,[hz_c]
        shl     ax,1
        mov     bx,[hz_b]
        call    near_eq
        mov     dx,msg_c_pass
        jnc     .c_ok
        mov     dx,msg_c_fail
        mov     byte [result],1
.c_ok:  call    puts
        mov     ax,[hz_d]
        mov     bx,[hz_b]
        call    near_eq
        mov     dx,msg_d_pass
        jnc     .d_ok
        mov     dx,msg_d_fail
        mov     byte [result],1
.d_ok:  call    puts
        ret

; ---- Part 2 ----
part2:
        mov     si,vbe_modes
        mov     di,vbe_hz
.next:  lodsw
        or      ax,ax
        jz      .end
        mov     [mode],ax
        mov     word [di],0             ; 0: not available
        mov     cx,ax
        mov     ax,4F01h
        push    ds
        pop     es
        push    di
        mov     di,modeinfo
        push    si
        int     10h
        pop     si
        pop     di
        cmp     ax,004Fh
        jne     .none
        test    byte [modeinfo],1       ; supported by the hardware
        jz      .none
        mov     ax,4F02h
        mov     bx,[mode]
        push    si
        push    di
        int     10h
        pop     di
        pop     si
        cmp     ax,004Fh
        jne     .none
        call    measure
        mov     [di],ax
.none:  add     di,2
        jmp     .next
.end:   mov     ax,0003h
        int     10h
        ret

report2:
        mov     dx,msg_vbe
        call    puts
        mov     si,vbe_modes
        mov     di,vbe_hz
.next:  lodsw
        or      ax,ax
        jz      .end
        mov     [mode],ax
        call    put_mode
        mov     ax,[di]
        add     di,2
        or      ax,ax
        jz      .none
        mov     dx,msg_empty
        push    si
        push    di
        call    put_hz
        pop     di
        pop     si
        jmp     .next
.none:  mov     dx,msg_nomode
        call    puts
        jmp     .next
.end:   ret

put_mode:
        mov     dx,msg_mode
        call    puts
        mov     al,[mode+1]
        call    puthex
        mov     al,[mode]
        call    puthex
        mov     dx,msg_h
        jmp     puts

; Frame rate in 0.1 Hz in AX: vertical retraces counted over TICKS timer ticks.
measure:
        push    es
        push    si
        xor     ax,ax
        mov     es,ax
        sti
        mov     ax,[es:046Ch]           ; wait for a tick to start on its edge
.t0:    cmp     ax,[es:046Ch]
        je      .t0
        mov     si,[es:046Ch]
        add     si,TICKS
        xor     cx,cx                   ; retrace starts counted
        mov     dx,3DAh
        in      al,dx
        mov     bl,al
.loop:  in      al,dx
        mov     bh,al
        not     bl
        and     bl,al                   ; bits that went 0 -> 1
        test    bl,08h
        jz      .no
        inc     cx
.no:    mov     bl,bh
        mov     ax,[es:046Ch]
        cmp     ax,si
        jne     .loop
        ; 0.1 Hz = count * 10 * 1193182 / (65536 * TICKS)
        movzx   eax,cx
        mov     ebx,11931820
        mul     ebx
        mov     ebx,65536 * TICKS
        div     ebx
        pop     si
        pop     es
        ret

; CF clear if AX is within 3 % of BX.
near_eq:
        movzx   eax,ax
        movzx   ebx,bx
        sub     eax,ebx
        jns     .pos
        neg     eax
.pos:   imul    eax,eax,100
        imul    ebx,ebx,3
        cmp     eax,ebx
        ja      .no
        clc
        ret
.no:    stc
        ret

; Print the string at DX, then AX (0.1 Hz) as "nnn.n Hz".
put_hz:
        push    ax
        call    puts
        pop     ax
        xor     dx,dx
        mov     bx,10
        div     bx
        push    dx
        call    putdec
        mov     dl,'.'
        mov     ah,2
        int     21h
        pop     dx
        add     dl,'0'
        mov     ah,2
        int     21h
        mov     dx,msg_hz
        jmp     puts

putdec:                                 ; AX unsigned
        xor     cx,cx
        mov     bx,10
.d:     xor     dx,dx
        div     bx
        push    dx
        inc     cx
        or      ax,ax
        jnz     .d
.p:     pop     dx
        add     dl,'0'
        mov     ah,2
        int     21h
        loop    .p
        ret

crtc_rd:                                ; AL = index -> AL = value
        mov     dx,CRTC
        out     dx,al
        inc     dx
        in      al,dx
        ret

crtc_wr:                                ; AL = index, AH = value
        mov     dx,CRTC
        out     dx,ax
        ret

seq_rd:                                 ; AL = index -> AL = value
        mov     dx,SEQ
        out     dx,al
        inc     dx
        in      al,dx
        ret

seq_wr:                                 ; AL = index, AH = value
        mov     dx,SEQ
        out     dx,ax
        ret

puts:
        mov     ah,9
        int     21h
        ret

puthex:
        push    ax
        shr     al,4
        call    .nib
        pop     ax
        and     al,0Fh
.nib:   add     al,'0'
        cmp     al,'9'
        jbe     .out
        add     al,7
.out:   mov     dl,al
        mov     ah,2
        int     21h
        ret

msg_title   db  'SR15TEST - S3 Trio SR15 bit 4 (DCLK / 2) and SR18 bit 7',13,10,'$'
msg_chip    db  'CR30 chip ID: $'
msg_dev     db  'h, CR2E device ID: $'
msg_crlf    db  'h',13,10,'$'
msg_nochip  db  'Not an S3 Trio (CR30 is not E1h).',13,10,'$'
msg_a       db  'A  clock 01b (28.322 MHz)            $'
msg_b       db  'B  DCLK PLL 28.34 MHz                $'
msg_c       db  'C  B + SR15 bit 4 (DCLK / 2)         $'
msg_d       db  'D  C + CR67 mode 8 + SR18 bit 7      $'
msg_hz      db  ' Hz',13,10,'$'
msg_c_pass  db  'C = B / 2: PASS',13,10,'$'
msg_c_fail  db  'C = B / 2: FAIL',13,10,'$'
msg_d_pass  db  'D = B:     PASS',13,10,'$'
msg_d_fail  db  'D = B:     FAIL',13,10,'$'
msg_vbe     db  'VBE modes:',13,10,'$'
msg_mode    db  '  $'
msg_h       db  'h $'
msg_empty   db  '$'
msg_nomode  db  'not available',13,10,'$'

vbe_modes   dw  010Dh, 010Eh, 010Fh, 0101h, 0107h, 0

result      db  0
vbe         db  0
old38       db  0, 0
old39       db  0
oldsr8      db  0
chipid      db  0
devid       db  0
misc        db  0
sr12        db  0
sr13        db  0
sr15        db  0
sr15b       db  0
sr18        db  0
cr67        db  0
mode        dw  0
hz_a        dw  0
hz_b        dw  0
hz_c        dw  0
hz_d        dw  0
vbe_hz      times 8 dw 0
modeinfo    times 256 db 0
