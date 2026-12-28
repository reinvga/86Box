; Vendor video BIOS regression walk. Mailbox at 0040:00F0 (physical 4F0h):
; F0 step (guest), F1 ack (host), F2 mode word, F4 kind, F6 AX of the BIOS call, F8 bank errors, FA banks tested
; kind 1 = mode set and filled, 2 = display start moved, 3 = text mode, 0FFh = done
bits 16
org 100h
        cld
        xor ax,ax
        mov [step],al
        mov si,modes
next:   lodsw
        cmp ax,0FFFFh
        je done
        mov [mode],ax
        push si
        call domode
        pop si
        jmp next
done:   mov ax,3
        int 10h
        mov dx,msg
        mov ah,9
        int 21h
        mov word [mode],3
        mov byte [kind],0FFh
        call signal
        mov ax,4C00h
        int 21h

domode: mov word [errs],0
        mov word [banks],0
        mov ax,[mode]
        test ax,0FF00h
        jnz vbe
        int 10h
        mov word [rc],4Fh
        mov al,[mode]
        cmp al,3
        je text
        mov ax,0A000h
        mov es,ax
        xor dx,dx
        call fill
        mov byte [kind],1
        jmp signal
text:   mov dx,msg
        mov ah,9
        int 21h
        mov byte [kind],3
        jmp signal
vbe:    mov ax,4F01h
        mov cx,[mode]
        and cx,1FFh
        push ds
        pop es
        mov di,info
        int 10h
        mov ax,4F02h
        mov bx,[mode]
        int 10h
        mov [rc],ax
        cmp ax,4Fh
        jne .sig
        ; banks per 64 KB
        mov ax,64
        xor dx,dx
        mov cx,[info+4]
        jcxz .sig
        div cx
        mov [gran],ax
        ; memory size
        push ds
        pop es
        mov di,vinfo
        mov ax,4F00h
        int 10h
        mov ax,[vinfo+12h]
        mov [banks],ax
        mov ax,0A000h
        mov es,ax
        xor dx,dx
.f:     call setbank
        call fill
        inc dx
        cmp dx,[banks]
        jb .f
        xor dx,dx
.v:     call setbank
        call verify
        inc dx
        cmp dx,[banks]
        jb .v
        xor dx,dx
        call setbank
.sig:   mov byte [kind],1
        call signal
        cmp word [rc],4Fh
        jne .ret
        ; move the display start to line 430
        mov ax,4F07h
        xor bx,bx
        xor cx,cx
        mov dx,430
        int 10h
        mov [rc],ax
        mov byte [kind],2
        call signal
.ret:   ret

setbank: push dx                ; DX = 64 KB bank
        mov ax,dx
        mul word [gran]
        mov dx,ax
        xor bx,bx
        mov ax,4F05h
        int 10h
        pop dx
        ret
fill:   xor di,di
        mov cx,8000h
.l:     mov ax,di
        shr ax,3
        xor al,dl
        add ah,dl
        stosw
        loop .l
        ret
verify: xor di,di
        mov cx,8000h
.l:     mov ax,di
        shr ax,3
        xor al,dl
        add ah,dl
        scasw
        je .o
        inc word [errs]
.o:     loop .l
        ret

signal: push ds
        push es
        mov ax,40h
        mov es,ax
        mov ax,[mode]
        mov [es:0F2h],ax
        mov al,[kind]
        mov [es:0F4h],al
        mov ax,[rc]
        mov [es:0F6h],ax
        mov ax,[errs]
        mov [es:0F8h],ax
        mov ax,[banks]
        mov [es:0FAh],ax
        inc byte [step]
        mov al,[step]
        mov [es:0F0h],al
.w:     cmp [es:0F1h],al
        jne .w
        pop es
        pop ds
        ret

modes:  dw 03h,13h,12h,100h,03h,101h,103h,03h,105h,111h,114h,117h,112h,115h,4101h,4111h,03h,0FFFFh
msg:    db 'Vendor BIOS text mode check: The quick brown fox 0123456789',13,10,'$'
step:   db 0
kind:   db 0
mode:   dw 0
rc:     dw 0
errs:   dw 0
banks:  dw 0
gran:   dw 1
        align 16
vinfo:  db 'VBE2'
        times 508 db 0
info:   times 256 db 0
