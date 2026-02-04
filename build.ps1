# Script de compilacion para MalvinasOS
# Requiere: NASM instalado y en PATH

param(
    [switch]$Clean,
    [switch]$Run
)

# Colores para la consola
function Write-Success { Write-Host $args -ForegroundColor Green }
function Write-ErrorMsg { Write-Host "ERROR: $args" -ForegroundColor Red }
function Write-Info { Write-Host $args -ForegroundColor Cyan }

Write-Info "=== MalvinasOS Build System ==="
Write-Info ""

# Verificar si NASM esta instalado
$nasmCheck = & { nasm -version 2>&1 }
if ($LASTEXITCODE -ne 0) {
    Write-ErrorMsg "NASM no esta instalado o no esta en PATH"
    Write-Info "Descarga NASM desde: https://www.nasm.us/"
    exit 1
}

# Crear carpeta build si no existe
if (!(Test-Path "build")) {
    New-Item -ItemType Directory -Path "build" | Out-Null
}

# Limpiar si se solicita
if ($Clean) {
    Write-Info "Limpiando archivos antiguos..."
    Remove-Item "build/*.bin" -ErrorAction SilentlyContinue
    Remove-Item "build/*.img" -ErrorAction SilentlyContinue
    Write-Success "Limpieza completada"
}

Write-Info ""
Write-Info "Compilando bootloader..."
& nasm src/bootloader.asm -o build/bootloader.bin
if ($LASTEXITCODE -ne 0) {
    Write-ErrorMsg "Falló la compilación del bootloader"
    exit 1
}
Write-Success "[OK] Bootloader compilado (build/bootloader.bin)"

Write-Info ""
Write-Info "Compilando kernel de 32 bits..."
& nasm src/kernel32.asm -f bin -o build/kernel.bin
if ($LASTEXITCODE -ne 0) {
    Write-ErrorMsg "Falló la compilación del kernel"
    exit 1
}
Write-Success "[OK] Kernel de 32 bits compilado (build/kernel.bin)"

Write-Info ""
Write-Info "Creando imagen de disco..."

$bootloaderFile = "build/bootloader.bin"
$kernelFile = "build/kernel.bin"

if (!(Test-Path $bootloaderFile) -or !(Test-Path $kernelFile)) {
    Write-ErrorMsg "Archivos compilados no encontrados"
    exit 1
}

$bootloader = [io.file]::ReadAllBytes($bootloaderFile)
$kernel = [io.file]::ReadAllBytes($kernelFile)

# Crear imagen de disquete de 1.44MB
$imageSize = 1474560
$image = New-Object byte[] $imageSize

# Copiar bootloader en sector 0 (512 bytes)
[array]::Copy($bootloader, 0, $image, 0, $bootloader.Length)

# Copiar kernel a partir de sector 1 (offset 512)
[array]::Copy($kernel, 0, $image, 512, $kernel.Length)

# Escribir imagen
[io.file]::WriteAllBytes("build/malvinas.img", $image)
$sizeMB = [math]::Round($imageSize / 1024 / 1024, 2)
Write-Success "[OK] Imagen de disco creada (build/malvinas.img) - $sizeMB MB"

Write-Success ""
Write-Success "=== COMPILACION EXITOSA ==="
Write-Info ""
Write-Info "Para ejecutar en QEMU:"
Write-Info "  qemu-system-i386 -fda build/malvinas.img"
Write-Info ""

if ($Run) {
    Write-Info "Iniciando QEMU..."
    & qemu-system-i386 -drive file=build/malvinas.img,format=raw,if=floppy
}
