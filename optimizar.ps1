# optimizador-tvbox-economicos - script principal (Windows PowerShell 5.1, sin instalar nada, sin administrador)
#
# Uso (también lo llama INICIAR.bat, que pregunta la IP):
#   optimizar.bat                         -> pregunta la IP; diagnóstico + plan + confirmación
#   optimizar.bat 192.168.1.50            -> igual, con la IP
#   optimizar.bat 192.168.1.50 --diagnostico            -> SOLO diagnóstico (no cambia nada)
#   optimizar.bat 192.168.1.50 --perfil perfiles\q9max-s905w.json
#   optimizar.bat 192.168.1.50 --modo-seguro            -> ignora perfiles (solo lo básico, sin root)
#   optimizar.bat --reintentar            -> lista las corridas con pasos fallidos y reintenta solo esos pasos
#   Opcionales: --caja-android "Android 12" --caja-ram "4 GB" --caja-almacenamiento "64 GB"  (lo que dice la caja, para el informe)
#   Lo usa la app de ventanas ("optiTECH TV Box.bat"): --app (mensajes y preguntas en la ventana)
#     y --corrida <carpeta de salida> (reintentar lo que falló en esa corrida).
#
# REGLAS FIJAS (no se pueden desactivar):
#   - Siempre empieza con el DIAGNÓSTICO (solo lectura) y muestra el plan antes de cambiar algo.
#   - Pide confirmación (S/N) antes de cada paso crítico y hace backup antes de cada cambio.
#   - NUNCA desinstala apps de sistema, NUNCA usa "pm clear", "disable-user", factory reset ni flasheo.
#   - NUNCA escribe en la micro SD / almacenamiento externo ni en /system.
#   - NUNCA toca juegos/emuladores (listas\juegos_keywords.txt), el launcher original, lo protegido
#     (listas\proteger_duro.txt) ni paquetes desconocidos.
#   - El TÉCNICO ELIGE qué apps quitar (pantalla "Elegir apps"): basura conocida tildada por defecto; preinstaladas,
#     útiles (listas\recomendadas.txt) y del cliente sin tildar (las útiles y las del cliente piden confirmación), protegidas grisadas, y las de sistema solo se
#     pueden ocultar en FLauncher. Prioridad: nombre exacto en proteger_duro.txt > nombre exacto en bloat_conocido.txt >
#     palabras clave (lib\proteccion.ps1). Backup del APK antes de quitar y todo en restaurar.bat.
#   - Root y /data/local.prop solo con un perfil que coincida con el box. En modo seguro, el root solo se usa para
#     apagar la animación de FLauncher.
#   - Genera salida\<modelo>_<fecha>\ con informe, backup, restaurar.bat, log y estado.json (resultado de cada
#     paso: OK, FALLÓ, SALTEADO o PENDIENTE). Si el mismo box tiene una corrida con pasos fallidos o sin terminar,
#     ofrece reintentar solo esos pasos (sin repetir diagnóstico ni plan).

$ErrorActionPreference = "Continue"
$Raiz = Split-Path -Parent $MyInvocation.MyCommand.Path
$argv = @($args)

# ---------------------------------------------------------------- utilidades de pantalla (consola o app: lib\ui.ps1)
function Titulo($t) { UI-Log 'TITULO' $t }
function Ok($t)    { UI-Log 'OK' $t }
function Aviso($t) { UI-Log 'AVISO' $t }
function Mal($t)   { UI-Log 'MAL' $t }
function Info($t)  { UI-Log 'INFO' $t }
# S/N sin valor por defecto (sin teclado / entrada cortada: NO). En la app: ventana de confirmación.
function Preguntar([string]$t) { UI-Preguntar $t }
# Empieza un módulo del plan (la app lo marca EN CURSO).
function Modulo([string]$id, [string]$t) { Titulo $t; UI-Evento 'modulo' ([pscustomobject]@{ Id = $id }) }
function Salir([int]$codigo) {
    try { Stop-Transcript | Out-Null } catch {}
    UI-Evento 'fin' ([pscustomobject]@{ Codigo = $codigo; Carpeta = $script:Out; Informe = $script:Informe; Restaurar = $script:Rest; EstadoRuta = $script:EstadoRuta })
    exit $codigo
}

# ---------------------------------------------------------------- argumentos
$Ip = ""; $Puerto = 5555; $PerfilArg = ""; $SoloDiag = $false; $ModoSeguro = $false; $ModoReintentar = $false; $Reintento = $null
$App = $false; $CorridaArg = ""; $Out = ""; $Informe = ""; $Rest = ""; $EstadoRuta = ""
$CajaAndroid = ""; $CajaRam = ""; $CajaAlm = ""
for ($i = 0; $i -lt $argv.Count; $i++) {
    $a = [string]$argv[$i]
    if ($a -match '^--?perfil$') { $i++; $PerfilArg = [string]$argv[$i] }
    elseif ($a -match '^--?ip$') { $i++; $Ip = [string]$argv[$i] }
    elseif ($a -match '^--?(diagnostico|solo-diagnostico|SoloDiagnostico)$') { $SoloDiag = $true }
    elseif ($a -match '^--?modo-seguro$') { $ModoSeguro = $true }
    elseif ($a -match '^--?reintentar$') { $ModoReintentar = $true }
    elseif ($a -match '^--?app$') { $App = $true }
    elseif ($a -match '^--?corrida$') { $i++; $CorridaArg = [string]$argv[$i] }
    elseif ($a -match '^--?caja-android$') { $i++; $CajaAndroid = [string]$argv[$i] }
    elseif ($a -match '^--?caja-ram$') { $i++; $CajaRam = [string]$argv[$i] }
    elseif ($a -match '^--?caja-almacenamiento$') { $i++; $CajaAlm = [string]$argv[$i] }
    elseif ($a -match '^(--?ayuda|-h|/\?)$') { Get-Content $MyInvocation.MyCommand.Path -TotalCount 20 | Select-Object -Skip 1; exit 0 }
    elseif ($a -match '^\d{1,3}(\.\d{1,3}){3}(:\d+)?$') { $Ip = $a }
    else { Write-Host "Opción desconocida: $a (usá --ayuda)" -ForegroundColor Yellow }
}
# --app solo tiene sentido dentro de la app de ventanas (ella crea $global:TroyaUI); desde la consola se ignora.
if ($App -and -not $global:TroyaUI) { $App = $false }
if ($Ip -match '^(.+):(\d+)$') { $Ip = $Matches[1]; $Puerto = [int]$Matches[2] }

# ---------------------------------------------------------------- herramientas y marca
. (Join-Path $Raiz "lib\comun.ps1")
. (Join-Path $Raiz "lib\estado.ps1")
. (Join-Path $Raiz "lib\flauncher.ps1")
. (Join-Path $Raiz "lib\proteccion.ps1")
$Adb = Buscar-Adb
$ApkSmartTube = Join-Path $Raiz "herramientas\apks\smarttube.apk"
$ApkFLauncher = Join-Path $Raiz "herramientas\apks\flauncher-0.18.0.apk"
$Marca = [ordered]@{ nombre = "optiTECH TV Box"; fondo = "fondo.png"; paquete_perfil = "para_crear_perfil.zip"; zona_horaria = "America/Argentina/Buenos_Aires" }
$fm = Join-Path $Raiz "marca\marca.json"
if (Test-Path $fm) { try { $j = Get-Content -Raw -Encoding UTF8 $fm | ConvertFrom-Json; foreach ($p in $j.PSObject.Properties) { if ($p.Value) { $Marca[$p.Name] = $p.Value } } } catch { Aviso "marca\marca.json tiene un error de formato: se ignora." } }
$Fondo = Join-Path $Raiz ("marca\" + $Marca.fondo)

Titulo $(if ($Marca.nombre -eq "optiTECH TV Box") { "optiTECH TV Box by Troya Tech" } else { "$($Marca.nombre) - optiTECH TV Box by Troya Tech" })
Info "Este programa NUNCA borra juegos, ROMs ni partidas, y no toca la tarjeta de memoria."
Info "Primero revisa el equipo sin cambiar nada. Antes de cada cambio te pregunta."
if (-not $Adb) {
    Mal "No encuentro la herramienta adb (carpeta herramientas\platform-tools)."
    Info "Solución: con internet, ejecutá descargas.bat una vez. Si estás en un pendrive, copiá la carpeta completa de nuevo."
    if (-not $App) { [void](Read-Host "  Apretá Enter para salir") }
    Salir 1
}

# ---------------------------------------------------------------- ayuda si no conecta (mismos pasos que GUIA_TECNICOS.html)
function Mostrar-AyudaConexion {
    Titulo "No pude conectar con el TV Box: hagamos esto"
    foreach ($bloque in (Textos-AyudaConexion)) {
        Write-Host "  $($bloque.Titulo)" -ForegroundColor Cyan
        $n = 0; foreach ($l in $bloque.Lineas) { $n++; Info "$n) $l" }
        Write-Host ""
    }
    Info "Más detalle, según el tipo de box: GUIA_TECNICOS.html (opción 4 del menú)."
    Write-Host ""
}
function Ya-LoHiciste {
    if (Preguntar "¿Ya lo hiciste?") { return $true }
    Info "Cuando lo tengas listo, abrí INICIAR.bat de nuevo."
    [void](Read-Host "  Apretá Enter para salir"); exit 1
}

# ---------------------------------------------------------------- reintentar (INICIAR.bat, opción 6): elegir la corrida
if ($CorridaArg) {
    # La app ya eligió la corrida (pantalla Conectar o Resultado > REINTENTAR)
    $e = Leer-Estado (Join-Path $CorridaArg "estado.json")
    if (-not $e) { Mal "No encuentro estado.json en $CorridaArg."; Salir 1 }
    $Reintento = [pscustomobject]@{ Carpeta = $CorridaArg; Estado = $e }
    if (-not $Ip -and $e.box.ip) { $Ip = [string]$e.box.ip; if ($e.box.puerto) { $Puerto = [int]$e.box.puerto } }
} elseif ($ModoReintentar) {
    Titulo "Reintentar lo que falló en un box"
    $Reintento = Elegir-CorridaConFallas (Join-Path $Raiz "salida")
    if (-not $Reintento) { exit 0 }
    if (-not $Ip -and $Reintento.Estado.box.ip) { $Ip = [string]$Reintento.Estado.box.ip; if ($Reintento.Estado.box.puerto) { $Puerto = [int]$Reintento.Estado.box.puerto } }
    Info "Me conecto al box en ${Ip}. Si cambió la IP, te la pido."
}

# ---------------------------------------------------------------- IP
if ($App -and -not ($Ip -match '^\d{1,3}(\.\d{1,3}){3}$')) { Mal "Falta la IP del box."; Salir 1 }
while (-not ($Ip -match '^\d{1,3}(\.\d{1,3}){3}$')) {
    Write-Host ""
    Info "¿Cuál es la IP del TV Box? La ves en el box: Ajustes > Red (o Acerca de > Estado). Ejemplo: 192.168.1.50"
    Info "Si no la sabés, apretá Enter y la busco en la red."
    $Ip = Read-Host "  IP del box"
    if ($null -eq $Ip) { exit 1 }
    $Ip = $Ip.Trim()
    if (-not $Ip) { $Ip = Elegir-Box $Adb $Puerto; if (-not $Ip) { Mostrar-AyudaConexion; [void](Ya-LoHiciste); continue } }
    if ($Ip -match '^(.+):(\d+)$') { $Ip = $Matches[1]; $Puerto = [int]$Matches[2] }
    if (-not ($Ip -match '^\d{1,3}(\.\d{1,3}){3}$')) { Aviso "Eso no parece una IP. Tiene que ser 4 números separados por puntos." }
}
$Dev = "${Ip}:$Puerto"

function Sh([string]$cmd) { (& $Adb -s $Dev shell $cmd 2>$null | Out-String).Trim() }
function Lista([string]$cmd) { @((Sh $cmd) -split "`n" | ForEach-Object { $_.Trim() -replace '^package:','' } | Where-Object { $_ }) }
# ---------------------------------------------------------------- conexión (con ayuda ante cada error)
function Conectar {
    Titulo "Conectando con el box ($Dev)"
    $r = Probar-Conexion $Adb $Ip $Puerto 120
    if ($r -eq 'ok') { Ok "Conectado."; return $true }
    $t = Textos-ErrorConexion $r $Ip
    Mal $t.Titulo
    $n = 0; foreach ($l in $t.Lineas) { $n++; Info "$n) $l" }
    UI-Evento 'error-conexion' ([pscustomobject]@{ Resultado = $r; Titulo = $t.Titulo; Lineas = $t.Lineas })
    # Puerto 5555 cerrado: si hay un box conectado por USB (cable A-A al puerto OTG), ofrecer "adb tcpip 5555" automáticamente.
    if ($r -eq 'sin-adb') {
        $ipUsb = Ofrecer-TcpipPorUsb $Adb $Puerto
        if ($ipUsb) {
            if ($ipUsb -ne '?' -and $ipUsb -ne $Ip) { Info "Uso la IP que informa el box: $ipUsb (escribiste $Ip)."; $script:Ip = $ipUsb; $script:Dev = "${ipUsb}:$Puerto"; UI-Evento 'ip' ([pscustomobject]@{ Ip = $ipUsb }) }
            Titulo "Conectando con el box ($script:Dev)"
            if ((Probar-Conexion $Adb $script:Ip $Puerto 120) -eq 'ok') { Ok "Conectado."; return $true }
            Mal "Sigue sin conectar por red. Probá las otras soluciones de arriba."
        }
    }
    # Android 11+: "Depuración inalámbrica" con código de vinculación (solo en la consola)
    if ($r -eq 'sin-adb' -and -not $App -and (Preguntar "¿El box muestra 'Depuración inalámbrica' con un CÓDIGO de vinculación?")) {
        $pp = (Read-Host "  Escribí IP:PUERTO que aparece junto al código (ej. 192.168.1.50:37123)").Trim()
        $cod = (Read-Host "  Escribí el código de 6 números").Trim()
        & $Adb pair $pp $cod | Out-Host
        $pc = (Read-Host "  Ahora escribí el PUERTO de conexión que muestra la pantalla principal de 'Depuración inalámbrica' (ej. 41234)").Trim()
        if ($pc -match '^\d+$') {
            $script:Puerto = [int]$pc; $script:Dev = "${Ip}:$pc"
            if ((Probar-Conexion $Adb $Ip ([int]$pc) 120) -eq 'ok') { Ok "Conectado."; return $true }
        }
    }
    return $false
}
while (-not (Conectar)) {
    if ($App) { Salir 1 }    # la app muestra la ayuda en su pantalla
    Mostrar-AyudaConexion
    [void](Ya-LoHiciste)
    # Volver a intentar: la IP puede haber cambiado
    $r = Read-Host "  IP del box (Enter = probar de nuevo con $Ip, B = buscar en la red)"
    if ($null -eq $r) { exit 1 }
    $r = $r.Trim()
    if ($r -match '^[bB]$') { $r = Elegir-Box $Adb $Puerto }
    if ($r -match '^(.+):(\d+)$') { $r = $Matches[1]; $Puerto = [int]$Matches[2] }
    if ($r -match '^\d{1,3}(\.\d{1,3}){3}$') { $Ip = $r }
    elseif ($r) { Aviso "Eso no parece una IP: pruebo de nuevo con $Ip." }
    $Dev = "${Ip}:$Puerto"
}

# ---------------------------------------------------------------- ¿este box tiene una corrida anterior sin terminar?
$IdBox = Get-IdBox $Adb $Dev
if ($Reintento) {
    $b = $Reintento.Estado.box
    if ($IdBox.modelo -ne $b.modelo -or ($IdBox.id -and $b.id -and $IdBox.id -ne $b.id)) {
        Mal "El box conectado ($($IdBox.modelo)) NO es el de esa corrida ($($b.modelo)). No se cambió nada."
        Info "Conectá el box correcto (revisá la IP) y volvé a elegir 'Reintentar lo que falló'."
        exit 1
    }
    if (-not ($IdBox.id -and $b.id)) {
        Aviso "Este box no tiene serial ni MAC legibles: no puedo confirmar que sea el mismo de esa corrida (mismo modelo: $($b.modelo))."
        if (-not (Preguntar "¿Es el mismo box?")) { Ok "No se cambió nada."; exit 0 }
    }
} elseif (-not $SoloDiag) {
    $prev = Ultima-CorridaConFallas (Buscar-Corridas (Join-Path $Raiz "salida")) $IdBox
    if ($prev) {
        switch (Preguntar-CorridaAnterior $prev) {
            1 { $Reintento = $prev }
            3 { Ok "Cancelado. No se cambió nada."; exit 0 }
        }
    }
}

# ---------------------------------------------------------------- medición ANTES (temperatura y CPU en reposo, RAM libre)
$MedAntes = $null
if ($Reintento -and $Reintento.Estado.mediciones -and $Reintento.Estado.mediciones.antes) { $MedAntes = $Reintento.Estado.mediciones.antes }
else {
    Esperar-Reposo $Adb $Dev
    $MedAntes = Medir-Box $Adb $Dev 10
    if (Texto-ProcesoTop $MedAntes) { Info "El proceso que más CPU usa: $(Texto-ProcesoTop $MedAntes)." }
    Info ("Medición inicial: temperatura {0}, CPU en reposo {1}, RAM libre {2}." -f $(if ($null -ne $MedAntes.TempC) { "$($MedAntes.TempC) °C" } else { "(no informa)" }), $(if ($null -ne $MedAntes.CpuPct) { "$($MedAntes.CpuPct) %" } else { "?" }), $(if ($MedAntes.RamLibreMb) { "$($MedAntes.RamLibreMb) MB" } else { "?" }))
}
UI-Evento 'medicion' ([pscustomobject]@{ Cuando = 'antes'; Datos = $MedAntes })
$Caliente = Calienta $MedAntes; $resaltadoOk = $false
if ($Caliente) { Mal "EL EQUIPO CALIENTA DEMASIADO: $($MedAntes.TempC) °C en reposo (máximo aconsejado: $TempMaxReposo °C). Mejorá la ventilación. No se recomienda instalar FLauncher." }
# Las mediciones van también a la carpeta del informe del cliente.
function Guardar-Mediciones($despues) { [pscustomobject]@{ antes = $MedAntes; despues = $despues } | ConvertTo-Json -Depth 5 | Set-Content -Encoding UTF8 (Join-Path $Informe "mediciones.json") }

# ---------------------------------------------------------------- carpeta de salida (en un reintento, la misma de esa corrida)
$modelo = Sh "getprop ro.product.model"; if (-not $modelo) { $modelo = "box" }
$Out = if ($Reintento) { $Reintento.Carpeta } else { Join-Path $Raiz ("salida\" + ($modelo -replace '[^\w\-]','_') + "_" + (Get-Date -Format "yyyyMMdd_HHmmss")) }
$Bk = Join-Path $Out "backup"
New-Item -ItemType Directory -Force (Join-Path $Out "informe"), (Join-Path $Bk "apks") | Out-Null
if ($App) { $global:TroyaUI.LogFile = Join-Path $Out "log.txt"; if ($Reintento) { Add-Content -Encoding UTF8 $global:TroyaUI.LogFile "`r`n===== Reintento del $(Get-Date -Format 'yyyy-MM-dd HH:mm') =====" } }
else { Start-Transcript -Path (Join-Path $Out "log.txt") -Append:([bool]$Reintento) | Out-Null }
$EstadoRuta = Join-Path $Out "estado.json"
$Estado = $null; $aReintentar = @()
function Ruta-Relativa([string]$p) { $r = $Raiz.TrimEnd('\') + '\'; if ($p.StartsWith($r, [StringComparison]::OrdinalIgnoreCase)) { $p.Substring($r.Length) } else { $p } }

if (-not $Reintento) {
    # ------------------------------------------------------------ 1. DIAGNÓSTICO (solo lectura)
    Titulo "Paso 1: diagnóstico (solo lectura, no cambia nada)"
    $diag = & (Join-Path $Raiz "lib\diagnostico.ps1") -Ip $Ip -Puerto $Puerto -Salida (Join-Path $Out "informe") -CajaAndroid $CajaAndroid -CajaRam $CajaRam -CajaAlmacenamiento $CajaAlm | Select-Object -Last 1
    if (-not $diag -or -not $diag.Carpeta) { Mal "El diagnóstico falló. No se hizo ningún cambio."; Salir 1 }
    $Informe = $diag.Carpeta
    if ($Caliente) { Guardar-Mediciones $null; & (Join-Path $Raiz "lib\diagnostico.ps1") -RegenerarHtml $Informe | Out-Null }
    Ok "Informe técnico y del cliente en: $Informe"
    UI-Evento 'diagnostico' ([pscustomobject]@{ Informe = $Informe; Carpeta = $Out })

    # Backup de estado (antes de cualquier cambio)
    $todos = Lista "pm list packages -u"; $desh = Lista "pm list packages -d"; $sist = Lista "pm list packages -s"
    $todos | Sort-Object | ForEach-Object { "{0}`t{1}`t{2}" -f $_, $(if ($desh -contains $_) {'deshabilitado'} else {'habilitado'}), $(if ($sist -contains $_) {'sistema'} else {'usuario'}) } |
        Set-Content -Encoding UTF8 (Join-Path $Bk "paquetes_original.txt")
    $orig = [ordered]@{
        window_animation_scale = Sh "settings get global window_animation_scale"
        transition_animation_scale = Sh "settings get global transition_animation_scale"
        animator_duration_scale = Sh "settings get global animator_duration_scale"
        auto_time = Sh "settings get global auto_time"; auto_time_zone = Sh "settings get global auto_time_zone"
        zona_horaria = Sh "getprop persist.sys.timezone"; launcher = $diag.Launcher
    }
    $orig | ConvertTo-Json | Set-Content -Encoding UTF8 (Join-Path $Bk "ajustes_originales.json")

    # ------------------------------------------------------------ 2. perfil
    function Coincide($p) {
        $c = $p.coincide; if (-not $c) { return $false }
        if ($c.modelo -and $c.modelo -ne $diag.Modelo) { return $false }
        if ($c.device -and $c.device -ne $diag.Device) { return $false }
        if ($c.plataforma -and $c.plataforma -ne $diag.Plataforma) { return $false }
        if ($c.fingerprint_contiene -and -not $diag.Fingerprint.Contains($c.fingerprint_contiene)) { return $false }
        return $true
    }
    $Perfil = $null; $PerfilRuta = ""
    if ($PerfilArg -and -not $ModoSeguro) {
        $pf = @($PerfilArg, (Join-Path $Raiz $PerfilArg), (Join-Path $Raiz "perfiles\$PerfilArg"), (Join-Path $Raiz "perfiles\$PerfilArg.json")) | Where-Object { Test-Path $_ } | Select-Object -First 1
        if (-not $pf) { Aviso "No encuentro el perfil '$PerfilArg'. Sigo en modo seguro." }
        else {
            $p = Get-Content -Raw -Encoding UTF8 $pf | ConvertFrom-Json
            if (Coincide $p) { $Perfil = $p }
            else { Aviso "El perfil '$($p.nombre)' NO coincide con este box (modelo/placa distintos)."; if (Preguntar "¿Usarlo igual? (NO recomendado: respondé N si dudás)") { $Perfil = $p } }
            if ($Perfil) { $PerfilRuta = Ruta-Relativa ((Resolve-Path $pf).Path) }
        }
    } elseif (-not $ModoSeguro) {
        foreach ($f in (Get-ChildItem (Join-Path $Raiz "perfiles") -Filter *.json -ErrorAction SilentlyContinue)) {
            try { $p = Get-Content -Raw -Encoding UTF8 $f.FullName | ConvertFrom-Json } catch { continue }
            if (Coincide $p) { $Perfil = $p; $PerfilRuta = Ruta-Relativa $f.FullName; break }
        }
    }
    $Seguro = -not $Perfil
    Titulo "Paso 2: tipo de box"
    if ($Perfil) { Ok "Box reconocido: $($Perfil.nombre)"; $Perfil.observaciones | ForEach-Object { Info "- $_" } }
    else {
        Aviso "Este box no coincide con ningún perfil conocido: se usa el MODO SEGURO."
        Info "Modo seguro = diagnóstico, ajustes, quitar apps basura de usuario conocidas, SmartTube y FLauncher (opcional)."
        Info "Nada de cambios avanzados. El root, si el box lo tiene, solo se usa para apagar la animación de FLauncher."
        $zip = Join-Path $Out $Marca.paquete_perfil
        # Copia sin la IP de la red de la casa/local antes de comprimir (privacidad)
        $tmpZ = Join-Path $env:TEMP "perfil_$([guid]::NewGuid().ToString('N'))"; New-Item -ItemType Directory $tmpZ | Out-Null
        foreach ($f in @((Join-Path $Informe "tecnico.txt"), (Join-Path $Informe "datos.json"), (Join-Path $Bk "paquetes_original.txt"))) {
            if (Test-Path $f) { (Get-Content -Raw -Encoding UTF8 $f) -replace [regex]::Escape($Ip), 'IP-OCULTA' | Set-Content -Encoding UTF8 (Join-Path $tmpZ (Split-Path $f -Leaf)) }
        }
        Compress-Archive -Force -Path (Join-Path $tmpZ '*') -DestinationPath $zip
        Remove-Item -Recurse -Force $tmpZ
        Ok "Generé $(Split-Path $zip -Leaf): mandalo para que se cree el perfil de este box (ver CONTRIBUIR.md)."
        Info "Ubicación: $zip"
    }
    if ($SoloDiag) { Ok "Modo solo diagnóstico: no se cambió nada."; Info "Abrí el informe del cliente: $(Join-Path $Informe 'informe_cliente.html')"; Salir 0 }
} else {
    # ------------------------------------------------------------ REINTENTO: sin diagnóstico ni plan, con los datos de esa corrida
    $Estado = $Reintento.Estado
    $ctx = $Estado.contexto
    Titulo "Reintentar lo que falló (corrida del $(Fecha-Corta $Estado.creado))"
    Info "Se saltean el diagnóstico y el plan: se usan los de esa corrida. Carpeta: $Out"
    $Informe = Join-Path $Out "informe"
    $diag = [pscustomobject]@{ Carpeta = $Informe; Root = [bool]$ctx.root; Launcher = [string]$ctx.launcher_original }
    $Perfil = $null; $PerfilRuta = [string]$ctx.perfil
    if ($PerfilRuta) {
        $pf = if ([IO.Path]::IsPathRooted($PerfilRuta)) { $PerfilRuta } else { Join-Path $Raiz $PerfilRuta }
        if (Test-Path $pf) { $Perfil = Get-Content -Raw -Encoding UTF8 $pf | ConvertFrom-Json }
        else { Aviso "No encuentro el perfil de esa corrida ($PerfilRuta): sigo en modo seguro (sin root)." }
    }
    $Seguro = -not $Perfil
    $todos = Lista "pm list packages -u"
    $orig = @{}
    $fo = Join-Path $Bk "ajustes_originales.json"
    if (Test-Path $fo) { (Get-Content -Raw -Encoding UTF8 $fo | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $orig[$_.Name] = $_.Value } }
    $aReintentar = @((Pasos-AReintentar $Estado) | ForEach-Object { $_.id })
    $Estado.box.ip = $Ip; $Estado.box.puerto = $Puerto    # la IP puede haber cambiado
}

# ---------------------------------------------------------------- estado de cada paso (estado.json, se guarda después de cada uno)
$tocados = New-Object System.Collections.Generic.List[string]
function Marcar([string]$id, [string]$valor, [string]$detalle = "", [string]$err = "") {
    if (-not $script:Estado) { return }
    [void](Set-Paso $script:Estado $id $valor $detalle $err); $script:tocados.Add($id)
    UI-Evento 'paso' ([pscustomobject]@{ Id = $id; Nombre = (Nombre-Paso $id); Estado = $valor; Detalle = $detalle; Error = $err })
    try { Guardar-Estado $script:Estado $script:EstadoRuta } catch { Aviso "No pude guardar estado.json: $($_.Exception.Message)" }
}
# En una corrida normal corren todos los pasos; en un reintento, solo los que fallaron o quedaron sin terminar.
function Paso([string]$id) { (-not $Reintento) -or ($aReintentar -contains $id) }
# Módulos elegidos en la app (pantalla Diagnóstico y plan). En la consola: todos ($null).
$Elegidos = $null
function Elegido([string]$m) { ($null -eq $script:Elegidos) -or ($script:Elegidos -contains $m) }

# ---------------------------------------------------------------- protección
$ProtLista = Leer-Proteccion $Raiz; $Recomendadas = Leer-Recomendadas $Raiz
$pkProt = @()
$kwJuegos = @(Get-Content -Encoding UTF8 (Join-Path $Raiz "listas\juegos_keywords.txt") | Where-Object { $_ -and -not $_.StartsWith('#') } | ForEach-Object { $_.Trim().ToLower() })
if ($Perfil -and $Perfil.proteger) { $pkProt += @($Perfil.proteger) }
$launcherPkg = ($diag.Launcher -split '/')[0]
# Apps del cliente: se leen del box en este momento (también en un reintento).
$InfoPk = Leer-InfoPaquetes $Adb $Dev
$AppsCliente = @(Detectar-AppsCliente $InfoPk $Raiz)
function EsDelCliente([string]$p) { @($AppsCliente | Where-Object { $_.paquete -eq $p }).Count -gt 0 }
# Protección que NADA puede saltear (ni la elección del técnico): proteger_duro.txt (nombre exacto; palabra clave
# salvo que esté por nombre exacto en recomendadas.txt o bloat_conocido.txt), perfil, launcher original, juegos.
function Protegido([string]$p) {
    $l = $p.ToLower()
    if ($pkProt -contains $p -or $p -eq $launcherPkg) { return $true }
    if (Protegido-PorNombre $p $ProtLista) { return $true }
    if ((Coincide-PalabraProteger $p $ProtLista) -and -not (Protegido-PorNombre $p $Recomendadas) -and -not (Es-BloatExacto $p (Leer-BloatConocido $Raiz))) { return $true }
    foreach ($k in $kwJuegos) { if ($l.Contains($k)) { return $true } }
    return $false
}
function EsAppDeUsuario([string]$p) {
    $d = Sh "dumpsys package $p | grep -E 'codePath=|pkgFlags='"
    $paths = @([regex]::Matches($d, 'codePath=(\S+)') | ForEach-Object { $_.Groups[1].Value })
    return ($paths.Count -gt 0) -and (@($paths | Where-Object { $_ -notmatch '^/data/app/' }).Count -eq 0) -and ($d -notmatch 'SYSTEM')
}

# ---------------------------------------------------------------- 3. plan (en un reintento: se vuelve a chequear lo mínimo)
$tieneRoot = [bool]$diag.Root -and -not $Seguro
$sqlite = $tieneRoot -and ((Sh "ls /system/xbin/sqlite3 /system/bin/sqlite3 2>/dev/null") -ne "")
$ajustes = if ($Perfil -and $Perfil.ajustes) { $Perfil.ajustes } else { [pscustomobject]@{ animaciones = 0.5; hora_automatica = $true; zona_horaria = $Marca.zona_horaria } }
$aDesinstalar = @(); $Catalogo = @()
$Bloat = @(Leer-BloatConocido $Raiz)
if ($Reintento) {
    # Reintento: las apps que se eligieron en esa corrida y fallaron (se vuelven a chequear las protecciones fuertes).
    foreach ($x in @($ctx.desinstalar | Where-Object { $_ -and $aReintentar -contains "desinstalar:$($_.paquete)" })) {
        if (-not ($todos -contains $x.paquete)) { Ok "Ya no está instalada: $($x.paquete)"; Marcar "desinstalar:$($x.paquete)" 'OK' "ya no estaba instalada"; continue }
        if (Protegido $x.paquete) { Info "Protegido, no se toca: $($x.paquete)"; Marcar "desinstalar:$($x.paquete)" 'SALTEADO' "protegida"; continue }
        if (-not (EsAppDeUsuario $x.paquete)) { Info "Es de sistema, no se desinstala: $($x.paquete)"; Marcar "desinstalar:$($x.paquete)" 'SALTEADO' "es de sistema"; continue }
        $aDesinstalar += $x
    }
}
$smartOk = (Test-Path $ApkSmartTube) -and -not ($todos -contains 'org.smarttube.stable')
$flOk = Test-Path $ApkFLauncher
$flCfg = if ($Perfil -and $Perfil.instalar) { $Perfil.instalar.flauncher } else { $null }
$ocultar = @()
if ($Reintento) {
    $ocultar = @(if ($sqlite) { if ($null -ne $ctx.ocultar) { $ctx.ocultar | Where-Object { $_ -and $todos -contains $_.paquete } } elseif ($Perfil) { $Perfil.ocultar_en_flauncher | Where-Object { $todos -contains $_.paquete -and -not (Coincide-Proteger $_.paquete $ProtLista) -and -not (Coincide-Proteger $_.paquete $Recomendadas) } } })
} else {
    # Catálogo para "Elegir apps" (lib\proteccion.ps1): grupos, nombre, tamaño, fecha de instalación e instalador.
    $descPerfil = @{}; if ($Perfil) { foreach ($d in @($Perfil.desinstalar_apps_usuario) + @($Perfil.ocultar_en_flauncher)) { if ($d.paquete) { $descPerfil[$d.paquete] = $d.que_es } } }
    $puedeOcultar = $sqlite -and $flOk
    $Catalogo = @(Armar-CatalogoApps -Info $InfoPk -Kit $Raiz -Prot $ProtLista -Bloat $Bloat -AppsCliente $AppsCliente -Instalados $todos `
        -ProtegerExtra (@($pkProt) + @($launcherPkg)) -KwJuegos $kwJuegos -Tamanos (Leer-TamanosApk $Adb $Dev) -ConIcono (Leer-AppsConIcono $Adb $Dev) `
        -OcultarSugeridas @(if ($Perfil) { $Perfil.ocultar_en_flauncher | ForEach-Object { $_.paquete } }) -PuedeOcultar $puedeOcultar `
        -MotivoNoOcultar $(if (-not $flOk) { "ocultar necesita FLauncher (falta el APK)" } else { "ocultar necesita root y sqlite3 (perfil del box)" }) -DescPerfil $descPerfil)
    # Lo tildado por defecto (se confirma en "Elegir apps")
    $aDesinstalar = @($Catalogo | Where-Object { $_.marcado -and $_.accion -eq 'quitar' } | ForEach-Object { [pscustomobject]@{ paquete = $_.paquete; que_es = $(if ($_.que_es) { $_.que_es } else { $_.nombre }) } })
    $ocultar = @($Catalogo | Where-Object { $_.marcado -and $_.accion -eq 'ocultar' } | ForEach-Object { [pscustomobject]@{ paquete = $_.paquete; que_es = $_.nombre } })
}
# Aplica lo elegido en "Elegir apps" (lista de paquetes). Solo vale lo elegible del catálogo.
function Aplicar-Eleccion([string[]]$Paquetes) {
    $el = @($script:Catalogo | Where-Object { $_.elegible -and $Paquetes -contains $_.paquete })
    $script:aDesinstalar = @($el | Where-Object { $_.accion -eq 'quitar' } | ForEach-Object { [pscustomobject]@{ paquete = $_.paquete; que_es = $(if ($_.que_es) { $_.que_es } else { $_.nombre }) } })
    $script:ocultar = @($el | Where-Object { $_.accion -eq 'ocultar' } | ForEach-Object { [pscustomobject]@{ paquete = $_.paquete; que_es = $_.nombre } })
    $q = @($el | Where-Object { $_.accion -eq 'quitar' }); $o = @($el | Where-Object { $_.accion -eq 'ocultar' })
    Info "Elegidas para quitar ($($q.Count)): $(if ($q.Count) { ($q | ForEach-Object { $_.paquete }) -join ', ' } else { 'ninguna' })"
    if ($o.Count) { Info "Elegidas para ocultar en FLauncher ($($o.Count)): $(($o | ForEach-Object { $_.paquete }) -join ', ')" }
    $ut = @($q | Where-Object { $_.grupo -eq 'recomendada' }); if ($ut.Count) { Aviso "Incluye $($ut.Count) app(s) útil(es) (confirmado): $(($ut | ForEach-Object { $_.paquete }) -join ', ')" }
    $c = @($q | Where-Object { $_.del_cliente }); if ($c.Count) { Aviso "Incluye $($c.Count) app(s) instalada(s) por el cliente (confirmado): $(($c | ForEach-Object { $_.paquete }) -join ', ')" }
}
$localProp = $tieneRoot -and $Perfil.sin_animacion_arranque.aplicar
$debuggable = Sh "getprop ro.debuggable"
if ($localProp -and $debuggable -ne "1") {
    $localProp = $false
    Aviso "Animación de arranque: en este box NO aplica (ro.debuggable=$(if ($debuggable) {$debuggable} else {'vacío'}); el sistema ignora /data/local.prop). Se saltea."
}

if (-not $Reintento) {
    Titulo "Paso 3: plan propuesto"
    Info "1. Ajustes: animaciones a $($ajustes.animaciones)x, hora automática, zona $($ajustes.zona_horaria)."
    $nEleg = @($Catalogo | Where-Object { $_.elegible }).Count
    Info "2. Elegir apps: $($aDesinstalar.Count) basura conocida sugerida$(if ($aDesinstalar.Count -ne 1) {'s'}) para quitar (con backup del APK); $nEleg apps para elegir en total."
    if ($AppsCliente.Count) { Info "   Apps del cliente (sin tildar; si se eligen, piden confirmación): $(($AppsCliente | ForEach-Object { $_.paquete }) -join ', ')" }
    Info "3. Instalar SmartTube (YouTube sin publicidad): $(if ($smartOk) {'opcional'} elseif ($todos -contains 'org.smarttube.stable') {'ya está instalado'} else {'no disponible (falta el APK en herramientas)'})"
    Info "4. Instalar FLauncher (launcher alternativo con fondo propio): $(if (-not $flOk) {'no disponible'} elseif ($Caliente) {"NO RECOMENDADO, el equipo está a $($MedAntes.TempC) °C"} else {'opcional'})"
    if ($ocultar.Count) { Info "     y ocultar en FLauncher (sugeridas): $(($ocultar | ForEach-Object { $_.paquete }) -join ', ')" }
    if ($localProp) { Info "5. Quitar el video/animación de arranque con /data/local.prop (reversible)." }
    Info "Al final: reinicio y verificación. Todo queda en: $Out"
    if ($App) {
        # La app muestra el diagnóstico y los módulos con casillas; el botón EJECUTAR es la confirmación del plan.
        $mods = @(
            [pscustomobject]@{ Id = 'ajustes'; Nombre = 'Velocidad'; Desc = "animaciones $($ajustes.animaciones)x, hora y zona automáticas"; Tag = 'RECOMENDADO'; Marcado = $true; Disponible = $true; Motivo = '' }
            [pscustomobject]@{ Id = 'desinstalar'; Nombre = 'Elegir apps'; Desc = $(if ($aDesinstalar.Count) { "$($aDesinstalar.Count) basura sugerida$(if ($aDesinstalar.Count -ne 1) {'s'}) · elegís cuáles quitar" } elseif ($nEleg) { "no hay basura conocida · podés elegir" } else { "no hay apps para elegir" }); Tag = 'RECOMENDADO'; Marcado = [bool]$aDesinstalar.Count; Disponible = [bool]$nEleg; Motivo = ''; Apps = @($aDesinstalar | ForEach-Object { "$($_.paquete): $($_.que_es)" }) }
            [pscustomobject]@{ Id = 'smarttube'; Nombre = 'SmartTube'; Desc = $(if ($smartOk) { "YouTube liviano para TV" } elseif ($todos -contains 'org.smarttube.stable') { "ya está instalado" } else { "falta el APK (descargas.bat)" }); Tag = 'RECOMENDADO'; Marcado = $smartOk; Disponible = $smartOk; Motivo = '' }
            [pscustomobject]@{ Id = 'flauncher'; Nombre = 'FLauncher + fondo'; Desc = $(if (-not $flOk) { "falta el APK (descargas.bat)" } elseif ($Caliente) { "a $($MedAntes.TempC) °C: primero, ventilación" } else { "menú liviano con fondo propio" }); Tag = $(if ($Caliente) { 'NO RECOMENDADO' } else { 'OPCIONAL' }); Marcado = $false; Disponible = $flOk; Motivo = '' }
            [pscustomobject]@{ Id = 'arranque'; Nombre = 'Arranque sin video'; Desc = $(if ($localProp) { "necesita root, reversible" } elseif ($tieneRoot) { "no aplica en este box" } else { "necesita root y perfil del box" }); Tag = 'ROOT'; Marcado = $localProp; Disponible = $localProp; Motivo = '' }
        )
        $resp = UI-EsperarRespuesta 'plan' ([pscustomobject]@{ Informe = $Informe; Carpeta = $Out; Perfil = $(if ($Perfil) { $Perfil.nombre } else { "" }); Seguro = $Seguro; Modulos = $mods; Box = $IdBox; Ip = $Ip; AppsCliente = @($AppsCliente | ForEach-Object { $_.paquete }) })
        $Elegidos = @($resp | Where-Object { $_ })
        if (-not $Elegidos.Count) { Ok "No se cambió nada."; Salir 0 }
        Info "Módulos elegidos: $($Elegidos -join ', ')"
        # "Elegir apps": quitar solo si se eligió ese módulo; ocultar solo con FLauncher.
        if ((Elegido 'desinstalar') -or (Elegido 'flauncher')) {
            foreach ($a in $Catalogo) {
                if ($a.accion -eq 'quitar' -and -not (Elegido 'desinstalar')) { $a.elegible = $false; $a.marcado = $false; $a.motivo = "no elegiste el módulo Elegir apps" }
                if ($a.accion -eq 'ocultar' -and -not (Elegido 'flauncher') -and $a.elegible) { $a.elegible = $false; $a.marcado = $false; $a.motivo = "ocultar necesita el módulo FLauncher" }
            }
            Titulo "Elegir apps"
            Aplicar-Eleccion (UI-ElegirApps $Catalogo)
        } else { $aDesinstalar = @(); $ocultar = @() }
    }
    else {
        Titulo "Elegir apps"
        Aplicar-Eleccion (UI-ElegirApps $Catalogo)
        if (-not (Preguntar "¿Empezamos con el plan? Te voy a preguntar antes de cada paso")) { Ok "No se cambió nada."; Salir 0 }
    }

    # Desde acá cada paso queda registrado en estado.json (para "Reintentar solo lo que falló").
    $Estado = [pscustomobject]@{
        version = 1; creado = (Ahora); actualizado = ""; terminado = $false; reintentos = 0
        box = [pscustomobject]@{ modelo = $IdBox.modelo; serial = $IdBox.serial; mac = $IdBox.mac; id = $IdBox.id; ip = $Ip; puerto = $Puerto }
        contexto = [pscustomobject]@{
            perfil = $PerfilRuta; root = [bool]$diag.Root; launcher_original = [string]$diag.Launcher
            desinstalar = @($aDesinstalar | ForEach-Object { [pscustomobject]@{ paquete = $_.paquete; que_es = $_.que_es } })
            ocultar = @($ocultar | ForEach-Object { [pscustomobject]@{ paquete = $_.paquete; que_es = $_.que_es } })
        }
        mediciones = [pscustomobject]@{ antes = $MedAntes; despues = $null; apps_basura_antes = $aDesinstalar.Count; apps_basura_despues = $null }
        pasos = @()
    }
    if (Elegido 'ajustes') { [void](Set-Paso $Estado 'ajustes' 'PENDIENTE') }
    if (Elegido 'desinstalar') { foreach ($x in $aDesinstalar) { [void](Set-Paso $Estado "desinstalar:$($x.paquete)" 'PENDIENTE') } }
    if ($smartOk -and (Elegido 'smarttube')) { [void](Set-Paso $Estado 'smarttube' 'PENDIENTE') }
    if ($flOk -and (Elegido 'flauncher')) { [void](Set-Paso $Estado 'flauncher' 'PENDIENTE') }
    if ($localProp -and (Elegido 'arranque')) { [void](Set-Paso $Estado 'arranque' 'PENDIENTE') }
    [void](Set-Paso $Estado 'reinicio' 'PENDIENTE')
    Guardar-Estado $Estado $EstadoRuta
    UI-Evento 'estado' ([pscustomobject]@{ Estado = $Estado; Ruta = $EstadoRuta })
} else {
    Titulo "Se va a reintentar"
    foreach ($p in @($Estado.pasos | Where-Object { $aReintentar -contains $_.id })) { Info "- $($p.nombre)$(if ($p.error) { ' (antes: ' + $p.error + ')' })" }
    if (-not (Preguntar "¿Seguimos? Te voy a preguntar antes de cada paso")) { Ok "No se cambió nada."; Salir 0 }
    $Estado.reintentos = [int]$Estado.reintentos + 1; $Estado.terminado = $false
    Guardar-Estado $Estado $EstadoRuta
    UI-Evento 'estado' ([pscustomobject]@{ Estado = $Estado; Ruta = $EstadoRuta; Reintentar = $aReintentar })
}

# ---------------------------------------------------------------- apps instaladas justo ANTES del primer cambio
# La lista del diagnóstico ($todos) puede tener varios minutos: si un servicio del box instala algo en el medio
# (TV BOX-3: netservice puso YouCine 2 segundos antes de guardarse la lista), no es "nueva después de la optimización".
function Origen-App([string]$pkg) {
    $d = Sh "dumpsys package $pkg | grep -E 'firstInstallTime|installerPackageName'"
    $i = if ($d -match 'installerPackageName=(\S+)' -and $Matches[1] -ne 'null') { "la instaló $($Matches[1])" } else { "instalador desconocido" }
    $f = if ($d -match 'firstInstallTime=([\d-]+ [\d:]+)') { ", $($Matches[1]) hora del box" } else { "" }
    "$pkg ($i$f)"
}
$AntesCambios = Lista "pm list packages -u"
if ($AntesCambios.Count -lt $todos.Count / 2) { $AntesCambios = $todos }      # lectura cortada
$enElMedio = @($AntesCambios | Where-Object { $todos -notcontains $_ })
if ($enElMedio.Count) { Aviso "Aparecieron durante el diagnóstico, antes de cambiar nada: $(($enElMedio | ForEach-Object { Origen-App $_ }) -join '; ')" }

# ---------------------------------------------------------------- root: confirmarlo ANTES de cualquier paso que lo use
# En boxes con la app Superuser (com.koushikdutta.superuser), la primera vez sale un cartel en la TV;
# si nadie lo acepta, su lo niega. Sin root se saltean solo los pasos que lo necesitan (quedan como FALLÓ,
# para poder reintentarlos después de aceptar el cartel).
function Root([string[]]$Lineas, [int]$TimeoutS = 60) { Invoke-BoxRoot $Adb $Dev $Lineas $TimeoutS }
$rootNegado = $false
$sqlitePlan = $sqlite; $ocultarPlan = @($ocultar); $localPropPlan = $localProp
$pasosConRoot = 'flauncher', 'flauncher_resaltado', 'flauncher_fondo', 'flauncher_favoritos', 'flauncher_ocultar', 'arranque'
$necesitaRoot = $tieneRoot -and ((-not $Reintento) -or @($aReintentar | Where-Object { $pasosConRoot -contains $_ }).Count)
if ($null -ne $Elegidos -and -not ((Elegido 'flauncher') -or ((Elegido 'arranque') -and $localProp))) { $necesitaRoot = $false; $tieneRoot = $false }   # en la app: solo si un módulo elegido lo usa
if ($necesitaRoot) {
    Titulo "Permiso de root"
    if (-not (Confirmar-Root $Adb $Dev)) {
        $saltea = @("zona horaria por root", "ajustes internos de FLauncher (animación de resaltado, fondo, favoritos, ocultar apps)")
        if ($localProp) { $saltea += "quitar la animación de arranque (/data/local.prop)" }
        Aviso "Se saltean: $($saltea -join '; '). Quedan como FALLÓ para reintentarlos después (INICIAR.bat, opción 6)."
        $rootNegado = $true; $tieneRoot = $false; $sqlite = $false; $ocultar = @(); $localProp = $false
    }
}
$ErrSinRoot = "sin permiso de root (no se aceptó el cartel de Superuser en la TV)"

# ---------------------------------------------------------------- restaurar.bat y limpieza (en un reintento se agrega al que ya había)
$Rest = Join-Path $Out "restaurar.bat"
$restL = New-Object System.Collections.Generic.List[string]
if ($Reintento -and (Test-Path $Rest)) {
    $prevL = @(Get-Content $Rest)
    $k = $prevL.Count; while ($k -gt 0 -and $prevL[$k - 1] -match '^(pause|echo Listo\. Reinicia el box)') { $k-- }
    for ($i = 0; $i -lt $k; $i++) { $restL.Add($prevL[$i]) }
    $restL.Add("rem --- Reintento del $(Get-Date -Format 'yyyy-MM-dd HH:mm') ---")
} else {
    $restL.Add("@echo off"); $restL.Add("rem Deshace lo que hizo optimizar.ps1 en este box ($modelo). Generado $(Get-Date -Format 'yyyy-MM-dd HH:mm').")
    $restL.Add("set ADB=`"%~dp0..\..\herramientas\platform-tools\adb.exe`""); $restL.Add("set /p IP=IP del box (Enter = $Ip): "); $restL.Add("if `"%IP%`"==`"`" set IP=$Ip")
    $restL.Add("set DEV=%IP%:$Puerto"); $restL.Add("%ADB% connect %DEV%")
}
function Guardar-Restaurar { ($restL + @("echo Listo. Reinicia el box: %ADB% -s %DEV% reboot", "pause")) | Set-Content -Encoding ASCII $Rest }
$Limp = Join-Path $Informe "limpieza.txt"
function Anotar([string]$s) { Add-Content -Encoding UTF8 $Limp $s }

# ---------------------------------------------------------------- 4. ajustes
if ((Paso 'ajustes') -and (Elegido 'ajustes')) {
    Modulo 'ajustes' "Ajustes"
    foreach ($k in "window_animation_scale","transition_animation_scale","animator_duration_scale") { Sh "settings put global $k $($ajustes.animaciones)" | Out-Null; $v = if ($orig[$k] -and $orig[$k] -ne 'null') { $orig[$k] } else { "1" }; $restL.Add("%ADB% -s %DEV% shell settings put global $k $v") }
    if ($ajustes.hora_automatica) { Sh "settings put global auto_time 1" | Out-Null }
    if ($ajustes.zona_horaria -and (Sh "getprop persist.sys.timezone") -ne $ajustes.zona_horaria) {
        Sh "settings put global auto_time_zone 0" | Out-Null
        Sh "service call alarm 3 s16 $($ajustes.zona_horaria)" | Out-Null
        if ((Sh "getprop persist.sys.timezone") -ne $ajustes.zona_horaria -and $tieneRoot) {
            $r = Root @("service call alarm 3 s16 $($ajustes.zona_horaria)")
            if (-not $r.Ok) { Aviso "Zona horaria por root falló: $(Texto-Error $r)" }
        }
    }
    $anim = Sh "settings get global window_animation_scale"
    $zona = Sh "getprop persist.sys.timezone"
    if ($anim -ne [string]$ajustes.animaciones) {
        Mal "No se pudieron cambiar las animaciones (quedó: $(if ($anim) {$anim} else {'sin respuesta'}))."
        Marcar 'ajustes' 'FALLÓ' "" "window_animation_scale quedó en '$anim' (se esperaba $($ajustes.animaciones))"
    } elseif ($zona -eq $ajustes.zona_horaria) { Ok "Animaciones $($ajustes.animaciones)x, hora automática, zona $zona."; Marcar 'ajustes' 'OK' "zona $zona" }
    else { Ok "Animaciones $($ajustes.animaciones)x y hora automática."; Aviso "La zona horaria hay que ponerla a mano: Ajustes > Fecha y hora > Zona horaria."; Marcar 'ajustes' 'OK' "zona horaria a mano" }
    Anotar "Animaciones del sistema más rápidas y fecha/hora automáticas."
    Guardar-Restaurar
}

# ---------------------------------------------------------------- 5. quitar las apps elegidas (apps de usuario)
if ($aDesinstalar.Count -and (Elegido 'desinstalar')) {
    Modulo 'desinstalar' "Quitar las apps elegidas"
    $aDesinstalar | ForEach-Object { Info "- $($_.paquete): $($_.que_es)" }
    if (Preguntar "¿Desinstalar estas $($aDesinstalar.Count) apps? (antes se guarda una copia de cada APK; se pueden reinstalar con restaurar.bat)") {
        foreach ($x in $aDesinstalar) {
            $id = "desinstalar:$($x.paquete)"
            if (-not (EsAppDeUsuario $x.paquete) -or (Protegido $x.paquete)) { Aviso "Salteo $($x.paquete) (no es app de usuario o está protegida)."; Marcar $id 'SALTEADO' "no es app de usuario o está protegida"; continue }
            # Backup de TODOS los APK de la app (las "split APK" tienen varios) en backup\apks\<paquete>\
            $apks = @((Sh "pm path $($x.paquete)") -split "`n" | ForEach-Object { $_.Trim() -replace '^package:','' } | Where-Object { $_ })
            $dirBk = Join-Path $Bk "apks\$($x.paquete)"; New-Item -ItemType Directory -Force $dirBk | Out-Null
            $errPull = @()
            foreach ($apk in $apks) {
                $dst = Join-Path $dirBk (Split-Path $apk -Leaf)
                $pr = (& $Adb -s $Dev pull $apk $dst 2>&1 | Out-String).Trim()
                if (-not ((Test-Path $dst) -and (Get-Item $dst).Length -gt 0)) { $errPull += "$apk : $(if ($pr) {$pr} else {'adb no devolvió ningún mensaje'})" }
            }
            if (-not $apks.Count -or $errPull.Count) {
                $e = if ($apks.Count) { $errPull -join ' | ' } else { "pm path no devolvió ningún APK" }
                Mal "No pude guardar la copia de $($x.paquete): NO se desinstala. $e"
                Marcar $id 'FALLÓ' "" "no se pudo guardar la copia del APK: $e"; continue
            }
            $r = (Invoke-BoxShell $Adb $Dev "pm uninstall $($x.paquete)").Salida
            if ($r -match 'Success') {
                Ok "Quitada: $($x.paquete)"; Anotar "Se quitó: $($x.que_es)."
                # Proxy: el informe del cliente tiene una sección propia (lib\diagnostico.ps1, Escribir-Html)
                if (@($Bloat | Where-Object { $_.paquete -eq $x.paquete -and $_.categoria -eq 'proxy' }).Count) { Add-Content -Encoding UTF8 (Join-Path $Informe "proxy.txt") "Desinstalamos la app que compartía tu conexión ($($x.paquete)). Guardamos una copia por si hace falta revisarla." }
                $rel = "backup\apks\$($x.paquete)"
                $restL.Add("choice /M `"Reinstalar $($x.paquete)`"")
                if ($apks.Count -gt 1) {
                    $archivos = ($apks | ForEach-Object { "`"%~dp0$rel\$(Split-Path $_ -Leaf)`"" }) -join ' '
                    $restL.Add("if not errorlevel 2 %ADB% -s %DEV% install-multiple $archivos")
                } else { $restL.Add("if not errorlevel 2 %ADB% -s %DEV% install `"%~dp0$rel\$(Split-Path $apks[0] -Leaf)`"") }
                Marcar $id 'OK'
            }
            else { $e = if ($r) {$r} else {'adb no devolvió ningún mensaje'}; Mal "No se pudo quitar $($x.paquete): $e"; Marcar $id 'FALLÓ' "" $e }
        }
        Guardar-Restaurar
    } else { foreach ($x in $aDesinstalar) { Marcar "desinstalar:$($x.paquete)" 'SALTEADO' "respondiste N" } }
}

# ---------------------------------------------------------------- 6. SmartTube
$hacerSt = if ($Reintento) { Paso 'smarttube' } else { $smartOk -and (Elegido 'smarttube') }
if ($hacerSt) {
    Modulo 'smarttube' "SmartTube"
    if ($todos -contains 'org.smarttube.stable') { Ok "SmartTube ya está instalado."; Marcar 'smarttube' 'OK' "ya estaba instalado" }
    elseif (-not (Test-Path $ApkSmartTube)) { Mal "Falta el APK de SmartTube (herramientas\apks\smarttube.apk). Ejecutá descargas.bat."; Marcar 'smarttube' 'FALLÓ' "" "falta herramientas\apks\smarttube.apk" }
    elseif (Preguntar "¿Instalar SmartTube (YouTube para TV sin publicidad)?") {
        $r = (& $Adb -s $Dev install $ApkSmartTube 2>&1 | Out-String).Trim()
        if ($r -match 'Success') { Ok "SmartTube instalado."; Anotar "Se instaló SmartTube (YouTube sin publicidad)."; $restL.Add("choice /M `"Desinstalar SmartTube`""); $restL.Add("if not errorlevel 2 %ADB% -s %DEV% shell pm uninstall org.smarttube.stable"); Marcar 'smarttube' 'OK' }
        else { $e = if ($r) {$r} else {'adb no devolvió ningún mensaje'}; Mal "No se pudo instalar SmartTube: $e"; Marcar 'smarttube' 'FALLÓ' "" $e }
        Guardar-Restaurar
    } else { Marcar 'smarttube' 'SALTEADO' "respondiste N" }
}

# ---------------------------------------------------------------- 7. FLauncher (+ fondo, favoritos, ocultar)
function Achicar-Imagen([string]$src, [string]$dst, [int]$w, [int]$h) {
    Add-Type -AssemblyName System.Drawing
    $img = [System.Drawing.Image]::FromFile($src); $bmp = New-Object System.Drawing.Bitmap $w, $h; $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = 'HighQualityBicubic'; $g.PixelOffsetMode = 'HighQuality'
    $r = [math]::Min($img.Width / $w, $img.Height / $h); $sw = [int]($w * $r); $sh = [int]($h * $r)
    $g.DrawImage($img, (New-Object System.Drawing.Rectangle 0, 0, $w, $h), (New-Object System.Drawing.Rectangle ([int](($img.Width - $sw) / 2)), ([int](($img.Height - $sh) / 2)), $sw, $sh), [System.Drawing.GraphicsUnit]::Pixel)
    $bmp.Save($dst, [System.Drawing.Imaging.ImageFormat]::Png); $g.Dispose(); $bmp.Dispose(); $img.Dispose()
}
function SqlFLauncher([string]$sql) {
    $tmp = Join-Path $env:TEMP "flauncher_$([guid]::NewGuid().ToString('N')).sql"
    [IO.File]::WriteAllText($tmp, $sql)
    & $Adb -s $Dev push $tmp /data/local/tmp/fl.sql *> $null; Remove-Item $tmp
    # Devuelve $null si salió bien; si no, el error real (nunca vacío).
    $r = Root @("am force-stop me.efesser.flauncher", "sqlite3 /data/data/me.efesser.flauncher/app_flutter/db.sqlite < /data/local/tmp/fl.sql", "rc=`$?", "rm -f /data/local/tmp/fl.sql", "exit `$rc")
    if ($r.Ok -and $r.Salida -notmatch 'Error') { return $null }
    return (Texto-Error $r)
}
# Corrida normal: todo el bloque. Reintento: el bloque entero si falló la instalación, o solo los ajustes que fallaron.
$flTodo = if ($Reintento) { Paso 'flauncher' } else { $flOk -and (Elegido 'flauncher') }
$flSub = @(if ($Reintento) { $aReintentar | Where-Object { $_ -like 'flauncher_*' } })
function SubPasoFl([string]$id) { $flTodo -or ($flSub -contains $id) }
if ($flTodo -or $flSub.Count) {
    Modulo 'flauncher' "FLauncher (launcher alternativo)"
    $flSigue = $false
    if ($flTodo) {
        if (-not $flOk) { Mal "Falta el APK de FLauncher (herramientas\apks). Ejecutá descargas.bat."; Marcar 'flauncher' 'FALLÓ' "" "falta herramientas\apks\flauncher-0.18.0.apk" }
        else {
            Info "El launcher original NO se desinstala: queda en el box y se puede volver con restaurar.bat."
            $yaFl = $todos -contains 'me.efesser.flauncher'
            if (Preguntar "$(if ($Caliente) {"NO RECOMENDADO: el equipo está a $($MedAntes.TempC) °C en reposo. "})¿$(if ($yaFl) {'Configurar'} else {'Instalar'}) FLauncher y ponerlo como pantalla de inicio?") {
                $instOk = $true
                if (-not $yaFl) {
                    $r = (& $Adb -s $Dev install $ApkFLauncher 2>&1 | Out-String).Trim()
                    if ($r -notmatch 'Success') { $e = if ($r) {$r} else {'adb no devolvió ningún mensaje'}; Mal "No se pudo instalar FLauncher: $e"; Marcar 'flauncher' 'FALLÓ' "" $e; $instOk = $false }
                }
                if ($instOk) {
                    $r = (Invoke-BoxShell $Adb $Dev "cmd package set-home-activity me.efesser.flauncher/.MainActivity").Salida
                    if ($r -match 'Success') {
                        Ok "FLauncher es la pantalla de inicio."; Anotar "Se instaló un launcher más liviano y personalizable (FLauncher)."
                        $restL.Add("choice /M `"Volver al launcher original ($($diag.Launcher))`"")
                        $restL.Add("if not errorlevel 2 %ADB% -s %DEV% shell cmd package set-home-activity $($diag.Launcher)")
                        $restL.Add("choice /M `"Desinstalar FLauncher`""); $restL.Add("if not errorlevel 2 %ADB% -s %DEV% shell pm uninstall me.efesser.flauncher")
                        Marcar 'flauncher' 'OK'
                    } else {
                        $e = if ($r) {$r} else {'sin respuesta de adb'}
                        Aviso "No pude ponerlo como predeterminado automáticamente ($e). Apretá HOME en el control y elegí FLauncher > 'Siempre'."
                        Marcar 'flauncher' 'FALLÓ' "instalado; falta ponerlo de inicio" "no se pudo poner como pantalla de inicio: $e"
                    }
                    Sh "input keyevent KEYCODE_HOME" | Out-Null; Start-Sleep 10    # primer arranque: FLauncher crea su base de datos
                    Guardar-Restaurar
                    $flSigue = $true
                }
            } else { Marcar 'flauncher' 'SALTEADO' "respondiste N" }
        }
    } else {
        # Reintento de ajustes sueltos de FLauncher (ya instalado)
        $nombres = ($flSub | ForEach-Object { (Nombre-Paso $_) -replace '^FLauncher: ', '' }) -join ', '
        if (-not ($todos -contains 'me.efesser.flauncher')) { Mal "FLauncher no está instalado en el box: no se pueden reintentar sus ajustes."; foreach ($s in $flSub) { Marcar $s 'FALLÓ' "" "FLauncher no está instalado" } }
        elseif (Preguntar "¿Reintentar en FLauncher: $($nombres)?") { $flSigue = $true }
        else { foreach ($s in $flSub) { Marcar $s 'SALTEADO' "respondiste N" } }
    }

    if ($flSigue) {
        # IMPORTANTE: la "animación de resaltado" de FLauncher redibuja la pantalla sin parar. En boxes de gama baja
        # (probado en Amlogic S905W) usa 55-90 % de un núcleo con el menú quieto y lleva el CPU a 85-89 °C.
        # Desactivada: 1-3 % de CPU y ~65 °C. También se apagan la analítica y los informes de errores de FLauncher.
        if (SubPasoFl 'flauncher_resaltado') {
            # Sin perfil (modo seguro) el root no se usa para nada más: solo para esto, que es un ajuste de la propia app FLauncher.
            $rootFl = $tieneRoot
            if (-not $rootFl -and $Seguro -and $diag.Root -and -not $rootNegado) { $rootFl = Confirmar-Root $Adb $Dev; if (-not $rootFl) { $rootNegado = $true } }
            if ($rootFl) {
                $e = Apagar-ResaltadoFl $Adb $Dev ([string]$diag.Launcher)
                if (-not $e) { Ok "Animación de resaltado de FLauncher desactivada y comprobada en el box."; Marcar 'flauncher_resaltado' 'OK' "comprobada con FLauncher abierto"; $resaltadoOk = $true }
                else {
                    Mal "La animación de resaltado sigue PRENDIDA: $e"
                    Aviso "Hacelo a mano: en FLauncher, engranaje (Ajustes) > DESACTIVAR la animación de resaltado (App highlight animation)."
                    Marcar 'flauncher_resaltado' 'FALLÓ' "" $e
                }
            } else {
                Aviso "IMPORTANTE: en FLauncher entrá al engranaje (Ajustes) y DESACTIVÁ la animación de resaltado de apps (App highlight animation)."
                Info "Si no, FLauncher usa mucho CPU con el menú quieto y el box se calienta."
                if ($rootNegado) { Marcar 'flauncher_resaltado' 'FALLÓ' "" $ErrSinRoot } else { Marcar 'flauncher_resaltado' 'SALTEADO' "sin root: se apaga a mano en FLauncher" }
            }
        }

        # Fondo
        if ((SubPasoFl 'flauncher_fondo') -and (Test-Path $Fondo)) {
            $tam = if ((Sh "wm size") -match '(\d+)x(\d+)\s*$') { @([int]$Matches[1], [int]$Matches[2]) } else { @(1920, 1080) }
            $chico = Join-Path $env:TEMP "fondo_tvbox.png"; Achicar-Imagen $Fondo $chico $tam[0] $tam[1]
            if ($tieneRoot -and $Perfil.instalar.flauncher.fondo_desde_marca) {
                & $Adb -s $Dev push $chico /data/local/tmp/fondo.png *> $null
                $r = Root @(
                    "am force-stop me.efesser.flauncher",
                    "D=/data/data/me.efesser.flauncher/app_flutter; U=`$(stat -c %u `$D)",
                    "cp /data/local/tmp/fondo.png `$D/wallpaper && chown `$U:`$U `$D/wallpaper && chmod 600 `$D/wallpaper || exit 1",
                    "restorecon `$D/wallpaper", "rm -f /data/local/tmp/fondo.png", "ls -l `$D/wallpaper")
                if ($r.Ok -and $r.Salida -match 'wallpaper') { Ok "Fondo puesto ($($tam[0])x$($tam[1]))."; Anotar "Se puso el fondo de pantalla personalizado."; Marcar 'flauncher_fondo' 'OK' }
                else { $e = Texto-Error $r; Aviso "No pude poner el fondo automáticamente: $e"; Info "Ponelo a mano: en FLauncher, engranaje > Wallpaper > elegir imagen."; Marcar 'flauncher_fondo' 'FALLÓ' "" $e }
            } else {
                & $Adb -s $Dev push $chico /sdcard/Pictures/fondo.png *> $null
                Aviso "Fondo copiado a la memoria interna (Imágenes/fondo.png). Ponelo a mano: en FLauncher, engranaje > Wallpaper > elegir imagen."
                if ($rootNegado -and $Perfil.instalar.flauncher.fondo_desde_marca) { Marcar 'flauncher_fondo' 'FALLÓ' "copiado a Imágenes/fondo.png" $ErrSinRoot }
                else { Marcar 'flauncher_fondo' 'OK' "copiado a Imágenes/fondo.png: se pone a mano" }
            }
            Remove-Item $chico -ErrorAction SilentlyContinue
        }
        # Favoritos y ocultar (solo perfil + root + sqlite3)
        if (SubPasoFl 'flauncher_favoritos') {
            if ($sqlite -and $flCfg -and $flCfg.favoritos) {
                $fav = @($flCfg.favoritos | Where-Object { $todos -contains $_ -or $_ -eq 'org.smarttube.stable' })
                $vals = @(); $o = 0; foreach ($p in $fav) { $vals += "((SELECT id FROM categories WHERE name='Favoritos'), '$p', $o)"; $o++ }
                $sql = "BEGIN;`n" +
                       "INSERT INTO categories (name, sort, type, row_height, columns_count, `"order`") SELECT 'Favoritos', 0, 0, 110, 6, -1 WHERE NOT EXISTS (SELECT 1 FROM categories WHERE name='Favoritos');`n" +
                       "UPDATE categories SET `"order`" = `"order`" + 1;`n" +
                       "DELETE FROM apps_categories WHERE category_id=(SELECT id FROM categories WHERE name='Favoritos');`n" +
                       "INSERT OR IGNORE INTO apps_categories (category_id, app_package_name, `"order`") VALUES " + ($vals -join ",") + ";`n" +
                       "COMMIT;`n"
                $r = SqlFLauncher $sql
                if ($r) { Aviso "No pude armar la fila Favoritos: $r"; Marcar 'flauncher_favoritos' 'FALLÓ' "" $r } else { Ok "Fila 'Favoritos': $($fav -join ', ')"; Marcar 'flauncher_favoritos' 'OK' }
            } elseif ($rootNegado -and $sqlitePlan -and $flCfg -and $flCfg.favoritos) { Aviso "Fila Favoritos: no se hizo ($ErrSinRoot)."; Marcar 'flauncher_favoritos' 'FALLÓ' "" $ErrSinRoot }
        }
        if (SubPasoFl 'flauncher_ocultar') {
            if ($ocultar.Count) {
                $lista = ($ocultar | ForEach-Object { "'$($_.paquete)'" }) -join ","
                $r = SqlFLauncher "UPDATE apps SET hidden=1 WHERE package_name IN ($lista);"
                if ($r) { Aviso "No pude ocultar apps: $r"; Marcar 'flauncher_ocultar' 'FALLÓ' "" $r } else {
                    Ok "Ocultas en FLauncher (siguen instaladas): $(($ocultar | ForEach-Object { $_.paquete }) -join ', ')"; Anotar "Se ocultaron del menú apps que no se usan (siguen instaladas)."; Marcar 'flauncher_ocultar' 'OK'
                    $restL.Add("rem Apps ocultas en FLauncher (siguen instaladas): $(($ocultar | ForEach-Object { $_.paquete }) -join ', '). Para volver a mostrarlas: FLauncher, engranaje, Apps ocultas.")
                    Guardar-Restaurar
                }
            } elseif ($rootNegado -and $ocultarPlan.Count) { Aviso "Ocultar apps en FLauncher: no se hizo ($ErrSinRoot)."; Marcar 'flauncher_ocultar' 'FALLÓ' "" $ErrSinRoot }
        }
        Sh "input keyevent KEYCODE_HOME" | Out-Null
    }
}

# ---------------------------------------------------------------- 8. animación de arranque (solo perfil + root)
$lpAplicado = $false
if ($localProp -and (Paso 'arranque') -and (Elegido 'arranque')) {
    Modulo 'arranque' "Animación / video de arranque"
    Info "Se crea /data/local.prop con: $($Perfil.sin_animacion_arranque.local_prop -join ' y ')"
    Info "Resultado: pantalla negra sin música hasta el menú. No toca /system. Se revierte borrando ese archivo."
    if (Preguntar "¿Quitar la animación de arranque?") {
        $lp = @($Perfil.sin_animacion_arranque.local_prop)
        $dbg = Sh "getprop ro.debuggable"
        if ($dbg -ne "1") { Aviso "En este box no aplica (ro.debuggable=$(if ($dbg) {$dbg} else {'vacío'})): se saltea."; Marcar 'arranque' 'SALTEADO' "no aplica: ro.debuggable=$dbg" }
        else {
            $prev = Root @("if [ -f /data/local.prop ]; then cat /data/local.prop; fi")
            if (-not $prev.Ok) { $e = Texto-Error $prev; Mal "No pude leer /data/local.prop con root: $e"; Aviso "Se saltea este paso; el resto quedó aplicado."; Marcar 'arranque' 'FALLÓ' "" "no se pudo leer /data/local.prop: $e" }
            else {
                $bkLp = Join-Path $Bk "local.prop.original"
                if ($prev.Salida -and -not (Test-Path $bkLp)) { $prev.Salida | Set-Content -Encoding ASCII $bkLp; $restL.Add("rem Había un /data/local.prop previo: está en backup\local.prop.original") }
                # Las líneas van como argumentos de printf entre comillas simples (vienen del perfil: solo clave=valor)
                $valoresLp = ($lp | ForEach-Object { "'" + ($_ -replace "'", '') + "'" }) -join ' '
                $r = Root @("printf '%s\n' $valoresLp > /data/local.prop || exit 1", "chown root:root /data/local.prop || exit 1", "chmod 0644 /data/local.prop || exit 1")
                # Verificación: leerlo de nuevo con root y comprobar cada línea
                $v = Root @("cat /data/local.prop")
                $faltan = @($lp | Where-Object { $v.Salida -notmatch ('(?m)^' + [regex]::Escape($_) + '\s*$') })
                if ($r.Ok -and $v.Ok -and -not $faltan.Count) {
                    Ok "/data/local.prop creado y verificado:"; $v.Salida -split "`n" | ForEach-Object { Info "  $($_.Trim())" }
                    Ok "Listo (se nota en el próximo reinicio)."; $lpAplicado = $true; Anotar "Se quitó el video de arranque del fabricante."
                    $restL.Add("choice /M `"Volver a activar el video de arranque`""); $restL.Add("if not errorlevel 2 %ADB% -s %DEV% shell `"su -c 'rm /data/local.prop'`"")
                    Marcar 'arranque' 'OK'
                } elseif (-not $r.Ok) { $e = Texto-Error $r; Mal "No se pudo crear /data/local.prop: $e"; Marcar 'arranque' 'FALLÓ' "" "no se pudo crear /data/local.prop: $e" }
                else { $e = "faltan: $($faltan -join ', '); contenido leído: $(Texto-Error $v)"; Mal "/data/local.prop no quedó bien. $e"; Marcar 'arranque' 'FALLÓ' "" $e }
            }
        }
        Guardar-Restaurar
    } else { Marcar 'arranque' 'SALTEADO' "respondiste N" }
} elseif ($localPropPlan -and $rootNegado -and (Paso 'arranque') -and (Elegido 'arranque')) {
    Aviso "Animación de arranque: no se hizo ($ErrSinRoot)."
    Marcar 'arranque' 'FALLÓ' "" $ErrSinRoot
}

# ---------------------------------------------------------------- 9. reinicio y verificación
if ((-not $Reintento) -or (Paso 'reinicio') -or $lpAplicado) {
    Modulo 'reinicio' "Reinicio y verificación"
    if (Preguntar "¿Reiniciar el box ahora para verificar que todo quedó bien?") {
        & $Adb -s $Dev reboot | Out-Null; Start-Sleep 15; $ok = $false
        for ($i = 0; $i -lt 40; $i++) { & $Adb connect $Dev *> $null; if ((Sh "getprop sys.boot_completed") -eq "1") { $ok = $true; break }; Start-Sleep 5 }
        if ($ok) {
            Start-Sleep 20; Ok "El box arrancó."
            $notas = @()
            $pant = Sh "dumpsys activity activities | grep mResumedActivity"; Info "En pantalla: $(($pant -split ' ') | Where-Object { $_ -match '/' } | Select-Object -First 1)"
            $ahora = Lista "pm list packages -u"
            $volvieron = @($aDesinstalar | Where-Object { $ahora -contains $_.paquete })
            if ($volvieron.Count) { $t = "Volvieron a aparecer: $(($volvieron | ForEach-Object { $_.paquete }) -join ', ')"; Aviso $t; $notas += $t } elseif ($aDesinstalar.Count) { Ok "Las apps quitadas no volvieron." }
            $nuevas = @($ahora | Where-Object { $AntesCambios -notcontains $_ -and $todos -notcontains $_ -and $_ -notin 'org.smarttube.stable','me.efesser.flauncher' })
            if ($nuevas.Count) { $t = "Apps nuevas que se instalaron solas: $(($nuevas | ForEach-Object { Origen-App $_ }) -join '; ')"; Aviso $t; $notas += $t }
            if ($lpAplicado) { if ((Sh "getprop service.bootvideo") -eq "0") { Ok "Animación de arranque desactivada." } else { $t = "La animación de arranque sigue activa en este box."; Aviso $t; $notas += $t } }
            if ($resaltadoOk) {      # ¿siguió apagada después de reiniciar?
                $v = Leer-ResaltadoFl $Adb $Dev
                if ($v -eq 'false') { Ok "La animación de resaltado de FLauncher sigue desactivada después de reiniciar." }
                else { $t = "la preferencia no se mantuvo después de reiniciar (quedó: $v)"; Mal "Animación de resaltado de FLauncher: $t"; Marcar 'flauncher_resaltado' 'FALLÓ' "" $t }
            }
            Info "Ahora probá con el control: el menú de juegos, abrir un juego, SmartTube y Netflix."
            Marcar 'reinicio' 'OK' ($notas -join ' | ')
        } else { Mal "El box no terminó de arrancar en 3 minutos. Esperá un poco más; si no arranca, ejecutá restaurar.bat cuando vuelva."; Marcar 'reinicio' 'FALLÓ' "" "el box no terminó de arrancar en 3 minutos" }
    } else { Marcar 'reinicio' 'SALTEADO' "respondiste N" }
}

# ---------------------------------------------------------------- 10. inicio de sesión de Google asistido (opcional)
# El programa nunca pide, ve, guarda ni escribe la contraseña: el cliente la escribe en la ventana de scrcpy.
if (-not $Reintento) {
    Titulo "Cuenta de Google (opcional)"
    Info "Si el cliente quiere usar Play Store en el box, puede iniciar sesión ahora con su cuenta."
    if (Preguntar "¿Hacer ahora el inicio de sesión de Google asistido? (el CLIENTE escribe su correo y contraseña)") {
        $g = Iniciar-SesionGoogleAsistido $Adb $Dev (Buscar-Scrcpy)
        if ($g -and $g.Agregada) { Anotar "El cliente inició sesión con su cuenta de Google (la escribió él; el técnico no la vio ni la guardó)." }
    }
}

# ---------------------------------------------------------------- medición DESPUÉS (lo mismo que al principio, medido de nuevo)
$MedDespues = $null; $basuraDespues = $null
if ((Probar-Conexion $Adb $Ip $Puerto 20) -eq 'ok') {
    Titulo "Medición final"
    Esperar-Reposo $Adb $Dev      # recién reiniciado, la CPU está ocupada arrancando
    $MedDespues = Medir-Box $Adb $Dev 10
    $ahoraPk = Lista "pm list packages -u"
    $basuraTotal = if ($Reintento -and $ctx.desinstalar) { @($ctx.desinstalar) } else { @($aDesinstalar) }
    $basuraDespues = @($basuraTotal | Where-Object { $ahoraPk -contains $_.paquete }).Count
    $fmt = { param($m) "temperatura $(if ($null -ne $m.TempC) { "$($m.TempC) °C" } else { '?' }), CPU en reposo $(if ($null -ne $m.CpuPct) { "$($m.CpuPct) %" } else { '?' }), RAM libre $(if ($m.RamLibreMb) { "$($m.RamLibreMb) MB" } else { '?' })" }
    Info "Antes  : $(& $fmt $MedAntes)"
    Info "Después: $(& $fmt $MedDespues)"
    if (Texto-ProcesoTop $MedDespues) { Info "El proceso que más CPU usa: $(Texto-ProcesoTop $MedDespues)." }
    Guardar-Mediciones $MedDespues
    if (Calienta $MedDespues) {
        Mal "EL EQUIPO CALIENTA DEMASIADO: $($MedDespues.TempC) °C en reposo (máximo aconsejado: $TempMaxReposo °C). Mejorá la ventilación."
        if ("$(Texto-ProcesoTop $MedDespues)" -match 'flauncher') { Mal "FLauncher es lo que más CPU usa: conviene volver al launcher original (restaurar.bat)." }
    }
    if ($Estado) {
        if (-not $Estado.mediciones) { $Estado | Add-Member -NotePropertyName mediciones -NotePropertyValue ([pscustomobject]@{ antes = $MedAntes; despues = $null; apps_basura_antes = $basuraTotal.Count; apps_basura_despues = $null }) -Force }
        $Estado.mediciones.despues = $MedDespues; $Estado.mediciones.apps_basura_despues = $basuraDespues
    }
    UI-Evento 'medicion' ([pscustomobject]@{ Cuando = 'despues'; Datos = $MedDespues; BasuraAntes = $(if ($Estado -and $Estado.mediciones) { $Estado.mediciones.apps_basura_antes } else { $basuraTotal.Count }); BasuraDespues = $basuraDespues })
} else { Aviso "No pude volver a conectar con el box para la medición final." }

# ---------------------------------------------------------------- fin
Guardar-Restaurar
# Pasos que no se llegaron a ejecutar porque en esta corrida no aplicaban (no quedan como "sin terminar")
if ($Estado) {
    foreach ($p in @($Estado.pasos)) {
        if ($tocados -contains $p.id) { continue }
        if ($p.estado -eq 'PENDIENTE' -or ($Reintento -and $aReintentar -contains $p.id)) { [void](Set-Paso $Estado $p.id 'SALTEADO' "no aplicó en esta corrida" ([string]$p.error)) }
    }
    $Estado.terminado = $true
    Guardar-Estado $Estado $EstadoRuta
    UI-Evento 'estado' ([pscustomobject]@{ Estado = $Estado; Ruta = $EstadoRuta })
}
& (Join-Path $Raiz "lib\diagnostico.ps1") -RegenerarHtml $Informe | Out-Null
Titulo "Terminado"
Ok "Informe para el cliente: $(Join-Path $Informe 'informe_cliente.html')"
Ok "Informe técnico:        $(Join-Path $Informe 'tecnico.txt')"
Ok "Para deshacer:          $Rest"
Ok "Estado de cada paso:    $EstadoRuta"
$fallas = @(if ($Estado) { Pasos-AReintentar $Estado })
if ($fallas.Count) {
    Aviso "Quedaron $($fallas.Count) paso(s) sin hacer:"
    Mostrar-PasosAReintentar $Estado
    Info "Para reintentar solo eso: INICIAR.bat > opción 6 (o conectá de nuevo este box con la opción 1)."
    Info "Si desactivás la depuración ahora, para reintentar vas a tener que volver a activarla en el box."
}
# Seguridad: ofrecer desactivar la depuración (por defecto Sí). En la app es el bloque DESACTIVAR DEPURACIÓN de la pantalla Resultado.
if (-not $App -and (Ofrecer-DesactivarDepuracion $Adb $Dev)) { Registrar-DepuracionDesactivada $Informe }
Salir 0
