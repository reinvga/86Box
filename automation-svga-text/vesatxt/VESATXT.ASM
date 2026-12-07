; VESATXT - set a video mode through VBE and stay in it, for the automation
; requests text and wait text.
;
;   VESATXT <mode in hex>       e.g. VESATXT 109 (132x25), VESATXT 3
;
; Sets the mode with INT 10h AX=4F02h, BX=<mode>, then prints one line
; through DOS, on the new screen:
;
;   VESATXT 0109h AX=004Fh BDA mode 47h, 132 cols, 25 rows
;
; (the VBE status, and the mode number, columns and rows the BIOS stored at
; 0040:0049, 0040:004A and 0040:0084), and returns to DOS in that mode.
; Exit code 0 if the BIOS answered 004Fh, 1 if not, 2 for a bad command line.
;
; nasm -f bin -o VESATXT.COM VESATXT.ASM

        cpu     186
        org     100h

start:
        mov     si,81h
.skip:  lodsb
        cmp     al,' '
        je      .skip
        cmp     al,9
        je      .skip
        xor     bx,bx                   ; the mode
        xor     cx,cx                   ; digits seen
.digit: cmp     al,'0'
        jb      .end
        cmp     al,'9'
        jbe     .dec
        and     al,0DFh
        cmp     al,'A'
        jb      .end
        cmp     al,'F'
        ja      .end
        sub     al,'A'-10
        jmp     .add
.dec:   sub     al,'0'
.add:   shl     bx,4
        or      bl,al
        inc     cx
        lodsb
        jmp     .digit
.end:   cmp     al,0Dh
        je      .got
        cmp     al,' '
        jne     usage
.got:   jcxz    usage
        cmp     cx,4
        ja      usage

        mov     [mode],bx
        mov     ax,4F02h
        int     10h
        mov     [status],ax

        mov     di,l_mode
        mov     ax,[mode]
        call    hex16
        mov     di,l_ax
        mov     ax,[status]
        call    hex16
        mov     ax,40h
        mov     es,ax
        mov     al,[es:49h]
        mov     di,l_bda
        call    hex8
        mov     ax,[es:4Ah]
        mov     di,l_cols
        call    dec3
        mov     al,[es:84h]
        xor     ah,ah
        inc     ax
        mov     di,l_rows
        call    dec3
        mov     dx,line
        mov     ah,09h
        int     21h

        mov     al,0
        cmp     word [status],004Fh
        je      .exit
        mov     al,1
.exit:  mov     ah,4Ch
        int     21h

usage:  mov     dx,msg_usage
        mov     ah,09h
        int     21h
        mov     ax,4C02h
        int     21h

; AX as four hex digits at DS:DI.
hex16:  push    ax
        mov     al,ah
        call    hex8
        pop     ax
; AL as two hex digits at DS:DI.
hex8:   push    ax
        shr     al,4
        call    .nib
        pop     ax
        and     al,0Fh
.nib:   add     al,'0'
        cmp     al,'9'
        jbe     .put
        add     al,'A'-'9'-1
.put:   mov     [di],al
        inc     di
        ret

; AX (0-999) as three decimal digits, right aligned with spaces, at DS:DI.
dec3:   mov     bl,10
        add     di,2
        mov     cx,3
.loop:  div     bl
        add     ah,'0'
        mov     [di],ah
        dec     di
        xor     ah,ah
        loop    .loop
        ; leading zeros to spaces
        inc     di
        mov     cx,2
.blank: cmp     byte [di],'0'
        jne     .done
        mov     byte [di],' '
        inc     di
        loop    .blank
.done:  ret

mode    dw      0
status  dw      0
line    db      'VESATXT '
l_mode  db      '0000h AX='
l_ax    db      '0000h BDA mode '
l_bda   db      '00h, '
l_cols  db      '000 cols, '
l_rows  db      '000 rows', 13, 10, '$'
msg_usage db    'VESATXT <mode in hex> sets the mode with INT 10h 4F02h and stays in it', 13, 10, '$'
