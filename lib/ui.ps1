# Interfaz compartida: los mismos scripts (optimizar.ps1, lib\*.ps1) hablan con la CONSOLA o con la APP DE VENTANAS.
# (se carga con: . lib\ui.ps1)
#
# - Consola (INICIAR.bat): Write-Host y Read-Host, como siempre.
# - App (optiTECH TV Box.bat): la app crea $global:TroyaUI (hashtable sincronizada) antes de correr el motor en
#   segundo plano. Cada mensaje es un evento en $TroyaUI.Eventos (cola) que la ventana dibuja; cada pregunta espera
#   la respuesta en $TroyaUI.Respuestas (la ventana muestra un cuadro de confirmación con el mismo estilo).
#
# Nunca se pide ni se pasa por acá una contraseña.

function UI-EsApp { return [bool]$global:TroyaUI }

function UI-Evento([string]$Tipo, $Datos = $null) {
    if (-not (UI-EsApp)) { return }
    $global:TroyaUI.Eventos.Enqueue([pscustomobject]@{ Tipo = $Tipo; Datos = $Datos })
}

# Niveles: TITULO, OK, AVISO, MAL, INFO, TEXTO (texto suelto), y colores opcionales para TEXTO.
function UI-Log([string]$Nivel, [string]$Texto, [string]$Color = "") {
    if (UI-EsApp) {
        UI-Evento 'log' ([pscustomobject]@{ Nivel = $Nivel; Texto = $Texto })
        # En la app no hay transcripción de consola: el registro va a log.txt de la corrida.
        if ($global:TroyaUI.LogFile) {
            $pre = @{ TITULO = '== '; OK = '[OK] '; AVISO = '[!]  '; MAL = '[X]  '; INFO = '     ' }[$Nivel]
            try { Add-Content -Encoding UTF8 -LiteralPath $global:TroyaUI.LogFile "$pre$Texto" } catch {}
        }
        return
    }
    switch ($Nivel) {
        'TITULO' { Write-Host ""; Write-Host ("=" * 70) -ForegroundColor DarkCyan; Write-Host "  $Texto" -ForegroundColor Cyan; Write-Host ("=" * 70) -ForegroundColor DarkCyan }
        'OK'     { Write-Host "  [OK] $Texto" -ForegroundColor Green }
        'AVISO'  { Write-Host "  [!]  $Texto" -ForegroundColor Yellow }
        'MAL'    { Write-Host "  [X]  $Texto" -ForegroundColor Red }
        'INFO'   { Write-Host "       $Texto" }
        default  { if ($Color) { Write-Host $Texto -ForegroundColor $Color } else { Write-Host $Texto } }
    }
}

# Espera la respuesta de la ventana a una pregunta (evento con Id). Si la app se cierra, devuelve $null.
function UI-EsperarRespuesta([string]$Tipo, $Datos) {
    $id = [guid]::NewGuid().ToString('N')
    $Datos | Add-Member -NotePropertyName Id -NotePropertyValue $id -Force
    UI-Evento $Tipo $Datos
    $r = $null
    while ($true) {
        if ($global:TroyaUI.Respuestas.TryRemove($id, [ref]$r)) { return $r }
        if ($global:TroyaUI.Cerrando) { return $null }
        Start-Sleep -Milliseconds 120
    }
}

# Pregunta Sí/No. En consola: (S/N), o con valor por defecto (Enter = por defecto). Sin teclado = NO.
function UI-Preguntar([string]$Texto, $PorDefecto = $null, [string]$Detalle = "") {
    if (UI-EsApp) {
        $r = UI-EsperarRespuesta 'pregunta' ([pscustomobject]@{ Texto = $Texto; Detalle = $Detalle; PorDefecto = $PorDefecto })
        return [bool]$r
    }
    if ($Detalle) { Write-Host "  $Detalle" }
    $suf = if ($null -eq $PorDefecto) { "(S/N)" } elseif ($PorDefecto) { "(S/n, Enter = Sí)" } else { "(s/N, Enter = No)" }
    for ($i = 0; $i -lt 5; $i++) {
        $r = Read-Host "  $Texto $suf"
        if ($null -eq $r) { return $false }          # entrada cortada: se toma como NO
        $r = $r.Trim().ToLower()
        if ($r -eq '' -and $null -ne $PorDefecto) { return [bool]$PorDefecto }
        if ($r -in 's', 'si', 'sí', 'y') { return $true }
        if ($r -in 'n', 'no') { return $false }
        Write-Host "  Respondé S (sí) o N (no)." -ForegroundColor Yellow
    }
    return $false
}

# Elegir una opción (1..N). Devuelve el número elegido, o $Cancelar si se cierra / no hay respuesta.
function UI-Elegir([string]$Titulo, [string[]]$Lineas, [string[]]$Opciones, [int]$Cancelar) {
    if (UI-EsApp) {
        $r = UI-EsperarRespuesta 'elegir' ([pscustomobject]@{ Titulo = $Titulo; Lineas = $Lineas; Opciones = $Opciones })
        if ($null -eq $r) { return $Cancelar }
        return [int]$r
    }
    Write-Host ""
    Write-Host "  $Titulo" -ForegroundColor Cyan
    foreach ($l in $Lineas) { Write-Host "       - $l" -ForegroundColor Yellow }
    Write-Host ""
    Write-Host "  ¿Qué querés hacer?" -ForegroundColor Cyan
    for ($i = 0; $i -lt $Opciones.Count; $i++) { Write-Host "    $($i + 1)) $($Opciones[$i])" }
    $validas = 1..$Opciones.Count | ForEach-Object { "$_" }
    for ($i = 0; $i -lt 5; $i++) {
        $r = Read-Host "  Elegí $(($validas[0..($validas.Count - 2)]) -join ', ') o $($validas[-1])"
        if ($null -eq $r) { return $Cancelar }
        if ($validas -contains $r.Trim()) { return [int]$r.Trim() }
        Write-Host "  Escribí $($validas -join ', ')." -ForegroundColor Yellow
    }
    return $Cancelar
}

# Cartel "MIRÁ LA TV: aceptá el cartel de Superuser". Devuelve $true para probar de nuevo, $false para seguir sin root.
function UI-Superuser([int]$Intento, [int]$Maximo, [string]$Respuesta) {
    if (UI-EsApp) {
        if ($Intento -gt $Maximo) { return $false }
        $r = UI-EsperarRespuesta 'superuser' ([pscustomobject]@{ Intento = $Intento; Maximo = $Maximo; Respuesta = $Respuesta })
        return [bool]$r
    }
    Write-Host ""
    Write-Host ("  " + ("#" * 66)) -ForegroundColor Yellow
    Write-Host "  ##" -ForegroundColor Yellow
    Write-Host "  ##   MIRÁ LA TV: aceptá el cartel de Superuser" -ForegroundColor Yellow
    Write-Host "  ##   Marcá 'Recordar' / 'Siempre' y elegí 'Permitir'." -ForegroundColor Yellow
    Write-Host "  ##   (Si no aparece nada: abrí la app Superuser en el box y" -ForegroundColor Yellow
    Write-Host "  ##    permití 'shell' / 'com.android.shell'.)" -ForegroundColor Yellow
    Write-Host "  ##" -ForegroundColor Yellow
    Write-Host ("  " + ("#" * 66)) -ForegroundColor Yellow
    Write-Host "  Respuesta de su: $Respuesta" -ForegroundColor DarkYellow
    if ($Intento -gt $Maximo) { return $false }
    $x = Read-Host "  Cuando lo hayas aceptado, apretá Enter para probar de nuevo (intento $Intento de $Maximo)"
    return ($null -ne $x)
}

# Cartel grande (aviso importante) + pregunta Sí/No (Enter = Sí). En la app: ventana de confirmación con el cartel.
function UI-Cartel([string]$Titulo, [string[]]$Lineas, [string]$Detalle, [string]$Pregunta) {
    if (UI-EsApp) {
        $r = UI-EsperarRespuesta 'pregunta' ([pscustomobject]@{ Texto = $Pregunta; Detalle = $Detalle; PorDefecto = $true; Titulo = $Titulo; Cartel = $Lineas })
        return [bool]$r
    }
    Write-Host ""
    Write-Host ("  " + ("#" * 70)) -ForegroundColor Yellow
    Write-Host "  ##" -ForegroundColor Yellow
    foreach ($l in $Lineas) { if ($l) { Write-Host "  ##   $l" -ForegroundColor Yellow } else { Write-Host "  ##" -ForegroundColor Yellow } }
    Write-Host "  ##" -ForegroundColor Yellow
    Write-Host ("  " + ("#" * 70)) -ForegroundColor Yellow
    if ($Detalle) { Write-Host "  $Detalle" }
    return (UI-Preguntar $Pregunta $true)
}

# Espera a que el técnico avise que terminó (Enter en consola; botón en la app).
function UI-Esperar([string]$Texto) {
    if (UI-EsApp) { [void](UI-EsperarRespuesta 'esperar' ([pscustomobject]@{ Texto = $Texto })); return }
    [void](Read-Host "  $Texto")
}

# "Elegir apps": el técnico elige qué apps quitar (u ocultar en FLauncher, las de sistema).
# $Catalogo: lista de lib\proteccion.ps1 (Armar-CatalogoApps). Devuelve la lista de paquetes elegidos.
# Consola: lista numerada por grupos; se escriben los números separados por coma (ej. 1,3,5).
#   Enter = lo tildado por defecto [x]; 0 = ninguna; sin teclado (entrada cortada) = ninguna.
# App: ventana con casillas (la confirmación extra de las apps útiles y del cliente la pide la ventana).
function UI-ElegirApps($Catalogo) {
    if (UI-EsApp) {
        $r = UI-EsperarRespuesta 'elegir-apps' ([pscustomobject]@{ Apps = @($Catalogo); Grupos = $script:GruposApps })
        return @($r | Where-Object { $_ })
    }
    $mapa = @{}; $n = 0
    Write-Host ""
    Write-Host "  ELEGIR APPS: cuáles quitar (con backup del APK) u ocultar en FLauncher" -ForegroundColor Cyan
    foreach ($g in $script:GruposApps.Keys) {
        $items = @($Catalogo | Where-Object { $_.grupo -eq $g }); if (-not $items.Count) { continue }
        Write-Host ""
        Write-Host "  $($script:GruposApps[$g].ToUpper())" -ForegroundColor $(switch ($g) { 'basura' { 'Yellow' } 'iptv' { 'Magenta' } 'recomendada' { 'White' } 'cliente' { 'Green' } 'protegida' { 'DarkGray' } default { 'Cyan' } })
        foreach ($a in $items) {
            $txt = Texto-App $a
            if ($a.elegible) {
                $n++; $mapa[$n] = $a
                $acc = if ($a.accion -eq 'ocultar') { "  -> OCULTAR" } else { "" }
                Write-Host ("   {0,3}) [{1}] {2}{3}" -f $n, $(if ($a.marcado) { 'x' } else { ' ' }), $txt, $acc)
                if ($a.que_es) { Write-Host ("             {0}" -f $a.que_es) -ForegroundColor DarkGray }
                if ($a.aviso) { Write-Host ("             ! {0}" -f $a.aviso) -ForegroundColor Yellow }
            } else {
                Write-Host ("        --  {0}  ({1})" -f $txt, $a.motivo) -ForegroundColor DarkGray
            }
        }
    }
    if (-not $mapa.Count) { Write-Host "  No hay apps para elegir."; return @() }
    Write-Host ""
    Write-Host "  Escribí los números separados por coma (ej. 1,3,5). Enter = lo tildado [x]. 0 = ninguna."
    for ($i = 0; $i -lt 5; $i++) {
        $r = Read-Host "  Apps a quitar/ocultar"
        if ($null -eq $r) { return @() }    # entrada cortada: ninguna
        $r = $r.Trim()
        if ($r -eq '') { $sel = @($mapa.Values | Where-Object { $_.marcado }); break }
        if ($r -eq '0') { return @() }
        $nums = @($r -split '[,;\s]+' | Where-Object { $_ })
        $malos = @($nums | Where-Object { $_ -notmatch '^\d+$' -or -not $mapa.ContainsKey([int]$_) })
        if ($malos.Count) { Write-Host "  No entiendo: $($malos -join ', '). Usá números de la lista (1 a $n), separados por coma." -ForegroundColor Yellow; continue }
        $sel = @($nums | ForEach-Object { $mapa[[int]$_] } | Sort-Object paquete -Unique); break
    }
    if ($null -eq $sel) { return @() }
    $ok = @()
    foreach ($a in $sel) {
        if ($a.grupo -eq 'cliente') {
            Write-Host ""
            Write-Host "  [!]  $($a.nombre) ($($a.paquete)): la instaló el CLIENTE ($($a.motivo))." -ForegroundColor Yellow
            if (-not (UI-Preguntar "La instaló el cliente$(if ($a.recomendada) { ' y es una app útil' }). ¿Seguro que la querés quitar?" $false)) { Write-Host "       No se toca: $($a.paquete)"; continue }
        }
        elseif ($a.grupo -eq 'recomendada') {
            Write-Host ""
            Write-Host "  [!]  $($a.nombre) ($($a.paquete)): es una app útil, se recomienda dejarla." -ForegroundColor Yellow
            if (-not (UI-Preguntar "Es una app útil, ¿seguro que la querés quitar? (antes se guarda una copia)" $false)) { Write-Host "       No se toca: $($a.paquete)"; continue }
        }
        $ok += $a.paquete
    }
    return $ok
}

