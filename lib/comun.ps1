# Funciones compartidas por optimizar.ps1 y herramientas.ps1 (se cargan con: . lib\comun.ps1)
# Requiere que antes esté definida $Raiz (carpeta del proyecto).
# Los mensajes y preguntas pasan por lib\ui.ps1: en la consola se ven como siempre; en la app, en la ventana.
. (Join-Path $PSScriptRoot "ui.ps1")

function Buscar-Adb {
    @((Join-Path $Raiz "herramientas\platform-tools\adb.exe"), (Join-Path $Raiz "platform-tools\adb.exe")) | Where-Object { Test-Path $_ } | Select-Object -First 1
}
function Buscar-Scrcpy {
    Get-ChildItem (Join-Path $Raiz "herramientas") -Recurse -Filter scrcpy.exe -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
}

# Ejecuta adb con una línea de argumentos ya armada (evita los problemas de comillas de PowerShell 5.1).
function Invoke-AdbRaw([string]$Adb, [string]$ArgLine, [switch]$NoEsperar) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Adb; $psi.Arguments = $ArgLine
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = -not $NoEsperar; $psi.RedirectStandardError = -not $NoEsperar
    $p = [System.Diagnostics.Process]::Start($psi)
    if ($NoEsperar) { return }
    $out = $p.StandardOutput.ReadToEnd(); $err = $p.StandardError.ReadToEnd(); $p.WaitForExit()
    return ($out + $err).Trim()
}

# Redes locales de la PC (las que tienen puerta de enlace), como prefijo /24: "192.168.1."
function Get-SubredesLocales {
    $ips = @()
    try {
        $ips = @(Get-NetIPConfiguration -ErrorAction Stop | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } |
                 ForEach-Object { $_.IPv4Address.IPAddress })
    } catch {}
    if (-not $ips.Count) {
        $ips = @([System.Net.Dns]::GetHostAddresses([System.Net.Dns]::GetHostName()) | Where-Object { $_.AddressFamily -eq 'InterNetwork' } | ForEach-Object { $_.IPAddressToString })
    }
    @($ips | Where-Object { $_ -match '^(10|172\.(1[6-9]|2\d|3[01])|192\.168)\.' } | ForEach-Object { ($_ -replace '\d+$', '') } | Select-Object -Unique)
}

# Escanea las subredes locales buscando el puerto de ADB abierto. Devuelve objetos {Ip, Modelo, Estado}.
function Buscar-Boxes([string]$Adb, [int]$Puerto = 5555, [int]$EsperaMs = 1500) {
    $subredes = Get-SubredesLocales
    if (-not $subredes.Count) { UI-Log 'AVISO' "No encuentro una red local en esta PC (¿está conectada al router?)."; return @() }
    UI-Log 'TEXTO' "  Buscando TV Box en la red $(($subredes | ForEach-Object { $_ + '0/24' }) -join ', ') (puerto $Puerto)..."
    $intentos = foreach ($s in $subredes) { foreach ($n in 1..254) {
        $c = New-Object System.Net.Sockets.TcpClient
        [pscustomobject]@{ Ip = "$s$n"; Cliente = $c; Res = $c.BeginConnect("$s$n", $Puerto, $null, $null) }
    } }
    Start-Sleep -Milliseconds $EsperaMs
    $abiertos = @($intentos | Where-Object { $_.Res.IsCompleted -and $_.Cliente.Connected } | ForEach-Object { $_.Ip })
    $intentos | ForEach-Object { try { $_.Cliente.Close() } catch {} }
    foreach ($ip in $abiertos) {
        & $Adb connect "${ip}:$Puerto" *> $null
        $estado = ((& $Adb devices 2>$null) | Where-Object { $_ -match "^$([regex]::Escape("${ip}:$Puerto"))\s+(\S+)" } | ForEach-Object { ($_ -split '\s+')[1] }) | Select-Object -First 1
        $modelo = ""
        if ($estado -eq 'device') { $modelo = (& $Adb -s "${ip}:$Puerto" shell getprop ro.product.model 2>$null | Out-String).Trim() }
        elseif ($estado -eq 'unauthorized') { $modelo = "(falta aceptar 'Permitir depuración' en la TV)" }
        else { $modelo = "(no responde a ADB)" }
        [pscustomobject]@{ Ip = $ip; Modelo = $modelo; Estado = $estado }
    }
}

# Muestra la lista y deja elegir. Devuelve la IP elegida o "".
function Elegir-Box([string]$Adb, [int]$Puerto = 5555) {
    $lista = @(Buscar-Boxes $Adb $Puerto)
    if (-not $lista.Count) {
        Write-Host "  No encontré ningún box con la depuración por red activada." -ForegroundColor Yellow
        Write-Host "  Revisá que esté en el mismo router y con 'Depuración USB' / 'ADB por red' activados (ver GUIA_TECNICOS.html)."
        return ""
    }
    Write-Host ""
    for ($i = 0; $i -lt $lista.Count; $i++) { Write-Host ("   [{0}] {1,-16} {2}" -f ($i + 1), $lista[$i].Ip, $lista[$i].Modelo) }
    Write-Host "   [0] Ninguno / escribir la IP a mano"
    $r = Read-Host "  Elegí un número"
    if ($r -match '^\d+$' -and [int]$r -ge 1 -and [int]$r -le $lista.Count) { return $lista[[int]$r - 1].Ip }
    return ""
}

# Pregunta S/N con respuesta por defecto (Enter = por defecto). Sin teclado (entrada cortada) = NO. En la app: cuadro de confirmación.
function Confirmar([string]$Texto, [bool]$PorDefecto = $false) { return (UI-Preguntar $Texto $PorDefecto) }

# ---------------------------------------------------------------- comandos en el box con el error real
# Comillas para la línea de comandos de Windows (adb.exe la lee con las reglas de MSVCRT).
# OJO: PowerShell 5.1 NO escapa las comillas dobles internas al llamar a un .exe con "& $Adb ... $cmd":
# 'su -c "printf ... > /data/local.prop && ..."' llegaba partido y la redirección corría SIN root.
function ConvertTo-ArgWin([string]$s) {
    $e = [regex]::Replace($s, '(\\*)"', { param($m) ($m.Groups[1].Value * 2) + '\"' })
    '"' + ($e -replace '(\\+)$', '$1$1') + '"'
}

# Corre un comando en el box. Devuelve TODO lo que dijo (stdout + stderr), el código de salida y si se colgó.
function Invoke-BoxShell([string]$Adb, [string]$Dev, [string]$Cmd, [int]$TimeoutS = 60) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Adb; $psi.Arguments = "-s $Dev shell " + (ConvertTo-ArgWin $Cmd)
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8; $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    try { $p = [System.Diagnostics.Process]::Start($psi) } catch { return [pscustomobject]@{ Ok = $false; Codigo = -1; Salida = "No se pudo ejecutar adb: $($_.Exception.Message)"; Timeout = $false } }
    $tOut = $p.StandardOutput.ReadToEndAsync(); $tErr = $p.StandardError.ReadToEndAsync()
    $fin = $p.WaitForExit($TimeoutS * 1000)
    if (-not $fin) { try { $p.Kill() } catch {} }
    [void]$tOut.Wait(5000); [void]$tErr.Wait(5000)
    $sal = ((@($tOut, $tErr) | Where-Object { $_.IsCompleted } | ForEach-Object { $_.Result }) -join "`n").Trim()
    $cod = if ($fin) { $p.ExitCode } else { -1 }
    [pscustomobject]@{ Ok = ($fin -and $cod -eq 0); Codigo = $cod; Salida = $sal; Timeout = -not $fin }
}

# Corre varias líneas de shell como root. Se copian como script a /data/local/tmp (sin líos de comillas)
# y se ejecutan con "su -c". Si su no responde o lo niegan, Ok = $false y Salida trae lo que dijo su.
function Invoke-BoxRoot([string]$Adb, [string]$Dev, [string[]]$Lineas, [int]$TimeoutS = 60) {
    $tmp = Join-Path $env:TEMP "kit_root_$([guid]::NewGuid().ToString('N')).sh"
    [IO.File]::WriteAllText($tmp, (($Lineas -join "`n") + "`n"))
    $push = Invoke-AdbRaw $Adb "-s $Dev push `"$tmp`" /data/local/tmp/kit_root.sh"
    Remove-Item $tmp -ErrorAction SilentlyContinue
    if ($push -notmatch 'pushed') { return [pscustomobject]@{ Ok = $false; Codigo = -1; Salida = "No se pudo copiar el script al box: $push"; Timeout = $false } }
    $r = Invoke-BoxShell $Adb $Dev "su -c 'sh /data/local/tmp/kit_root.sh; echo __RC=`$?'; rm -f /data/local/tmp/kit_root.sh" $TimeoutS
    if ($r.Salida -match '__RC=(\d+)') {
        $r.Codigo = [int]$Matches[1]; $r.Ok = ($r.Codigo -eq 0)
        $r.Salida = ($r.Salida -replace '\s*__RC=\d+\s*', "`n").Trim()
    } else {
        $r.Ok = $false
        if (-not $r.Timeout) { $r.Salida = ("su no ejecutó el comando (¿permiso de Superuser negado?). " + $r.Salida).Trim() }
    }
    return $r
}

# Texto del error para mostrar: nunca vacío.
function Texto-Error($r) {
    if ($r.Timeout) { return "adb/su no respondió a tiempo (¿quedó un cartel abierto en la TV?)$(if ($r.Salida) { ': ' + $r.Salida })" }
    if ($r.Salida) { return $r.Salida }
    return "adb/su no devolvió ningún mensaje (código de salida $($r.Codigo))"
}

# Antes de cualquier paso con root: prueba "su -c id". Si no da uid=0, pide aceptar el cartel de Superuser
# en la TV y reintenta hasta 3 veces. Devuelve $true si hay root.
function Confirmar-Root([string]$Adb, [string]$Dev) {
    UI-Log 'TEXTO' ""
    UI-Log 'TEXTO' "  Probando el root del box (su -c id)... si en la TV aparece un cartel de Superuser, aceptalo." 'Cyan'
    for ($i = 0; $i -le 3; $i++) {
        $r = Invoke-BoxShell $Adb $Dev "su -c id" 30
        if ($r.Salida -match 'uid=0\(') { UI-Log 'OK' "Root disponible."; return $true }
        if (-not (UI-Superuser ($i + 1) 3 (Texto-Error $r))) { break }
    }
    UI-Log 'AVISO' "No hay permiso de root: se saltean SOLO los pasos que lo necesitan. El resto sigue normal."
    return $false
}

# ---------------------------------------------------------------- inicio de sesión de Google asistido
# REGLA: el programa NUNCA pide, recibe, guarda ni escribe contraseñas ni correos (nada de "adb input text" acá).
# Solo abre la pantalla de agregar cuenta en el box y scrcpy en la PC: el CLIENTE escribe con el teclado de la PC
# directamente en el box. Para verificar se CUENTAN las cuentas de Google dentro del box: el correo nunca sale del box.
function Contar-CuentasGoogle([string]$Adb, [string]$Dev) {
    $r = Invoke-BoxShell $Adb $Dev "dumpsys account | grep -c 'Account {name=.*type=com.google}'" 20
    if ($r.Salida -match '^\s*(\d+)\s*$') { return [int]$Matches[1] }
    return -1    # no se pudo verificar
}

# Abre la pantalla de agregar cuenta (cada box trae un "Ajustes" distinto: se prueba de la más directa a la más general).
function Abrir-AgregarCuenta([string]$Adb, [string]$Dev) {
    $opciones = @(
        @{ c = "am start -a android.settings.ADD_ACCOUNT_SETTINGS --esa account_types com.google"; d = "Agregar cuenta de Google" },
        @{ c = "am start -a android.settings.ADD_ACCOUNT_SETTINGS"; d = "Agregar cuenta (elegí Google)" },
        @{ c = "am start -a android.settings.SYNC_SETTINGS"; d = "Cuentas (elegí Agregar cuenta > Google)" },
        @{ c = "am start -a android.settings.SETTINGS"; d = "Ajustes (entrá a Cuentas > Agregar cuenta > Google)" })
    foreach ($o in $opciones) {
        $r = Invoke-BoxShell $Adb $Dev $o.c 20
        if ($r.Ok -and $r.Salida -notmatch 'Error|unable to resolve|Exception|not found') { return $o.d }
    }
    return $null
}

function Iniciar-SesionGoogleAsistido([string]$Adb, [string]$Dev, [string]$Scrcpy) {
    UI-Log 'TEXTO' ""
    UI-Log 'TEXTO' "  INICIO DE SESIÓN DE GOOGLE ASISTIDO" 'Cyan'
    $gms = Invoke-BoxShell $Adb $Dev "pm path com.google.android.gms" 20
    if ($gms.Salida -notmatch 'package:') {
        UI-Log 'AVISO' "Este box no tiene los servicios de Google (Google Play Services): no se puede iniciar sesión de Google."
        return $null
    }
    $antes = Contar-CuentasGoogle $Adb $Dev
    $cartel = @("Que el CLIENTE escriba su correo y contraseña", "con el teclado de la PC (en la ventana del box).", "",
                "Recomendado: una cuenta de Google SECUNDARIA", "(este box puede traer malware de fábrica).")
    $detalle = "El técnico no mira ni escribe la contraseña. Este programa NO la ve, NO la guarda y NO la escribe: lo que se tipea va directo de la ventana al box. Si Google pide un código, llega al celular del cliente."
    if (-not (UI-Cartel "SESIÓN DE GOOGLE ASISTIDA" $cartel $detalle "¿El cliente está listo para escribir su cuenta?")) { UI-Log 'INFO' "Cancelado. No se tocó nada."; return $null }

    $pant = Abrir-AgregarCuenta $Adb $Dev
    if ($pant) { UI-Log 'OK' "En el box se abrió: $pant" }
    else { UI-Log 'AVISO' "No pude abrir la pantalla de cuentas: en el box entrá a Ajustes > Cuentas > Agregar cuenta > Google." }

    $esperoConEnter = $true
    if ($Scrcpy) {
        $env:ADB = $Adb    # scrcpy usa el mismo adb
        # Sin grabación y sin copiar el portapapeles del box a la PC.
        $a = @("-s", $Dev, "--stay-awake", "--no-audio", "--no-clipboard-autosync", "--max-fps", "30", "--window-title", "`"Cuenta de Google - la escribe el CLIENTE`"")
        UI-Log 'TEXTO' "  Abriendo la pantalla del box en la PC. Cuando terminen, CERRÁ esa ventana para seguir." 'Cyan'
        $ini = Get-Date
        try {
            $p = Start-Process -FilePath $Scrcpy -ArgumentList $a -WorkingDirectory (Split-Path $Scrcpy) -WindowStyle Minimized -PassThru
            $p.WaitForExit()
            if (((Get-Date) - $ini).TotalSeconds -ge 8) { $esperoConEnter = $false }
            else { UI-Log 'AVISO' "La ventana de scrcpy se cerró enseguida (¿falló la conexión?). Pueden seguir con el control remoto o un teclado USB." }
        } catch { UI-Log 'AVISO' "No pude abrir scrcpy: $($_.Exception.Message)" }
    } else {
        UI-Log 'AVISO' "No encuentro scrcpy (se baja con descargas.bat): que el cliente escriba con el control remoto o un teclado USB en el box."
    }
    if ($esperoConEnter) { UI-Esperar "Cuando el cliente termine, apretá Enter" }

    # Verificación: solo cuántas cuentas de Google hay, nunca cuáles.
    $despues = Contar-CuentasGoogle $Adb $Dev
    if ($despues -lt 0) { UI-Log 'AVISO' "No pude verificar si quedó una cuenta (fijate en el box: Ajustes > Cuentas)." }
    elseif ($antes -ge 0 -and $despues -gt $antes) { UI-Log 'OK' "Se agregó una cuenta de Google en el box." }
    elseif ($despues -gt 0) { UI-Log 'OK' "El box tiene una cuenta de Google ($despues en total), pero no se detectó una nueva: ¿ya estaba?" }
    else {
        UI-Log 'AVISO' "No quedó ninguna cuenta de Google en el box."
        UI-Log 'INFO' "Si dio error al conectar: revisá que la fecha y la hora del box estén bien y que haya internet."
    }
    return [pscustomobject]@{ Antes = $antes; Despues = $despues; Agregada = ($antes -ge 0 -and $despues -gt $antes) }
}

# Desactiva la depuración (ADB). Al desactivarla, el box corta la conexión: no se espera respuesta.
function Desactivar-Depuracion([string]$Adb, [string]$Dev) {
    Invoke-AdbRaw $Adb "-s $Dev shell settings put global adb_enabled 0" -NoEsperar
    Start-Sleep 4
    & $Adb disconnect $Dev *> $null
}
$script:TextoSeguridadDepuracion = @(
    "Con la depuración por red activada, cualquier PC de la misma red Wi-Fi que haya sido autorizada",
    "(y en algunos boxes, CUALQUIER PC sin pedir permiso) puede ver la pantalla, instalar apps y controlar",
    "el box por completo. Al cliente no le sirve para nada: es una puerta abierta. Recomendado: desactivarla.",
    "Ojo: después, para usar restaurar.bat o las herramientas, hay que volver a activarla en el box",
    "(Ajustes > Opciones de desarrollador > Depuración USB).")
# Ofrece desactivar la depuración (ADB) al terminar. Por defecto: Sí.
function Ofrecer-DesactivarDepuracion([string]$Adb, [string]$Dev) {
    UI-Log 'TEXTO' ""
    UI-Log 'TEXTO' "  SEGURIDAD: desactivar la depuración (ADB) del box" 'Cyan'
    foreach ($l in $script:TextoSeguridadDepuracion) { UI-Log 'TEXTO' "  $l" }
    if (-not (Confirmar "¿Desactivar la depuración ahora?" $true)) { UI-Log 'TEXTO' "  Queda activada. Acordate de avisarle al cliente." 'Yellow'; return $false }
    Desactivar-Depuracion $Adb $Dev
    UI-Log 'OK' "Depuración desactivada. La conexión con el box se cerró."
    UI-Log 'INFO' "Nota: algunos firmwares la vuelven a activar solos al reiniciar; si pasa, se puede desactivar a mano."
    return $true
}

# Deja constancia en el informe del cliente de que se desactivó la depuración (y lo regenera).
function Registrar-DepuracionDesactivada([string]$Informe) {
    if (-not $Informe -or -not (Test-Path $Informe)) { return }
    Add-Content -Encoding UTF8 (Join-Path $Informe "limpieza.txt") "Se desactivó la depuración (ADB) para que nadie pueda controlar el equipo por la red."
    & (Join-Path $Raiz "lib\diagnostico.ps1") -RegenerarHtml $Informe | Out-Null
}

# ---------------------------------------------------------------- conexión (la usan la consola y la app)
# Prueba conectar por red. Devuelve 'ok', 'sin-equipo' (nadie en esa IP), 'sin-adb' (responde pero sin depuración por red),
# 'no-autorizado' (no se aceptó "Permitir depuración" en la TV) u 'offline'. Espera hasta $EsperaS a que acepten el cartel.
function Probar-Conexion([string]$Adb, [string]$Ip, [int]$Puerto = 5555, [int]$EsperaS = 120) {
    $dev = "${Ip}:$Puerto"
    & $Adb start-server *> $null
    $abierto = $false
    try { $c = New-Object System.Net.Sockets.TcpClient; $r = $c.BeginConnect($Ip, $Puerto, $null, $null); $abierto = $r.AsyncWaitHandle.WaitOne(3000) -and $c.Connected; $c.Close() } catch {}
    if (-not $abierto) {
        $responde = Test-Connection -ComputerName $Ip -Count 2 -Quiet -ErrorAction SilentlyContinue
        if ($responde) { return 'sin-adb' } else { return 'sin-equipo' }
    }
    & $Adb connect $dev *> $null
    $avisado = $false; $fin = (Get-Date).AddSeconds($EsperaS); $e = ""
    while ((Get-Date) -lt $fin) {
        $l = (& $Adb devices 2>$null) | Where-Object { $_ -match "^$([regex]::Escape($dev))\s+(\S+)" }
        $e = if ($l) { ($l -split '\s+')[1] } else { "" }
        if ($e -eq "device") { return 'ok' }
        if ($e -eq "unauthorized" -and -not $avisado) {
            UI-Log 'AVISO' "MIRÁ LA TV: tiene que aparecer el cartel '¿Permitir depuración USB?'."
            UI-Log 'INFO' "Marcá 'Permitir siempre desde esta computadora' y elegí 'Aceptar' con el control. Te espero hasta $([math]::Round($EsperaS / 60)) minutos..."
            UI-Evento 'autorizar' $null
            $avisado = $true
        }
        if ($e -eq "offline" -or -not $e) { & $Adb disconnect $dev *> $null; & $Adb connect $dev *> $null }
        if ($global:TroyaUI -and $global:TroyaUI.Cerrando) { break }
        Start-Sleep 3
    }
    if ($e -eq 'unauthorized') { return 'no-autorizado' }
    return 'offline'
}

# Qué pasó y qué hacer, según el resultado de Probar-Conexion. Devuelve {Titulo; Lineas}.
function Textos-ErrorConexion([string]$Resultado, [string]$Ip) {
    switch ($Resultado) {
        'sin-equipo' { [pscustomobject]@{ Titulo = "No encuentro ningún equipo en $Ip."; Lineas = @(
            "Fijate que la PC y el box estén conectados al MISMO router/Wi-Fi.",
            "Revisá la IP en el box (Ajustes > Red). Puede cambiar si el box se reinició.",
            "Si el box está apagado o en reposo, encendelo y volvé a intentar.") } }
        'sin-adb' { [pscustomobject]@{ Titulo = "El box responde (ping), pero el puerto 5555 de la depuración por red está CERRADO. Probá en este orden:"; Lineas = $script:SolucionesPuertoCerrado } }
        default { [pscustomobject]@{ Titulo = "No se pudo autorizar la conexión."; Lineas = @(
            "Si el cartel nunca apareció: en Opciones de desarrollador desactivá y volvé a activar 'Depuración USB', y tocá 'Revocar autorizaciones de depuración USB'.",
            "Si sigue igual, reiniciá el box.",
            "Si apretaste 'Cancelar' por error, volvé a intentar: el cartel vuelve a salir.") } }
    }
}

# Box que responde al ping pero con el puerto 5555 cerrado (caso real: MX10 que dice "Android 14.1" con parche de 2018,
# y en Opciones de desarrollador solo trae "Depuración por USB", sin depuración por red). Las 3 soluciones, en orden:
$script:SolucionesPuertoCerrado = @(
    "REINICIAR EL BOX: con 'Depuración USB' activada (Ajustes > Opciones de desarrollador), desenchufalo 10 segundos, volvé a enchufarlo y probá de nuevo. Algunos firmwares abren el puerto 5555 recién al arrancar.",
    "ABRIR EL PUERTO CON UNA APP DE TERMINAL Y ROOT: instalá en el box una app de terminal (ej. Termux o 'Terminal Emulator', con el pendrive o Downloader), escribí  su  (aceptá el cartel de Superuser) y después:  setprop service.adb.tcp.port 5555; stop adbd; start adbd   Después volvé a conectar.",
    "CABLE USB A-A AL PUERTO OTG: conectá la PC al puerto USB OTG del box (el marcado 'OTG' o el que está más cerca de la ficha de energía) con un cable USB macho-macho y ejecutá  adb tcpip 5555  (si la PC ve el box por USB, el kit te ofrece hacerlo solo). Después desconectá el cable y conectá por red.")

# Boxes conectados por USB (cable A-A al puerto OTG): seriales sin ":" en "adb devices". Devuelve {Serial, Estado, Modelo}.
function Buscar-BoxesUsb([string]$Adb) {
    & $Adb start-server *> $null
    @((& $Adb devices 2>$null) | Where-Object { $_ -match '^(\S+)\s+(device|unauthorized|offline)\s*$' -and $Matches[1] -notmatch ':' -and $Matches[1] -notmatch '^emulator-' } | ForEach-Object {
        $c = $_ -split '\s+'
        $mod = if ($c[1] -eq 'device') { (& $Adb -s $c[0] shell getprop ro.product.model 2>$null | Out-String).Trim() } else { "" }
        [pscustomobject]@{ Serial = $c[0]; Estado = $c[1]; Modelo = $mod }
    })
}

# IP del box (Wi-Fi o cable) leída por USB. "" si no tiene.
function Leer-IpBox([string]$Adb, [string]$Serial) {
    $t = (& $Adb -s $Serial shell "ip -f inet addr show wlan0; ip -f inet addr show eth0" 2>$null | Out-String)
    foreach ($m in [regex]::Matches($t, 'inet (\d{1,3}(\.\d{1,3}){3})/')) { if ($m.Groups[1].Value -notmatch '^127\.') { return $m.Groups[1].Value } }
    $t = (& $Adb -s $Serial shell "ip route" 2>$null | Out-String)
    if ($t -match 'src (\d{1,3}(\.\d{1,3}){3})') { return $Matches[1] }
    return ""
}

# Hace "adb tcpip <puerto>" en un box conectado por USB (abre la depuración por red). Devuelve la IP del box o "".
function Activar-RedPorUsb([string]$Adb, [string]$Serial, [int]$Puerto = 5555) {
    $ip = Leer-IpBox $Adb $Serial
    $r = Invoke-AdbRaw $Adb "-s $Serial tcpip $Puerto"
    UI-Log 'INFO' "adb tcpip ${Puerto}: $(if ($r) { $r } else { 'sin mensaje' })"
    if ($r -match 'error|not found|failed') { return "" }
    Start-Sleep 4    # adbd se reinicia en modo red
    return $ip
}

# Si hay un box por USB, ofrece hacer "adb tcpip 5555" automáticamente.
# Devuelve la IP del box, '?' si se hizo pero no se pudo leer la IP, o "" si no se hizo.
function Ofrecer-TcpipPorUsb([string]$Adb, [int]$Puerto = 5555) {
    $usb = @(Buscar-BoxesUsb $Adb)
    if (-not $usb.Count) { return "" }
    $b = $usb[0]
    if ($b.Estado -eq 'unauthorized') { UI-Log 'AVISO' "Hay un box por USB ($($b.Serial)) pero falta aceptar 'Permitir depuración USB' en la TV. Aceptalo y volvé a intentar."; return "" }
    if ($b.Estado -ne 'device') { UI-Log 'AVISO' "Hay un box por USB ($($b.Serial)) pero no responde (offline). Desconectá y volvé a conectar el cable."; return "" }
    UI-Log 'OK' "Encontré un box conectado por USB: $(if ($b.Modelo) { $b.Modelo } else { $b.Serial })."
    if (-not (Confirmar "¿Abrir la depuración por red en ese box ahora (adb tcpip $Puerto)?" $true)) { return "" }
    $ip = Activar-RedPorUsb $Adb $b.Serial $Puerto
    if ($ip) { UI-Log 'OK' "Listo: puerto $Puerto abierto. IP del box: $ip. Ya podés desconectar el cable USB." }
    else { UI-Log 'AVISO' "Hice 'adb tcpip $Puerto', pero no pude leer la IP del box: fijate en Ajustes > Red."; return '?' }
    return $ip
}

# Pasos para activar la depuración y encontrar la IP (los mismos de GUIA_TECNICOS.html). Lista de {Titulo, Lineas}.
function Textos-AyudaConexion {
    $redes = @(Get-SubredesLocales)
    $ip = @("Ajustes > Red > tocá el Wi-Fi conectado > 'Dirección IP'. O Acerca de > Estado.", "Es algo como 192.168.1.50.")
    if ($redes.Count) { $ip += "Tiene que empezar igual que esta PC: $(($redes | ForEach-Object { $_ + 'xxx' }) -join ' o ')" }
    $ip += "Si ves 'IP estática' con un número cargado, ese no sirve: dejá la red en automático (DHCP)."
    @(
        [pscustomobject]@{ Titulo = "PASO 1. Activar la depuración en el box (con el control)"; Lineas = @(
            "Abrí Ajustes (el engranaje). Si ves un menú simple, buscá 'Más ajustes' o 'Avanzado'.",
            "Entrá a 'Acerca de' o 'Información' (en Android TV: Ajustes > Preferencias del dispositivo > Información).",
            "Bajá hasta 'Número de compilación' o 'Compilación' y apretá OK 7 veces, hasta que diga 'Ya sos desarrollador'.",
            "Volvé atrás, entrá a 'Opciones de desarrollador' y activá 'Depuración USB'. Si aparece, activá también 'Depuración por red' o 'ADB por red'.") }
        [pscustomobject]@{ Titulo = "PASO 2. Encontrar la IP del box"; Lineas = $ip }
        [pscustomobject]@{ Titulo = "PASO 3. Revisá"; Lineas = @(
            "La PC y el box en el MISMO Wi-Fi o router (no en la red de 'invitados').",
            "El box encendido, no en reposo.",
            "Cuando vuelva a intentar, MIRÁ LA TV y aceptá 'Permitir depuración' con el control.") }
    )
}

# ---------------------------------------------------------------- medir el box (antes / después) y estado
# Temperatura (la zona más alta), CPU en reposo (2 s de /proc/stat), núcleos activos y RAM libre (MemAvailable).
function Medir-Box([string]$Adb, [string]$Dev, [int]$MuestraS = 2) {
    $sh = { param($c) (& $Adb -s $Dev shell $c 2>$null | Out-String).Trim() }
    $temp = $null
    foreach ($t in ((& $sh "cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null") -split "\s+")) {
        if ($t -match '^-?\d+$') { $v = [double]$t; if ([math]::Abs($v) -gt 1000) { $v = $v / 1000 }; if ($v -gt 0 -and $v -lt 150 -and ($null -eq $temp -or $v -gt $temp)) { $temp = $v } }
    }
    $leer = { $l = (& $sh "head -1 /proc/stat") -split '\s+' | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [double]$_ }; if ($l.Count -ge 4) { , $l } else { $null } }
    $a = & $leer; Start-Sleep -Seconds $MuestraS; $b = & $leer
    $cpu = $null
    if ($a -and $b) {
        $tot = ($b | Measure-Object -Sum).Sum - ($a | Measure-Object -Sum).Sum
        $idle = ($b[3] + $(if ($b.Count -gt 4) { $b[4] } else { 0 })) - ($a[3] + $(if ($a.Count -gt 4) { $a[4] } else { 0 }))
        if ($tot -gt 0) { $cpu = [math]::Round(100 * ($tot - $idle) / $tot) }
    }
    $nuc = 0
    foreach ($r in ((& $sh "cat /sys/devices/system/cpu/online") -split ',')) { if ($r -match '^(\d+)-(\d+)$') { $nuc += [int]$Matches[2] - [int]$Matches[1] + 1 } elseif ($r -match '^\d+$') { $nuc++ } }
    $libre = $null; if ((& $sh "grep MemAvailable /proc/meminfo") -match '(\d+)') { $libre = [math]::Round([double]$Matches[1] / 1024) }
    [pscustomobject]@{ TempC = $(if ($null -ne $temp) { [math]::Round($temp) } else { $null }); CpuPct = $cpu; Nucleos = $nuc; RamLibreMb = $libre }
}

# Estado completo del box (lo que muestra Herramientas > Estado del box). Solo lectura.
function Leer-EstadoBox([string]$Adb, [string]$Dev) {
    $sh = { param($c) (& $Adb -s $Dev shell $c 2>$null | Out-String).Trim() }
    $mem = & $sh "cat /proc/meminfo"
    $kb = { param($n) if ($mem -match "$n\:\s+(\d+)") { [int64]$Matches[1] } else { 0 } }
    $alm = @(); $vistos = @()
    foreach ($linea in ((& $sh "df /data /storage/* 2>/dev/null") -split "`n" | Select-Object -Skip 1)) {
        $c = $linea.Trim() -split '\s+'
        if ($c.Count -lt 6 -or $c[1] -notmatch '^\d+$') { continue }
        $mp = $c[-1]
        if ($mp -in '/storage', '/storage/emulated', '/storage/self' -or $vistos -contains $mp) { continue }
        $vistos += $mp
        $alm += [pscustomobject]@{ Nombre = $(if ($mp -eq '/data') { "Memoria interna" } else { "Tarjeta / USB ($($mp -replace '^/storage/',''))" }); TotalGb = [double]$c[1] / 1MB; LibreGb = [double]$c[3] / 1MB; Uso = $c[4] }
    }
    $temps = @()
    foreach ($l in ((& $sh "for z in /sys/class/thermal/thermal_zone*; do echo `$(cat `$z/type 2>/dev/null) `$(cat `$z/temp 2>/dev/null); done") -split "`n")) {
        $p = $l.Trim() -split '\s+'
        if ($p.Count -ge 2 -and $p[-1] -match '^-?\d+$') { $t = [double]$p[-1]; if ([math]::Abs($t) -gt 1000) { $t = $t / 1000 }; $temps += [pscustomobject]@{ Zona = $p[0]; C = $t } }
    }
    $red = $null
    $wifi = & $sh "dumpsys wifi | grep -m1 mWifiInfo"
    if ($wifi -match 'RSSI: (-?\d+)') {
        $rssi = [int]$Matches[1]
        $red = [pscustomobject]@{ Tipo = "wifi"; Rssi = $rssi; Mbps = $(if ($wifi -match 'Link speed: (\d+)') { $Matches[1] } else { "?" }); Banda = $(if ($wifi -match 'Frequency: (\d+)') { if ([int]$Matches[1] -ge 5000) { "5 GHz" } else { "2,4 GHz" } } else { "?" })
            Calidad = $(if ($rssi -ge -55) { "excelente" } elseif ($rssi -ge -67) { "buena" } elseif ($rssi -ge -75) { "regular (puede cortar en HD)" } else { "MALA: acercar el router o usar cable" }) }
    } elseif ((& $sh "cat /sys/class/net/eth0/operstate 2>/dev/null") -eq 'up') {
        $red = [pscustomobject]@{ Tipo = "cable"; Mbps = (& $sh 'cat /sys/class/net/eth0/speed 2>/dev/null') }
    }
    $m = Medir-Box $Adb $Dev 2
    [pscustomobject]@{
        Modelo = (& $sh "getprop ro.product.model"); Android = (& $sh "getprop ro.build.version.release"); Sdk = (& $sh "getprop ro.build.version.sdk")
        RamLibreMb = [math]::Round((& $kb 'MemAvailable') / 1024); RamTotalMb = [math]::Round((& $kb 'MemTotal') / 1024)
        Almacenamiento = $alm; Temperaturas = $temps; Red = $red; CpuPct = $m.CpuPct; Nucleos = $m.Nucleos
    }
}
