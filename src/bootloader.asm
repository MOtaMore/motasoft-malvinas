[BITS 16]
[ORG 0x7C00]

; Bootloader de 32 bits - MalvinasOS
; Carga el kernel y cambia a modo protegido

start:
    ; Inicializar segmentos
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti

    ; Limpiar pantalla
    mov ax, 0x0003
    int 0x10

    ; Mostrar mensaje de bienvenida
    mov si, msg_welcome
    call print_string

    ; Cargar el kernel desde disco a 0x10000 (64KB)
    mov ax, 0x1000
    mov es, ax
    xor bx, bx
    
    mov ah, 0x02        ; Función: leer sectores
    mov al, 0x20        ; Leer 32 sectores (16 KB)
    mov ch, 0x00        ; Cilindro 0
    mov cl, 0x02        ; Sector 2
    mov dh, 0x00        ; Cabeza 0
    mov dl, 0x00        ; Disco 0
    int 0x13
    
    jc error_load

    mov si, msg_loaded
    call print_string

    ; Habilitar la línea A20
    call enable_a20

    ; Cargar la GDT
    lgdt [gdt_descriptor]

    ; Cambiar a modo protegido
    mov eax, cr0
    or eax, 1
    mov cr0, eax

    ; Saltar a código de 32 bits
    jmp 0x08:protected_mode

enable_a20:
    ; Método del teclado para habilitar A20
    call wait_input
    mov al, 0xAD
    out 0x64, al
    
    call wait_input
    mov al, 0xD0
    out 0x64, al
    
    call wait_output
    in al, 0x60
    push ax
    
    call wait_input
    mov al, 0xD1
    out 0x64, al
    
    call wait_input
    pop ax
    or al, 2
    out 0x60, al
    
    call wait_input
    mov al, 0xAE
    out 0x64, al
    
    call wait_input
    ret

wait_input:
    in al, 0x64
    test al, 2
    jnz wait_input
    ret

wait_output:
    in al, 0x64
    test al, 1
    jz wait_output
    ret

[BITS 32]
protected_mode:
    ; Configurar segmentos de datos
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, 0x90000
    
    ; Saltar al kernel de 32 bits
    jmp 0x10000

[BITS 16]

error_load:
    mov si, msg_error
    call print_string
    hlt

print_string:
    ; SI apunta al string
    ; Usar BIOS int 10h
.loop:
    lodsb
    cmp al, 0
    je .done
    mov ah, 0x0E
    mov bh, 0x00
    int 0x10
    jmp .loop
.done:
    ret

; GDT (Global Descriptor Table)
gdt_start:
    ; Descriptor nulo
    dq 0x0

gdt_code:
    ; Descriptor de código
    dw 0xFFFF       ; Límite (0-15)
    dw 0x0000       ; Base (0-15)
    db 0x00         ; Base (16-23)
    db 10011010b    ; Flags de acceso
    db 11001111b    ; Flags + límite (16-19)
    db 0x00         ; Base (24-31)

gdt_data:
    ; Descriptor de datos
    dw 0xFFFF
    dw 0x0000
    db 0x00
    db 10010010b
    db 11001111b
    db 0x00

gdt_end:

gdt_descriptor:
    dw gdt_end - gdt_start - 1
    dd gdt_start

msg_welcome: db "MalvinasOS 32-bit - Iniciando...", 0x0D, 0x0A, 0
msg_loaded:  db "Kernel de 32 bits cargado. Cambiando a modo protegido...", 0x0D, 0x0A, 0
msg_error:   db "Error cargando kernel", 0x0D, 0x0A, 0

; Rellenar hasta 510 bytes y agregar firma de boot
times 510 - ($-$$) db 0
dw 0xAA55
