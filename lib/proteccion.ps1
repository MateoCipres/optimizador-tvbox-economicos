# REGLA DE MÁXIMA PRIORIDAD: las apps que instaló el CLIENTE no se tocan nunca (ni desinstalar, ni deshabilitar, ni ocultar).
# (se carga con: . lib\proteccion.ps1; la usan optimizar.ps1 y lib\diagnostico.ps1)
#
# DOS NIVELES de protección:
#   Nivel 1, listas\proteger_duro.txt: NUNCA se puede elegir (junto con launcher original, perfil, juegos, malware de sistema).
#   Nivel 2, listas\recomendadas.txt: apps útiles. Sin tildar; se pueden quitar con confirmación y copia del APK.
# Orden para decidir qué se puede hacer con una app (Armar-CatalogoApps):
#   1. Nombre exacto (pkg:) en proteger_duro.txt, perfil, launcher original, juegos, malware de sistema -> nunca.
#   2. App de sistema -> nunca se quita (si no es protegida ni recomendada, se puede ocultar en FLauncher).
#   3. Nombre exacto en bloat_conocido.txt (no recomendada ni del cliente) -> basura (tildada) o Cine/IPTV (sin tildar).
#      El nombre exacto de bloat_conocido GANA sobre las palabras clave (kw:) de proteger_duro.txt.
#   4. Palabra clave (kw:) de proteger_duro.txt -> nunca (salvo nombre exacto en recomendadas.txt).
#   5. App del cliente -> sin tildar, confirmación extra.
#   6. recomendadas.txt -> sin tildar, confirmación "Es una app útil, ¿seguro?".
#   7. Cualquier otra app de usuario -> "Preinstaladas por el fabricante", sin tildar.
#
# App del cliente = app de usuario (no de sistema) que:
#   - instaló Play Store (com.android.vending), Downloader (com.esaba.downloader) o el instalador de paquetes (APK), o
#   - se instaló DESPUÉS de la primera configuración del box (firstInstallTime), por adb o por cualquier otro medio.
#     Excepción: si la instaló un servicio del box (Motivo-Fabricante), no la eligió el cliente: no cuenta como suya.
#     Ante la duda, cuenta como del cliente (no se toca).
# Instalada por el fabricante = la instaló un paquete de listas\instaladores_sospechosos.txt o malware_conocido.txt,
# cualquier app de SISTEMA que no sea Play Store, Downloader, instalador de paquetes ni adb, o una app que a su vez vino
# por esa vía (ej. netservice -> com.lssa.service -> com.core.rss). Va a "Preinstaladas por el fabricante", sin tildar.
# La "primera configuración" es el primer arranque del box: la fecha de instalación más vieja de las apps de sistema,
# más 1 hora de margen (las apps de fábrica de /system/preinstall se instalan en ese primer arranque).

$script:InstaladoresCliente = [ordered]@{
    'com.android.vending'                = 'Play Store'
    'com.esaba.downloader'               = 'Downloader'
    'com.google.android.packageinstaller' = 'instalador de paquetes (APK)'
    'com.android.packageinstaller'       = 'instalador de paquetes (APK)'
    'com.android.apkinstaller'           = 'instalador de APK del box (Rockchip)'
}
# adb: algunos Android anotan com.android.shell como instalador. No es del fabricante: decide la fecha de instalación.
$script:InstaladoresAdb = @('com.android.shell')
# YouTube oficial de TV: si alguno de estos SmartTube está instalado, se puede elegir (sin tildar).
$script:YouTubeTv = 'com.google.android.youtube.tv'
$script:PaquetesSmartTube = @('org.smarttube.stable', 'org.smarttube.beta', 'com.teamsmart.videomanager.tv', 'com.liskovsoft.smarttubetv', 'com.liskovsoft.smarttubetv.beta')
$script:NotaYouTubeTv = "SmartTube ya lo reemplaza; dejalo si el cliente transmite desde el celular"
$script:MargenPrimeraConfigHoras = 1

function Leer-ListaKit([string]$Kit, [string]$Archivo) {
    $f = Join-Path $Kit "listas\$Archivo"
    if (-not (Test-Path $f)) { return @() }
    @(Get-Content -Encoding UTF8 $f | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') })
}

# Lista con líneas "kw:" y "pkg:" -> {Kw (palabras clave, minúsculas), Pkg (paquetes exactos)}
function Leer-ListaKwPkg([string]$Kit, [string]$Archivo) {
    $l = @(Leer-ListaKit $Kit $Archivo)
    [pscustomobject]@{
        Kw  = @($l | Where-Object { $_.StartsWith('kw:') } | ForEach-Object { $_.Substring(3).Trim().ToLower() } | Where-Object { $_ })
        Pkg = @($l | Where-Object { $_.StartsWith('pkg:') } | ForEach-Object { $_.Substring(4).Trim() } | Where-Object { $_ })
    }
}

# Nivel 1: listas\proteger_duro.txt. Si falta o está vacía NO se sigue: sin ella se podría elegir cualquier cosa.
function Leer-Proteccion([string]$Kit) {
    $r = Leer-ListaKwPkg $Kit 'proteger_duro.txt'
    if (-not $r.Kw.Count -or -not $r.Pkg.Count) { throw "Falta listas\proteger_duro.txt o está vacío: el kit está incompleto. Copialo de nuevo entero (no se tocó nada en el box)." }
    $r
}
# Nivel 2: listas\recomendadas.txt (apps útiles).
function Leer-Recomendadas([string]$Kit) { Leer-ListaKwPkg $Kit 'recomendadas.txt' }

# Paquete EXACTO de la lista (pkg:).
function Protegido-PorNombre([string]$Paquete, $Prot) { [bool]($Prot -and $Prot.Pkg -contains $Paquete) }
# Palabra clave de la lista (kw:) en el paquete (o en el nombre visible, si se conoce).
function Coincide-PalabraProteger([string]$Paquete, $Prot, [string]$Nombre = "") {
    if (-not $Prot) { return $false }
    $t = "$Paquete $Nombre".ToLower()
    foreach ($k in $Prot.Kw) { if ($t.Contains($k)) { return $true } }
    return $false
}
# ¿Coincide con la lista? (paquete exacto o palabra clave).
function Coincide-Proteger([string]$Paquete, $Prot, [string]$Nombre = "") {
    (Protegido-PorNombre $Paquete $Prot) -or (Coincide-PalabraProteger $Paquete $Prot $Nombre)
}
# Paquete EXACTO en bloat_conocido.txt.
function Es-BloatExacto([string]$Paquete, $Bloat) { @($Bloat | Where-Object { $_.paquete -eq $Paquete }).Count -gt 0 }

# listas\bloat_conocido.txt (paquete|qué es|categoría) -> lista de {paquete, que_es, categoria}
function Leer-BloatConocido([string]$Kit) {
    @(Leer-ListaKit $Kit 'bloat_conocido.txt' | ForEach-Object {
        $c = $_.Split('|'); if ($c[0].Trim()) { [pscustomobject]@{ paquete = $c[0].Trim(); que_es = $(if ($c.Count -gt 1) { $c[1].Trim() } else { "app basura conocida" }); categoria = $(if ($c.Count -gt 2) { $c[2].Trim() } else { "" }) } }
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

# Instaladores que no son del cliente: listas\instaladores_sospechosos.txt + paquetes de malware_conocido.txt -> paquete -> qué es
function Leer-InstaladoresSospechosos([string]$Kit) {
    $h = @{}
    foreach ($l in (Leer-ListaKit $Kit 'malware_conocido.txt')) { $c = $l.Split('|'); if ($c[0] -eq 'pkg') { $h[$c[1].Trim()] = "malware conocido" } }
    foreach ($l in (Leer-ListaKit $Kit 'instaladores_sospechosos.txt')) { $c = $l.Split('|'); $h[$c[0].Trim()] = $(if ($c.Count -gt 1) { $c[1].Trim() } else { "instalador sospechoso" }) }
    $h
}

# listas\servidores_bloquear.txt (dominio|IP|paquete) -> lista de {dominio, ip, paquete}
function Leer-ServidoresBloquear([string]$Kit) {
    @(Leer-ListaKit $Kit 'servidores_bloquear.txt' | ForEach-Object { $c = @($_.Split('|') | ForEach-Object { $_.Trim() }); if ($c.Count -ge 3) { [pscustomobject]@{ dominio = $c[0]; ip = $c[1]; paquete = $c[2] } } })
}

# listas\apps_conocidas.txt (paquete | nombre | qué es | veredicto) -> hashtable paquete -> {nombre, que_es, veredicto}
function Leer-AppsConocidas([string]$Kit) {
    $h = @{}
    foreach ($l in (Leer-ListaKit $Kit 'apps_conocidas.txt')) {
        $c = @($l.Split('|') | ForEach-Object { $_.Trim() }); if ($c.Count -lt 4 -or -not $c[0]) { continue }
        $h[$c[0]] = [pscustomobject]@{ nombre = $c[1]; que_es = $c[2]; veredicto = $c[3] }
    }
    $h
}

# ¿La instaló un servicio del box y no el cliente? Devuelve el aviso, o "" si no.
function Motivo-Fabricante([string]$Paquete, $Info, $Sospechosos) {
    $directo = if ($Info[$Paquete]) { [string]$Info[$Paquete].instalador } else { "" }
    $ins = $directo; $vistos = @($Paquete)
    while ($ins -and $vistos -notcontains $ins) {
        if ($script:InstaladoresCliente.Contains($ins) -or $script:InstaladoresAdb -contains $ins) { return "" }
        $que = if ($Sospechosos[$ins]) { $Sospechosos[$ins] } elseif ($Info[$ins] -and $Info[$ins].sistema) { "servicio del sistema" } else { "" }
        if ($que) {
            if ($ins -eq $directo) { return "la instaló $ins ($que), no el cliente" }
            return "la instaló $directo, que vino de $ins ($que); no el cliente"
        }
        $vistos += $ins
        $ins = if ($Info[$ins]) { [string]$Info[$ins].instalador } else { "" }
    }
    return ""
}

# Apps de usuario instaladas por un servicio del box: {paquete, instalador, por, instalada}
function Detectar-AppsFabricante($Info, [string]$Kit) {
    $sosp = Leer-InstaladoresSospechosos $Kit
    foreach ($p in ($Info.Values | Where-Object { -not $_.sistema } | Sort-Object paquete)) {
        $m = Motivo-Fabricante $p.paquete $Info $sosp; if (-not $m) { continue }
        [pscustomobject]@{ paquete = $p.paquete; instalador = $p.instalador; por = $m; instalada = $(if ($p.primera) { $p.primera.ToString('yyyy-MM-dd HH:mm') } else { "" }) }
    }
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
    $sosp = Leer-InstaladoresSospechosos $Kit
    $firmas = Leer-FirmasOficiales $Kit
    $res = @()
    foreach ($p in ($Info.Values | Sort-Object paquete)) {
        if ($p.sistema) { continue }
        $ins = [string]$p.instalador
        $por = ""
        if ($script:InstaladoresCliente.Contains($ins)) { $por = "instalada con $($script:InstaladoresCliente[$ins])" }
        elseif ($limite -and $p.primera -and $p.primera -gt $limite -and -not (Motivo-Fabricante $p.paquete $Info $sosp)) {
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

# ================================================================ "Elegir apps": el técnico elige qué quitar u ocultar
# Grupos (en este orden):
#   basura     - paquete exacto de bloat_conocido.txt (app de usuario, no del cliente): TILDADA por defecto.
#   iptv       - bloat_conocido.txt con categoría "IPTV/cine precargada" (no del cliente): SIN tildar, con nota.
#   fabrica    - app de usuario que ya estaba al primer arranque o que instaló un servicio del box (con aviso del
#                instalador): sin tildar.
#   recomendada - recomendadas.txt (Kodi, Netflix, YouTube, SmartTube...): sin tildar; si se tilda, confirmación
#                "Es una app útil, ¿seguro?".
#   cliente    - app de usuario instalada por el cliente: sin tildar; si se tilda, confirmación extra.
#   protegida  - proteger_duro.txt (nombre exacto o palabra clave), perfil, launcher, juegos/emuladores, Play Store,
#                malware que no se puede quitar: visible pero GRISADA (no se puede elegir).
#   sistema    - app de sistema con ícono: solo "Ocultar en FLauncher" (nunca se quita).
$script:CategoriaIptv = 'IPTV/cine precargada'
$script:NotaIptv = "Preguntá al cliente si la usa o la paga"
$script:GruposApps = [ordered]@{
    basura    = "Basura y publicidad conocida"
    iptv      = "Cine/IPTV precargada"
    fabrica   = "Preinstaladas por el fabricante"
    recomendada = "Apps útiles (recomendado dejarlas)"
    cliente   = "Instaladas por el cliente"
    protegida = "Protegidas (no se pueden elegir)"
    sistema   = "Apps de sistema (solo ocultar en FLauncher)"
}

# Nombre visible: listas\nombres_apps.txt (paquete|Nombre), si no apps_conocidas.txt; si no está, se arma con el paquete.
function Leer-NombresApps([string]$Kit) {
    $h = @{}; $con = Leer-AppsConocidas $Kit; foreach ($k in $con.Keys) { $h[$k] = $con[$k].nombre }
    foreach ($l in (Leer-ListaKit $Kit 'nombres_apps.txt')) { $c = $l.Split('|'); if ($c.Count -ge 2) { $h[$c[0].Trim()] = $c[1].Trim() } }; $h
}
function Nombre-Visible([string]$Paquete, $Nombres) {
    if ($Nombres -and $Nombres[$Paquete]) { return $Nombres[$Paquete] }
    $ruido = 'com|org|net|tv|me|io|app|apps|android|google|mobile|client|mediaclient|stable|beta|free|pro|lite|ad|main|player'
    $seg = @($Paquete.Split('.') | Where-Object { $_ -and $_ -notmatch "^($ruido)$" })
    $n = if ($seg.Count) { $seg[-1] } else { $Paquete.Split('.')[-1] }
    return ($n.Substring(0, 1).ToUpper() + $n.Substring(1))
}

# Tamaño del APK de cada paquete (MB), en una sola llamada: "pm list packages -f" + stat.
function Leer-TamanosApk([string]$Adb, [string]$Dev) {
    $h = @{}
    $cmd = 'pm list packages -f -u | while IFS= read -r l; do p=${l#package:}; f=${p%=*}; n=${p##*=}; s=$(stat -c %s "$f" 2>/dev/null); echo "$n ${s:-0}"; done'
    $r = Invoke-AdbRaw $Adb ("-s $Dev shell " + (ConvertTo-ArgWin $cmd))
    foreach ($l in ($r -split "`n")) { if ($l.Trim() -match '^(\S+)\s+(\d+)$') { $h[$Matches[1]] = [math]::Round([double]$Matches[2] / 1MB, 1) } }
    $h
}

# Paquetes con ícono en el menú (Android TV o celular): solo esos tiene sentido ocultar en FLauncher.
function Leer-AppsConIcono([string]$Adb, [string]$Dev) {
    $pk = @()
    foreach ($cat in 'android.intent.category.LEANBACK_LAUNCHER', 'android.intent.category.LAUNCHER') {
        $r = Invoke-AdbRaw $Adb "-s $Dev shell cmd package query-activities --brief -a android.intent.action.MAIN -c $cat"
        foreach ($l in ($r -split "`n")) { if ($l.Trim() -match '^([A-Za-z][\w.]+)/[\w.$]+$') { $pk += $Matches[1] } }
    }
    @($pk | Select-Object -Unique)
}

# Arma la lista de apps para la pantalla "Elegir apps". Devuelve objetos:
#   {paquete, nombre, tamano_mb, instalada, instalador, grupo, accion ('quitar'|'ocultar'|''), marcado, elegible, motivo, que_es, aviso, del_cliente, recomendada}
function Armar-CatalogoApps {
    param($Info, [string]$Kit, $Prot, $Bloat, $AppsCliente, [string[]]$Instalados, [string[]]$ProtegerExtra = @(), [string[]]$KwJuegos = @(),
          [hashtable]$Tamanos = @{}, [string[]]$ConIcono = @(), [string[]]$OcultarSugeridas = @(), [bool]$PuedeOcultar = $false,
          [string]$MotivoNoOcultar = "", $DescPerfil = $null)
    $nombres = Leer-NombresApps $Kit
    $malw = @{}; foreach ($l in (Leer-ListaKit $Kit 'malware_conocido.txt')) { $c = $l.Split('|'); if ($c[0] -eq 'pkg') { $malw[$c[1]] = $c[2] } }
    $sosp = Leer-InstaladoresSospechosos $Kit; $conoc = Leer-AppsConocidas $Kit; $Rec = Leer-Recomendadas $Kit
    $haySmart = @($Instalados | Where-Object { $script:PaquetesSmartTube -contains $_ }).Count -gt 0
    $primera = Primera-Configuracion $Info; $limite = if ($primera) { $primera.AddHours($script:MargenPrimeraConfigHoras) } else { $null }
    $res = @()
    foreach ($pkg in ($Instalados | Sort-Object -Unique)) {
        $i = $Info[$pkg]
        $sistema = if ($i) { [bool]$i.sistema } else { $true }    # sin datos: se trata como de sistema (nunca se quita)
        $cli = @($AppsCliente | Where-Object { $_.paquete -eq $pkg }) | Select-Object -First 1
        $b = @($Bloat | Where-Object { $_.paquete -eq $pkg }) | Select-Object -First 1
        $desc = if ($DescPerfil -and $DescPerfil[$pkg]) { $DescPerfil[$pkg] } elseif ($b) { $b.que_es } elseif ($malw[$pkg]) { $malw[$pkg] } elseif ($conoc[$pkg]) { $conoc[$pkg].que_es } else { "" }
        $fab = if ($sistema) { "" } else { Motivo-Fabricante $pkg $Info $sosp }
        # YouTube de TV de fábrica con SmartTube instalado: lleva una nota (si estaba al primer arranque no es del cliente,
        # aunque después lo haya actualizado Play Store)
        $ytFab = $pkg -eq $script:YouTubeTv -and -not $sistema -and $haySmart -and (-not $cli -or ($limite -and $i.primera -and $i.primera -le $limite))
        if ($ytFab) { $cli = $null }
        $l = $pkg.ToLower()
        # Apps de sistema: solo se muestran las que tienen ícono en el menú (o sugeridas por el perfil, o malware conocido)
        if ($sistema -and -not ($ConIcono -contains $pkg -or $OcultarSugeridas -contains $pkg -or $malw[$pkg])) { continue }
        # Protecciones fuertes (nombre exacto, perfil, launcher, juegos, malware de sistema)
        # (ojo: PowerShell no distingue mayúsculas; esta variable NO puede llamarse $prot, pisaría el parámetro $Prot)
        $motivoProt = ""
        if (Protegido-PorNombre $pkg $Prot) { $motivoProt = "proteger_duro.txt (nombre exacto)" }
        elseif ($malw[$pkg] -and $sistema) { $motivoProt = "malware de sistema: no se puede quitar sin riesgo" }
        elseif ($ProtegerExtra -contains $pkg) { $motivoProt = "perfil del box / launcher original" }
        elseif (@($KwJuegos | Where-Object { $_ -and $l.Contains($_) }).Count) { $motivoProt = "juego / emulador" }
        $recPkg = Protegido-PorNombre $pkg $Rec; $esRec = $recPkg -or (Coincide-PalabraProteger $pkg $Rec)
        $bloatOk = $b -and -not $cli -and -not $recPkg
        $grupo = ""; $accion = ""; $marcado = $false; $elegible = $false; $motivo = ""; $aviso = ""
        if ($motivoProt) { $grupo = 'protegida'; $motivo = $motivoProt }
        elseif ($sistema) {
            if (Coincide-PalabraProteger $pkg $Prot) { $grupo = 'protegida'; $motivo = "proteger_duro.txt (palabra clave)" }
            elseif ($esRec) { $grupo = 'protegida'; $motivo = "app útil, pero viene como app de sistema: no se quita" }
            else {
                $grupo = 'sistema'; $accion = 'ocultar'; $elegible = $PuedeOcultar
                $marcado = $PuedeOcultar -and ($OcultarSugeridas -contains $pkg)
                $motivo = if ($PuedeOcultar) { "solo se puede ocultar en FLauncher" } else { $MotivoNoOcultar }
            }
        }
        elseif ($bloatOk -and $b.categoria -eq $script:CategoriaIptv) { $grupo = 'iptv'; $accion = 'quitar'; $elegible = $true; $motivo = $script:NotaIptv; $aviso = (@($script:NotaIptv, $fab) | Where-Object { $_ }) -join ' · ' }
        elseif ($bloatOk) { $grupo = 'basura'; $accion = 'quitar'; $elegible = $true; $marcado = $true; $motivo = "bloat_conocido.txt"; $aviso = $fab }
        elseif (-not $recPkg -and (Coincide-PalabraProteger $pkg $Prot)) { $grupo = 'protegida'; $motivo = "proteger_duro.txt (palabra clave)" }
        elseif ($cli) { $grupo = 'cliente'; $accion = 'quitar'; $elegible = $true; $motivo = $cli.por }
        elseif ($esRec) {
            $grupo = 'recomendada'; $accion = 'quitar'; $elegible = $true; $motivo = "recomendadas.txt"
            $aviso = (@($(if ($ytFab) { $script:NotaYouTubeTv }), $fab) | Where-Object { $_ }) -join ' · '
        }
        elseif ($fab) { $grupo = 'fabrica'; $accion = 'quitar'; $elegible = $true; $motivo = $fab; $aviso = $fab }
        else { $grupo = 'fabrica'; $accion = 'quitar'; $elegible = $true; $motivo = "estaba al primer arranque" }
        if ($cli -and $grupo -eq 'protegida') { $motivo += " · instalada por el cliente" }
        if ($conoc[$pkg] -and $grupo -ne 'iptv') { $aviso = (@($conoc[$pkg].veredicto, $aviso) | Where-Object { $_ }) -join ' · ' }
        $res += [pscustomobject]@{
            paquete = $pkg; nombre = (Nombre-Visible $pkg $nombres); que_es = $desc
            tamano_mb = $(if ($Tamanos.ContainsKey($pkg)) { $Tamanos[$pkg] } else { $null })
            instalada = $(if ($i -and $i.primera) { $i.primera.ToString('yyyy-MM-dd') } else { "" })
            instalador = $(if ($i -and $i.instalador) { $i.instalador } elseif ($sistema) { "sistema" } else { "adb / desconocido" })
            grupo = $grupo; accion = $accion; marcado = $marcado; elegible = $elegible; motivo = $motivo; aviso = $aviso; del_cliente = [bool]$cli; recomendada = [bool]$esRec
        }
    }
    $orden = @($script:GruposApps.Keys)
    @($res | Sort-Object @{ e = { $orden.IndexOf($_.grupo) } }, nombre)
}

# Texto de una línea para mostrar una app (consola y diálogos).
function Texto-App($a) {
    $t = if ($null -ne $a.tamano_mb) { "$($a.tamano_mb) MB" } else { "? MB" }
    "{0} ({1}) · {2} · {3} · {4}" -f $a.nombre, $a.paquete, $t, $(if ($a.instalada) { $a.instalada } else { "fecha ?" }), $a.instalador
}

