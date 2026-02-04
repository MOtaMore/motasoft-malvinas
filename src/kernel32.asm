[BITS 32]
[ORG 0x10000]

; Kernel de 32 bits - MalvinasOS
; Modo protegido con acceso directo a hardware

; Constantes
VIDEO_MEMORY equ 0xB8000
VIDEO_WIDTH equ 80
VIDEO_HEIGHT equ 25
WHITE_ON_BLACK equ 0x0F
CYAN_ON_BLACK equ 0x0B

global _start
_start:
    ; Inicializar segmentos
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, 0x90000

    ; Limpiar pantalla
    call clear_screen

    ; Mostrar banner
    mov esi, msg_banner
    mov bl, CYAN_ON_BLACK
    call print_string_color

    mov esi, msg_welcome
    call print_string
    
    mov esi, msg_version
    call print_string
    
    mov esi, msg_ready
    call print_string

    ; Configurar IDT básica
    call setup_idt

    ; Habilitar interrupciones
    sti

; Loop principal del kernel
kernel_loop:
    ; Mostrar prompt
    mov esi, msg_prompt
    call print_string

    ; Leer comando
    mov edi, cmd_buffer
    call read_line

    ; Procesar comando
    mov esi, cmd_buffer
    
    ; Comando vacío
    cmp byte [cmd_buffer], 0
    je kernel_loop

    ; Comando: help
    mov esi, cmd_buffer
    mov edi, cmd_help
    call strcmp
    cmp eax, 0
    je cmd_help_handler

    ; Comando: clear
    mov esi, cmd_buffer
    mov edi, cmd_clear
    call strcmp
    cmp eax, 0
    je cmd_clear_handler

    ; Comando: ver
    mov esi, cmd_buffer
    mov edi, cmd_ver
    call strcmp
    cmp eax, 0
    je cmd_ver_handler

    ; Comando: about
    mov esi, cmd_buffer
    mov edi, cmd_about
    call strcmp
    cmp eax, 0
    je cmd_about_handler

    ; Comando: mem
    mov esi, cmd_buffer
    mov edi, cmd_mem
    call strcmp
    cmp eax, 0
    je cmd_mem_handler

    ; Comando: cpuinfo
    mov esi, cmd_buffer
    mov edi, cmd_cpuinfo
    call strcmp
    cmp eax, 0
    je cmd_cpuinfo_handler

    ; Comando: echo
    mov esi, cmd_buffer
    mov edi, cmd_echo
    call strcmp_starts
    cmp eax, 0
    je cmd_echo_handler

    ; Comando: shutdown
    mov esi, cmd_buffer
    mov edi, cmd_shutdown
    call strcmp
    cmp eax, 0
    je cmd_shutdown_handler

    ; Comando desconocido
    mov esi, msg_unknown
    call print_string
    jmp kernel_loop

; === Handlers de comandos ===

cmd_help_handler:
    mov esi, msg_help
    call print_string
    jmp kernel_loop

cmd_clear_handler:
    call clear_screen
    jmp kernel_loop

cmd_ver_handler:
    mov esi, msg_version_full
    call print_string
    jmp kernel_loop

cmd_about_handler:
    mov esi, msg_about
    call print_string
    jmp kernel_loop

cmd_mem_handler:
    mov esi, msg_mem_info
    call print_string
    jmp kernel_loop

cmd_cpuinfo_handler:
    mov esi, msg_cpu_header
    call print_string
    
    ; Obtener vendor ID
    xor eax, eax
    cpuid
    mov [cpu_vendor], ebx
    mov [cpu_vendor+4], edx
    mov [cpu_vendor+8], ecx
    
    mov esi, msg_cpu_vendor
    call print_string
    mov esi, cpu_vendor
    call print_string
    call print_newline
    
    ; Obtener información del procesador
    mov eax, 1
    cpuid
    
    mov esi, msg_cpu_family
    call print_string
    mov eax, [esp-16]
    shr eax, 8
    and eax, 0xF
    add al, '0'
    mov [temp_char], al
    mov esi, temp_char
    call print_string
    call print_newline
    
    call print_newline
    jmp kernel_loop

cmd_echo_handler:
    cmp byte [cmd_buffer + 5], 0
    je .empty
    mov esi, cmd_buffer + 5
    call print_string
.empty:
    call print_newline
    jmp kernel_loop

cmd_shutdown_handler:
    mov esi, msg_shutdown
    call print_string
    
    ; ACPI shutdown (funciona en QEMU)
    mov dx, 0x604
    mov ax, 0x2000
    out dx, ax
    
    ; Si no funciona, halt
    cli
    hlt

; === Funciones de video ===

clear_screen:
    pushad
    mov edi, VIDEO_MEMORY
    mov ecx, VIDEO_WIDTH * VIDEO_HEIGHT
    mov ax, 0x0F20  ; Espacio blanco
.loop:
    mov [edi], ax
    add edi, 2
    loop .loop
    
    ; Resetear cursor
    mov dword [cursor_pos], 0
    popad
    ret

print_string:
    pushad
    mov bl, WHITE_ON_BLACK
    jmp print_string_internal

print_string_color:
    pushad
    ; BL ya contiene el color
print_string_internal:
    mov edi, [cursor_pos]
    shl edi, 1
    add edi, VIDEO_MEMORY
.loop:
    lodsb
    cmp al, 0
    je .done
    
    cmp al, 0x0A  ; Line feed
    je .newline
    
    cmp al, 0x0D  ; Carriage return
    je .loop      ; Ignorar
    
    ; Escribir carácter
    mov [edi], al
    mov [edi+1], bl
    add edi, 2
    jmp .loop

.newline:
    ; Calcular nueva posición
    mov eax, [cursor_pos]
    xor edx, edx
    mov ecx, VIDEO_WIDTH
    div ecx
    inc eax
    mul ecx
    mov [cursor_pos], eax
    
    mov edi, eax
    shl edi, 1
    add edi, VIDEO_MEMORY
    jmp .loop

.done:
    ; Actualizar posición del cursor
    sub edi, VIDEO_MEMORY
    shr edi, 1
    mov [cursor_pos], edi
    popad
    ret

print_newline:
    pushad
    mov eax, [cursor_pos]
    xor edx, edx
    mov ecx, VIDEO_WIDTH
    div ecx
    inc eax
    mul ecx
    mov [cursor_pos], eax
    popad
    ret

print_char:
    ; AL contiene el carácter
    pushad
    mov edi, [cursor_pos]
    shl edi, 1
    add edi, VIDEO_MEMORY
    mov [edi], al
    mov byte [edi+1], WHITE_ON_BLACK
    inc dword [cursor_pos]
    popad
    ret

; === Funciones de teclado ===

read_line:
    pushad
    xor ecx, ecx  ; Contador de caracteres
.loop:
    call wait_for_key
    
    cmp al, 0x0D  ; Enter
    je .done
    
    cmp al, 0x08  ; Backspace
    je .backspace
    
    cmp ecx, 63   ; Límite de buffer
    jge .loop
    
    ; Imprimir carácter
    call print_char
    
    ; Guardar en buffer
    mov [edi + ecx], al
    inc ecx
    jmp .loop

.backspace:
    cmp ecx, 0
    je .loop
    
    ; Retroceder cursor
    dec dword [cursor_pos]
    mov eax, [cursor_pos]
    shl eax, 1
    add eax, VIDEO_MEMORY
    mov word [eax], 0x0F20  ; Espacio
    
    dec ecx
    jmp .loop

.done:
    mov byte [edi + ecx], 0
    call print_newline
    popad
    ret

wait_for_key:
    ; Esperar a que haya una tecla disponible
.wait:
    in al, 0x64
    test al, 1
    jz .wait
    
    ; Leer scancode
    in al, 0x60
    
    ; Filtrar release codes
    test al, 0x80
    jnz .wait
    
    ; Convertir scancode a ASCII
    movzx eax, al
    cmp eax, 58
    jge .wait
    
    mov al, [scancode_to_ascii + eax]
    cmp al, 0
    je .wait
    
    ret

; === Funciones de string ===

strcmp:
    push esi
    push edi
.loop:
    mov al, [esi]
    mov bl, [edi]
    cmp al, bl
    jne .not_equal
    
    cmp al, 0
    je .equal
    
    inc esi
    inc edi
    jmp .loop

.equal:
    xor eax, eax
    pop edi
    pop esi
    ret

.not_equal:
    mov eax, 1
    pop edi
    pop esi
    ret

strcmp_starts:
    push esi
    push edi
.loop:
    mov al, [edi]
    cmp al, 0
    je .match
    
    mov bl, [esi]
    cmp al, bl
    jne .no_match
    
    inc esi
    inc edi
    jmp .loop

.match:
    xor eax, eax
    pop edi
    pop esi
    ret

.no_match:
    mov eax, 1
    pop edi
    pop esi
    ret

; === Configuración de IDT ===

setup_idt:
    ; Configurar IDT básica (solo para no crashear)
    mov edi, idt_start
    mov ecx, 256
    mov eax, default_handler
    mov bx, 0x08
    
.loop:
    mov word [edi], ax      ; Offset bajo
    mov word [edi+2], bx    ; Selector de código
    mov byte [edi+4], 0     ; Reservado
    mov byte [edi+5], 0x8E  ; Flags
    shr eax, 16
    mov word [edi+6], ax    ; Offset alto
    shl eax, 16
    add edi, 8
    loop .loop
    
    ; Cargar IDT
    lidt [idt_descriptor]
    ret

default_handler:
    iretd

; === Datos ===

cursor_pos: dd 0

; Scancode to ASCII table (simplificado)
scancode_to_ascii:
    db 0, 0, '1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '-', '=', 0x08, 0  ; 0-15
    db 'q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p', '[', ']', 0x0D, 0  ; 16-29
    db 'a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l', ';', 0x27, '`', 0  ; 30-42
    db 0, 0x5C, 'z', 'x', 'c', 'v', 'b', 'n', 'm', ',', '.', '/', 0, 0  ; 43-56
    db 0, ' '  ; 57-58

cpu_vendor: times 13 db 0
temp_char: db 0, 0

; === Mensajes ===

msg_banner:
    db "  __  __       _       _                        ___   ____  ", 0x0A
    db " |  \/  | __ _| |_   _(_)_ __   __ _ ___       / _ \ / ___| ", 0x0A
    db " | |\/| |/ _` | \ \ / / | '_ \ / _` / __| [=] | | | |\___ \ ", 0x0A
    db " | |  | | (_| | |\ V /| | | | | (_| \__ \ [=] | |_| | ___) |", 0x0A
    db " |_|  |_|\__,_|_| \_/ |_|_| |_|\__,_|___/      \___/ |____/ ", 0x0A
    db 0x0A, 0

msg_welcome:
    db "Bienvenido a MalvinasOS 32-bit", 0x0A, 0

msg_version:
    db "Version 2.0 - Build 2026.02 [Protected Mode]", 0x0A, 0

msg_ready:
    db "Sistema de 32 bits inicializado en modo protegido.", 0x0A
    db "Escribe 'help' para ver los comandos disponibles.", 0x0A, 0x0A, 0

msg_prompt:
    db "root@malvinas:~$ ", 0

msg_unknown:
    db "Error: Comando no reconocido. Usa 'help' para ver comandos.", 0x0A, 0

msg_help:
    db 0x0A
    db "=== COMANDOS DISPONIBLES ===", 0x0A
    db 0x0A
    db "  help      - Muestra esta ayuda", 0x0A
    db "  ver       - Informacion de version", 0x0A
    db "  about     - Acerca del sistema", 0x0A
    db "  clear     - Limpia la pantalla", 0x0A
    db "  echo      - Imprime texto en pantalla", 0x0A
    db "  mem       - Muestra informacion de memoria", 0x0A
    db "  cpuinfo   - Informacion del procesador", 0x0A
    db "  shutdown  - Apaga el sistema", 0x0A
    db 0x0A, 0

msg_version_full:
    db 0x0A
    db "MalvinasOS Version 2.0 (Build 2026.02.04)", 0x0A
    db "Sistema Operativo de 32 bits", 0x0A
    db "Kernel en modo protegido x86", 0x0A
    db "Arquitectura: i386 Protected Mode", 0x0A
    db 0x0A, 0

msg_about:
    db 0x0A
    db "=== ACERCA DE MALVINAS OS 32-BIT ===", 0x0A
    db 0x0A
    db "Sistema Operativo de 32 bits desarrollado en", 0x0A
    db "lenguaje ensamblador x86 con modo protegido.", 0x0A
    db 0x0A
    db "Caracteristicas:", 0x0A
    db "  - Bootloader con soporte A20", 0x0A
    db "  - Modo protegido de 32 bits", 0x0A
    db "  - GDT (Global Descriptor Table)", 0x0A
    db "  - IDT (Interrupt Descriptor Table)", 0x0A
    db "  - Shell interactivo avanzado", 0x0A
    db "  - Acceso directo a video memoria", 0x0A
    db "  - Controlador de teclado PS/2", 0x0A
    db 0x0A
    db "(c) 2026 MalvinasOS Project", 0x0A
    db 0x0A, 0

msg_mem_info:
    db 0x0A
    db "=== INFORMACION DE MEMORIA ===", 0x0A
    db 0x0A
    db "Modo:                 Protegido de 32 bits", 0x0A
    db "Kernel cargado en:    0x10000 - 0x30000", 0x0A
    db "Stack pointer (ESP):  0x90000", 0x0A
    db "Video memoria:        0xB8000 (VGA Text Mode)", 0x0A
    db "Segmentos GDT:        Codigo=0x08, Datos=0x10", 0x0A
    db 0x0A, 0

msg_cpu_header:
    db 0x0A
    db "=== INFORMACION DEL PROCESADOR ===", 0x0A
    db 0x0A, 0

msg_cpu_vendor:
    db "Fabricante: ", 0

msg_cpu_family:
    db "Familia: ", 0

msg_shutdown:
    db 0x0A
    db "Apagando MalvinasOS 32-bit...", 0x0A
    db "Es seguro apagar la maquina virtual.", 0x0A
    db 0x0A, 0

; Comandos
cmd_help:       db "help", 0
cmd_clear:      db "clear", 0
cmd_echo:       db "echo ", 0
cmd_ver:        db "ver", 0
cmd_about:      db "about", 0
cmd_mem:        db "mem", 0
cmd_cpuinfo:    db "cpuinfo", 0
cmd_shutdown:   db "shutdown", 0

; Buffer
cmd_buffer: times 64 db 0

; IDT
align 8
idt_start:
    times 256*8 db 0
idt_end:

idt_descriptor:
    dw idt_end - idt_start - 1
    dd idt_start
