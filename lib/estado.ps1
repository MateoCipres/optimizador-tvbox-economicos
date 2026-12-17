# Estado de cada corrida de optimizar.ps1, para "Reintentar solo lo que falló" (se carga con: . lib\estado.ps1)
#
# salida\<modelo>_<fecha>\estado.json guarda el resultado de cada paso y se reescribe después de cada uno:
#   PENDIENTE = planeado y todavía no terminado (si la corrida se cortó, queda así)
#   OK        = hecho
#   FALLÓ     = se intentó y no salió (con el error real), o no se pudo hacer por falta de root
#   SALTEADO  = no se hizo a propósito: respondiste N, o no aplica en ese box
# Se reintentan los pasos FALLÓ y PENDIENTE.
# El archivo tiene datos del box (IP, serial o MAC): queda solo en salida\, que no se comparte.

$script:EstadosReintentables = @('FALLÓ', 'PENDIENTE')

function Nombre-Paso([string]$id) {
    switch -regex ($id) {
        '^ajustes$'             { return "Ajustes (animaciones, fecha y hora)" }
        '^desinstalar:(.+)$'    { return "Quitar app basura: $($Matches[1])" }
        '^smarttube$'           { return "Instalar SmartTube" }
        '^flauncher$'           { return "Instalar FLauncher y ponerlo de inicio" }
        '^flauncher_resaltado$' { return "FLauncher: apagar la animación de resaltado" }
        '^flauncher_fondo$'     { return "FLauncher: fondo de pantalla" }
        '^flauncher_favoritos$' { return "FLauncher: fila Favoritos" }
        '^flauncher_ocultar$'   { return "FLauncher: ocultar apps" }
        '^arranque$'            { return "Quitar la animación de arranque (/data/local.prop)" }
        '^reinicio$'            { return "Reinicio y verificación" }
        default                 { return $id }
    }
}

function Ahora { Get-Date -Format 'yyyy-MM-ddTHH:mm:ss' }

# Identidad del box: modelo + serial. Muchos boxes baratos traen el serial vacío o genérico
# (el Game-Box, por ejemplo): en ese caso se usa la MAC de wlan0/eth0.
function Get-IdBox([string]$Adb, [string]$Dev) {
    $sh = { param($c) (& $Adb -s $Dev shell $c 2>$null | Out-String).Trim() }
    $serial = & $sh "getprop ro.serialno"
    if (-not $serial) { $serial = & $sh "getprop ro.boot.serialno" }
    $mac = ""
    foreach ($i in 'wlan0', 'eth0') {
        $m = (& $sh "cat /sys/class/net/$i/address 2>/dev/null").ToLower()
        if ($m -match '^([0-9a-f]{2}:){5}[0-9a-f]{2}$' -and $m -notin '00:00:00:00:00:00', '02:00:00:00:00:00') { $mac = $m; break }
    }
    $generico = (-not $serial) -or ($serial -match '^(0123456789abcdef|unknown|0+|1234567890|null)$')
    $id = if (-not $generico) { "serial:$serial" } elseif ($mac) { "mac:$mac" } else { "" }
    [pscustomobject]@{ modelo = (& $sh "getprop ro.product.model"); serial = $serial; mac = $mac; id = $id }
}

function Mismo-Box($a, $b) { return ($a.modelo -eq $b.modelo) -and $a.id -and ($a.id -eq $b.id) }

function Guardar-Estado($Estado, [string]$Ruta) {
    $Estado.actualizado = Ahora
    $tmp = "$Ruta.tmp"
    $Estado | ConvertTo-Json -Depth 8 | Set-Content -Encoding UTF8 $tmp
    Move-Item -Force $tmp $Ruta
}

function Leer-Estado([string]$Ruta) {
    try { $e = Get-Content -Raw -Encoding UTF8 $Ruta | ConvertFrom-Json } catch { return $null }
    if (-not $e -or -not $e.box) { return $null }
    $e.pasos = @($e.pasos | Where-Object { $_ })
    return $e
}

# Cambia (o agrega) un paso. Devuelve el paso.
function Set-Paso($Estado, [string]$Id, [string]$Valor, [string]$Detalle = "", [string]$Err = "") {
    $p = $Estado.pasos | Where-Object { $_.id -eq $Id } | Select-Object -First 1
    if (-not $p) {
        $p = [pscustomobject]@{ id = $Id; nombre = (Nombre-Paso $Id); estado = ""; detalle = ""; error = ""; fecha = "" }
        $Estado.pasos = @($Estado.pasos) + $p
    }
    $p.estado = $Valor; $p.detalle = $Detalle; $p.error = $Err; $p.fecha = Ahora
    return $p
}

function Pasos-AReintentar($Estado) { @($Estado.pasos | Where-Object { $script:EstadosReintentables -contains $_.estado }) }

# Todas las corridas con estado.json, de la más nueva a la más vieja.
function Buscar-Corridas([string]$CarpetaSalida) {
    if (-not (Test-Path $CarpetaSalida)) { return @() }
    $l = foreach ($d in (Get-ChildItem $CarpetaSalida -Directory -ErrorAction SilentlyContinue)) {
        $f = Join-Path $d.FullName "estado.json"
        if (-not (Test-Path $f)) { continue }
        $e = Leer-Estado $f
        if ($e) { [pscustomobject]@{ Carpeta = $d.FullName; Ruta = $f; Estado = $e; Fecha = [string]$e.actualizado } }
    }
    @($l | Sort-Object Fecha -Descending)
}

# La corrida más nueva de ESE box, solo si le quedó algo por hacer. (Si la última salió bien, las viejas no cuentan.)
function Ultima-CorridaConFallas($Corridas, $Box) {
    $c = @($Corridas | Where-Object { Mismo-Box $_.Estado.box $Box }) | Select-Object -First 1
    if ($c -and @(Pasos-AReintentar $c.Estado).Count) { return $c }
    return $null
}

# Para el menú: la corrida más nueva de cada box, solo las que tienen pasos fallidos o sin terminar.
function Corridas-ConFallas($Corridas) {
    $vistos = @{}; $res = @()
    foreach ($c in $Corridas) {
        $clave = if ($c.Estado.box.id) { "$($c.Estado.box.modelo)|$($c.Estado.box.id)" } else { $c.Carpeta }
        if ($vistos.ContainsKey($clave)) { continue }
        $vistos[$clave] = $true
        if (@(Pasos-AReintentar $c.Estado).Count) { $res += $c }
    }
    return $res
}

function Fecha-Corta([string]$iso) { try { ([datetime]$iso).ToString('dd/MM/yyyy HH:mm') } catch { $iso } }

function Mostrar-PasosAReintentar($Estado) {
    foreach ($p in (Pasos-AReintentar $Estado)) {
        $que = if ($p.estado -eq 'PENDIENTE') { "SIN TERMINAR" } else { "FALLÓ" }
        Write-Host "       - $($p.nombre): $que$(if ($p.error) { ' (' + $p.error + ')' })" -ForegroundColor Yellow
    }
}

# Al conectar con un box que tiene una corrida anterior con fallas. Devuelve 1, 2 o 3.
function Preguntar-CorridaAnterior($Corrida) {
    Write-Host ""
    Write-Host "  Encontré una corrida anterior de este box ($(Fecha-Corta $Corrida.Estado.creado), carpeta $(Split-Path $Corrida.Carpeta -Leaf))." -ForegroundColor Cyan
    Write-Host "  Quedó pendiente:"
    Mostrar-PasosAReintentar $Corrida.Estado
    Write-Host ""
    Write-Host "  ¿Qué querés hacer?" -ForegroundColor Cyan
    Write-Host "    1) Reintentar solo lo que falló"
    Write-Host "    2) Empezar de cero (diagnóstico y plan nuevos)"
    Write-Host "    3) Cancelar"
    for ($i = 0; $i -lt 5; $i++) {
        $r = Read-Host "  Elegí 1, 2 o 3"
        if ($null -eq $r) { return 3 }
        if ($r.Trim() -in '1', '2', '3') { return [int]$r.Trim() }
        Write-Host "  Escribí 1, 2 o 3." -ForegroundColor Yellow
    }
    return 3
}

# INICIAR.bat opción 6: lista las corridas con pasos fallidos y devuelve la elegida (o $null).
function Elegir-CorridaConFallas([string]$CarpetaSalida) {
    $lista = @(Corridas-ConFallas (Buscar-Corridas $CarpetaSalida))
    if (-not $lista.Count) {
        Write-Host "  No hay corridas con pasos fallidos o sin terminar en la carpeta salida." -ForegroundColor Green
        return $null
    }
    Write-Host "  Corridas con pasos fallidos o sin terminar:" -ForegroundColor Cyan
    for ($i = 0; $i -lt $lista.Count; $i++) {
        $e = $lista[$i].Estado
        Write-Host ""
        Write-Host "  $($i + 1)) $($e.box.modelo) - $(Fecha-Corta $e.creado) - IP $($e.box.ip) - carpeta $(Split-Path $lista[$i].Carpeta -Leaf)"
        Mostrar-PasosAReintentar $e
    }
    Write-Host ""
    for ($k = 0; $k -lt 5; $k++) {
        $r = Read-Host "  Número de la corrida (Enter = cancelar)"
        if ($null -eq $r -or -not $r.Trim()) { return $null }
        if ($r.Trim() -match '^\d+$' -and [int]$r -ge 1 -and [int]$r -le $lista.Count) { return $lista[[int]$r - 1] }
        Write-Host "  Escribí un número de la lista." -ForegroundColor Yellow
    }
    return $null
}
