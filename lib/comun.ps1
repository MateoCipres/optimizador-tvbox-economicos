# Funciones compartidas por optimizar.ps1 y herramientas.ps1 (se cargan con: . lib\comun.ps1)
# Requiere que antes esté definida $Raiz (carpeta del proyecto).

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
    if (-not $subredes.Count) { Write-Host "  No encuentro una red local en esta PC (¿está conectada al router?)." -ForegroundColor Yellow; return @() }
    Write-Host "  Buscando TV Box en la red $(($subredes | ForEach-Object { $_ + '0/24' }) -join ', ') (puerto $Puerto)..."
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

# Pregunta S/N con respuesta por defecto (Enter = por defecto). Sin teclado (entrada cortada) = NO.
function Confirmar([string]$Texto, [bool]$PorDefecto = $false) {
    $suf = if ($PorDefecto) { "(S/n, Enter = Sí)" } else { "(s/N, Enter = No)" }
    for ($i = 0; $i -lt 5; $i++) {
        $r = Read-Host "  $Texto $suf"
        if ($null -eq $r) { return $false }
        $r = $r.Trim().ToLower()
        if ($r -eq '') { return $PorDefecto }
        if ($r -in 's','si','sí','y') { return $true }
        if ($r -in 'n','no') { return $false }
        Write-Host "  Respondé S o N." -ForegroundColor Yellow
    }
    return $false
}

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
    Write-Host ""
    Write-Host "  Probando el root del box (su -c id)... si en la TV aparece un cartel de Superuser, aceptalo." -ForegroundColor Cyan
    for ($i = 0; $i -le 3; $i++) {
        $r = Invoke-BoxShell $Adb $Dev "su -c id" 30
        if ($r.Salida -match 'uid=0\(') { Write-Host "  [OK] Root disponible." -ForegroundColor Green; return $true }
        Write-Host ""
        Write-Host ("  " + ("#" * 66)) -ForegroundColor Yellow
        Write-Host "  ##"  -ForegroundColor Yellow
        Write-Host "  ##   MIRÁ LA TV: aceptá el cartel de Superuser" -ForegroundColor Yellow
        Write-Host "  ##   Marcá 'Recordar' / 'Siempre' y elegí 'Permitir'." -ForegroundColor Yellow
        Write-Host "  ##   (Si no aparece nada: abrí la app Superuser en el box y" -ForegroundColor Yellow
        Write-Host "  ##    permití 'shell' / 'com.android.shell'.)" -ForegroundColor Yellow
        Write-Host "  ##" -ForegroundColor Yellow
        Write-Host ("  " + ("#" * 66)) -ForegroundColor Yellow
        Write-Host "  Respuesta de su: $(Texto-Error $r)" -ForegroundColor DarkYellow
        if ($i -lt 3) {
            $x = Read-Host "  Cuando lo hayas aceptado, apretá Enter para probar de nuevo (intento $($i + 1) de 3)"
            if ($null -eq $x) { break }
        }
    }
    Write-Host "  [!]  No hay permiso de root: se saltean SOLO los pasos que lo necesitan. El resto sigue normal." -ForegroundColor Yellow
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
    Write-Host ""
    Write-Host "  INICIO DE SESIÓN DE GOOGLE ASISTIDO" -ForegroundColor Cyan
    $gms = Invoke-BoxShell $Adb $Dev "pm path com.google.android.gms" 20
    if ($gms.Salida -notmatch 'package:') {
        Write-Host "  [!]  Este box no tiene los servicios de Google (Google Play Services): no se puede iniciar sesión de Google." -ForegroundColor Yellow
        return $null
    }
    $antes = Contar-CuentasGoogle $Adb $Dev
    Write-Host ""
    Write-Host ("  " + ("#" * 70)) -ForegroundColor Yellow
    Write-Host "  ##" -ForegroundColor Yellow
    Write-Host "  ##   Que el CLIENTE escriba su correo y contraseña" -ForegroundColor Yellow
    Write-Host "  ##   con el teclado de la PC (en la ventana del box)." -ForegroundColor Yellow
    Write-Host "  ##" -ForegroundColor Yellow
    Write-Host "  ##   Recomendado: una cuenta de Google SECUNDARIA" -ForegroundColor Yellow
    Write-Host "  ##   (este box puede traer malware de fábrica)." -ForegroundColor Yellow
    Write-Host "  ##" -ForegroundColor Yellow
    Write-Host ("  " + ("#" * 70)) -ForegroundColor Yellow
    Write-Host "  El técnico no mira ni escribe la contraseña. Este programa NO la ve, NO la guarda y NO la escribe:"
    Write-Host "  lo que se tipea va directo de la ventana al box. Si Google pide un código, llega al celular del cliente."
    if (-not (Confirmar "¿El cliente está listo para escribir su cuenta?" $true)) { Write-Host "  Cancelado. No se tocó nada."; return $null }

    $pant = Abrir-AgregarCuenta $Adb $Dev
    if ($pant) { Write-Host "  [OK] En el box se abrió: $pant" -ForegroundColor Green }
    else { Write-Host "  [!]  No pude abrir la pantalla de cuentas: en el box entrá a Ajustes > Cuentas > Agregar cuenta > Google." -ForegroundColor Yellow }

    $esperoConEnter = $true
    if ($Scrcpy) {
        $env:ADB = $Adb    # scrcpy usa el mismo adb
        # Sin grabación y sin copiar el portapapeles del box a la PC.
        $a = @("-s", $Dev, "--stay-awake", "--no-audio", "--no-clipboard-autosync", "--max-fps", "30", "--window-title", "`"Cuenta de Google - la escribe el CLIENTE`"")
        Write-Host "  Abriendo la pantalla del box en la PC. Cuando terminen, CERRÁ esa ventana para seguir." -ForegroundColor Cyan
        $ini = Get-Date
        try {
            $p = Start-Process -FilePath $Scrcpy -ArgumentList $a -WorkingDirectory (Split-Path $Scrcpy) -WindowStyle Minimized -PassThru
            $p.WaitForExit()
            if (((Get-Date) - $ini).TotalSeconds -ge 8) { $esperoConEnter = $false }
            else { Write-Host "  [!]  La ventana de scrcpy se cerró enseguida (¿falló la conexión?). Pueden seguir con el control remoto o un teclado USB." -ForegroundColor Yellow }
        } catch { Write-Host "  [!]  No pude abrir scrcpy: $($_.Exception.Message)" -ForegroundColor Yellow }
    } else {
        Write-Host "  [!]  No encuentro scrcpy (se baja con descargas.bat): que el cliente escriba con el control remoto o un teclado USB en el box." -ForegroundColor Yellow
    }
    if ($esperoConEnter) { [void](Read-Host "  Cuando el cliente termine, apretá Enter") }

    # Verificación: solo cuántas cuentas de Google hay, nunca cuáles.
    $despues = Contar-CuentasGoogle $Adb $Dev
    if ($despues -lt 0) { Write-Host "  [!]  No pude verificar si quedó una cuenta (fijate en el box: Ajustes > Cuentas)." -ForegroundColor Yellow }
    elseif ($antes -ge 0 -and $despues -gt $antes) { Write-Host "  [OK] Se agregó una cuenta de Google en el box." -ForegroundColor Green }
    elseif ($despues -gt 0) { Write-Host "  [OK] El box tiene una cuenta de Google ($despues en total), pero no se detectó una nueva: ¿ya estaba?" -ForegroundColor Green }
    else {
        Write-Host "  [!]  No quedó ninguna cuenta de Google en el box." -ForegroundColor Yellow
        Write-Host "       Si dio error al conectar: revisá que la fecha y la hora del box estén bien y que haya internet."
    }
    return [pscustomobject]@{ Antes = $antes; Despues = $despues; Agregada = ($antes -ge 0 -and $despues -gt $antes) }
}

# Ofrece desactivar la depuración (ADB) al terminar. Por defecto: Sí.
function Ofrecer-DesactivarDepuracion([string]$Adb, [string]$Dev) {
    Write-Host ""
    Write-Host "  SEGURIDAD: desactivar la depuración (ADB) del box" -ForegroundColor Cyan
    Write-Host "  Con la depuración por red activada, cualquier PC de la misma red Wi-Fi que haya sido autorizada"
    Write-Host "  (y en algunos boxes, CUALQUIER PC sin pedir permiso) puede ver la pantalla, instalar apps y controlar"
    Write-Host "  el box por completo. Al cliente no le sirve para nada: es una puerta abierta. Recomendado: desactivarla."
    Write-Host "  Ojo: después, para usar restaurar.bat o las herramientas, hay que volver a activarla en el box"
    Write-Host "  (Ajustes > Opciones de desarrollador > Depuración USB)."
    if (-not (Confirmar "¿Desactivar la depuración ahora?" $true)) { Write-Host "  Queda activada. Acordate de avisarle al cliente." -ForegroundColor Yellow; return $false }
    # Al desactivarla, el box corta la conexión: no se espera respuesta.
    Invoke-AdbRaw $Adb "-s $Dev shell settings put global adb_enabled 0" -NoEsperar
    Start-Sleep 4
    & $Adb disconnect $Dev *> $null
    Write-Host "  [OK] Depuración desactivada. La conexión con el box se cerró." -ForegroundColor Green
    Write-Host "       Nota: algunos firmwares la vuelven a activar solos al reiniciar; si pasa, se puede desactivar a mano."
    return $true
}
