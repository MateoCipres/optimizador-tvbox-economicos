# Animación de resaltado de FLauncher: apagarla y COMPROBAR que quedó apagada (necesita root). La carga optimizar.ps1.
$RutaPrefsFl = "/data/data/me.efesser.flauncher/shared_prefs/FlutterSharedPreferences.xml"

# Agrega (o cambia) las preferencias en el XML que ya tenga FLauncher, sin perder las demás.
function Prefs-SinResaltado([string]$Xml) {
    if ($Xml -notmatch '</map>') { $Xml = "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>`n<map>`n</map>`n" }
    foreach ($k in 'app_highlight_animation_enabled', 'analytics_enabled', 'crash_reports_enabled') {
        $Xml = [regex]::Replace($Xml, "[ \t]*<boolean name=`"flutter\.$k`"[^>]*/>\r?\n?", '')
        $Xml = $Xml.Replace('</map>', "    <boolean name=`"flutter.$k`" value=`"false`" />`n</map>")
    }
    return $Xml
}

# Lo que dice HOY el archivo del box: 'false' (apagada), 'true', 'sin valor' (nunca se escribió = prendida) o 'error: ...'.
function Leer-ResaltadoFl([string]$Adb, [string]$Dev) {
    $r = Invoke-BoxRoot $Adb $Dev @("if [ -f $RutaPrefsFl ]; then cat $RutaPrefsFl; else echo SIN_ARCHIVO; fi")
    if (-not $r.Ok) { return "error: $(Texto-Error $r)" }
    if ($r.Salida -match 'flutter\.app_highlight_animation_enabled"\s+value="(true|false)"') { return $Matches[1] }
    return 'sin valor'
}

# Apaga la animación. Devuelve $null si quedó comprobado, o el motivo del error.
# Mientras FLauncher es la pantalla de inicio, Android lo vuelve a abrir apenas se lo cierra; y si está abierto puede
# pisar el archivo con lo que tiene en memoria. Por eso se pasa un momento al launcher original, se escribe con
# FLauncher cerrado y se vuelve a leer con FLauncher ya abierto de nuevo.
function Apagar-ResaltadoFl([string]$Adb, [string]$Dev, [string]$LauncherOriginal = "", [int]$Intentos = 3, [int]$EsperaS = 8) {
    $fl = "me.efesser.flauncher/.MainActivity"
    $sh = { param($c) (Invoke-BoxShell $Adb $Dev $c).Salida }
    $eraInicio = (& $sh "cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME") -match 'me\.efesser\.flauncher'
    $cambiar = $eraInicio -and $LauncherOriginal -and $LauncherOriginal -notmatch 'flauncher'
    $err = ""
    for ($n = 1; $n -le $Intentos; $n++) {
        if ($n -gt 1) { UI-Log 'INFO' "No quedó aplicada ($err). Intento $n de $Intentos..." }
        if ($cambiar) { [void](& $sh "cmd package set-home-activity $LauncherOriginal"); [void](& $sh "input keyevent 3"); Start-Sleep 2 }
        $a = Invoke-BoxRoot $Adb $Dev @("cat $RutaPrefsFl 2>/dev/null; true")
        $tmp = Join-Path $env:TEMP "fsp_$([guid]::NewGuid().ToString('N')).xml"
        [IO.File]::WriteAllText($tmp, (Prefs-SinResaltado $(if ($a.Ok) { $a.Salida } else { "" })))
        [void](Invoke-AdbRaw $Adb "-s $Dev push `"$tmp`" /data/local/tmp/fsp.xml"); Remove-Item $tmp -ErrorAction SilentlyContinue
        $w = Invoke-BoxRoot $Adb $Dev @(
            "am force-stop me.efesser.flauncher", "sleep 1",
            "B=/data/data/me.efesser.flauncher; D=`$B/shared_prefs; U=`$(stat -c %u `$B)",
            "mkdir -p `$D && cp /data/local/tmp/fsp.xml $RutaPrefsFl && chown `$U:`$U `$D $RutaPrefsFl && chmod 771 `$D && chmod 660 $RutaPrefsFl || exit 1",
            "restorecon -R `$D", "rm -f /data/local/tmp/fsp.xml", "exit 0")
        $v1 = if ($w.Ok) { Leer-ResaltadoFl $Adb $Dev } else { "error: $(Texto-Error $w)" }
        # Abrir FLauncher y leer de nuevo
        if ($cambiar) {
            $h = & $sh "cmd package set-home-activity $fl"
            if ($h -notmatch 'Success') { [void](& $sh "cmd package set-home-activity $fl") }
        }
        [void](& $sh $(if ($eraInicio) { "input keyevent 3" } else { "am start -n $fl" })); Start-Sleep $EsperaS
        if ($v1 -ne 'false') { $err = "el archivo no se pudo escribir: $v1"; continue }
        $v2 = Leer-ResaltadoFl $Adb $Dev
        if ($v2 -eq 'false') { return $null }
        $err = "FLauncher pisó la preferencia al abrirse (quedó: $v2)"
    }
    return $err
}
