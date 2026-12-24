# Menú de HERRAMIENTAS para técnicos (Windows PowerShell 5.1, portable, sin instalar nada en la PC).
# Usa solo herramientas oficiales y de código abierto: adb (Google) y scrcpy (Genymobile, Apache 2.0).
# Uso: INICIAR.bat -> opción 2, o: powershell -ExecutionPolicy Bypass -File herramientas.ps1 [IP]
# La app de ventanas (optiTECH TV Box.bat) carga este archivo con $HerramientasSinMenu = $true para usar las
# mismas funciones (sin el menú de consola).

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

if (-not $Adb) {
    if ($HerramientasSinMenu) { UI-Log 'MAL' "Falta herramientas\platform-tools\adb.exe. Con internet, ejecutá descargas.bat."; return }
    Write-Host "Falta herramientas\platform-tools\adb.exe. Con internet, ejecutá descargas.bat." -ForegroundColor Red; Pausa; exit 1
}
# scrcpy usa el MISMO adb (evita que dos versiones distintas de adb se peleen y corten la conexión)
$env:ADB = $Adb

# ------------------------------------------------------------------ conexión
function Conectar-Box {
    if ($script:Ip) {
        & $Adb connect (Dev) *> $null
        $e = ((& $Adb devices) | Where-Object { $_ -match "^$([regex]::Escape((Dev)))\s+(\S+)" } | ForEach-Object { ($_ -split '\s+')[1] }) | Select-Object -First 1
        if ($e -eq 'device') { $script:Modelo = Sh "getprop ro.product.model"; return $true }
        if ($e -eq 'unauthorized') { UI-Log 'AVISO' "Aceptá 'Permitir depuración' en la TV y volvé a intentar." }
        else {
            UI-Log 'AVISO' "No puedo conectar con $($script:Ip). ¿Misma red? ¿Depuración activada?"
            # Responde al ping pero el puerto 5555 está cerrado: las 3 soluciones y, si hay un box por USB, adb tcpip 5555.
            $res = Probar-Conexion $Adb $script:Ip $Puerto 5
            if ($res -eq 'sin-adb') {
                $t = Textos-ErrorConexion $res $script:Ip
                UI-Log 'AVISO' $t.Titulo; $n = 0; foreach ($l in $t.Lineas) { $n++; UI-Log 'INFO' "$n) $l" }
                $ipUsb = Ofrecer-TcpipPorUsb $Adb $Puerto
                if ($ipUsb -and $ipUsb -ne '?') { $script:Ip = $ipUsb }
                if ($ipUsb) { & $Adb connect (Dev) *> $null; if (((& $Adb devices) -match "^$([regex]::Escape((Dev)))\s+device")) { $script:Modelo = Sh "getprop ro.product.model"; return $true } }
            }
        }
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
    if ($HerramientasSinMenu) { if (-not $script:Ip) { UI-Log 'AVISO' "Primero conectá un box (pantalla CONECTAR)." }; return $false }
    Elegir-O-Escribir
    return [bool]($script:Ip -and $script:Modelo)
}

# ------------------------------------------------------------------ 1. scrcpy
function Abrir-Scrcpy([switch]$Grabar, [switch]$PantallaApagada) {
    if (-not $Scrcpy) { UI-Log 'MAL' "Falta scrcpy (herramientas\scrcpy...). Con internet, ejecutá descargas.bat."; return }
    if (-not (Necesita-Box)) { return }
    $sdk = [int](Sh "getprop ro.build.version.sdk")
    $a = @("-s", (Dev), "--stay-awake", "--window-title", "`"TV Box $($script:Ip) - $($script:Modelo)`"", "--max-fps", "60")
    if ($sdk -lt 30) { $a += "--no-audio" }      # el audio solo se puede capturar desde Android 11
    if ($PantallaApagada) { $a += "--turn-screen-off" }
    if ($Grabar) {
        New-Item -ItemType Directory -Force $DirGrabaciones | Out-Null
        $f = Join-Path $DirGrabaciones ("{0}_{1}.mp4" -f ($script:Modelo -replace '[^\w\-]','_'), (Get-Date -Format "yyyyMMdd_HHmmss"))
        $a += "--record=`"$f`""
        UI-Log 'TEXTO' "  Grabando en: $f  (se guarda al cerrar la ventana)" 'Cyan'
    }
    UI-Log 'TEXTO' "  Abriendo la pantalla del box... (cerrá la ventana para terminar)"
    UI-Log 'TEXTO' "  Atajos: ver GUIA_TECNICOS.html > 'Ver y manejar el box'. Clic derecho = Atrás. Alt+O apaga la pantalla de la TV."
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
    if (-not $HerramientasSinMenu) { Write-Host "  Control remoto abierto (cerrá la ventana para volver al menú)." }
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
        if (Test-Path $f) { UI-Log 'OK' "Captura guardada: $f"; UI-Log 'INFO' "(Videos de Netflix/YouTube pueden salir en negro: el box los muestra por un plano protegido.)" }
        else { UI-Log 'MAL' "No se pudo sacar la captura." }
    }
    if (Test-Path $f) { return $f }
}

# ------------------------------------------------------------------ 6. estado
function Estado-Box {
    if (-not (Necesita-Box)) { return }
    $e = Leer-EstadoBox $Adb (Dev)
    Write-Host ""
    Write-Host ("  Modelo      : {0}  (Android {1}, SDK {2})" -f $e.Modelo, $e.Android, $e.Sdk)
    Write-Host ("  RAM         : {0:N0} MB libres de {1:N0} MB reales" -f $e.RamLibreMb, $e.RamTotalMb)
    Write-Host ("  CPU         : {0} % en uso, {1} núcleos activos. El que más consume: {2}" -f $e.CpuPct, $e.Nucleos, (Texto-ProcesoTop $e))
    Write-Host "  Almacenamiento:"
    foreach ($a in $e.Almacenamiento) {
        $col = if ($a.LibreGb / [math]::Max($a.TotalGb, 0.001) -lt 0.1) { 'Yellow' } else { 'Gray' }
        Write-Host ("     {0,-28} {1,6:N1} GB libres de {2,6:N1} GB ({3})" -f $a.Nombre, $a.LibreGb, $a.TotalGb, $a.Uso) -ForegroundColor $col
    }
    Write-Host "  Temperatura:"
    foreach ($t in $e.Temperaturas) {
        $color = if ($t.C -ge 85) { 'Red' } elseif ($t.C -ge 75) { 'Yellow' } else { 'Green' }
        $txt = if ($t.C -ge 85) { "MUY CALIENTE: revisar ventilación / no taparlo" } elseif ($t.C -ge 75) { "caliente" } else { "normal" }
        Write-Host ("     {0,-20} {1,5:N1} °C  {2}" -f $t.Zona, $t.C, $txt) -ForegroundColor $color
    }
    if (-not $e.Temperaturas.Count) { Write-Host "     (este box no informa la temperatura)" }
    if ($e.Red -and $e.Red.Tipo -eq 'wifi') {
        $col = if ($e.Red.Rssi -ge -67) { 'Green' } elseif ($e.Red.Rssi -ge -75) { 'Yellow' } else { 'Red' }
        Write-Host ("  Wi-Fi       : señal {0} dBm ({1}), velocidad de enlace {2} Mbps, banda {3}" -f $e.Red.Rssi, $e.Red.Calidad, $e.Red.Mbps, $e.Red.Banda) -ForegroundColor $col
    } elseif ($e.Red) { Write-Host "  Red         : cable (Ethernet) $($e.Red.Mbps) Mbps" }
    else { Write-Host "  Red         : no pude leer el estado del Wi-Fi" }
}

# ------------------------------------------------------------------ 7. instalar APKs
function Instalar-Apks {
    New-Item -ItemType Directory -Force $DirApks | Out-Null
    $apks = @(Get-ChildItem $DirApks -Filter *.apk -File)
    if (-not $apks.Count) { UI-Log 'AVISO' "No hay APKs en: $DirApks"; UI-Log 'INFO' "Copiá ahí los .apk (de fuentes oficiales) y volvé a elegir esta opción."; return }
    if (-not (Necesita-Box)) { return }
    UI-Log 'TEXTO' "  Se van a instalar (o actualizar) en $($script:Modelo):"
    $apks | ForEach-Object { UI-Log 'TEXTO' ("     - {0}  ({1:N1} MB)" -f $_.Name, ($_.Length / 1MB)) }
    if (-not (Confirmar "¿Instalar estos $($apks.Count) APK en $($script:Modelo)?" $false)) { return }
    foreach ($a in $apks) {
        UI-Log 'INFO' "Instalando $($a.Name)..."
        $r = (& $Adb -s (Dev) install -r $a.FullName 2>&1 | Out-String)
        if ($r -match 'Success') { UI-Log 'OK' "$($a.Name) instalado." }
        else { UI-Log 'MAL' "$($a.Name): $((($r -split "`n") | Where-Object { $_ -match 'Failure|Error' } | Select-Object -First 1))"
               if ($r -match 'NO_MATCHING_ABIS') { UI-Log 'INFO' "Ese APK no es para este procesador: buscá la versión armeabi-v7a o arm64." } }
    }
}

# ------------------------------------------------------------------ menú
if ($HerramientasSinMenu) { return }    # cargado desde la app: solo las funciones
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
