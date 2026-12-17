# Menú de HERRAMIENTAS para técnicos (Windows PowerShell 5.1, portable, sin instalar nada en la PC).
# Usa solo herramientas oficiales y de código abierto: adb (Google) y scrcpy (Genymobile, Apache 2.0).
# Uso: INICIAR.bat -> opción 2, o: powershell -ExecutionPolicy Bypass -File herramientas.ps1 [IP]

$ErrorActionPreference = "Continue"
$Raiz = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $Raiz "lib\comun.ps1")
$Adb = Buscar-Adb
$Scrcpy = Buscar-Scrcpy
$Puerto = 5555
$script:Ip = ""; $script:Modelo = ""
if ($args.Count -and $args[0] -match '^\d{1,3}(\.\d{1,3}){3}$') { $script:Ip = $args[0] }

$DirCapturas = Join-Path $Raiz "capturas"
$DirGrabaciones = Join-Path $Raiz "grabaciones"
$DirApks = Join-Path $Raiz "apks_para_instalar"

function Dev { "$($script:Ip):$Puerto" }
function Sh([string]$c) { (& $Adb -s (Dev) shell $c 2>$null | Out-String).Trim() }
function Pausa { [void](Read-Host "`n  Enter para volver al menú") }

if (-not $Adb) { Write-Host "Falta herramientas\platform-tools\adb.exe. Con internet, ejecutá descargas.bat." -ForegroundColor Red; Pausa; exit 1 }
# scrcpy usa el MISMO adb (evita que dos versiones distintas de adb se peleen y corten la conexión)
$env:ADB = $Adb

# ------------------------------------------------------------------ conexión
function Conectar-Box {
    if ($script:Ip) {
        & $Adb connect (Dev) *> $null
        $e = ((& $Adb devices) | Where-Object { $_ -match "^$([regex]::Escape((Dev)))\s+(\S+)" } | ForEach-Object { ($_ -split '\s+')[1] }) | Select-Object -First 1
        if ($e -eq 'device') { $script:Modelo = Sh "getprop ro.product.model"; return $true }
        if ($e -eq 'unauthorized') { Write-Host "  Aceptá 'Permitir depuración' en la TV y volvé a intentar." -ForegroundColor Yellow }
        else { Write-Host "  No puedo conectar con $($script:Ip). ¿Misma red? ¿Depuración activada?" -ForegroundColor Yellow }
    }
    return $false
}
function Elegir-O-Escribir {
    Write-Host ""
    Write-Host "  [1] Buscar TV Box en la red automáticamente"
    Write-Host "  [2] Escribir la IP a mano"
    $r = Read-Host "  Elegí"
    if ($r -eq '1') { $ip = Elegir-Box $Adb $Puerto; if ($ip) { $script:Ip = $ip } }
    if ($r -eq '2' -or (-not $script:Ip -and $r -eq '1')) {
        $ip = Read-Host "  IP del box (ej. 192.168.1.50)"
        if ($ip -match '^\d{1,3}(\.\d{1,3}){3}$') { $script:Ip = $ip }
    }
    if ($script:Ip) { if (Conectar-Box) { Write-Host "  [OK] Conectado a $($script:Ip) ($($script:Modelo))" -ForegroundColor Green } }
}
function Necesita-Box {
    if ($script:Ip -and (Conectar-Box)) { return $true }
    Elegir-O-Escribir
    return [bool]($script:Ip -and $script:Modelo)
}

# ------------------------------------------------------------------ 1. scrcpy
function Abrir-Scrcpy([switch]$Grabar, [switch]$PantallaApagada) {
    if (-not $Scrcpy) { Write-Host "  Falta scrcpy (herramientas\scrcpy...). Con internet, ejecutá descargas.bat." -ForegroundColor Red; return }
    if (-not (Necesita-Box)) { return }
    $sdk = [int](Sh "getprop ro.build.version.sdk")
    $a = @("-s", (Dev), "--stay-awake", "--window-title", "`"TV Box $($script:Ip) - $($script:Modelo)`"", "--max-fps", "60")
    if ($sdk -lt 30) { $a += "--no-audio" }      # el audio solo se puede capturar desde Android 11
    if ($PantallaApagada) { $a += "--turn-screen-off" }
    if ($Grabar) {
        New-Item -ItemType Directory -Force $DirGrabaciones | Out-Null
        $f = Join-Path $DirGrabaciones ("{0}_{1}.mp4" -f ($script:Modelo -replace '[^\w\-]','_'), (Get-Date -Format "yyyyMMdd_HHmmss"))
        $a += "--record=`"$f`""
        Write-Host "  Grabando en: $f  (se guarda al cerrar la ventana)" -ForegroundColor Cyan
    }
    Write-Host "  Abriendo la pantalla del box... (cerrá la ventana para terminar)"
    Write-Host "  Atajos: ver GUIA_TECNICOS.html > 'Ver y manejar el box'. Clic derecho = Atrás. Alt+O apaga la pantalla de la TV."
    Start-Process -FilePath $Scrcpy -ArgumentList $a -WorkingDirectory (Split-Path $Scrcpy) -WindowStyle Minimized
}

# ------------------------------------------------------------------ 3. control remoto virtual
function Control-Remoto {
    if (-not (Necesita-Box)) { return }
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $dev = Dev
    $tecla = { param($k) Invoke-AdbRaw $Adb "-s $dev shell input keyevent $k" -NoEsperar }
    $f = New-Object System.Windows.Forms.Form
    $f.Text = "Control - $($script:Modelo)"; $f.Size = New-Object System.Drawing.Size(300, 470); $f.StartPosition = 'CenterScreen'
    $f.FormBorderStyle = 'FixedSingle'; $f.MaximizeBox = $false; $f.TopMost = $true; $f.KeyPreview = $true; $f.BackColor = [System.Drawing.Color]::FromArgb(30, 34, 52)
    $bot = {
        param($txt, $x, $y, $w, $h, $k)
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $txt; $b.Location = New-Object System.Drawing.Point($x, $y); $b.Size = New-Object System.Drawing.Size($w, $h)
        $b.FlatStyle = 'Flat'; $b.ForeColor = 'White'; $b.BackColor = [System.Drawing.Color]::FromArgb(60, 70, 110); $b.Font = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
        $b.TabStop = $false; $b.Tag = $k
        $b.Add_Click({ param($s) & $tecla $s.Tag })
        $f.Controls.Add($b); $b
    }
    [void](& $bot "Encender/Apagar" 20 15 250 32 "KEYCODE_POWER")
    [void](& $bot "▲" 110 60 70 50 "KEYCODE_DPAD_UP")
    [void](& $bot "◄" 35 115 70 50 "KEYCODE_DPAD_LEFT")
    [void](& $bot "OK" 110 115 70 50 "KEYCODE_DPAD_CENTER")
    [void](& $bot "►" 185 115 70 50 "KEYCODE_DPAD_RIGHT")
    [void](& $bot "▼" 110 170 70 50 "KEYCODE_DPAD_DOWN")
    [void](& $bot "Atrás" 20 235 80 40 "KEYCODE_BACK")
    [void](& $bot "Home" 105 235 80 40 "KEYCODE_HOME")
    [void](& $bot "Menú" 190 235 80 40 "KEYCODE_MENU")
    [void](& $bot "Vol -" 20 285 80 40 "KEYCODE_VOLUME_DOWN")
    [void](& $bot "Mute" 105 285 80 40 "KEYCODE_VOLUME_MUTE")
    [void](& $bot "Vol +" 190 285 80 40 "KEYCODE_VOLUME_UP")
    $cap = & $bot "Captura" 20 335 120 40 ""
    $cap.Add_Click({ Sacar-Captura -Silencioso })
    $rb = & $bot "Reiniciar" 150 335 120 40 ""
    $rb.BackColor = [System.Drawing.Color]::FromArgb(140, 40, 40)
    $rb.Add_Click({
        if ([System.Windows.Forms.MessageBox]::Show("¿Reiniciar el TV Box?", "Confirmar", 'YesNo', 'Question') -eq 'Yes') { Invoke-AdbRaw $Adb "-s $dev reboot" -NoEsperar }
    })
    $l = New-Object System.Windows.Forms.Label
    $l.Text = "Teclado: flechas, Enter = OK, Esc/Retroceso = Atrás, H = Home, M = Menú, +/- = volumen"
    $l.ForeColor = [System.Drawing.Color]::Gainsboro; $l.Location = New-Object System.Drawing.Point(20, 385); $l.Size = New-Object System.Drawing.Size(250, 40)
    $f.Controls.Add($l)
    $f.Add_KeyDown({
        param($s, $e)
        $m = @{ Up = "KEYCODE_DPAD_UP"; Down = "KEYCODE_DPAD_DOWN"; Left = "KEYCODE_DPAD_LEFT"; Right = "KEYCODE_DPAD_RIGHT"; Return = "KEYCODE_DPAD_CENTER"
                Escape = "KEYCODE_BACK"; Back = "KEYCODE_BACK"; H = "KEYCODE_HOME"; M = "KEYCODE_MENU"; Add = "KEYCODE_VOLUME_UP"; Oemplus = "KEYCODE_VOLUME_UP"
                Subtract = "KEYCODE_VOLUME_DOWN"; OemMinus = "KEYCODE_VOLUME_DOWN" }
        $k = $m[[string]$e.KeyCode]
        if ($k) { & $tecla $k; $e.Handled = $true; $e.SuppressKeyPress = $true }
    })
    Write-Host "  Control remoto abierto (cerrá la ventana para volver al menú)."
    [void]$f.ShowDialog()
}

# ------------------------------------------------------------------ 4. escribir texto
function Escapar-ParaInputText([string]$t) {
    # 'input text' no admite espacios sueltos: se mandan como %s. El resto va dentro de "$(cat archivo)" en el box,
    # así que el shell del box no interpreta ningún carácter especial (comillas, &, |, ;, $, etc.).
    $t -replace ' ', '%s'
}
function Escribir-Texto {
    if (-not (Necesita-Box)) { return }
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $f = New-Object System.Windows.Forms.Form
    $f.Text = "Escribir en el TV Box"; $f.Size = New-Object System.Drawing.Size(520, 260); $f.StartPosition = 'CenterScreen'; $f.TopMost = $true
    $av = New-Object System.Windows.Forms.Label
    $av.Text = "⚠ Lo que escribas se ve en la TV y en esta PC. NO lo uses para contraseñas de clientes si hay otra persona mirando: que el cliente escriba su propia contraseña. Solo letras sin tilde, números y símbolos comunes (para tildes/ñ usá 'Ver y manejar el box' y pegá con Ctrl+V)."
    $av.ForeColor = [System.Drawing.Color]::DarkRed; $av.Location = New-Object System.Drawing.Point(12, 10); $av.Size = New-Object System.Drawing.Size(480, 64)
    $tb = New-Object System.Windows.Forms.TextBox; $tb.Location = New-Object System.Drawing.Point(12, 82); $tb.Size = New-Object System.Drawing.Size(480, 24); $tb.Font = New-Object System.Drawing.Font("Segoe UI", 11)
    $ch = New-Object System.Windows.Forms.CheckBox; $ch.Text = "Apretar Enter al final"; $ch.Location = New-Object System.Drawing.Point(12, 120); $ch.Size = New-Object System.Drawing.Size(250, 24)
    $ok = New-Object System.Windows.Forms.Button; $ok.Text = "Enviar al box"; $ok.Location = New-Object System.Drawing.Point(300, 160); $ok.Size = New-Object System.Drawing.Size(190, 40)
    $st = New-Object System.Windows.Forms.Label; $st.Location = New-Object System.Drawing.Point(12, 165); $st.Size = New-Object System.Drawing.Size(280, 40)
    $f.Controls.AddRange(@($av, $tb, $ch, $ok, $st)); $f.AcceptButton = $ok
    $dev = Dev
    $ok.Add_Click({
        $t = $tb.Text
        if (-not $t) { return }
        if ($t -match '[^\x20-\x7E]') { $st.Text = "Tiene tildes, ñ o emojis: no se pueden mandar así."; $st.ForeColor = 'DarkRed'; return }
        $tmp = Join-Path $env:TEMP ("txt_" + [guid]::NewGuid().ToString('N'))
        [IO.File]::WriteAllText($tmp, (Escapar-ParaInputText $t), (New-Object System.Text.ASCIIEncoding))
        & $Adb -s $dev push $tmp /data/local/tmp/texto_pc.txt *> $null
        Remove-Item $tmp -Force
        [void](Invoke-AdbRaw $Adb "-s $dev shell `"input text \`"`$(cat /data/local/tmp/texto_pc.txt)\`"; rm /data/local/tmp/texto_pc.txt`"")
        if ($ch.Checked) { [void](Invoke-AdbRaw $Adb "-s $dev shell input keyevent KEYCODE_ENTER") }
        $tb.Clear(); $st.Text = "Enviado."; $st.ForeColor = 'DarkGreen'
    })
    [void]$f.ShowDialog()
}

# ------------------------------------------------------------------ 5. captura
function Sacar-Captura([switch]$Silencioso) {
    if (-not $Silencioso -and -not (Necesita-Box)) { return }
    New-Item -ItemType Directory -Force $DirCapturas | Out-Null
    $f = Join-Path $DirCapturas ("{0}_{1}.png" -f ($script:Modelo -replace '[^\w\-]','_'), (Get-Date -Format "yyyyMMdd_HHmmss"))
    Sh "screencap -p /data/local/tmp/captura_pc.png" | Out-Null
    & $Adb -s (Dev) pull /data/local/tmp/captura_pc.png $f *> $null
    Sh "rm /data/local/tmp/captura_pc.png" | Out-Null
    if (-not $Silencioso) {
        if (Test-Path $f) { Write-Host "  [OK] Captura guardada: $f" -ForegroundColor Green; Write-Host "  (Videos de Netflix/YouTube pueden salir en negro: el box los muestra por un plano protegido.)" }
        else { Write-Host "  No se pudo sacar la captura." -ForegroundColor Red }
    }
}

# ------------------------------------------------------------------ 6. estado
function Estado-Box {
    if (-not (Necesita-Box)) { return }
    $mem = Sh "cat /proc/meminfo"
    $kb = { param($n) if ($mem -match "$n\:\s+(\d+)") { [int64]$Matches[1] } else { 0 } }
    $tot = & $kb 'MemTotal'; $disp = & $kb 'MemAvailable'
    Write-Host ""
    Write-Host ("  Modelo      : {0}  (Android {1}, SDK {2})" -f $script:Modelo, (Sh "getprop ro.build.version.release"), (Sh "getprop ro.build.version.sdk"))
    Write-Host ("  RAM         : {0:N0} MB libres de {1:N0} MB (lo que informa el sistema; algunos boxes lo falsean)" -f ($disp / 1024), ($tot / 1024))
    Write-Host "  Almacenamiento:"; $vistos = @()
    foreach ($linea in ((Sh "df /data /storage/* 2>/dev/null") -split "`n" | Select-Object -Skip 1)) {
        $c = $linea.Trim() -split '\s+'
        if ($c.Count -lt 6 -or $c[1] -notmatch '^\d+$') { continue }
        $mp = $c[-1]
        if ($mp -in '/storage', '/storage/emulated', '/storage/self' -or $vistos -contains $mp) { continue }
        $vistos += $mp
        $nombre = if ($mp -eq '/data') { "Memoria interna" } else { "Tarjeta / USB ($($mp -replace '^/storage/',''))" }
        $tam = [double]$c[1] / 1MB; $lib = [double]$c[3] / 1MB
        $col = if ($lib / [math]::Max($tam, 0.001) -lt 0.1) { 'Yellow' } else { 'Gray' }
        Write-Host ("     {0,-28} {1,6:N1} GB libres de {2,6:N1} GB ({3})" -f $nombre, $lib, $tam, $c[4]) -ForegroundColor $col
    }
    Write-Host "  Temperatura:"
    $zonas = Sh "for z in /sys/class/thermal/thermal_zone*; do echo `$(cat `$z/type 2>/dev/null) `$(cat `$z/temp 2>/dev/null); done"
    $hay = $false
    foreach ($l in ($zonas -split "`n")) {
        $p = $l.Trim() -split '\s+'
        if ($p.Count -ge 2 -and $p[-1] -match '^-?\d+$') {
            $t = [double]$p[-1]; if ([math]::Abs($t) -gt 1000) { $t = $t / 1000 }
            $color = if ($t -ge 85) { 'Red' } elseif ($t -ge 75) { 'Yellow' } else { 'Green' }
            $txt = if ($t -ge 85) { "MUY CALIENTE: revisar ventilación / no taparlo" } elseif ($t -ge 75) { "caliente" } else { "normal" }
            Write-Host ("     {0,-20} {1,5:N1} °C  {2}" -f $p[0], $t, $txt) -ForegroundColor $color; $hay = $true
        }
    }
    if (-not $hay) { Write-Host "     (este box no informa la temperatura)" }
    $wifi = Sh "dumpsys wifi | grep -m1 mWifiInfo"
    if ($wifi -match 'RSSI: (-?\d+)') {
        $rssi = [int]$Matches[1]
        $vel = if ($wifi -match 'Link speed: (\d+)') { "$($Matches[1]) Mbps" } else { "?" }
        $fr = if ($wifi -match 'Frequency: (\d+)') { if ([int]$Matches[1] -ge 5000) { "5 GHz" } else { "2,4 GHz" } } else { "?" }
        $cal = if ($rssi -ge -55) { "excelente" } elseif ($rssi -ge -67) { "buena" } elseif ($rssi -ge -75) { "regular (puede cortar en HD)" } else { "MALA: acercar el router o usar cable" }
        $col = if ($rssi -ge -67) { 'Green' } elseif ($rssi -ge -75) { 'Yellow' } else { 'Red' }
        Write-Host ("  Wi-Fi       : señal {0} dBm ({1}), velocidad de enlace {2}, banda {3}" -f $rssi, $cal, $vel, $fr) -ForegroundColor $col
    } else {
        $eth = Sh "cat /sys/class/net/eth0/operstate 2>/dev/null"
        if ($eth -eq 'up') { Write-Host "  Red         : cable (Ethernet) $(Sh 'cat /sys/class/net/eth0/speed 2>/dev/null') Mbps" } else { Write-Host "  Red         : no pude leer el estado del Wi-Fi" }
    }
}

# ------------------------------------------------------------------ 7. instalar APKs
function Instalar-Apks {
    New-Item -ItemType Directory -Force $DirApks | Out-Null
    $apks = @(Get-ChildItem $DirApks -Filter *.apk -File)
    if (-not $apks.Count) { Write-Host "  No hay APKs en: $DirApks"; Write-Host "  Copiá ahí los .apk (de fuentes oficiales) y volvé a elegir esta opción."; return }
    if (-not (Necesita-Box)) { return }
    Write-Host "  Se van a instalar (o actualizar) en $($script:Modelo):"
    $apks | ForEach-Object { Write-Host ("     - {0}  ({1:N1} MB)" -f $_.Name, ($_.Length / 1MB)) }
    if (-not (Confirmar "¿Instalar estos $($apks.Count) APK?" $false)) { return }
    foreach ($a in $apks) {
        Write-Host "  Instalando $($a.Name)..." -NoNewline
        $r = (& $Adb -s (Dev) install -r $a.FullName 2>&1 | Out-String)
        if ($r -match 'Success') { Write-Host " OK" -ForegroundColor Green }
        else { Write-Host " ERROR" -ForegroundColor Red; Write-Host "     $((($r -split "`n") | Where-Object { $_ -match 'Failure|Error' } | Select-Object -First 1))"
               if ($r -match 'NO_MATCHING_ABIS') { Write-Host "     Ese APK no es para este procesador: buscá la versión armeabi-v7a o arm64." } }
    }
}

# ------------------------------------------------------------------ menú
while ($true) {
    Clear-Host
    Write-Host ("=" * 64) -ForegroundColor DarkCyan
    Write-Host "  HERRAMIENTAS para TV Box" -ForegroundColor Cyan
    Write-Host ("=" * 64) -ForegroundColor DarkCyan
    if ($script:Ip -and $script:Modelo) { Write-Host "  Box: $($script:Ip)  ($($script:Modelo))" -ForegroundColor Green } else { Write-Host "  Box: ninguno elegido todavía" -ForegroundColor Yellow }
    Write-Host ""
    Write-Host "   1. Ver y manejar el box en la PC (scrcpy)"
    Write-Host "   2. Ver y manejar + GRABAR la pantalla (se guarda en grabaciones\)"
    Write-Host "   3. Ver y manejar con la pantalla de la TV apagada"
    Write-Host "   4. Buscar TV Box en la red / cambiar de box"
    Write-Host "   5. Control remoto virtual"
    Write-Host "   6. Escribir texto en el box"
    Write-Host "   7. Captura de pantalla (se guarda en capturas\)"
    Write-Host "   8. Estado del box (RAM, almacenamiento, temperatura, Wi-Fi)"
    Write-Host "   9. Instalar todos los APK de la carpeta apks_para_instalar\"
    Write-Host "  10. Desactivar la depuración del box (al terminar el trabajo)"
    Write-Host "  11. Inicio de sesión de Google asistido (el CLIENTE escribe su cuenta)"
    Write-Host "   0. Salir"
    $op = Read-Host "`n  Elegí una opción"
    if ($null -eq $op) { exit 0 }
    switch ($op.Trim()) {
        '1'  { Abrir-Scrcpy; Pausa }
        '2'  { Abrir-Scrcpy -Grabar; Pausa }
        '3'  { Abrir-Scrcpy -PantallaApagada; Pausa }
        '4'  { $script:Ip = ""; $script:Modelo = ""; Elegir-O-Escribir; Pausa }
        '5'  { Control-Remoto }
        '6'  { Escribir-Texto }
        '7'  { Sacar-Captura; Pausa }
        '8'  { Estado-Box; Pausa }
        '9'  { Instalar-Apks; Pausa }
        '10' { if (Necesita-Box) { if (Ofrecer-DesactivarDepuracion $Adb (Dev)) { $script:Ip = ""; $script:Modelo = "" } }; Pausa }
        '11' { if (Necesita-Box) { [void](Iniciar-SesionGoogleAsistido $Adb (Dev) $Scrcpy) }; Pausa }
        '0'  { exit 0 }
        default { }
    }
}
