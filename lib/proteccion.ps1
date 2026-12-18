# REGLA DE MÁXIMA PRIORIDAD: las apps que instaló el CLIENTE no se tocan nunca (ni desinstalar, ni deshabilitar, ni ocultar).
# (se carga con: . lib\proteccion.ps1; la usan optimizar.ps1 y lib\diagnostico.ps1)
#
# Una app de usuario solo se puede quitar si se cumple TODO esto (Puede-QuitarseApp):
#   1. está en listas\bloat_conocido.txt,
#   2. NO coincide con listas\proteger.txt (paquete exacto o palabra clave en el nombre),
#   3. NO es una app del cliente (Detectar-AppsCliente).
# Cualquier otra app de usuario queda intacta, sin preguntar.
#
# App del cliente = app de usuario (no de sistema) que:
#   - instaló Play Store (com.android.vending), Downloader (com.esaba.downloader) o el instalador de paquetes (APK), o
#   - se instaló DESPUÉS de la primera configuración del box (firstInstallTime), por adb o por cualquier otro medio.
#     Excepción: si la instaló una app de listas\malware_conocido.txt (ej. com.master.accessibility), no la eligió el
#     cliente: no cuenta como suya. Ante la duda, cuenta como del cliente (no se toca).
# La "primera configuración" es el primer arranque del box: la fecha de instalación más vieja de las apps de sistema,
# más 1 hora de margen (las apps de fábrica de /system/preinstall se instalan en ese primer arranque).

$script:InstaladoresCliente = [ordered]@{
    'com.android.vending'                = 'Play Store'
    'com.esaba.downloader'               = 'Downloader'
    'com.google.android.packageinstaller' = 'instalador de paquetes (APK)'
    'com.android.packageinstaller'       = 'instalador de paquetes (APK)'
}
$script:MargenPrimeraConfigHoras = 1

function Leer-ListaKit([string]$Kit, [string]$Archivo) {
    $f = Join-Path $Kit "listas\$Archivo"
    if (-not (Test-Path $f)) { return @() }
    @(Get-Content -Encoding UTF8 $f | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') })
}

# listas\proteger.txt -> {Kw (palabras clave, minúsculas), Pkg (paquetes exactos)}
function Leer-Proteccion([string]$Kit) {
    $l = Leer-ListaKit $Kit 'proteger.txt'
    [pscustomobject]@{
        Kw  = @($l | Where-Object { $_.StartsWith('kw:') } | ForEach-Object { $_.Substring(3).Trim().ToLower() } | Where-Object { $_ })
        Pkg = @($l | Where-Object { $_.StartsWith('pkg:') } | ForEach-Object { $_.Substring(4).Trim() } | Where-Object { $_ })
    }
}

# ¿Coincide con proteger.txt? Paquete exacto, o palabra clave en el paquete (o en el nombre visible, si se conoce).
function Coincide-Proteger([string]$Paquete, $Prot, [string]$Nombre = "") {
    if (-not $Prot) { return $false }
    if ($Prot.Pkg -contains $Paquete) { return $true }
    $t = "$Paquete $Nombre".ToLower()
    foreach ($k in $Prot.Kw) { if ($t.Contains($k)) { return $true } }
    return $false
}

# listas\bloat_conocido.txt (paquete|qué es) -> lista de {paquete, que_es}
function Leer-BloatConocido([string]$Kit) {
    @(Leer-ListaKit $Kit 'bloat_conocido.txt' | ForEach-Object {
        $c = $_.Split('|'); if ($c[0].Trim()) { [pscustomobject]@{ paquete = $c[0].Trim(); que_es = $(if ($c.Count -gt 1) { $c[1].Trim() } else { "app basura conocida" }) } }
    })
}

# listas\firmas_oficiales.txt (paquete|firma) -> hashtable paquete -> @(firmas)
function Leer-FirmasOficiales([string]$Kit) {
    $h = @{}
    foreach ($l in (Leer-ListaKit $Kit 'firmas_oficiales.txt')) {
        $c = $l.Split('|'); if ($c.Count -lt 2) { continue }
        $p = $c[0].Trim(); if (-not $h[$p]) { $h[$p] = @() }; $h[$p] += $c[1].Trim().ToLower()
    }
    $h
}

function Convertir-Fecha([string]$s) {
    if ($s -match '^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)') { try { return [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd HH:mm:ss', $null) } catch {} }
    return $null
}

# Lee del box lo necesario (solo lectura): "dumpsys package packages" y "pm list packages -i -3".
# $DumpLineas: si ya se leyó el dumpsys (lib\diagnostico.ps1), se reusa.
# Devuelve hashtable paquete -> {sistema, primera (datetime o $null), instalador, firma, codePaths}
function Leer-InfoPaquetes([string]$Adb, [string]$Dev, [string[]]$DumpLineas = $null) {
    if (-not $DumpLineas) { $DumpLineas = @(& $Adb -s $Dev exec-out "dumpsys package packages" 2>$null) }
    $info = @{}; $cur = $null; $oculto = $false
    foreach ($l in $DumpLineas) {
        if ($l -match '^Hidden system packages:') { $oculto = $true; continue }
        if ($l -match '^\S') { if ($l -notmatch '^Packages:') { $cur = $null }; continue }
        if ($l -match '^\s{2}Package \[(.+?)\]') {
            if ($oculto) { $cur = $null; continue }
            $n = $Matches[1]
            if (-not $info.ContainsKey($n)) { $info[$n] = [pscustomobject]@{ paquete = $n; sistema = $false; primera = $null; instalador = ""; firma = ""; codePaths = @() } }
            $cur = $info[$n]; continue
        }
        if (-not $cur) { continue }
        if ($l -match '^\s+pkgFlags=\[(.*)\]') { $cur.sistema = ($Matches[1] -match '\bSYSTEM\b') }
        elseif ($l -match '^\s+codePath=(\S+)') { $cur.codePaths += $Matches[1] }
        elseif ($l -match '^\s+firstInstallTime=(.+)$') { $cur.primera = Convertir-Fecha $Matches[1].Trim() }
        elseif ($l -match '^\s+installerPackageName=(\S+)') { if ($Matches[1] -ne 'null') { $cur.instalador = $Matches[1] } }
        elseif ($l -match '^\s+signatures=PackageSignatures\{.*?\[([0-9a-fA-F]+)') { if (-not $cur.firma) { $cur.firma = $Matches[1].ToLower() } }
    }
    # Instalador según "pm list packages -i -3" (apps de usuario): package:<paquete>  installer=<instalador|null>
    foreach ($l in @(& $Adb -s $Dev shell "pm list packages -i -3" 2>$null)) {
        if ($l -match '^package:(\S+)\s+installer=(\S+)') {
            $n = $Matches[1]; $ins = if ($Matches[2] -eq 'null') { "" } else { $Matches[2] }
            if (-not $info.ContainsKey($n)) { $info[$n] = [pscustomobject]@{ paquete = $n; sistema = $false; primera = $null; instalador = ""; firma = ""; codePaths = @() } }
            $info[$n].instalador = $ins
        }
    }
    $info
}

# Primera configuración del box = instalación más vieja de una app de sistema (primer arranque).
function Primera-Configuracion($Info) {
    $f = @($Info.Values | Where-Object { $_.sistema -and $_.primera -and $_.primera.Year -ge 2000 } | ForEach-Object { $_.primera } | Sort-Object)
    if ($f.Count) { return $f[0] }
    return $null
}

# Apps del cliente (no se tocan). Devuelve una lista de objetos:
#   {paquete, instalador, por (motivo), instalada (texto), origen_no_oficial (motivos; vacío = oficial o sin datos), firma}
function Detectar-AppsCliente($Info, [string]$Kit) {
    $primera = Primera-Configuracion $Info
    $limite = if ($primera) { $primera.AddHours($script:MargenPrimeraConfigHoras) } else { $null }
    $instMalware = @(Leer-ListaKit $Kit 'malware_conocido.txt' | ForEach-Object { $c = $_.Split('|'); if ($c[0] -eq 'pkg') { $c[1] } })
    $firmas = Leer-FirmasOficiales $Kit
    $res = @()
    foreach ($p in ($Info.Values | Sort-Object paquete)) {
        if ($p.sistema) { continue }
        $ins = [string]$p.instalador
        $por = ""
        if ($script:InstaladoresCliente.Contains($ins)) { $por = "instalada con $($script:InstaladoresCliente[$ins])" }
        elseif ($limite -and $p.primera -and $p.primera -gt $limite -and $instMalware -notcontains $ins) {
            $por = if ($ins) { "instalada por $ins después de la primera configuración" } else { "instalada por adb / instalación directa después de la primera configuración" }
        }
        if (-not $por) { continue }
        # Origen no oficial: SOLO un dato para el informe técnico (no cambia nada: la app no se toca igual).
        $nof = @()
        if ($p.paquete -match '(?i)mod') { $nof += "nombre con 'mod'" }
        if ($ins -ne 'com.android.vending') { $nof += "instalada por APK (no desde Play Store)" }
        if ($p.firma -and $firmas[$p.paquete] -and ($firmas[$p.paquete] -notcontains $p.firma)) { $nof += "firma distinta a la oficial ($($p.firma))" }
        $res += [pscustomobject]@{
            paquete = $p.paquete; instalador = $(if ($ins) { $ins } else { "adb / desconocido" }); por = $por
            instalada = $(if ($p.primera) { $p.primera.ToString('yyyy-MM-dd HH:mm') } else { "" })
            origen_no_oficial = @($nof); firma = $p.firma
        }
    }
    $res
}

# ¿Se puede quitar esta app de usuario? Solo si está en bloat_conocido.txt, NO coincide con proteger.txt y NO es del cliente.
# Devuelve "" si se puede, o el motivo por el que NO se toca.
function Motivo-NoQuitar([string]$Paquete, $Bloat, $Prot, $AppsCliente) {
    if (@($AppsCliente | Where-Object { $_.paquete -eq $Paquete }).Count) { return "app del cliente" }
    if (-not @($Bloat | Where-Object { $_.paquete -eq $Paquete }).Count) { return "no está en listas\bloat_conocido.txt" }
    if (Coincide-Proteger $Paquete $Prot) { return "coincide con listas\proteger.txt" }
    return ""
}
