# Lectura de RAM, temperatura y CPU del box (solo lectura). La usan comun.ps1 y diagnostico.ps1.

# Temperatura máxima en reposo. Si se pasa: aviso en rojo, no se recomienda FLauncher y sale en el informe del cliente.
$TempMaxReposo = 85
function Calienta($m) { $null -ne $m -and $null -ne $m.TempC -and [double]$m.TempC -gt $TempMaxReposo }

# RAM física en MB. MemTotal puede venir falseado por el firmware (un TV BOX-3 decía 512 GB), así que se usa:
#   1) los bloques "System RAM" de /proc/iomem; 2) las páginas presentes de /proc/zoneinfo; 3) free (sysinfo).
# La RAM no siempre empieza en la dirección 0 (Rockchip rk322x: 0x60000000): se suma el TAMAÑO de los bloques, no la
# dirección final. Los huecos chicos (hasta 256 MB) son RAM reservada para video/seguridad y cuentan; los grandes no.
function Ram-FisicaMb([string]$Iomem, [string]$Zoneinfo = "", [string]$Free = "") {
    $bloques = @(foreach ($m in [regex]::Matches($Iomem, '(?im)^\s*([0-9a-f]+)-([0-9a-f]+)\s*:\s*System RAM')) {
        $i = [Convert]::ToInt64($m.Groups[1].Value, 16); $f = [Convert]::ToInt64($m.Groups[2].Value, 16)
        if ($f -gt $i) { [pscustomobject]@{ I = $i; F = $f } }      # sin permiso, el kernel muestra 0-0
    }) | Sort-Object I
    $tot = 0; $ant = 0
    foreach ($b in $bloques) {
        $hueco = $b.I - $ant
        if ($hueco -gt 0 -and $hueco -le 256MB) { $tot += $hueco }
        $tot += $b.F - $b.I + 1; $ant = $b.F + 1
    }
    if ($tot -gt 0) { return [int][math]::Round($tot / 1MB) }
    $pag = 0; foreach ($m in [regex]::Matches($Zoneinfo, '(?m)^\s*present\s+(\d+)')) { $pag += [int64]$m.Groups[1].Value }
    if ($pag -gt 0) { return [int][math]::Round($pag * 4 / 1024) }
    if ($Free -match '(?m)^Mem:\s+(\d+)') { return [int]$Matches[1] }
    return 0
}

# RAM libre en MB. Los kernels viejos (3.10) no traen MemAvailable: se estima como lo hace el kernel nuevo
# (libre + caché de archivos + memoria recuperable).
function Ram-LibreMb([string]$Meminfo) {
    if ($Meminfo -match '(?m)^MemAvailable:\s+(\d+)') { return [int][math]::Round([double]$Matches[1] / 1024) }
    if ($Meminfo -notmatch '(?m)^MemFree:\s+(\d+)') { return $null }
    $kb = [double]$Matches[1]
    foreach ($c in 'Active\(file\)', 'Inactive\(file\)', 'SReclaimable') { if ($Meminfo -match "(?m)^${c}:\s+(\d+)") { $kb += [double]$Matches[1] } }
    return [int][math]::Round($kb / 1024)
}

# Sensores de temperatura. Prueba todas las rutas conocidas: thermal_zone (Amlogic, Allwinner, Rockchip nuevos) y, si no
# hay, hwmon / tsadc (Rockchip con kernel 3.10). Devuelve {Zona, C}; vacío = el box no la informa.
function Leer-Temperaturas([string]$Adb, [string]$Dev) {
    $cmd = 'for f in /sys/class/thermal/*/temp /sys/devices/virtual/thermal/*/temp /sys/class/hwmon/*/temp*_input /sys/class/hwmon/*/device/temp*_input /sys/devices/*tsadc*/temp*_input /sys/devices/platform/*tsadc*/temp*_input /sys/devices/platform/*/temp*_input; do [ -r $f ] || continue; echo $f=$(cat $f 2>/dev/null)=$(cat ${f%/*}/type ${f%_input}_label 2>/dev/null); done'
    $todas = @(foreach ($l in @(& $Adb -s $Dev shell $cmd 2>$null)) {
        $p = ([string]$l).Trim() -split '=', 3
        if ($p.Count -lt 2 -or $p[1] -notmatch '^-?\d+$' -or $p[2] -match '(?i)batt') { continue }
        $t = [double]$p[1]; if ([math]::Abs($t) -gt 1000) { $t = $t / 1000 }
        if ($t -le 0 -or $t -ge 150) { continue }                 # 0 = canal sin usar
        [pscustomobject]@{ Zona = $(if ($p[2]) { $p[2].Trim() } else { ($p[0] -split '/')[-2] }); C = $t; Grupo = $(if ($p[0] -match '/thermal/') { 1 } else { 2 }) }
    })
    if (-not $todas.Count) { return }
    $g = ($todas | Measure-Object Grupo -Minimum).Minimum
    $vistas = @()
    foreach ($t in @($todas | Where-Object { $_.Grupo -eq $g })) { if ($vistas -notcontains $t.Zona) { $vistas += $t.Zona; $t | Select-Object Zona, C } }   # la misma zona aparece por varias rutas
}

# Procesos de la última muestra de "top", ordenados: {Nombre, Pct} con Pct sobre el total del equipo (100 = todos los núcleos).
# Android 7 y anteriores: CPU% ya es sobre el total. Android 8 en adelante: es por núcleo y se divide.
function Leer-Top([string]$Texto, [int]$Nucleos = 1) {
    $bloque = @(($Texto -replace '\x1b\[[0-9;?]*[a-zA-Z]', '') -split '(?m)^\s*PID\s[^\n]*\n')[-1]
    $r = foreach ($l in ($bloque -split "`n")) {
        $l = $l.Trim()
        if ($l -match '^\d+\s+\S+\s+\S+\s+\S+\s+(\d+)%\s+\S\s+\d+\s+\S+\s+\S+\s+(?:fg|bg|ta|unk|\S{2,3})?\s*(\S+)$') { [pscustomobject]@{ Nombre = $Matches[2]; Pct = [double]$Matches[1] } }
        elseif ($l -match '^\d+\s+\S+\s+\S+\s+\S+\s+\S+\s+\S+\s+\S+\s+[A-Za-z]\s+([\d.]+)\s+[\d.]+\s+[\d:.]+\s+(\S+)') { [pscustomobject]@{ Nombre = $Matches[2]; Pct = [math]::Round([double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture) / [math]::Max(1, $Nucleos)) } }
    }
    @($r | Where-Object { $_.Nombre -notmatch '(^|/)(top|adbd|sh|logcat)$' } | Sort-Object Pct -Descending)      # la propia medición no cuenta
}

# Un box recién prendido usa la CPU a fondo un par de minutos: medir ahí da un "reposo" falso. Espera a que pasen $MinS s.
function Esperar-Reposo([string]$Adb, [string]$Dev, [int]$MinS = 180) {
    $u = (& $Adb -s $Dev shell 'cat /proc/uptime' 2>$null | Out-String).Trim()
    if ($u -notmatch '^(\d+)') { return }
    $falta = $MinS - [int]$Matches[1]
    if ($falta -le 0) { return }
    UI-Log 'INFO' "El box arrancó hace $($Matches[1]) segundos: espero $falta segundos más para medir en reposo de verdad."
    while ($falta -gt 0) { $n = [math]::Min(30, $falta); Start-Sleep -Seconds $n; $falta -= $n; if ($falta -gt 0) { UI-Log 'INFO' "Faltan $falta segundos para medir..." } }
}

# Temperatura (la más alta), CPU en uso durante $MuestraS segundos, proceso que más consume, núcleos y RAM libre.
function Medir-Box([string]$Adb, [string]$Dev, [int]$MuestraS = 2) {
    $sh = { param($c) (& $Adb -s $Dev shell $c 2>$null | Out-String).Trim() }
    $nuc = 0
    foreach ($r in ((& $sh 'cat /sys/devices/system/cpu/online') -split ',')) { if ($r -match '^(\d+)-(\d+)$') { $nuc += [int]$Matches[2] - [int]$Matches[1] + 1 } elseif ($r -match '^\d+$') { $nuc++ } }
    # Todo en una sola orden: abrir varias conexiones de adb durante la muestra sube la CPU que se quiere medir.
    $b = if ((& $sh 'getprop ro.build.version.sdk') -match '^\d+$' -and [int]$Matches[0] -ge 26) { '-b ' } else { '' }
    $sal = & $sh "head -1 /proc/stat; top ${b}-n 2 -d $MuestraS -m 10; head -1 /proc/stat"
    $cpu = $null
    $st = @([regex]::Matches($sal, '(?m)^cpu\s+([\d ]+)') | ForEach-Object { , @($_.Groups[1].Value.Trim() -split '\s+' | ForEach-Object { [double]$_ }) })
    if ($st.Count -ge 2 -and $st[0].Count -ge 5) {
        $x = $st[0]; $y = $st[-1]
        $tot = ($y | Measure-Object -Sum).Sum - ($x | Measure-Object -Sum).Sum
        if ($tot -gt 0) { $cpu = [math]::Round(100 * ($tot - ($y[3] + $y[4] - $x[3] - $x[4])) / $tot) }
    }
    $proc = @(Leer-Top $sal $nuc | Where-Object { $_.Pct -gt 0 } | Select-Object -First 3)
    $temp = (@(Leer-Temperaturas $Adb $Dev) | Measure-Object C -Maximum).Maximum
    [pscustomobject]@{
        TempC = $(if ($null -ne $temp) { [math]::Round($temp) } else { $null }); CpuPct = $cpu; Nucleos = $nuc; RamLibreMb = (Ram-LibreMb (& $sh 'cat /proc/meminfo'))
        Procesos = $proc; EncendidoS = $(if ((& $sh 'cat /proc/uptime') -match '^(\d+)') { [int]$Matches[1] } else { $null })
    }
}
# "me.efesser.flauncher (11 %)" del que más consume, o "" si no hay dato (corridas viejas).
function Texto-ProcesoTop($m) { $p = @($m.Procesos | Where-Object { $_ }); if ($p.Count) { "$($p[0].Nombre) ($($p[0].Pct) %)" } else { "" } }
