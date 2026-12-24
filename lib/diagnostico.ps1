# MODO DIAGNÓSTICO - SOLO LECTURA. Nunca cambia nada en el box.
# Solo usa: getprop, dumpsys, cat, ls, df, pm list, cmd package query/resolve. No sube archivos, no usa su.
# Normalmente lo llama optimizar.ps1. Uso directo:
#   powershell -ExecutionPolicy Bypass -File lib\diagnostico.ps1 -Ip 192.168.1.50 [-Salida carpeta] [-CajaAndroid "Android 12"] [-CajaRam "4 GB"] [-CajaAlmacenamiento "64 GB"]
#   powershell -ExecutionPolicy Bypass -File lib\diagnostico.ps1 -RegenerarHtml <carpeta_informe>   (rehace el HTML con limpieza.txt)
# Salida: <Salida>\tecnico.txt, informe_cliente.html, datos.json  (por defecto salida\<modelo>_<fecha>\informe)
param(
    [string]$Ip,
    [int]$Puerto = 5555,
    [string]$CajaAndroid = "",
    [string]$CajaRam = "",
    [string]$CajaAlmacenamiento = "",
    [string]$RegenerarHtml = "",
    [string]$Salida = ""
)
$ErrorActionPreference = "Continue"
$Kit = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)   # raíz del proyecto (lib\..)
$Adb = @((Join-Path $Kit "herramientas\platform-tools\adb.exe"), (Join-Path $Kit "platform-tools\adb.exe")) | Where-Object { Test-Path $_ } | Select-Object -First 1
. (Join-Path $Kit "lib\proteccion.ps1")    # apps del cliente (no se tocan nunca)

# Marca del informe (opcional): marca\marca.json. Sin archivo se usa un estilo neutro.
function Leer-Marca {
    $m = [ordered]@{ nombre = "Informe de TV Box"; color_principal = "#2E5BBA"; color_fondo = "#F6F6F4"; fuente_titulos = "Georgia"; pie = "Servicio técnico de TV Box"; fondo = "fondo.png"; paquete_perfil = "para_crear_perfil.zip" }
    $f = Join-Path $Kit "marca\marca.json"
    if (Test-Path $f) { try { $j = Get-Content -Raw -Encoding UTF8 $f | ConvertFrom-Json; foreach ($p in $j.PSObject.Properties) { if ($p.Value) { $m[$p.Name] = $p.Value } } } catch { Write-Host "marca\marca.json tiene un error de formato; uso el estilo neutro." -ForegroundColor Yellow } }
    $m
}
$Marca = Leer-Marca

# =====================================================================
#  HTML para el cliente (colores y nombre de marca\marca.json)
# =====================================================================
function Esc([string]$s) { [System.Net.WebUtility]::HtmlEncode($s) }

function Escribir-Html([string]$Carpeta) {
    $D = Get-Content -Raw -Encoding UTF8 (Join-Path $Carpeta "datos.json") | ConvertFrom-Json
    $limpTxt = Join-Path $Carpeta "limpieza.txt"
    $limpieza = @(); if (Test-Path $limpTxt) { $limpieza = @(Get-Content -Encoding UTF8 $limpTxt | Where-Object { $_.Trim() }) }

    $filas = ($D.comparacion | ForEach-Object {
        $cls = if ($_.ok) { "ok" } else { "mal" }
        "<tr><th>$(Esc $_.que)</th><td>$(Esc $_.dice)</td><td class='$cls'>$(Esc $_.real)</td></tr>"
    }) -join "`n"
    $lis = { param($arr) ($arr | ForEach-Object { "<li>$(Esc $_)</li>" }) -join "`n" }
    $hecho = if ($limpieza.Count) { & $lis $limpieza } else { "<li>Este informe es solo de diagnóstico: todavía no se hizo ningún cambio en el equipo.</li>" }
    $noArr = & $lis $D.cliente_no_arreglable
    $recs  = & $lis $D.cliente_recomendaciones
    $juegos = Esc $D.cliente_juegos
    $cli = @($D.apps_cliente | Where-Object { $_ })
    $cliHtml = if ($cli.Count) { "<h2>Apps del cliente (no se tocan)</h2>`n<ul>`n" + (($cli | ForEach-Object { "<li>$(Esc $_.paquete)</li>" }) -join "`n") + "`n<li><i>Estas apps las instalaste vos: no se desinstalaron, no se deshabilitaron ni se ocultaron.</i></li>`n</ul>" } else { "" }
    # Proxy: datos.json (proxy_encontrado, proxy_instalador) + proxy.txt (lo hecho) + neutralizado.txt (instalador frenado y verificado)
    $proxyHtml = ""
    if (@($D.proxy_encontrado | Where-Object { $_ }).Count) {
        $leer = { param($n) $f = Join-Path $Carpeta $n; if (Test-Path $f) { Get-Content -Encoding UTF8 $f | Where-Object { $_.Trim() } } }
        $hechoPx = @(& $leer 'proxy.txt'); $neut = @(& $leer 'neutralizado.txt')
        $pasos = @($(if ($hechoPx.Count) { $hechoPx } else { "Todavía no se quitó. Conviene dejar el equipo desconectado de internet hasta hacerlo." })) + $neut
        if (@($D.proxy_instalador | Where-Object { $_ }).Count -and -not $neut.Count) {
            $pasos += "Falta frenar la parte del sistema que instaló ese software: hasta entonces puede volver a aparecer. Si no se puede frenar, recomendamos instalar un sistema (firmware) limpio o reemplazar el equipo."
        }
        $proxyHtml = "<h2>Se encontró software que usaba tu conexión como proxy para terceros</h2>`n<div class=`"nivel n3`">El equipo traía una app oculta que prestaba tu conexión a desconocidos: ellos podían navegar como si estuvieran en tu casa, con tu dirección de internet. Eso gasta tu conexión y lo que hicieran quedaría a nombre tuyo. No la instalaste vos: la puso un servicio que ya venía en el equipo.</div>`n<p><b>Qué se hizo</b></p>`n<ul>`n$(& $lis $pasos)`n</ul>"
    }
    $nivelTxt = Esc $D.nivel_cliente
    $nivelCls = "n$($D.nivel)"
    $fuente = [string]$Marca.fuente_titulos
    $fuenteCss = "'$fuente',Georgia,serif"
    $fuenteLink = if ($fuente -notmatch '^(Georgia|serif|Arial|Times New Roman)$') { "<link href=`"https://fonts.googleapis.com/css2?family=$($fuente -replace ' ','+'):wght@600;800&display=swap`" rel=`"stylesheet`">" } else { "" }

    $html = @"
<!DOCTYPE html>
<html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Informe de tu TV Box - $(Esc $Marca.nombre)</title>
$fuenteLink
<style>
:root{--azul:$($Marca.color_principal);--blanco:$($Marca.color_fondo);--tinta:#10142b}
*{box-sizing:border-box}
body{margin:0;background:var(--blanco);color:var(--tinta);font:16px/1.55 system-ui,-apple-system,"Segoe UI",Roboto,Arial,sans-serif}
header{background:var(--azul);color:var(--blanco);padding:32px 20px 28px;text-align:center}
header .marca{font-family:$fuenteCss;font-weight:800;font-size:34px;letter-spacing:.06em;margin:0}
header .sub{margin:6px 0 0;opacity:.9}
main{max-width:860px;margin:0 auto;padding:8px 18px 40px}
h2{font-family:$fuenteCss;color:var(--azul);font-size:22px;margin:34px 0 10px;border-bottom:2px solid var(--azul);padding-bottom:6px}
table{width:100%;border-collapse:collapse;background:#fff;border-radius:10px;overflow:hidden;box-shadow:0 1px 3px rgba(0,0,0,.08)}
th,td{padding:11px 12px;text-align:left;border-bottom:1px solid #e6e4e4;vertical-align:top}
thead th{background:var(--azul);color:var(--blanco);font-weight:600}
tbody th{font-weight:600;width:28%}
td.mal{color:#b3261e;font-weight:600} td.ok{color:#146c2e;font-weight:600}
ul{background:#fff;border-radius:10px;padding:14px 18px 14px 36px;margin:0;box-shadow:0 1px 3px rgba(0,0,0,.08)}
li{margin:6px 0}
.nivel{border-radius:10px;padding:14px 16px;background:#fff;border-left:6px solid var(--azul);box-shadow:0 1px 3px rgba(0,0,0,.08)}
.nivel.n2{border-left-color:#c77700}.nivel.n3{border-left-color:#b3261e}
footer{text-align:center;color:#555;font-size:14px;padding:20px}
footer b{font-family:$fuenteCss;color:var(--azul)}
.hecho{margin:6px 0 0;font-size:12px;color:#777}
@media print{header{-webkit-print-color-adjust:exact;print-color-adjust:exact}}
</style></head><body>
<header><p class="marca">$(Esc $Marca.nombre)</p><p class="sub">Informe de tu TV Box &middot; $(Esc $D.modelo) &middot; $(Esc $D.fecha_legible)</p></header>
<main>
<h2>Lo que dice la caja vs. lo real</h2>
<table><thead><tr><th></th><th>Lo que dice</th><th>Lo real</th></tr></thead><tbody>
$filas
</tbody></table>

<h2>Seguridad del equipo</h2>
<div class="nivel $nivelCls">$nivelTxt</div>

$proxyHtml

<h2>Lo que hicimos</h2>
<ul>
$hecho
</ul>

<h2>Tus juegos</h2>
<ul><li>$juegos</li></ul>

$cliHtml

<h2>Lo que no se puede arreglar</h2>
<ul>
$noArr
</ul>

<h2>Recomendaciones</h2>
<ul>
$recs
</ul>
</main>
<footer><b>$(Esc $Marca.nombre)</b> &middot; $(Esc $Marca.pie)<p class="hecho">Informe generado con optiTECH TV Box &middot; by Troya Tech</p></footer>
</body></html>
"@
    $html | Set-Content -Encoding UTF8 (Join-Path $Carpeta "informe_cliente.html")
}

if ($RegenerarHtml) {
    $c = if ([System.IO.Path]::IsPathRooted($RegenerarHtml)) { $RegenerarHtml } else { Join-Path $Kit $RegenerarHtml }
    Escribir-Html $c; Write-Host "HTML regenerado: $(Join-Path $c 'informe_cliente.html')"; exit 0
}
if (-not $Ip) { Write-Host "Falta la IP del box." -ForegroundColor Red; exit 1 }
if (-not $Adb) { Write-Host "Falta herramientas\platform-tools\adb.exe. Ejecutá descargas.bat (con internet) una vez." -ForegroundColor Red; exit 1 }
$Dev = "${Ip}:$Puerto"

function Sh([string]$cmd) { (& $Adb -s $Dev shell $cmd 2>$null | Out-String).Trim() }
function Lineas([string]$cmd) { @(& $Adb -s $Dev shell $cmd 2>$null | ForEach-Object { $_.TrimEnd() } | Where-Object { $_ }) }
function Kb2Mb($kb) { [math]::Round([double]$kb / 1024) }

# ---------- Conexion ----------
Write-Host "Conectando a $Dev ... (acepta 'Permitir depuracion' en la TV si aparece)" -ForegroundColor Cyan
& $Adb connect $Dev | Out-Null
for ($i = 0; $i -lt 12; $i++) {
    if ((((& $Adb devices) -match [regex]::Escape($Dev)) -match "\sdevice$")) { break }
    Start-Sleep 5; & $Adb connect $Dev *> $null
}
if (-not (((& $Adb devices) -match [regex]::Escape($Dev)) -match "\sdevice$")) { Write-Host "No se pudo conectar a $Dev." -ForegroundColor Red; exit 1 }

Write-Host "Leyendo el equipo (solo lectura)..." -ForegroundColor Cyan
$T = New-Object System.Collections.Generic.List[string]   # tecnico.txt
function Tec([string]$s) { $T.Add($s) }

# ---------- 1. Hardware y sistema ----------
$props = @{}
foreach ($l in (Lineas "getprop")) { if ($l -match '^\[(.+?)\]: \[(.*)\]$') { $props[$Matches[1]] = $Matches[2] } }
function P($k) { if ($props.ContainsKey($k)) { $props[$k] } else { "" } }

$modelo = P "ro.product.model"; if (-not $modelo) { $modelo = "box" }
$cpuinfo = Sh "cat /proc/cpuinfo"
$partes = @{ "0xd03"="Cortex-A53"; "0xd04"="Cortex-A35"; "0xd05"="Cortex-A55"; "0xd07"="Cortex-A57"; "0xd08"="Cortex-A72"; "0xd09"="Cortex-A73"; "0xc07"="Cortex-A7"; "0xc09"="Cortex-A9"; "0xc0f"="Cortex-A15"; "0xc0d"="Cortex-A17" }
$nucleos = ([regex]::Matches($cpuinfo, '(?m)^processor\s*:')).Count
if ((Sh "cat /sys/devices/system/cpu/possible") -match '^(\d+)-(\d+)$') { $nucleos = [int]$Matches[2] - [int]$Matches[1] + 1 }  # cuenta núcleos apagados (hotplug)
$cpuPart = ([regex]::Matches($cpuinfo, '(?m)^CPU part\s*:\s*(0x[0-9a-f]+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$cpuNom  = ($cpuPart | ForEach-Object { if ($partes[$_]) { $partes[$_] } else { $_ } }) -join " + "
$hwCpu   = if ($cpuinfo -match '(?m)^Hardware\s*:\s*(.+)$') { $Matches[1].Trim() } else { "" }
$plataforma = P "ro.board.platform"
$chipGuess = @{ "gxl"="Amlogic S905X/S905W/S905L (familia GXL)"; "gxbb"="Amlogic S905"; "gxm"="Amlogic S912"; "g12a"="Amlogic S905X2"; "g12b"="Amlogic S922X/A311D"; "sm1"="Amlogic S905X3"; "sc2"="Amlogic S905X4"; "rk3228"="Rockchip RK3228"; "rk3229"="Rockchip RK3229"; "rk3318"="Rockchip RK3318"; "rk3328"="Rockchip RK3328"; "rk3399"="Rockchip RK3399"; "rk3528"="Rockchip RK3528"; "rk3566"="Rockchip RK3566"; "h6"="Allwinner H6"; "h313"="Allwinner H313"; "h616"="Allwinner H616"; "h618"="Allwinner H618"; "mt8167"="MediaTek MT8167" }
$chip = if ($chipGuess[$plataforma]) { $chipGuess[$plataforma] } else { "$hwCpu $plataforma".Trim() }

$sdk = [int]("0" + (P "ro.build.version.sdk"))
$mapa = @{19="4.4";21="5.0";22="5.1";23="6.0";24="7.0";25="7.1";26="8.0";27="8.1";28="9";29="10";30="11";31="12";32="12L";33="13";34="14";35="15";36="16"}
$androidReal = if ($mapa[$sdk]) { $mapa[$sdk] } else { "SDK $sdk" }
$fp = P "ro.build.fingerprint"
$androidFp = if ($fp -match ':(\d+(\.\d+)*)/') { $Matches[1] } else { "" }   # version real que figura en la huella
if ($androidFp -and $androidFp.Split('.')[0] -eq $androidReal.Split('.')[0]) { $androidReal = $androidFp }
$androidDice = P "ro.build.version.release"
$androidFalso = -not $androidDice.StartsWith($androidReal.Split('.')[0])
$buildType = P "ro.build.type"; $buildTags = P "ro.build.tags"
$buildPrueba = ($buildType -ne "user") -or ($buildTags -match 'test-keys')

$memTot = [double](((Sh "grep MemTotal /proc/meminfo") -replace '\D',''))
$dmem = Sh "dumpsys meminfo | grep -E 'Total RAM|Free RAM|Used RAM|Lost RAM'"
$lost = 0; if ($dmem -match 'Lost RAM:\s*([\d,]+)K') { $lost = [double]($Matches[1] -replace ',','') }
$libre = 0; if ($dmem -match 'Free RAM:\s*([\d,]+)K') { $libre = [double]($Matches[1] -replace ',','') }
$ramDiceMb = Kb2Mb $memTot
# RAM física: fin del último bloque "System RAM" en /proc/iomem (el kernel no la puede falsear tan fácil como MemTotal)
$ioTop = 0
foreach ($l in (Lineas "cat /proc/iomem")) { if ($l -match '^\s*[0-9a-f]+-([0-9a-f]+)\s*:\s*System RAM') { $e = [Convert]::ToInt64($Matches[1],16); if ($e -gt $ioTop) { $ioTop = $e } } }
$ramFisicaMb = if ($ioTop -gt 0) { [math]::Round(($ioTop + 1) / 1MB) } else { 0 }
$ramRealMb = if ($ramFisicaMb -gt 0) { $ramFisicaMb } else { Kb2Mb ($memTot - $lost) }
$ramInflada = ($lost -gt 200000) -or ($ramFisicaMb -gt 0 -and $ramDiceMb -gt $ramFisicaMb * 1.15)
function Gb($mb) { if ($mb -ge 900) { "{0:N1} GB" -f ($mb/1024) } else { "$mb MB" } }
# RAM comercial más cercana (512 MB, 1, 1.5, 2, 3, 4, 6, 8 GB)
$ramComercial = @(512,1024,1536,2048,3072,4096,6144,8192) | Where-Object { $_ -ge $ramRealMb * 0.9 } | Select-Object -First 1

$dfData = Sh "df /data | tail -1"
$dataTotMb = 0; $dataLibMb = 0
if ($dfData -match '\s(\d+(\.\d+)?)([KMG])\s+(\d+(\.\d+)?)([KMG])\s+(\d+(\.\d+)?)([KMG])') {
    function ToMb($v,$u) { switch ($u) { 'K' { [double]$v/1024 } 'M' { [double]$v } 'G' { [double]$v*1024 } } }
    $dataTotMb = [math]::Round((ToMb $Matches[1] $Matches[3])); $dataLibMb = [math]::Round((ToMb $Matches[7] $Matches[9]))
} elseif ($dfData -match '\s(\d+)\s+(\d+)\s+(\d+)\s') { $dataTotMb = Kb2Mb $Matches[1]; $dataLibMb = Kb2Mb $Matches[3] }
$emmcKb = 0; foreach ($l in (Lineas "cat /proc/partitions")) { if ($l -match '^\s*\d+\s+\d+\s+(\d+)\s+(mmcblk\d|sd[a-z]|nvme\d+n\d)$') { $n = [double]$Matches[1]; $blk = $Matches[2]; if ($blk -ne 'mmcblk1' -and $n -gt $emmcKb) { $emmcKb = $n } } }
$emmcGb = [math]::Round($emmcKb / 1024 / 1024, 1)
$volExt = @(Lineas "ls /storage" | Where-Object { $_ -notmatch '^(emulated|self)$' })
$dfExt = Sh "df -h /storage/* 2>/dev/null"

$suPaths = Sh "ls /system/xbin/su /system/bin/su /sbin/su /su/bin/su /system/xbin/daemonsu 2>/dev/null"
$magisk  = (Sh "ls /sbin/.magisk /data/adb/magisk 2>/dev/null") -ne ""
$root = ($suPaths -ne "") -or $magisk
$suDaemon = (Sh "ps 2>/dev/null | grep -c daemonsu") -match '^[1-9]'

$gmsVer = if ((Sh "dumpsys package com.google.android.gms | grep -m1 versionName") -match 'versionName=(\S+)') { $Matches[1] } else { "" }
$vendVer = if ((Sh "dumpsys package com.android.vending | grep -m1 versionName") -match 'versionName=(\S+)') { $Matches[1] } else { "" }

$wvLib  = (Sh "ls /vendor/lib/mediadrm/libwvdrmengine.so /system/vendor/lib/mediadrm/libwvdrmengine.so /vendor/lib64/mediadrm/libwvdrmengine.so 2>/dev/null") -ne ""
$oemc   = (Sh "ls /vendor/lib/liboemcrypto.so /system/vendor/lib/liboemcrypto.so /vendor/lib64/liboemcrypto.so 2>/dev/null") -ne ""
$drmDump = if ($sdk -ge 28) { Sh "dumpsys media.drm 2>/dev/null | grep -iE 'securityLevel|widevine' | head -5" } else { "" }
$widevine = if (-not $wvLib) { "No tiene Widevine" }
            elseif ($drmDump -match 'L1|SW_SECURE_DECODE|HW_SECURE') { "Widevine (dumpsys: $($drmDump -replace '\s+',' '))" }
            elseif ($oemc -and -not $buildPrueba) { "Widevine con liboemcrypto: posible L1 (confirmar con app DRM Info)" }
            elseif ($oemc) { "Widevine con liboemcrypto, pero build de prueba: en la práctica L3 (confirmar con app DRM Info)" }
            else { "Widevine sin liboemcrypto: L3 (solo software)" }
$launcher = ((Lineas "cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME") | Select-Object -Last 1)

# ---------- 2. Paquetes ----------
$todos = @(Lineas "pm list packages -u" | ForEach-Object { $_ -replace '^package:','' })
$deshab = @(Lineas "pm list packages -d" | ForEach-Object { $_ -replace '^package:','' })
$dumpPk = @(& $Adb -s $Dev exec-out "dumpsys package packages" 2>$null)
$pk = @{}; $cur = $null; $hidden = $false
foreach ($l in $dumpPk) {
    if ($l -match '^Hidden system packages:') { $hidden = $true; continue }
    if ($l -match '^\S') { if ($l -notmatch '^Packages:') { $cur = $null } ; continue }
    if ($l -match '^\s{2}Package \[(.+?)\]') {
        $n = $Matches[1]
        if (-not $pk.ContainsKey($n)) { $pk[$n] = [ordered]@{ paquete=$n; uid=""; shared=""; codePaths=@(); flags=""; first=""; last=""; version="" } }
        $cur = $pk[$n]; continue
    }
    if (-not $cur) { continue }
    if ($l -match '^\s+userId=(\d+)' -and -not $cur.uid) { $cur.uid = $Matches[1] }
    elseif ($l -match '^\s+sharedUser=.*?\{\S+ (\S+?)/(\d+)\}') { $cur.shared = $Matches[1] }
    elseif ($l -match '^\s+codePath=(\S+)') { if ($cur.codePaths -notcontains $Matches[1]) { $cur.codePaths += $Matches[1] } }
    elseif ($l -match '^\s+pkgFlags=\[(.*)\]' -and -not $hidden) { $cur.flags = $Matches[1].Trim() }
    elseif ($l -match '^\s+firstInstallTime=(.+)$' -and -not $hidden) { $cur.first = $Matches[1].Trim() }
    elseif ($l -match '^\s+lastUpdateTime=(.+)$' -and -not $hidden) { $cur.last = $Matches[1].Trim() }
    elseif ($l -match '^\s+versionName=(.+)$' -and -not $cur.version) { $cur.version = $Matches[1].Trim() }
}
# Apps del cliente (Play Store, Downloader, APK/adb o instaladas después de la primera configuración): no se tocan nunca.
$infoPk = Leer-InfoPaquetes $Adb $Dev $dumpPk
$appsCliente = @(Detectar-AppsCliente $infoPk $Kit)
$appsFabricante = @(Detectar-AppsFabricante $infoPk $Kit)    # las instaló un servicio del box, no el cliente
$conocidas = Leer-AppsConocidas $Kit
# Apps proxy instaladas (bloat_conocido.txt, categoría proxy) e instaladores de sistema que siguen activos
$proxys = @(Leer-BloatConocido $Kit | Where-Object { $_.categoria -eq 'proxy' -and $todos -contains $_.paquete } | ForEach-Object { $_.paquete })
$instSistema = @((Leer-InstaladoresSospechosos $Kit).Keys | Where-Object { $infoPk[$_] -and $infoPk[$_].sistema -and $deshab -notcontains $_ })
$primeraConfig = Primera-Configuracion $infoPk
$uid2pk = @{}; foreach ($p in $pk.Values) { if ($p.uid) { if (-not $uid2pk[$p.uid]) { $uid2pk[$p.uid] = @() }; $uid2pk[$p.uid] += $p.paquete } }

# Servicios de accesibilidad
$accSvc = @{}
$svcName = $null; $enServiceInfo = $false
foreach ($l in (Lineas "cmd package query-services -a android.accessibilityservice.AccessibilityService")) {
    if ($l -match '^\s+ServiceInfo:') { $enServiceInfo = $true; continue }
    if ($l -match '^\s+ApplicationInfo:') { $enServiceInfo = $false }
    if ($enServiceInfo -and -not $svcName -and $l -match '^\s+name=(\S+)') { $svcName = $Matches[1] }
    if ($l -match '^\s+packageName=(\S+)' -and $svcName) { $accSvc[$Matches[1]] = $svcName; $svcName = $null }
}
$accActivos = P "settings.secure.enabled_accessibility_services"; if (-not $accActivos) { $accActivos = Sh "settings get secure enabled_accessibility_services" }

# Listas del kit
function Leer-Lista($f) { Get-Content -Encoding UTF8 (Join-Path $Kit "listas\$f") | Where-Object { $_ -and -not $_.StartsWith('#') } }
$mal = @(Leer-Lista "malware_conocido.txt" | ForEach-Object { $c = $_.Split('|'); [pscustomobject]@{ tipo=$c[0]; valor=$c[1]; desc=$c[2]; nivel=[int]$c[3] } })
$prot = @(Leer-Lista "proteger.txt")
$kwJuegos = ((Leer-Lista "juegos_keywords.txt") | ForEach-Object { [regex]::Escape($_.Trim()) }) -join '|'
if (-not $kwJuegos) { $kwJuegos = 'game|emu|retro|arcade' }
$vendorRx = '^(android$|com\.android\.|com\.google\.|com\.droidlogic|com\.amlogic|com\.rockchip|android\.rockchip|com\.softwinner|com\.allwinner|com\.mediatek|com\.mstar|com\.realtek|com\.hisilicon)'

# ---------- 3. Señales de malware ----------
$hall = New-Object System.Collections.Generic.List[object]
function Hallazgo($sev, $pkg, $que) { $hall.Add([pscustomobject]@{ sev=$sev; paquete=$pkg; detalle=$que }) }
$hoy = Get-Date
foreach ($p in $pk.Values) {
    $n = $p.paquete; $enSystem = @($p.codePaths | Where-Object { $_ -match '^/(system|vendor|product|oem)/' }).Count -gt 0
    $esSys = $p.flags -match 'SYSTEM'
    if (($p.shared -eq 'android.uid.system' -or $p.uid -eq '1000') -and $n -notmatch $vendorRx) { Hallazgo "ALTA" $n "Corre con UID system (1000) y no es del fabricante del chip ni de Android/Google" }
    if ($accSvc.ContainsKey($n)) {
        $dp = Sh "dumpsys package $n | grep -E 'INSTALL_PACKAGES|CHANGE_COMPONENT_ENABLED_STATE|INJECT_EVENTS'"
        $peligro = @(); foreach ($perm in 'INSTALL_PACKAGES','CHANGE_COMPONENT_ENABLED_STATE','INJECT_EVENTS') { if ($dp -match $perm -or $p.shared -eq 'android.uid.system') { $peligro += $perm } }
        if ($peligro -contains 'INSTALL_PACKAGES' -or $peligro -contains 'CHANGE_COMPONENT_ENABLED_STATE') { Hallazgo "ALTA" $n "Servicio de accesibilidad ($($accSvc[$n])) con permisos: $($peligro -join ', ')" }
        elseif ($n -notmatch $vendorRx) { Hallazgo "MEDIA" $n "Declara servicio de accesibilidad ($($accSvc[$n]))" }
    }
    foreach ($cp in $p.codePaths) {
        if ($cp -match '^/system/(priv-)?app/([^/]+)') {
            $carp = $Matches[2]
            if ($carp -match '(?i)netflix|google|youtube|android|update|system|settings|security|mouse' -and $n -notmatch [regex]::Escape(($carp -replace '\d+$','').ToLower()) -and $n -notmatch '^(com\.google\.|com\.android\.|com\.netflix\.|com\.droidlogic)') {
                Hallazgo "ALTA" $n "Nombre engañoso: se esconde en /system/.../$carp"
            }
        }
    }
    if ($n -match '^com\.(android|google)\.' -and -not $esSys -and $n -notmatch '^com\.google\.android\.(youtube|apps|gm|music|videos|play|tv|katniss)|^com\.android\.chrome$|^com\.android\.vending$') {
        Hallazgo "MEDIA" $n "Nombre engañoso: app de usuario con nombre de sistema ($($p.codePaths -join ', '))"
    }
    if ($p.first -match '^(\d{4}-\d\d-\d\d \d\d:\d\d)') {
        $fi = [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd HH:mm', $null)
        $porCliente = $infoPk[$n] -and $script:InstaladoresCliente.Contains([string]$infoPk[$n].instalador)
        if (($hoy - $fi).TotalDays -lt 7 -and $fi.Year -gt 2015 -and -not $porCliente -and $n -notmatch '^com\.google\.|^com\.android\.vending$|smarttube|flauncher|esaba\.downloader') { Hallazgo "MEDIA" $n "Instalada hace menos de 7 días ($($p.first)) sin que sea una app conocida" }
    }
    if ($esSys -and $p.flags -match 'UPDATED_SYSTEM_APP' -and $n -notmatch $vendorRx) { Hallazgo "MEDIA" $n "App de sistema de terceros que se actualizó sola fuera de /system (última: $($p.last))" }
}
foreach ($m in $mal) {
    switch ($m.tipo) {
        'pkg'     { if ($todos -contains $m.valor) { Hallazgo "CONOCIDO" $m.valor "Malware conocido: $($m.desc)" } }
        'carpeta' { $x = $pk.Values | Where-Object { $_.codePaths -match "/$([regex]::Escape($m.valor))$" }; if ($x) { Hallazgo "CONOCIDO" ($x.paquete -join ',') "Carpeta conocida /system/.../$($m.valor): $($m.desc)" } }
    }
}
$preDirs = @(Lineas "ls -d /system/preinstall* /system/vendor/preinstall* /vendor/preinstall* /system/etc/preinstall* /data/preinstall* 2>/dev/null")
$preApks = @(); foreach ($d in $preDirs) { $preApks += @(Lineas "ls $d" | Where-Object { $_ -match '\.apk$' } | ForEach-Object { "$d/$_" }) }
foreach ($a in $preApks) {
    $nom = Split-Path $a -Leaf
    $m = $mal | Where-Object { $_.tipo -eq 'preinstall' -and $_.valor -eq $nom }
    if ($m) { Hallazgo "CONOCIDO" $nom "En $a (se reinstala tras factory reset): $($m.desc)" }
}

# Conexiones activas
function Ip-Hex($h) {
    if ($h.Length -eq 32) { if ($h.Substring(0,24) -ne '0000000000000000FFFF0000') { return $null }; $h = $h.Substring(24) }
    $b = for ($i = 6; $i -ge 0; $i -= 2) { [Convert]::ToInt32($h.Substring($i,2),16) }; ($b -join '.')
}
$conex = @()
foreach ($l in (Lineas "cat /proc/net/tcp /proc/net/tcp6")) {
    $c = $l.Trim() -split '\s+'; if ($c.Count -lt 8 -or $c[0] -eq 'sl') { continue }
    if ($c[3] -notin '01','02') { continue }   # ESTABLISHED / SYN_SENT
    $r = $c[2].Split(':'); $ipR = Ip-Hex $r[0]; if (-not $ipR) { continue }
    if ($ipR -match '^(10\.|127\.|0\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|169\.254\.)') { continue }
    $uid = $c[7]; $duenio = if ($uid2pk[$uid]) { ($uid2pk[$uid] | Select-Object -First 3) -join ',' } elseif ($uid -eq '0') { 'root' } else { "uid $uid" }
    $conex += [pscustomobject]@{ ip=$ipR; puerto=[Convert]::ToInt32($r[1],16); uid=$uid; duenio=$duenio }
}
$conex = @($conex | Sort-Object ip,puerto,uid -Unique)
$sospechososPk = @($hall | Where-Object { $_.sev -in 'ALTA','CONOCIDO' } | ForEach-Object { $_.paquete -split ',' })
foreach ($c in $conex) {
    $m = $mal | Where-Object { $_.tipo -eq 'ip' -and $_.valor -eq $c.ip }
    if ($m) { Hallazgo "CONOCIDO" $c.duenio "Conexión a $($c.ip):$($c.puerto): $($m.desc)" }
    elseif ($c.uid -in '0','1000') { Hallazgo "MEDIA" $c.duenio "Conexión a Internet desde root/sistema: $($c.ip):$($c.puerto)" }
    elseif (@($c.duenio -split ',' | Where-Object { $sospechososPk -contains $_ }).Count) { Hallazgo "ALTA" $c.duenio "App sospechosa conectada a $($c.ip):$($c.puerto)" }
}

# ---------- 4. Juegos y datos a proteger ----------
$pkJuegos = @($todos | Where-Object { $_ -match $kwJuegos })
$carpJuegos = @()
foreach ($v in @($volExt + 'emulated/0')) {
    foreach ($d in (Lineas "ls /storage/$v 2>/dev/null")) {
        if ($d -match '(?i)^(roms?|V[A-Z0-9]{2,7}|RetroArch|PSP|PS[12X]|saves?|states?|bios|emulators?|games?|mame|ppsspp|n64|duckstation)$') { $carpJuegos += "/storage/$v/$d" }
    }
}
$hayJuegos = ($pkJuegos.Count + $carpJuegos.Count) -gt 0

# ---------- 5. Nivel recomendado ----------
$graves = @($hall | Where-Object { $_.sev -in 'ALTA','CONOCIDO' })
$pkGraves = @($graves | ForEach-Object { $_.paquete -split ',' } | Where-Object { $pk.ContainsKey($_) } | Sort-Object -Unique)
$enFirmware = @($pkGraves | Where-Object { $pk[$_].flags -match 'SYSTEM' -or @($pk[$_].codePaths | Where-Object { $_ -match '^/system/' }).Count })
$tocaControl = @($enFirmware | Where-Object { $accSvc.ContainsKey($_) -or $pk[$_].shared -eq 'android.uid.system' })
$nivelMal = ($mal | Where-Object { ($_.tipo -eq 'pkg' -and $todos -contains $_.valor) } | Measure-Object -Property nivel -Maximum).Maximum
$motivos = @()
if ($enFirmware.Count -and ($tocaControl.Count -or -not $root)) {
    $nivel = 3
    if ($tocaControl.Count) { $motivos += "Hay malware dentro del firmware ($($enFirmware -join ', ')) que corre como sistema y/o maneja accesibilidad/control remoto: sacarlo puede romper el control, el launcher o los juegos." }
    if (-not $root) { $motivos += "Hay malware en el firmware y el equipo no tiene root: no se puede neutralizar sin reflashear." }
    $motivos += "Recomendado: reflashear con un firmware limpio del fabricante si existe (cuidando juegos y saves), o dejarlo como está y ADVERTIR al cliente (cuenta secundaria, bloquear sus servidores en el router)."
} elseif ($enFirmware.Count) {
    $nivel = 2; $motivos += "Hay malware de sistema ($($enFirmware -join ', ')) que no toca el control ni comparte UID system, y hay root: se puede neutralizar con backup previo (renombrar .bak / pm hide), reversible."
} else {
    $nivel = 1; $motivos += "No hay malware en el firmware: alcanza con nivel 1 (sin root): desinstalar/deshabilitar apps de usuario basura, ajustes de animaciones y hora."
}
if ($nivelMal -and $nivelMal -gt $nivel) { $nivel = [int]$nivelMal; $motivos += "Un paquete de malware_conocido.txt sugiere nivel $nivelMal." }
if ($hayJuegos) { $motivos += "Tiene juegos/emuladores: cualquier cambio, en tandas chicas y probando los juegos entre tandas. Nunca escribir en la SD." }

# ---------- Comparación para el cliente ----------
$fechaDir = Get-Date -Format "yyyyMMdd_HHmm"
$modeloDir = ($modelo -replace '[^\w\-]','_')
$Out = if ($Salida) { $Salida } else { Join-Path $Kit "salida\${modeloDir}_$fechaDir\informe" }
New-Item -ItemType Directory -Force $Out | Out-Null

$dAndroid = if ($CajaAndroid) { $CajaAndroid } else { "Android $androidDice" }
$dRam = if ($CajaRam) { $CajaRam } else { Gb $ramDiceMb }
$dAlm = if ($CajaAlmacenamiento) { $CajaAlmacenamiento } else { "(no indicado)" }
$ramRealTxt = if ($ramInflada) { "Aprox. $(Gb $ramComercial) reales (el sistema muestra $(Gb $ramDiceMb))" } else { Gb $ramRealMb }
$comparacion = @(
    [pscustomobject]@{ que="Versión de Android"; dice=$dAndroid; real="Android $androidReal"; ok=(-not $androidFalso) }
    [pscustomobject]@{ que="Memoria RAM"; dice=$dRam; real=$ramRealTxt; ok=(-not $ramInflada) }
    [pscustomobject]@{ que="Almacenamiento interno"; dice=$dAlm; real="$emmcGb GB de chip ($([math]::Round($dataTotMb/1024,1)) GB para apps, $([math]::Round($dataLibMb/1024,1)) GB libres)"; ok=$true }
    [pscustomobject]@{ que="Procesador"; dice="-"; real="$chip, $nucleos núcleos $cpuNom"; ok=$true }
    [pscustomobject]@{ que="Certificado por Google"; dice="-"; real=$(if ($buildPrueba) { "No (sistema de prueba sin certificar)" } else { "Posiblemente sí" }); ok=(-not $buildPrueba) }
)
if ($CajaAlmacenamiento -and $CajaAlmacenamiento -match '(\d+)') { $comparacion[2].ok = ([double]$Matches[1] -le $emmcGb * 1.15) }

$noArr = @()
if ($buildPrueba -or $widevine -notmatch 'L1') { $noArr += "Netflix y otras apps de streaming con DRM: el equipo no está certificado por Google ($widevine). Netflix puede andar solo en calidad SD o dejar de funcionar con una actualización. Esto no se puede corregir sin cambiar el equipo." }
if ($androidFalso) { $noArr += "La versión real de Android es $androidReal (no $androidDice). No se puede actualizar: algunas apps nuevas pueden no instalarse." }
if ($ramInflada) { $noArr += "La RAM real es menor a la anunciada; conviene no dejar muchas apps abiertas." }
if ($nivel -eq 3) { $noArr += "El equipo trae software malicioso de fábrica dentro del sistema. Se puede limitar, pero sacarlo del todo requiere reinstalar el sistema (y puede afectar los juegos)." }
if ($noArr.Count -eq 0) { $noArr += "No se encontraron limitaciones importantes." }
$recs = @(
    "Usá una cuenta de Google secundaria en este equipo, no la principal.",
    "No uses homebanking, billeteras ni cuentas importantes en el TV Box.",
    "Instalá apps solo desde Play Store o desde fuentes oficiales.",
    "Si aparece una app que no instalaste, avisanos."
)
$ipsMal = @($conex | Where-Object { $ip = $_.ip; $mal | Where-Object { $_.tipo -eq 'ip' -and $_.valor -eq $ip } } | ForEach-Object { $_.ip }) + @($mal | Where-Object { $_.tipo -eq 'ip' } | ForEach-Object { $_.valor }) | Sort-Object -Unique
if ($nivel -ge 2) { $recs += "Bloqueá en el router las conexiones a estos servidores: $($ipsMal -join ', ')." }
if ($hayJuegos) { $recs += "Guardá una copia de la tarjeta de juegos en una PC por si la tarjeta falla." }
$nivelCliente = switch ($nivel) {
    1 { "Nivel 1 - Bien: no encontramos software malicioso en el sistema. Solo había apps de más, que se pueden quitar." }
    2 { "Nivel 2 - Atención: el sistema trae software no deseado que se puede neutralizar con herramientas avanzadas, con copia de seguridad previa." }
    3 { "Nivel 3 - Riesgo: el equipo trae software malicioso de fábrica dentro del sistema, que no se puede quitar sin riesgo para el control remoto o los juegos. Se puede usar, siguiendo las recomendaciones de abajo." }
}
$juegosCliente = if ($hayJuegos) { "Detectamos $($pkJuegos.Count) apps de juegos/emuladores y $($carpJuegos.Count) carpetas de juegos. No se tocaron." } else { "No se detectaron juegos ni emuladores." }

# ---------- tecnico.txt ----------
Tec "DIAGNÓSTICO TÉCNICO (solo lectura) - $(Get-Date -Format 'yyyy-MM-dd HH:mm') - $Dev"
Tec ("=" * 78)
Tec "Modelo/marca      : $modelo / $(P 'ro.product.brand') / $(P 'ro.product.manufacturer')"
Tec "Placa / device    : $(P 'ro.product.device')  board.platform=$plataforma  ro.hardware=$(P 'ro.hardware')"
Tec "Chip              : $chip  | cpuinfo Hardware=$hwCpu | $nucleos núcleos $cpuNom | ABI $(P 'ro.product.cpu.abi') (lista: $(P 'ro.product.cpu.abilist'))"
Tec "Android           : dice $androidDice | REAL $androidReal (SDK $sdk) $(if ($androidFalso) {'<-- VERSIÓN FALSA'})"
Tec "Build             : $(P 'ro.build.display.id') | type=$buildType tags=$buildTags | debuggable=$(P 'ro.debuggable') | parche $(P 'ro.build.version.security_patch')"
Tec "Fingerprint       : $fp"
Tec "RAM               : MemTotal $ramDiceMb MB | Lost RAM $(Kb2Mb $lost) MB | física (/proc/iomem) $ramFisicaMb MB (~$(Gb $ramComercial)) | libre $(Kb2Mb $libre) MB $(if ($ramInflada) {'<-- RAM INFLADA'})"
Tec "eMMC / data       : chip $emmcGb GB | /data $dataTotMb MB total, $dataLibMb MB libres"
Tec "Volúmenes externos: $($volExt -join ', ')"
Tec $dfExt
Tec "Root              : $(if ($root) {"SÍ ($($suPaths -replace '\s+',' '))$(if ($magisk) {' Magisk'})$(if ($suDaemon) {' daemonsu corriendo'})"} else {'no'})"
Tec "Google            : Servicios de Google Play $(if ($gmsVer) {$gmsVer} else {'NO'}) | Play Store $(if ($vendVer) {$vendVer} else {'NO'})"
Tec "Widevine          : $widevine (libwvdrmengine=$wvLib, liboemcrypto=$oemc)"
Tec "Launcher          : $launcher"
Tec "Accesibilidad     : declarados: $(($accSvc.GetEnumerator() | ForEach-Object { "$($_.Key)/$($_.Value)" }) -join ', ') | activos: $accActivos"
Tec "Paquetes          : $($todos.Count) instalados, $($deshab.Count) deshabilitados"
Tec ""
Tec "SEÑALES DE MALWARE"; Tec ("-" * 78)
if ($hall.Count) { $hall | Sort-Object sev,paquete -Unique | ForEach-Object { Tec ("[{0,-8}] {1,-34} {2}" -f $_.sev, $_.paquete, $_.detalle) } } else { Tec "Ninguna." }
Tec ""; Tec "APKs en preinstall ($($preDirs -join ', ')):"; $preApks | ForEach-Object { Tec "  $_" }
Tec ""; Tec "CONEXIONES ACTIVAS A INTERNET (en el momento del diagnóstico):"
if ($conex.Count) { $conex | ForEach-Object { Tec ("  {0,-16}:{1,-5} uid={2,-6} {3}" -f $_.ip, $_.puerto, $_.uid, $_.duenio) } } else { Tec "  ninguna" }
Tec ""; Tec "JUEGOS / DATOS A PROTEGER:"
Tec "  Apps: $($pkJuegos -join ', ')"
Tec "  Carpetas: $($carpJuegos -join ', ')"
Tec ""; Tec "APPS DEL CLIENTE (no se tocan: ni desinstalar, ni deshabilitar, ni ocultar):"
Tec "  Primera configuración del box: $(if ($primeraConfig) { $primeraConfig.ToString('yyyy-MM-dd HH:mm') } else { '(no se pudo calcular)' })"
if ($appsCliente.Count) {
    foreach ($a in $appsCliente) {
        Tec ("  {0,-38} {1} | instalador: {2} | {3}{4}" -f $a.paquete, $a.por, $a.instalador, $(if ($a.instalada) { "instalada $($a.instalada)" } else { "fecha ?" }), $(if ($a.firma) { " | firma $($a.firma)" } else { "" }))
        if (@($a.origen_no_oficial).Count) { Tec "      origen no oficial (solo como dato, no se toca): $(@($a.origen_no_oficial) -join '; ')" }
    }
} else { Tec "  ninguna detectada" }
Tec ""; Tec "PREINSTALADAS POR EL FABRICANTE (las instaló un servicio del box, no el cliente):"
if ($appsFabricante.Count) {
    foreach ($a in $appsFabricante) {
        Tec ("  {0,-38} {1} | {2}" -f $a.paquete, $a.por, $(if ($a.instalada) { "instalada $($a.instalada)" } else { "fecha ?" }))
        if ($conocidas[$a.paquete]) { $c = $conocidas[$a.paquete]; Tec "      $($c.nombre): $($c.que_es) | veredicto: $($c.veredicto)" }
    }
} else { Tec "  ninguna detectada" }
Tec ""; Tec "NIVEL DE LIMPIEZA RECOMENDADO: $nivel"; $motivos | ForEach-Object { Tec "  - $_" }
Tec ""; Tec "PAQUETES (paquete | uid | sharedUser | flags | codePath | instalado | actualizado)"; Tec ("-" * 78)
$pk.Values | Sort-Object paquete | ForEach-Object { Tec ("{0} | {1} | {2} | {3} | {4} | {5} | {6}" -f $_.paquete, $_.uid, $_.shared, $_.flags, ($_.codePaths -join ' + '), $_.first, $_.last) }
$T | Set-Content -Encoding UTF8 (Join-Path $Out "tecnico.txt")

# ---------- datos.json + HTML ----------
$datos = [ordered]@{
    modelo = $modelo; device = (P "ro.product.device"); plataforma = $plataforma; fingerprint = $fp; launcher = $launcher; widevine = $widevine; build_prueba = $buildPrueba; fecha = (Get-Date -Format 's'); fecha_legible = (Get-Date -Format 'dd/MM/yyyy')
    nivel = $nivel; motivos = $motivos; comparacion = $comparacion
    cliente_no_arreglable = $noArr; cliente_recomendaciones = $recs; nivel_cliente = $nivelCliente; cliente_juegos = $juegosCliente
    android_real = $androidReal; sdk = $sdk; ram_real_mb = $ramRealMb; libre_mb = (Kb2Mb $libre); root = $root
    hallazgos = @($hall | Sort-Object sev,paquete -Unique); conexiones = $conex; juegos_apps = $pkJuegos; juegos_carpetas = $carpJuegos
    # Para la app de ventanas (pantalla Diagnóstico y plan)
    android_dice = $androidDice; android_falso = $androidFalso; ram_dice_mb = $ramDiceMb; ram_comercial_mb = $ramComercial; ram_inflada = $ramInflada
    chip = $chip; nucleos = $nucleos; build_type = $buildType; play_store = [bool]$vendVer; servicios_google = [bool]$gmsVer; volumenes_externos = $volExt.Count
    malware_firmware = @($enFirmware)
    apps_cliente = @($appsCliente | ForEach-Object { [ordered]@{ paquete = $_.paquete; instalador = $_.instalador; por = $_.por; instalada = $_.instalada; origen_no_oficial = @($_.origen_no_oficial) } })
    proxy_encontrado = @($proxys); proxy_instalador = @($(if ($proxys.Count) { $instSistema }))
    apps_fabricante = @($appsFabricante | ForEach-Object { [ordered]@{ paquete = $_.paquete; instalador = $_.instalador; por = $_.por; instalada = $_.instalada; veredicto = $(if ($conocidas[$_.paquete]) { $conocidas[$_.paquete].veredicto } else { "" }) } })
    primera_configuracion = $(if ($primeraConfig) { $primeraConfig.ToString('s') } else { "" })
}
$datos | ConvertTo-Json -Depth 6 | Set-Content -Encoding UTF8 (Join-Path $Out "datos.json")
Escribir-Html $Out

# ---------- Resumen en pantalla ----------
Write-Host "`n===== DIAGNÓSTICO: $modelo =====" -ForegroundColor Cyan
Write-Host "Chip      : $chip ($nucleos núcleos $cpuNom)"
Write-Host ("Android   : dice {0} | real {1} (SDK {2})" -f $androidDice, $androidReal, $sdk) -ForegroundColor $(if ($androidFalso) {'Yellow'} else {'Gray'})
Write-Host ("RAM       : dice {0} | real ~{1} | libre {2} MB" -f (Gb $ramDiceMb), (Gb $ramComercial), (Kb2Mb $libre)) -ForegroundColor $(if ($ramInflada) {'Yellow'} else {'Gray'})
Write-Host "Build     : $buildType/$buildTags | root: $root | GMS: $(if ($gmsVer) {'sí'} else {'no'}) | Play Store: $(if ($vendVer) {'sí'} else {'no'})"
Write-Host "Widevine  : $widevine"
Write-Host "Juegos    : $($pkJuegos.Count) apps, $($carpJuegos.Count) carpetas"
Write-Host "Apps del cliente (no se tocan): $(if ($appsCliente.Count) { ($appsCliente | ForEach-Object { $_.paquete }) -join ', ' } else { 'ninguna detectada' })" -ForegroundColor Green
if ($appsFabricante.Count) { Write-Host "Instaladas por servicios del box (no por el cliente): $(($appsFabricante | ForEach-Object { $_.paquete }) -join ', ')" -ForegroundColor Yellow }
Write-Host "Señales de malware: $($hall.Count) (graves: $($graves.Count))" -ForegroundColor $(if ($graves.Count) {'Red'} else {'Green'})
$graves | Sort-Object paquete,detalle -Unique | Select-Object -First 10 | ForEach-Object { Write-Host "  - [$($_.sev)] $($_.paquete): $($_.detalle)" -ForegroundColor Red }
Write-Host "NIVEL RECOMENDADO: $nivel" -ForegroundColor $(switch ($nivel) { 1 {'Green'} 2 {'Yellow'} 3 {'Red'} })
$motivos | ForEach-Object { Write-Host "  - $_" }
Write-Host "Informes: $Out" -ForegroundColor Cyan

[pscustomobject]@{ Carpeta = $Out; Nivel = $nivel; Root = $root; HayJuegos = $hayJuegos; AppsCliente = @($appsCliente | ForEach-Object { $_.paquete }); Modelo = $modelo; Device = (P "ro.product.device"); Plataforma = $plataforma; Fingerprint = $fp; Launcher = $launcher; Sdk = $sdk }
