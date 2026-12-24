# optiTECH TV Box by Troya Tech - app de ventanas (Windows PowerShell 5.1 + WPF, portable, sin instalar nada).
# Entrada: "optiTECH TV Box.bat" (abre la ventana sin consola). INICIAR.bat sigue siendo la alternativa de consola.
#
# La app NO tiene lógica propia de optimización: corre optimizar.ps1 (--app) y las funciones de herramientas.ps1 y
# lib\*.ps1 en segundo plano (runspace), y dibuja los mensajes y preguntas que le llegan por lib\ui.ps1.
# Mismas reglas de siempre: nada de contraseñas, nunca la SD, nunca /system, confirmación antes de cada cambio.

$ErrorActionPreference = "Continue"
$AppDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Raiz = Split-Path -Parent $AppDir
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms, System.Drawing
# Sin consola no se vería ningún error: si algo falla al abrir, se avisa y queda el detalle en salida\optitech_error.txt
trap {
    $det = "$($_.Exception.Message)`r`n$($_.InvocationInfo.PositionMessage)"
    try { New-Item -ItemType Directory -Force (Join-Path $Raiz "salida") | Out-Null; Set-Content -Encoding UTF8 (Join-Path $Raiz "salida\optitech_error.txt") $det } catch {}
    [void][System.Windows.Forms.MessageBox]::Show("optiTECH TV Box no pudo seguir:`n`n$($_.Exception.Message)`n`nMientras tanto usá INICIAR.bat (la misma herramienta, en consola).`nDetalle: salida\optitech_error.txt", "optiTECH TV Box")
    exit 1
}

. (Join-Path $Raiz "lib\comun.ps1")
. (Join-Path $Raiz "lib\estado.ps1")
$HerramientasSinMenu = $true
. (Join-Path $Raiz "herramientas.ps1")      # Abrir-Scrcpy, Control-Remoto, Sacar-Captura, Instalar-Apks... (sin el menú)
$Raiz = Split-Path -Parent $AppDir           # (herramientas.ps1 la vuelve a calcular: es la misma)
$Salida = Join-Path $Raiz "salida"
$Inv = [Globalization.CultureInfo]::InvariantCulture

# ================================================================== ventana (XAML + marca)
$fuentes = Join-Path $Raiz "marca\fuentes"
function Fuente([string]$familia) {
    if (Test-Path $fuentes) { return ([Uri](Join-Path $fuentes "x")).AbsoluteUri -replace 'x$', "#$familia, Segoe UI" }
    return "Segoe UI"
}
$xaml = [IO.File]::ReadAllText((Join-Path $AppDir "optitech.xaml"), [Text.Encoding]::UTF8)
$xaml = $xaml.Replace("{F_CINZEL}", (Fuente "Cinzel")).Replace("{F_MONT}", (Fuente "Montserrat")).Replace("{F_MONTX}", (Fuente "Montserrat Black"))
$logo = Join-Path $Raiz "marca\troya-logo-blanco.png"
if (Test-Path $logo) { $xaml = $xaml.Replace("{LOGO}", ([Uri]$logo).AbsoluteUri) } else { $xaml = $xaml.Replace(' Source="{LOGO}"', '') }
$Win = [Windows.Markup.XamlReader]::Parse($xaml)
$U = @{}
foreach ($m in [regex]::Matches($xaml, 'x:Name="(\w+)"')) { $n = $m.Groups[1].Value; $o = $Win.FindName($n); if ($o) { $U[$n] = $o } }
$Recursos = $Win.Resources
function Pincel([string]$c) { New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString($c)) }

# ---------------------------------------------------------------- bordes cortados en diagonal (clip-path del diseño)
function Clip-Cortes($el) {
    $p = ([string]$el.Tag) -split ':'; $n = [double]$p[2]; $w = $el.ActualWidth; $h = $el.ActualHeight
    if ($w -le 0 -or $h -le 0) { return }
    $pts = switch ($p[1]) {
        'tlbr' { @($n,0, $w,0, $w,($h-$n), ($w-$n),$h, 0,$h, 0,$n) }
        'tl'   { @($n,0, $w,0, $w,$h, 0,$h, 0,$n) }
        'tr'   { @(0,0, ($w-$n),0, $w,$n, $w,$h, 0,$h) }
        'para' { @($n,0, $w,0, ($w-$n),$h, 0,$h) }
    }
    $s = "M"; for ($i = 0; $i -lt $pts.Count; $i += 2) { $s += [string]::Format($Inv, " {0:0.##},{1:0.##}", $pts[$i], $pts[$i + 1]) }
    $el.Clip = [Windows.Media.Geometry]::Parse("$s Z")
}
# ---------------------------------------------------------------- espaciado entre letras (letter-spacing del diseño)
function Set-Texto($tb, [string]$texto) { $tb.Inlines.Clear(); $tb.Inlines.Add((New-Object Windows.Documents.Run $texto)); Espaciar $tb }
function Espaciar($tb) {
    if (-not (([string]$tb.Tag) -match '^ls:(\d+(\.\d+)?)$')) { return }
    $ls = [double]::Parse($Matches[1], $Inv)
    $trozos = @()
    $local = { param($r, $prop) $v = $r.ReadLocalValue($prop); if ($v -ne [Windows.DependencyProperty]::UnsetValue) { $v } else { $null } }
    if ($tb.Inlines.Count) { foreach ($in in @($tb.Inlines)) { if ($in -is [Windows.Documents.Run]) {
        $trozos += ,@($in.Text, (& $local $in ([Windows.Documents.TextElement]::ForegroundProperty)), (& $local $in ([Windows.Documents.TextElement]::FontFamilyProperty)), (& $local $in ([Windows.Documents.TextElement]::FontSizeProperty))) } } }
    else { $trozos += ,@($tb.Text, $null, $null, $null) }
    $tb.Inlines.Clear()
    $todo = ($trozos | ForEach-Object { $_[0] }) -join ''
    $k = 0
    foreach ($t in $trozos) {
        foreach ($ch in $t[0].ToCharArray()) {
            $r = New-Object Windows.Documents.Run ([string]$ch); if ($t[1]) { $r.Foreground = $t[1] }; if ($t[2]) { $r.FontFamily = $t[2] }; if ($t[3]) { $r.FontSize = $t[3] }
            $tb.Inlines.Add($r); $k++
            if ($k -lt $todo.Length) { $b = New-Object Windows.Controls.Border; $b.Width = $ls; $tb.Inlines.Add((New-Object Windows.Documents.InlineUIContainer $b)) }
        }
    }
}
function Preparar-Arbol($nodo) {
    $pila = New-Object System.Collections.Stack; $pila.Push($nodo)
    while ($pila.Count) {
        $el = $pila.Pop()
        if ($el -is [Windows.FrameworkElement]) {
            $tag = [string]$el.Tag
            if ($tag -like 'cut:*') { $el.Add_SizeChanged({ param($s, $e) Clip-Cortes $s }) }
            if ($tag -like 'ls:*' -and $el -is [Windows.Controls.TextBlock]) { Espaciar $el }
        }
        if ($el -is [Windows.DependencyObject]) { foreach ($h in [Windows.LogicalTreeHelper]::GetChildren($el)) { if ($h -is [Windows.DependencyObject]) { $pila.Push($h) } } }
    }
}
Preparar-Arbol $Win

# ---------------------------------------------------------------- anillos (temperatura / CPU)
function Dibujar-Anillo($canvas, $fraccion, [string]$color, [string]$texto) {
    $canvas.Children.Clear()
    $pista = New-Object Windows.Shapes.Ellipse; $pista.Width = 100; $pista.Height = 100; $pista.Stroke = Pincel "#14275F"; $pista.StrokeThickness = 10
    [Windows.Controls.Canvas]::SetLeft($pista, 10); [Windows.Controls.Canvas]::SetTop($pista, 10); [void]$canvas.Children.Add($pista)
    if ($null -ne $fraccion -and $fraccion -gt 0) {
        $f = [math]::Min([double]$fraccion, 0.9999); $a = $f * 2 * [math]::PI
        $x = 60 + 50 * [math]::Sin($a); $y = 60 - 50 * [math]::Cos($a)
        $g = [Windows.Media.Geometry]::Parse([string]::Format($Inv, "M 60,10 A 50,50 0 {0} 1 {1:0.###},{2:0.###}", $(if ($f -gt 0.5) { 1 } else { 0 }), $x, $y))
        $arco = New-Object Windows.Shapes.Path; $arco.Data = $g; $arco.Stroke = Pincel $color; $arco.StrokeThickness = 10
        $arco.StrokeStartLineCap = 'Round'; $arco.StrokeEndLineCap = 'Round'; [void]$canvas.Children.Add($arco)
    }
    $t = New-Object Windows.Controls.TextBlock; $t.Text = $texto; $t.Width = 120; $t.TextAlignment = 'Center'
    $t.FontFamily = $Recursos["FMontX"]; $t.FontSize = 24; $t.Foreground = Pincel "#F5F3F3"
    [Windows.Controls.Canvas]::SetTop($t, 43); [void]$canvas.Children.Add($t)
}
function Mostrar-Mediciones($m) {
    foreach ($p in 'P2', 'P3') {
        if ($null -eq $m) { Dibujar-Anillo $U["${p}AnilloTemp"] 0 "#1944F1" "—"; Dibujar-Anillo $U["${p}AnilloCpu"] 0 "#3DDC84" "—"; continue }
        if ($null -ne $m.TempC) {
            $t = [double]$m.TempC
            $col = if ($t -ge 85) { "#E5484D" } elseif ($t -ge 75) { "#D2A75A" } else { "#1944F1" }
            Dibujar-Anillo $U["${p}AnilloTemp"] ($t / 100) $col "$([int]$t)°C"
            $est = if ($t -ge 85) { "MUY CALIENTE" } elseif ($t -ge 75) { "Caliente" } else { "Normal" }
            $U["${p}TempSub"].Text = if ($p -eq 'P3') { "$est · límite 75 °C" } else { $est }
        } else { Dibujar-Anillo $U["${p}AnilloTemp"] 0 "#1944F1" "—"; $U["${p}TempSub"].Text = "el box no la informa" }
        if ($null -ne $m.CpuPct) {
            $c = [double]$m.CpuPct
            Dibujar-Anillo $U["${p}AnilloCpu"] ($c / 100) $(if ($c -ge 50) { "#D2A75A" } else { "#3DDC84" }) "$([int]$c)%"
            $U["${p}CpuSub"].Text = if ($m.Nucleos) { "$($m.Nucleos) núcleos activos" } else { " " }
        } else { Dibujar-Anillo $U["${p}AnilloCpu"] 0 "#3DDC84" "—"; $U["${p}CpuSub"].Text = " " }
    }
}

# ================================================================== estado de la app
$App = @{
    Ip = ""; Modelo = ""; Motor = $null; Fase = "conectar"; Out = ""; Informe = ""; Rest = ""; EstadoRuta = ""
    PlanId = ""; Modulos = @(); Elegidos = @(); Pasos = [ordered]@{}; ModActual = ""; Terminado = $false; CodigoFin = $null
    MedAntes = $null; MedDespues = $null; BasuraAntes = $null; BasuraDespues = $null; Datos = $null; Perfil = ""; Reintento = $false
    EnDialogo = $false; Depuracion = $true; Contexto = @(); ContextoTitulo = ""; Pantalla = ""; Progreso = 0; Fallas = 0
}
$Tareas = New-Object System.Collections.ArrayList

# Módulos: id, nombre en el plan, nombre en "Optimizando" y en el resultado.
$ModInfo = [ordered]@{
    ajustes     = @{ Fila = "Velocidad: animaciones 0.5x + hora"; Res = "Velocidad: animaciones 0.5x + hora" }
    desinstalar = @{ Fila = "Limpieza: apps basura"; Res = "Limpieza de apps basura" }
    smarttube   = @{ Fila = "SmartTube"; Res = "SmartTube instalado" }
    flauncher   = @{ Fila = "FLauncher + fondo"; Res = "FLauncher" }
    arranque    = @{ Fila = "Arranque sin video (root)"; Res = "Arranque sin video" }
    reinicio    = @{ Fila = "Reinicio y verificación"; Res = "Reinicio y verificación" }
}
function Modulo-DePaso([string]$id) { if ($id -like 'desinstalar:*') { 'desinstalar' } elseif ($id -like 'flauncher*') { 'flauncher' } else { $id } }

# ================================================================== tareas en segundo plano (la ventana no se congela)
# Error interno de la app: se muestra corto y se guarda completo en salida\optitech_error.txt
function Error-App($e) {
    Agregar-Registro 'MAL' "Error de la app: $($e.Exception.Message)"
    try { Add-Content -Encoding UTF8 (Join-Path $Raiz "salida\optitech_error.txt") ("[{0:yyyy-MM-dd HH:mm:ss}] {1}`r`n{2}`r`n" -f (Get-Date), $e.Exception.Message, $e.ScriptStackTrace) } catch {}
}

function Nueva-UI {
    [hashtable]::Synchronized(@{
        Eventos = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
        Respuestas = New-Object 'System.Collections.Concurrent.ConcurrentDictionary[string,object]'
        Cerrando = $false; LogFile = $null })
}
# $Codigo corre en otro runspace con $TroyaUI, $Raiz y $Variables. Los eventos los atiende $AlEvento (en la ventana).
function Iniciar-Tarea([string]$Codigo, [hashtable]$Variables, [scriptblock]$AlEvento, [scriptblock]$AlTerminar) {
    $ui = Nueva-UI
    $rs = [runspacefactory]::CreateRunspace(); $rs.ApartmentState = 'STA'; $rs.ThreadOptions = 'ReuseThread'; $rs.Open()
    $rs.SessionStateProxy.SetVariable('TroyaUI', $ui); $rs.SessionStateProxy.SetVariable('Raiz', $Raiz)
    if ($Variables) { foreach ($k in $Variables.Keys) { $rs.SessionStateProxy.SetVariable($k, $Variables[$k]) } }
    $ps = [powershell]::Create(); $ps.Runspace = $rs; [void]$ps.AddScript($Codigo)
    $t = [pscustomobject]@{ PS = $ps; RS = $rs; H = $null; UI = $ui; AlEvento = $AlEvento; AlTerminar = $AlTerminar; Terminada = $false }
    $t.H = $ps.BeginInvoke()
    [void]$Tareas.Add($t)
    return $t
}
function Responder($t, $ev, $valor) { $t.UI.Respuestas[[string]$ev.Datos.Id] = $valor }
function Detener-Tarea($t) { if ($t -and -not $t.Terminada) { $t.UI.Cerrando = $true; try { [void]$t.PS.BeginStop($null, $null) } catch {} } }

$Timer = New-Object Windows.Threading.DispatcherTimer
$Timer.Interval = [TimeSpan]::FromMilliseconds(80)
$Timer.Add_Tick({
    if ($App.EnDialogo) { return }
    foreach ($t in @($Tareas)) {
        $ev = $null
        while (-not $App.EnDialogo -and $t.UI.Eventos.TryDequeue([ref]$ev)) {
            try { & $t.AlEvento $t $ev } catch { Error-App $_ }
        }
        if ($App.EnDialogo) { return }
        if (-not $t.Terminada -and $t.H.IsCompleted -and $t.UI.Eventos.IsEmpty) {
            $t.Terminada = $true; $res = $null
            try { $res = $t.PS.EndInvoke($t.H) } catch {}
            $errs = @($t.PS.Streams.Error | ForEach-Object { $_.ToString() })
            try { $t.PS.Dispose(); $t.RS.Dispose() } catch {}
            $Tareas.Remove($t)
            if ($t.AlTerminar) { try { & $t.AlTerminar $t $res $errs } catch { Error-App $_ } }
        }
    }
})
$Timer.Start()

# ================================================================== ventanas de confirmación (mismo estilo)
# $Botones: lista de @{ Texto; Valor; Estilo = 'azul'|'linea'|'oro'; Defecto; Cancelar }. Devuelve el Valor elegido.
function Dialogo {
    param([string]$Titulo, [string[]]$Cartel = @(), [string]$Texto = "", [string[]]$Lineas = @(), [object[]]$Botones,
          [string]$Tipo = "normal", [switch]$Vertical, [switch]$ConEntrada, [string]$Entrada = "", [string]$EntradaEtiqueta = "", $Duenio = $null)
    $color = switch ($Tipo) { 'alerta' { "#E5484D" } 'tv' { "#D2A75A" } 'seguridad' { "#B8893A" } default { "#1944F1" } }
    $ancho = if ($Tipo -eq 'tv') { 760 } else { 600 }
    $x = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
  WindowStyle="None" AllowsTransparency="True" Background="Transparent" ResizeMode="NoResize" SizeToContent="Height" Width="$ancho"
  ShowInTaskbar="False" WindowStartupLocation="CenterOwner" UseLayoutRounding="True">
  <Border x:Name="Marco" Tag="cut:tlbr:16" BorderBrush="$color" BorderThickness="1" Background="#0A1640" Padding="28,24">
    <StackPanel TextElement.FontFamily="$((Fuente 'Montserrat'))" TextElement.Foreground="#F5F3F3">
      <TextBlock x:Name="DTitulo" FontFamily="$((Fuente 'Cinzel'))" FontWeight="Bold" FontSize="$(if ($Tipo -eq 'tv') { 40 } else { 22 })" TextWrapping="Wrap" Foreground="$(if ($Tipo -eq 'tv') { '#E2BD78' } else { '#F5F3F3' })" Tag="ls:$(if ($Tipo -eq 'tv') { 6 } else { 3 })"/>
      <Border x:Name="DCartel" Margin="0,16,0,0" BorderBrush="#B8893A" BorderThickness="1" Background="#1FB8893A" Padding="18,14" Visibility="Collapsed"><StackPanel x:Name="DCartelLista"/></Border>
      <TextBlock x:Name="DTexto" Margin="0,14,0,0" FontSize="14" LineHeight="21" TextWrapping="Wrap" Visibility="Collapsed"/>
      <Border x:Name="DLineas" Margin="0,14,0,0" BorderBrush="#991944F1" BorderThickness="1" Background="#D902040E" Padding="14,10" Visibility="Collapsed">
        <ScrollViewer MaxHeight="260" VerticalScrollBarVisibility="Auto"><StackPanel x:Name="DLineasLista"/></ScrollViewer></Border>
      <StackPanel x:Name="DEntradaPanel" Margin="0,16,0,0" Visibility="Collapsed">
        <TextBlock x:Name="DEntradaEtiqueta" FontSize="12" FontWeight="Bold" Foreground="#D2A75A" Tag="ls:2"/>
        <TextBox x:Name="DEntrada" Margin="0,8,0,0" Height="48" Background="#02040E" BorderBrush="#1944F1" Foreground="#F5F3F3" CaretBrush="#F5F3F3" FontFamily="Consolas" FontSize="20" Padding="12,0" VerticalContentAlignment="Center"/>
      </StackPanel>
      <StackPanel x:Name="DBotones" Margin="0,22,0,0" Orientation="$(if ($Vertical) { 'Vertical' } else { 'Horizontal' })" HorizontalAlignment="$(if ($Vertical) { 'Stretch' } else { 'Right' })"/>
    </StackPanel>
  </Border>
</Window>
"@
    $dv = [Windows.Markup.XamlReader]::Parse($x)
    $C = @{}; foreach ($n in 'Marco','DTitulo','DCartel','DCartelLista','DTexto','DLineas','DLineasLista','DEntradaPanel','DEntradaEtiqueta','DEntrada','DBotones') { $C[$n] = $dv.FindName($n) }
    $C.DTitulo.Text = $Titulo
    if ($Cartel.Count) {
        $C.DCartel.Visibility = 'Visible'
        foreach ($l in $Cartel) { $tb = New-Object Windows.Controls.TextBlock; $tb.Text = $(if ($l) { $l } else { " " }); $tb.FontSize = $(if ($Tipo -eq 'tv') { 20 } else { 17 }); $tb.FontWeight = 'Bold'; $tb.TextWrapping = 'Wrap'; $tb.Foreground = Pincel "#E2BD78"; $tb.Margin = '0,2'; [void]$C.DCartelLista.Children.Add($tb) }
    }
    if ($Texto) { $C.DTexto.Visibility = 'Visible'; $C.DTexto.Text = $Texto }
    if ($Lineas.Count) {
        $C.DLineas.Visibility = 'Visible'
        foreach ($l in $Lineas) { $tb = New-Object Windows.Controls.TextBlock; $tb.Style = $Recursos["TerminalTexto"]; $tb.Text = $l; [void]$C.DLineasLista.Children.Add($tb) }
    }
    if ($ConEntrada) { $C.DEntradaPanel.Visibility = 'Visible'; $C.DEntradaEtiqueta.Text = $EntradaEtiqueta; $C.DEntrada.Text = $Entrada }
    try { $dv.Resources.MergedDictionaries.Add($Recursos) } catch {}
    $estado = @{ Valor = $null; Cancelar = $null; Defecto = $null }
    $i = 0
    foreach ($b in $Botones) {
        $btn = New-Object Windows.Controls.Button
        $btn.Style = $Recursos[$(switch ($b.Estilo) { 'azul' { 'BtnAzul' } 'oro' { 'BtnOro' } default { 'BtnLinea' } })]
        if ($b.Estilo -eq 'azul') { $btn.Tag = 'cut:para:14'; $btn.FontSize = 14; $btn.Padding = '24,14' } else { $btn.Padding = '20,13' }
        if ($b.Estilo -eq 'bronce') { $btn.Style = $Recursos['BtnAzul']; $btn.Background = Pincel "#B8893A"; $btn.Foreground = Pincel "#04081A"; $btn.FontSize = 14; $btn.Padding = '24,14' }
        $tb = New-Object Windows.Controls.TextBlock; $tb.Text = $b.Texto; $tb.Tag = 'ls:2'; $tb.TextWrapping = 'Wrap'; $tb.TextAlignment = 'Center'; $btn.Content = $tb
        if ($Vertical) { $btn.Margin = $(if ($i) { '0,10,0,0' } else { '0' }) } else { $btn.Margin = $(if ($i) { '12,0,0,0' } else { '0' }) }
        $btn.Add_Click({ param($s, $e) $estado.Valor = $s.DataContext; $estado.Listo = $true; [Windows.Window]::GetWindow($s).Close() }.GetNewClosure())
        $btn.DataContext = $b.Valor
        if ($b.Defecto) { $btn.IsDefault = $true; $estado.Defecto = $btn }
        if ($b.Cancelar) { $btn.IsCancel = $true; $estado.Cancelar = $b.Valor }
        [void]$C.DBotones.Children.Add($btn); $i++
    }
    Preparar-Arbol $dv
    $dv.Add_MouseLeftButtonDown({ param($s, $e) try { $s.DragMove() } catch {} })
    $dv.Add_ContentRendered({ param($s, $e) if ($C.DEntradaPanel.Visibility -eq 'Visible') { $C.DEntrada.Focus(); $C.DEntrada.SelectAll() } elseif ($estado.Defecto) { [void]$estado.Defecto.Focus() } }.GetNewClosure())
    $dv.Owner = $(if ($Duenio) { $Duenio } else { $Win })
    $App.EnDialogo = $true; $U.Velo.Visibility = 'Visible'
    try { [void]$dv.ShowDialog() } finally { $App.EnDialogo = $false; $U.Velo.Visibility = 'Collapsed' }
    if (-not $estado.Listo) { return $estado.Cancelar }
    if ($ConEntrada -and $estado.Valor -ne $estado.Cancelar) { return $C.DEntrada.Text.Trim() }
    return $estado.Valor
}
function Aviso-App([string]$Titulo, [string]$Texto, [string[]]$Lineas = @(), [string]$Tipo = "normal") {
    [void](Dialogo -Titulo $Titulo -Texto $Texto -Lineas $Lineas -Tipo $Tipo -Botones @(@{ Texto = "ENTENDIDO"; Valor = $true; Estilo = 'azul'; Defecto = $true; Cancelar = $true }))
}
function Confirmar-App([string]$Titulo, [string]$Texto, [string]$Si = "SÍ", [string]$No = "NO", $PorDefecto = $true, [string]$Tipo = "normal", [string[]]$Cartel = @(), [string[]]$Lineas = @()) {
    $b = @(@{ Texto = $No; Valor = $false; Estilo = 'linea'; Cancelar = $true; Defecto = ($PorDefecto -eq $false) },
           @{ Texto = $Si; Valor = $true; Estilo = $(if ($Tipo -eq 'seguridad') { 'bronce' } else { 'azul' }); Defecto = ($PorDefecto -ne $false) })
    return [bool](Dialogo -Titulo $Titulo -Texto $Texto -Cartel $Cartel -Lineas $Lineas -Tipo $Tipo -Botones $b)
}

# ================================================================== pantalla "ELEGIR APPS" (el técnico elige qué quitar u ocultar)
# Grupos con casillas: basura (tildadas), del fabricante (con aviso del instalador), útiles y del cliente (sin tildar; las útiles y las del cliente piden confirmación extra),
# protegidas (grisadas) y de sistema (solo ocultar en FLauncher). Devuelve la lista de paquetes elegidos.
function Elegir-AppsVentana($d) {
    $apps = @($d.Apps)
    $x = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
  WindowStyle="None" AllowsTransparency="True" Background="Transparent" ResizeMode="NoResize" Width="1060" Height="720"
  ShowInTaskbar="False" WindowStartupLocation="CenterOwner" UseLayoutRounding="True">
  <Border Tag="cut:tlbr:16" BorderBrush="#1944F1" BorderThickness="1" Background="#0A1640" Padding="28,22">
    <DockPanel TextElement.FontFamily="$((Fuente 'Montserrat'))" TextElement.Foreground="#F5F3F3">
      <StackPanel DockPanel.Dock="Top">
        <TextBlock x:Name="ETitulo" FontFamily="$((Fuente 'Cinzel'))" FontWeight="Bold" FontSize="26" Tag="ls:4" Text="ELEGIR APPS"/>
        <TextBlock Margin="0,8,0,0" FontSize="13" TextWrapping="Wrap" Foreground="#B9BFD3" Text="Tildá las apps a QUITAR (se guarda una copia del APK y se pueden reinstalar con restaurar.bat). Las de sistema solo se pueden OCULTAR en FLauncher. Las grisadas están protegidas."/>
      </StackPanel>
      <DockPanel DockPanel.Dock="Bottom" Margin="0,16,0,0" LastChildFill="False">
        <TextBlock x:Name="EResumen" DockPanel.Dock="Left" VerticalAlignment="Center" FontSize="13" Foreground="#E2BD78"/>
        <Button x:Name="EConfirmar" DockPanel.Dock="Right" Margin="12,0,0,0" Padding="24,14" FontSize="14"/>
        <Button x:Name="ENinguna" DockPanel.Dock="Right" Padding="20,13"/>
      </DockPanel>
      <Border Margin="0,14,0,0" BorderBrush="#991944F1" BorderThickness="1" Background="#D902040E" Padding="14,10">
        <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="ELista"/></ScrollViewer>
      </Border>
    </DockPanel>
  </Border>
</Window>
"@
    $w = [Windows.Markup.XamlReader]::Parse($x)
    try { $w.Resources.MergedDictionaries.Add($Recursos) } catch {}
    $E = @{}; foreach ($n in 'ETitulo', 'EResumen', 'EConfirmar', 'ENinguna', 'ELista') { $E[$n] = $w.FindName($n) }
    $E.EConfirmar.Style = $Recursos['BtnAzul']; $E.EConfirmar.Tag = 'cut:para:14'
    $E.ENinguna.Style = $Recursos['BtnLinea']; $E.ENinguna.Content = "NO QUITAR NI OCULTAR NADA"
    $estado = @{ Listo = $false; Cajas = @() }
    $actualizar = {
        $q = @($estado.Cajas | Where-Object { $_.IsChecked -and $_.DataContext.accion -eq 'quitar' }).Count
        $o = @($estado.Cajas | Where-Object { $_.IsChecked -and $_.DataContext.accion -eq 'ocultar' }).Count
        $E.EResumen.Text = "Quitar: $q · Ocultar en FLauncher: $o"
        $tb = New-Object Windows.Controls.TextBlock; $tb.Tag = 'ls:2'; $tb.Text = $(if ($q + $o) { "CONFIRMAR ($($q + $o))" } else { "CONFIRMAR (NINGUNA)" }); $E.EConfirmar.Content = $tb
    }
    $grupos = $d.Grupos
    foreach ($g in @('basura', 'iptv', 'fabrica', 'recomendada', 'cliente', 'protegida', 'sistema')) {
        $items = @($apps | Where-Object { $_.grupo -eq $g }); if (-not $items.Count) { continue }
        $h = New-Object Windows.Controls.TextBlock; $h.Text = ([string]$grupos.$g).ToUpper() + "  ($($items.Count))"; $h.FontSize = 13; $h.FontWeight = 'Bold'; $h.Margin = '0,10,0,6'
        $h.Foreground = Pincel $(switch ($g) { 'basura' { "#E2BD78" } 'iptv' { "#C9A2FF" } 'recomendada' { "#F5F3F3" } 'cliente' { "#3DDC84" } 'protegida' { "#6B7393" } default { "#8FA8FF" } })
        [void]$E.ELista.Children.Add($h)
        foreach ($a in $items) {
            $chk = New-Object Windows.Controls.CheckBox; $chk.Style = $Recursos["Chk"]; $chk.Margin = '0,0,0,6'
            $chk.IsChecked = [bool]$a.marcado; $chk.IsEnabled = [bool]$a.elegible; $chk.DataContext = $a
            $gr = New-Object Windows.Controls.Grid
            foreach ($wd in '*', '90', '110', '260') { $c = New-Object Windows.Controls.ColumnDefinition; $c.Width = $wd; $gr.ColumnDefinitions.Add($c) }
            $t1 = New-Object Windows.Controls.TextBlock; $t1.TextTrimming = 'CharacterEllipsis'; $t1.FontSize = 13
            $r1 = New-Object Windows.Documents.Run $a.nombre; $r1.FontWeight = 'Bold'; $t1.Inlines.Add($r1)
            $r2 = New-Object Windows.Documents.Run "  $($a.paquete)"; $r2.Foreground = Pincel "#B9BFD3"; $r2.FontFamily = 'Consolas'; $t1.Inlines.Add($r2)
            if ($a.accion -eq 'ocultar') { $r3 = New-Object Windows.Documents.Run "  · OCULTAR"; $r3.Foreground = Pincel "#8FA8FF"; $t1.Inlines.Add($r3) }
            $t1.ToolTip = (@($a.que_es, $a.motivo) | Where-Object { $_ }) -join "`n"
            $cols = @($(if ($null -ne $a.tamano_mb) { "$($a.tamano_mb) MB" } else { "? MB" }), $(if ($a.instalada) { $a.instalada } else { "fecha ?" }), [string]$a.instalador)
            [void]$gr.Children.Add($t1); $k = 1
            foreach ($cv in $cols) { $tc = New-Object Windows.Controls.TextBlock; $tc.Text = $cv; $tc.FontSize = 12; $tc.Foreground = Pincel "#B9BFD3"; $tc.TextTrimming = 'CharacterEllipsis'; $tc.Margin = '8,0,0,0'; $tc.ToolTip = $cv; [Windows.Controls.Grid]::SetColumn($tc, $k); [void]$gr.Children.Add($tc); $k++ }
            if ($a.aviso -and $a.elegible) {
                $sp = New-Object Windows.Controls.StackPanel; [void]$sp.Children.Add($gr)
                $ta = New-Object Windows.Controls.TextBlock; $ta.Text = $a.aviso; $ta.FontSize = 12; $ta.TextWrapping = 'Wrap'; $ta.Foreground = Pincel "#E2BD78"; $ta.Margin = '0,2,0,0'
                [void]$sp.Children.Add($ta); $chk.Content = $sp
            } else { $chk.Content = $gr }
            if (-not $a.elegible) { $chk.Opacity = 0.45; $chk.ToolTip = $a.motivo }
            $chk.Add_Checked({ param($s, $evt)   # (no $e: taparía a $E, PowerShell no distingue mayúsculas)
                $ap = $s.DataContext
                if ($ap.grupo -eq 'cliente' -and -not $estado.Cargando) {
                    $ok = Dialogo -Titulo "LA INSTALÓ EL CLIENTE" -Texto "$($ap.nombre) ($($ap.paquete)) la instaló el cliente ($($ap.motivo))$(if ($ap.recomendada) { ' y es una app útil' }). ¿Seguro que la querés quitar?" -Tipo 'alerta' -Duenio $w `
                        -Botones @(@{ Texto = "NO"; Valor = $false; Estilo = 'linea'; Cancelar = $true; Defecto = $true }, @{ Texto = "SÍ, QUITARLA"; Valor = $true; Estilo = 'azul' })
                    $App.EnDialogo = $true
                    if (-not $ok) { $s.IsChecked = $false }
                } elseif ($ap.grupo -eq 'recomendada' -and -not $estado.Cargando) {
                    $ok = Dialogo -Titulo "ES UNA APP ÚTIL" -Texto "$($ap.nombre) ($($ap.paquete)) es una app útil, ¿seguro que la querés quitar? Antes se guarda una copia del APK." -Tipo 'alerta' -Duenio $w `
                        -Botones @(@{ Texto = "NO, DEJARLA"; Valor = $false; Estilo = 'linea'; Cancelar = $true; Defecto = $true }, @{ Texto = "SÍ, QUITARLA"; Valor = $true; Estilo = 'azul' })
                    $App.EnDialogo = $true
                    if (-not $ok) { $s.IsChecked = $false }
                }
                & $actualizar })
            $chk.Add_Unchecked({ & $actualizar })
            $estado.Cajas += $chk
            [void]$E.ELista.Children.Add($chk)
        }
    }
    & $actualizar
    $E.EConfirmar.Add_Click({ $estado.Listo = $true; $w.Close() })
    $E.ENinguna.Add_Click({ foreach ($c in $estado.Cajas) { $estado.Cargando = $true; $c.IsChecked = $false }; $estado.Listo = $true; $w.Close() })
    Preparar-Arbol $w
    $w.Add_MouseLeftButtonDown({ param($s, $e) try { $s.DragMove() } catch {} })
    $w.Owner = $Win
    $App.EnDialogo = $true; $U.Velo.Visibility = 'Visible'
    try { [void]$w.ShowDialog() } finally { $App.EnDialogo = $false; $U.Velo.Visibility = 'Collapsed' }
    if (-not $estado.Listo) { return @() }
    @($estado.Cajas | Where-Object { $_.IsChecked -and $_.IsEnabled } | ForEach-Object { $_.DataContext.paquete })
}

# Las preguntas del motor (las S/N de la consola) llegan como eventos y se contestan con estas ventanas.
function Atender-Pregunta($t, $ev) {
    $d = $ev.Datos
    switch ($ev.Tipo) {
        'pregunta' {
            if ($d.Cartel) {
                $r = Confirmar-App -Titulo $d.Titulo -Cartel @($d.Cartel) -Texto "$($d.Detalle)`n`n$($d.Texto)" -PorDefecto $d.PorDefecto
            } else {
                # Contexto: lo que la consola mostraba justo antes de la pregunta (por ejemplo, la lista de apps a quitar)
                $ctx = @($App.Contexto | Select-Object -Last 8)
                $titulo = if ($App.ContextoTitulo) { $App.ContextoTitulo.ToUpper() } else { "CONFIRMAR" }
                if ($d.Detalle) { $ctx += $d.Detalle }
                $r = Confirmar-App -Titulo $titulo -Texto $d.Texto -Lineas $ctx -PorDefecto $d.PorDefecto
            }
            $App.Contexto = @()
            Responder $t $ev $r; return $true
        }
        'elegir' {
            $b = @(); $n = 0
            foreach ($o in $d.Opciones) { $n++; $b += @{ Texto = $o.ToUpper(); Valor = $n; Estilo = $(if ($n -eq 1) { 'azul' } else { 'linea' }); Defecto = ($n -eq 1); Cancelar = ($n -eq $d.Opciones.Count) } }
            $r = Dialogo -Titulo "CORRIDA ANTERIOR" -Texto $d.Titulo -Lineas @($d.Lineas) -Botones $b -Vertical
            if ($r -eq 1) { $App.Reintento = $true }      # "Reintentar solo lo que falló": sin diagnóstico ni plan
            if ($null -eq $r) { $r = $d.Opciones.Count }
            Responder $t $ev $r; return $true
        }
        'superuser' {
            $b = @(@{ Texto = "SEGUIR SIN ROOT"; Valor = $false; Estilo = 'linea'; Cancelar = $true },
                   @{ Texto = "YA LO ACEPTÉ · PROBAR DE NUEVO"; Valor = $true; Estilo = 'azul'; Defecto = $true })
            $r = Dialogo -Titulo "MIRÁ LA TV" -Tipo 'tv' -Cartel @("Aceptá el cartel de Superuser.", "Marcá 'Recordar' / 'Siempre' y elegí 'Permitir'.") `
                 -Texto "Si no aparece nada: abrí la app Superuser en el box y permití 'shell' / 'com.android.shell'. Intento $($d.Intento) de $($d.Maximo)." `
                 -Lineas @("Respuesta de su: $($d.Respuesta)") -Botones $b
            Responder $t $ev ([bool]$r); return $true
        }
        'elegir-apps' {
            $r = Elegir-AppsVentana $d
            Responder $t $ev @($r); return $true
        }
        'esperar' {
            [void](Dialogo -Titulo "ESPERANDO AL CLIENTE" -Texto $d.Texto -Botones @(@{ Texto = "LISTO, TERMINÓ"; Valor = $true; Estilo = 'azul'; Defecto = $true }))
            Responder $t $ev $true; return $true
        }
    }
    return $false
}

# ================================================================== registro en vivo
function Linea-Terminal([string]$Nivel, [string]$Texto, [Windows.Controls.Panel]$Destino, [int]$Tam = 12) {
    $tb = New-Object Windows.Controls.TextBlock; $tb.Style = $Recursos["TerminalTexto"]; $tb.FontSize = $Tam
    $pre = @{ OK = @("[OK] ", "#3DDC84"); AVISO = @("[!]  ", "#D2A75A"); MAL = @("[!!] ", "#FF8A8E"); CURSO = @("[..] ", "#D2A75A"); TITULO = @("== ", "#DCE3FD") }[$Nivel]
    if ($pre) { $r = New-Object Windows.Documents.Run $pre[0]; $r.Foreground = Pincel $pre[1]; $tb.Inlines.Add($r) }
    $r2 = New-Object Windows.Documents.Run $Texto
    if ($Nivel -eq 'TITULO') { $r2.Foreground = Pincel "#DCE3FD"; $r2.FontWeight = 'Bold' }
    $tb.Inlines.Add($r2)
    [void]$Destino.Children.Add($tb)
    return $tb
}
function Agregar-Registro([string]$Nivel, [string]$Texto) {
    if (-not $Texto.Trim()) { return }
    [void](Linea-Terminal $Nivel $Texto.Trim() $U.Registro)
    while ($U.Registro.Children.Count -gt 400) { $U.Registro.Children.RemoveAt(0) }
    $U.RegistroScroll.ScrollToEnd()
}

# ================================================================== navegación
function Ir-A([string]$p) {
    foreach ($x in 'P1', 'P2', 'P3', 'P4', 'P5') { $U[$x].Visibility = $(if ($x -eq $p) { 'Visible' } else { 'Collapsed' }) }
    foreach ($x in 'NavConectar', 'NavEstado', 'NavResultado', 'BtnVolver', 'BtnPieVolver') { $U[$x].Visibility = 'Collapsed' }
    $U.PieIzq.Visibility = 'Visible'
    $verde = $p -eq 'P4'
    $U.Encabezado.BorderBrush = Pincel $(if ($verde) { "#8C3DDC84" } else { "#991944F1" })
    $U.ResplandorColor.Color = [Windows.Media.ColorConverter]::ConvertFromString($(if ($verde) { "#383DDC84" } else { "#591944F1" }))
    $U.ResplandorFin.Color = [Windows.Media.ColorConverter]::ConvertFromString($(if ($verde) { "#003DDC84" } else { "#001944F1" }))
    $U.Contenido.Margin = $(if ($p -eq 'P2') { '0,18,0,18' } elseif ($p -eq 'P5') { '0,20,0,20' } else { '0,20,0,20' })
    $mod = ($App.Modelo).ToUpper()
    switch ($p) {
        'P1' { Titulo-Enc "optiTECH " "//" " TV BOX" "#D2A75A"; $U.NavConectar.Visibility = 'Visible'; Set-Texto $U.PieIzq "PASO 1 DE 4 · CONECTAR" }
        'P2' { Titulo-Enc "DIAGNÓSTICO " "//" " $(if ($mod) { $mod } else { 'TV BOX' })" "#D2A75A"; $U.NavEstado.Visibility = 'Visible'
               $U.PieIzq.Visibility = 'Collapsed'; $U.BtnPieVolver.Visibility = 'Visible'; Set-Texto $U.PieVolverTexto "← PASO 2 DE 4 · DIAGNÓSTICO" }
        'P3' { Titulo-Enc "optiTECH " "//" " TV BOX" "#D2A75A"; $U.NavEstado.Visibility = 'Visible'; Set-Texto $U.PieIzq "JUEGOS Y ROMS PROTEGIDOS · SD SOLO LECTURA" }
        'P4' { $U.NavResultado.Visibility = 'Visible'; Set-Texto $U.PieIzq "PASO 4 DE 4 · RESULTADO" }
        'P5' { Titulo-Enc "HERRAMIENTAS" "" "" "#D2A75A"; $U.BtnVolver.Visibility = 'Visible'; Pie-Herramientas }
    }
    $App.Pantalla = $p
}
function Titulo-Enc([string]$a, [string]$sep, [string]$b, [string]$colorSep) {
    $U.TituloTb.Inlines.Clear()
    foreach ($par in @(@($a, $null), @($sep, $colorSep), @($b, $null))) {
        if (-not $par[0]) { continue }
        $r = New-Object Windows.Documents.Run $par[0]; if ($par[1]) { $r.Foreground = Pincel $par[1] }
        # "optiTECH" con sus minúsculas: Cinzel solo tiene mayúsculas, así que el nombre va en Montserrat
        if ($par[0].Trim() -ceq 'optiTECH') { $r.FontFamily = $Recursos["FMontX"]; $r.FontSize = 25 }
        $U.TituloTb.Inlines.Add($r)
    }
    Espaciar $U.TituloTb
}
function Pie-Herramientas {
    if ($App.Ip -and $App.Modelo) { Set-Texto $U.PieIzq "CONECTADO · $($App.Modelo.ToUpper()) · $($App.Ip)" }
    else { Set-Texto $U.PieIzq "SIN BOX CONECTADO · AL USAR UNA HERRAMIENTA TE PIDO LA IP" }
}
function Nav-Estado([string]$texto) { $U.NavEstadoTexto.Text = $texto }

# ================================================================== pantalla 1: conectar
function Cargar-Corridas {
    $U.Corridas.Children.Clear()
    $l = @(Buscar-Corridas $Salida | Select-Object -First 4)
    if (-not $l.Count) { [void](Linea-Terminal 'INFO' "(todavía no hay corridas en salida\)" $U.Corridas); return }
    foreach ($c in $l) {
        $e = $c.Estado; $f = @(Pasos-AReintentar $e).Count
        $mod = if ($e.box.modelo) { $e.box.modelo } else { "box" }
        if ($f) { [void](Linea-Terminal 'MAL' "$mod · $f paso$(if ($f -ne 1) {'s'}) $(if ($f -ne 1) {'fallaron'} else {'falló'})" $U.Corridas) }
        else { [void](Linea-Terminal 'OK' "$mod · $((Fecha-Corta $e.creado) -replace '^(\d\d/\d\d)/\d{4}', '$1')" $U.Corridas) }
    }
}
function Mostrar-Ayuda($err) {
    $U.AyudaLista.Children.Clear()
    $tit = New-Object Windows.Controls.TextBlock; $tit.Text = $err.Titulo; $tit.FontWeight = 'Bold'; $tit.FontSize = 15; $tit.Foreground = Pincel "#FF8A8E"; $tit.TextWrapping = 'Wrap'
    [void]$U.AyudaLista.Children.Add($tit)
    $n = 0; foreach ($l in $err.Lineas) { $n++; $x = Linea-Terminal 'INFO' $(if ($err.Resultado -eq 'sin-adb') { "$n) $l" } else { "· $l" }) $U.AyudaLista; $x.Foreground = Pincel "#F5F3F3" }
    if ($err.Resultado -eq 'sin-adb') { [void](Linea-Terminal 'INFO' "Guía: GUIA_TECNICOS.html > 'Responde pero el puerto 5555 está cerrado'." $U.AyudaLista) }
    foreach ($bl in (Textos-AyudaConexion)) {
        $h = New-Object Windows.Controls.TextBlock; $h.Text = $bl.Titulo.ToUpper(); $h.Margin = '0,12,0,4'; $h.FontSize = 12; $h.FontWeight = 'Bold'; $h.Foreground = Pincel "#D2A75A"; $h.TextWrapping = 'Wrap'
        [void]$U.AyudaLista.Children.Add($h)
        $n = 0; foreach ($l in $bl.Lineas) { $n++; [void](Linea-Terminal 'INFO' "$n) $l" $U.AyudaLista) }
    }
    $U.LogoGrande.Visibility = 'Collapsed'; $U.TituloConectar.Visibility = 'Collapsed'; $U.Ayuda.Visibility = 'Visible'
}
function Ocultar-Ayuda { $U.Ayuda.Visibility = 'Collapsed'; $U.LogoGrande.Visibility = 'Visible'; $U.TituloConectar.Visibility = 'Visible' }
function Bloquear-Conexion([bool]$b) { foreach ($x in 'BtnConectar', 'BtnBuscar', 'IpBox', 'BtnReintentarP1', 'BtnHerramientas') { $U[$x].IsEnabled = -not $b } }
function Ip-Valida([string]$ip) { $ip -match '^\d{1,3}(\.\d{1,3}){3}$' -and -not (@($ip.Split('.') | Where-Object { [int]$_ -gt 255 }).Count) }

# ================================================================== motor: optimizar.ps1 --app en segundo plano
function Reiniciar-Corrida {
    $App.Out = ""; $App.Informe = ""; $App.Rest = ""; $App.EstadoRuta = ""; $App.PlanId = ""; $App.Modulos = @(); $App.Elegidos = @()
    $App.Pasos = [ordered]@{}; $App.ModActual = ""; $App.Terminado = $false; $App.CodigoFin = $null; $App.MedAntes = $null; $App.MedDespues = $null
    $App.BasuraAntes = $null; $App.BasuraDespues = $null; $App.Datos = $null; $App.Perfil = ""; $App.Reintento = $false; $App.Depuracion = $true
    $U.Registro.Children.Clear(); $U.Modulos.Children.Clear(); $U.Ficha.Children.Clear(); $U.Filas.Children.Clear()
    foreach ($x in 'P2Android', 'P2Ram', 'P2Root', 'P2Juegos', 'P3Android', 'P3Ram', 'P3Amenazas') { $U[$x].Text = "—" }
    foreach ($x in 'P2AndroidSub', 'P2RamSub', 'P2RootSub', 'P2JuegosSub', 'P3AndroidSub', 'P3RamSub', 'P3AmenazasSub') { $U[$x].Text = " " }
    $U.P2AmenazaPkg.Text = "analizando..."; $U.P2AmenazaTexto.Text = ""
    $U.BtnEjecutar.IsEnabled = $false; Set-Texto $U.BtnEjecutarTexto "DIAGNOSTICANDO..."; $U.BtnInformeP2.IsEnabled = $false
    $U.BtnVerResultado.IsEnabled = $false; $U.Cursor.Visibility = 'Visible'
    Mostrar-Mediciones $null; $U.P2TempSub.Text = "midiendo..."; $U.P2CpuSub.Text = "midiendo..."
    Progreso 0
}
function Iniciar-Motor([string]$Ip, [string]$Corrida = "") {
    Reiniciar-Corrida
    $App.Ip = $Ip; $App.Reintento = [bool]$Corrida
    $argsMotor = @("--app", "--ip", $Ip); if ($Corrida) { $argsMotor += @("--corrida", $Corrida) }
    Bloquear-Conexion $true
    $U.EstadoConexion.Foreground = Pincel "#B9BFD3"
    $U.EstadoConexion.Text = if ($Corrida) { "Conectando con $Ip para reintentar lo que falló..." } else { "Conectando con $Ip... (puede tardar unos segundos)" }
    $codigo = '$ErrorActionPreference = "Continue"; & (Join-Path $Raiz "optimizar.ps1") @ArgsMotor'
    $App.Motor = Iniciar-Tarea $codigo @{ ArgsMotor = $argsMotor } { param($t, $ev) Evento-Motor $t $ev } { param($t, $res, $errs) Fin-Motor $t $res $errs }
}
function Evento-Motor($t, $ev) {
    if (Atender-Pregunta $t $ev) { return }
    $d = $ev.Datos
    switch ($ev.Tipo) {
        'log' {
            $niv = switch ($d.Nivel) { 'OK' { 'OK' } 'AVISO' { 'AVISO' } 'MAL' { 'MAL' } 'TITULO' { 'TITULO' } default { 'INFO' } }
            Agregar-Registro $niv $d.Texto
            if ($d.Nivel -eq 'TITULO') { $App.ContextoTitulo = $d.Texto; $App.Contexto = @() }
            elseif ($d.Texto.Trim()) { $App.Contexto = @($App.Contexto) + @("$(@{ OK = '[OK] '; AVISO = '[!]  '; MAL = '[!!] ' }[$d.Nivel])$($d.Texto.Trim())") }
            if ($App.Pantalla -eq 'P1' -and $d.Nivel -in 'OK', 'AVISO', 'MAL', 'TITULO') { $U.EstadoConexion.Text = $d.Texto }
        }
        'autorizar' { $U.EstadoConexion.Foreground = Pincel "#E2BD78"; $U.EstadoConexion.Text = "MIRÁ LA TV: aceptá 'Permitir depuración' (marcá 'Permitir siempre desde esta computadora')." }
        'error-conexion' { Mostrar-Ayuda $d }
        'ip' { $App.Ip = $d.Ip; $U.IpBox.Text = $d.Ip }
        'medicion' {
            if ($d.Cuando -eq 'antes') {
                $App.MedAntes = $d.Datos; Mostrar-Mediciones $d.Datos
                if (-not $App.Reintento) { Ir-A 'P2'; Nav-Estado "$($App.Ip) · ONLINE · DIAGNOSTICANDO..." }
            } else { $App.MedDespues = $d.Datos; $App.BasuraAntes = $d.BasuraAntes; $App.BasuraDespues = $d.BasuraDespues }
        }
        'diagnostico' { $App.Informe = $d.Informe; $App.Out = $d.Carpeta; Cargar-Diagnostico }
        'plan' { Mostrar-Plan $t $ev }
        'estado' {
            $App.EstadoRuta = $d.Ruta; $App.Out = Split-Path $d.Ruta; if (-not $App.Informe) { $App.Informe = Join-Path $App.Out "informe" }
            foreach ($p in @($d.Estado.pasos)) { $App.Pasos[$p.id] = [pscustomobject]@{ Estado = $p.estado; Nombre = $p.nombre; Error = $p.error; Detalle = $p.detalle } }
            if ($d.Estado.box.modelo -and -not $App.Modelo) { $App.Modelo = $d.Estado.box.modelo }
            if ($d.Reintentar) {
                # Reintento: solo los módulos de los pasos a reintentar
                $App.Elegidos = @($d.Reintentar | ForEach-Object { Modulo-DePaso $_ } | Select-Object -Unique)
                if (-not $App.Datos) { Cargar-Diagnostico }
                Ir-A 'P3'; Armar-Filas
            }
            Nav-Estado "$($App.Modelo.ToUpper()) · $($App.Ip) · ONLINE"
            Actualizar-Filas
        }
        'modulo' { $App.ModActual = $d.Id; if ($App.Elegidos -notcontains $d.Id) { $App.Elegidos += $d.Id; Armar-Filas }; Actualizar-Filas }
        'paso' { $App.Pasos[$d.Id] = [pscustomobject]@{ Estado = $d.Estado; Nombre = $d.Nombre; Error = $d.Error; Detalle = $d.Detalle }; Actualizar-Filas }
        'fin' { $App.CodigoFin = $d.Codigo; if ($d.Carpeta) { $App.Out = $d.Carpeta }; if ($d.Informe) { $App.Informe = $d.Informe }; if ($d.Restaurar) { $App.Rest = $d.Restaurar }; if ($d.EstadoRuta) { $App.EstadoRuta = $d.EstadoRuta } }
    }
}
function Fin-Motor($t, $res, $errs) {
    $App.Motor = $null
    Bloquear-Conexion $false
    foreach ($e in $errs) { Agregar-Registro 'MAL' $e }
    $huboCambios = $App.Pasos.Count -gt 0
    if ($huboCambios -and $App.Pantalla -in 'P3', 'P2') {
        $App.Terminado = $true; $App.ModActual = ""; Actualizar-Filas; Progreso 100
        $U.Cursor.Visibility = 'Collapsed'; $U.BtnVerResultado.IsEnabled = $true
        Agregar-Registro 'OK' "Terminado. Tocá VER RESULTADO."
        Armar-Resultado
        return
    }
    # Sin cambios: se canceló, no conectó o terminó antes del plan
    Ir-A 'P1'; Cargar-Corridas
    if ($U.Ayuda.Visibility -ne 'Visible') {
        $U.EstadoConexion.Foreground = Pincel $(if ($App.CodigoFin -eq 0) { "#3DDC84" } else { "#FF8A8E" })
        $U.EstadoConexion.Text = if ($App.CodigoFin -eq 0) { "No se cambió nada en el box." } elseif ($errs.Count) { "Se cortó: $($errs[0])" } else { "No se pudo seguir: mirá el registro en salida\ (log.txt)." }
    }
}

# ---------------------------------------------------------------- pantalla 2: diagnóstico y plan
function Gb([double]$mb) { if ($mb -ge 900) { $g = $mb / 1024; if ([math]::Abs($g - [math]::Round($g)) -lt 0.05) { "$([math]::Round($g)) GB" } else { ($g.ToString("0.0", $Inv)) + " GB" } } else { "$([int]$mb) MB" } }
function Cargar-Diagnostico {
    $f = Join-Path $App.Informe "datos.json"
    if (-not (Test-Path $f)) { return }
    try { $D = Get-Content -Raw -Encoding UTF8 $f | ConvertFrom-Json } catch { return }
    $App.Datos = $D
    if ($D.modelo) { $App.Modelo = $D.modelo }
    if ($App.Pantalla -eq 'P2') { Titulo-Enc "DIAGNÓSTICO " "//" " $($App.Modelo.ToUpper())" "#D2A75A" }
    # Android real vs lo que dice
    $real = ([string]$D.android_real -split '\.')[0..1] -join '.'
    $dice = ([string]$D.android_dice -split '\.')[0..1] -join '.'
    $U.P2Android.Text = $real; $U.P3Android.Text = $real
    $sub = if ($D.android_falso) { "dice $dice" } else { "original" }
    $U.P2AndroidSub.Text = $sub; $U.P3AndroidSub.Text = $sub
    $U.P2AndroidSub.Foreground = Pincel $(if ($D.android_falso) { "#E2BD78" } else { "#3DDC84" }); $U.P3AndroidSub.Foreground = $U.P2AndroidSub.Foreground
    # RAM
    $ramReal = if ($D.ram_inflada -and $D.ram_comercial_mb) { Gb $D.ram_comercial_mb } else { Gb $D.ram_real_mb }
    $U.P2Ram.Text = $ramReal; $U.P3Ram.Text = $ramReal
    $sub = if ($D.ram_inflada) { "dice $(Gb $D.ram_dice_mb)" } else { "la que anuncia" }
    $U.P2RamSub.Text = $sub; $U.P3RamSub.Text = $sub
    $U.P2RamSub.Foreground = Pincel $(if ($D.ram_inflada) { "#E2BD78" } else { "#3DDC84" }); $U.P3RamSub.Foreground = $U.P2RamSub.Foreground
    # Root y juegos
    $U.P2Root.Text = if ($D.root) { "SÍ" } else { "NO" }; $U.P2RootSub.Text = if ($D.root) { "de fábrica" } else { "sin root" }
    $nj = @($D.juegos_apps).Count + @($D.juegos_carpetas).Count
    $U.P2Juegos.Text = "$nj"; $U.P2JuegosSub.Text = if ($nj) { "protegidos" } else { "no detectados" }
    $U.P2JuegosSub.Foreground = Pincel $(if ($nj) { "#3DDC84" } else { "#B9BFD3" })
    # Amenazas de fábrica: si hay malware dentro del firmware, se muestra ese (es lo que no se puede quitar)
    $graves = @($D.hallazgos | Where-Object { $_.sev -in 'ALTA', 'CONOCIDO' })
    $fw = @($D.malware_firmware)
    $pk = if ($fw.Count) { $fw } else { @($graves | ForEach-Object { $_.paquete -split ',' } | Where-Object { $_ -match '^[\w.]+$' } | Sort-Object -Unique) }
    if (-not $pk.Count -and $graves.Count) { $pk = @($graves | ForEach-Object { $_.paquete } | Sort-Object -Unique) }
    $U.P3Amenazas.Text = "$($pk.Count)"
    if ($graves.Count) {
        $U.P2Amenaza.BorderBrush = Pincel "#E5484D"; $U.P2Amenaza.Background = Pincel "#1AE5484D"; $U.P2AmenazaTitulo.Foreground = Pincel "#FF8A8E"
        Set-Texto $U.P2AmenazaTitulo $(if ($fw.Count) { "AMENAZA DE FÁBRICA" } else { "AMENAZA DETECTADA" })
        $U.P2AmenazaPkg.Text = ($pk | Select-Object -First 2) -join "`n"; if ($pk.Count -gt 2) { $U.P2AmenazaPkg.Text += "`n+ $($pk.Count - 2) más" }
        $rec = switch ([int]$D.nivel) {
            3 { "No se quita sin reflashear. Recomendá cuenta de Google secundaria y bloquear sus servidores en el router." }
            2 { "Se puede neutralizar con root y copia de seguridad (reversible)." }
            default { "Se quita con la limpieza (con copia del APK)." }
        }
        $del = @($D.hallazgos | Where-Object { ($_.paquete -split ',') -contains $pk[0] })
        $que = if ($fw.Count) { "Está dentro del sistema (firmware)" } else { "$(@($del | Select-Object -First 1).detalle)" }
        if ($fw.Count -and ($del.detalle -match 'UID system')) { $que = "Corre como sistema" }
        if ($fw.Count -and ($del.detalle -match 'accesibilidad')) { $que += " y maneja la accesibilidad (el mouse del control)" }
        $U.P2AmenazaTexto.Text = "$que. $rec"
        $U.P3AmenazasSub.Text = if ($fw.Count) { "de fábrica" } else { "detectadas" }; $U.P3AmenazasSub.Foreground = Pincel "#FF8A8E"
        $U.P3AmenazasCaja.BorderBrush = Pincel "#E5484D"; $U.P3AmenazasCaja.Background = Pincel "#1AE5484D"
    } else {
        $U.P2Amenaza.BorderBrush = Pincel "#3DDC84"; $U.P2Amenaza.Background = Pincel "#1A3DDC84"; $U.P2AmenazaTitulo.Foreground = Pincel "#3DDC84"
        Set-Texto $U.P2AmenazaTitulo "SIN AMENAZAS DE FÁBRICA"
        $U.P2AmenazaPkg.Text = "no se encontró malware en el sistema"; $U.P2AmenazaTexto.Text = "Igual conviene usar una cuenta de Google secundaria en el box."
        $U.P3AmenazasSub.Text = "ninguna"; $U.P3AmenazasSub.Foreground = Pincel "#3DDC84"
        $U.P3AmenazasCaja.BorderBrush = Pincel "#B8893A"; $U.P3AmenazasCaja.Background = Pincel "#8C0B1A4A"
    }
    Llenar-Ficha
    $U.BtnInformeP2.IsEnabled = Test-Path (Join-Path $App.Informe "informe_cliente.html")
}
function Llenar-Ficha {
    $D = $App.Datos; if (-not $D) { return }
    $U.Ficha.Children.Clear()
    $chip = ([string]$D.chip -replace '^(Amlogic|Rockchip|Allwinner|MediaTek) ', '' -replace '\s*\(familia (\w+)\)', ' ($1)').Trim()
    if (-not $chip) { $chip = "?" }
    $wv = [string]$D.widevine
    $wvc = if ($wv -match 'No tiene') { "no tiene" } elseif ($wv -match 'posible L1') { "posible L1" } elseif ($wv -match 'L1') { "L1 (Netflix HD)" } else { "L3 (Netflix SD)" }
    $basura = @($App.Modulos | Where-Object { $_.Id -eq 'desinstalar' } | ForEach-Object { @($_.Apps).Count })
    $filas = @(
        @("CHIP", $chip), @("FIRMWARE", $(if ($D.build_type) { $D.build_type } else { "?" })), @("WIDEVINE", $wvc),
        @("PLAY STORE", $(if ($D.play_store) { "sí" } else { "no" })), @("SD", $(if ([int]$D.volumenes_externos) { "solo lectura" } else { "no hay" })),
        @("BASURA", $(if ($basura.Count) { "$($basura[0]) app$(if ($basura[0] -ne 1) {'s'})" } else { "calculando..." })))
    # Apps del cliente: nunca se tocan (ni desinstalar, ni deshabilitar, ni ocultar)
    $cli = @($D.apps_cliente | Where-Object { $_ } | ForEach-Object { $_.paquete })
    if ($null -ne $D.apps_cliente) { $filas += , @("CLIENTE", $(if ($cli.Count) { "$($cli.Count) app$(if ($cli.Count -ne 1) {'s'}) · no se tocan" } else { "ninguna detectada" }), ($cli -join "`n")) }
    foreach ($f in $filas) {
        $tb = New-Object Windows.Controls.TextBlock; $tb.Style = $Recursos["TerminalTexto"]; $tb.LineHeight = 22; $tb.TextWrapping = 'NoWrap'; $tb.TextTrimming = 'CharacterEllipsis'
        if ($f.Count -gt 2 -and $f[2]) { $tb.ToolTip = "Apps del cliente (no se tocan):`n$($f[2])" }
        $tb.Text = ($f[0] + " ").PadRight(12, '.') + " " + $f[1]
        [void]$U.Ficha.Children.Add($tb)
    }
}
function Mostrar-Plan($t, $ev) {
    $d = $ev.Datos
    $App.PlanId = $d.Id; $App.Modulos = @($d.Modulos); $App.Perfil = $d.Perfil; $App.PlanTarea = $t; $App.PlanEvento = $ev
    if ($d.Box -and $d.Box.modelo) { $App.Modelo = $d.Box.modelo }
    Nav-Estado "$($App.Ip) · ONLINE · $(if ($d.Perfil) { 'PERFIL ' + ($d.Perfil -replace '\s*\(.*\)$', '').ToUpper() } else { 'MODO SEGURO' })"
    $U.Modulos.Children.Clear()
    foreach ($m in $App.Modulos) {
        $chk = New-Object Windows.Controls.CheckBox; $chk.Style = $Recursos["Chk"]; $chk.Margin = '0,0,0,10'
        $chk.IsChecked = [bool]$m.Marcado; $chk.IsEnabled = [bool]$m.Disponible; $chk.DataContext = $m.Id
        $g = New-Object Windows.Controls.Grid
        $c1 = New-Object Windows.Controls.ColumnDefinition; $c2 = New-Object Windows.Controls.ColumnDefinition; $c2.Width = 'Auto'
        $g.ColumnDefinitions.Add($c1); $g.ColumnDefinitions.Add($c2)
        $tb = New-Object Windows.Controls.TextBlock; $tb.FontSize = 14; $tb.TextTrimming = 'CharacterEllipsis'
        $r1 = New-Object Windows.Documents.Run $m.Nombre; $r1.FontWeight = 'Bold'; $tb.Inlines.Add($r1)
        $r2 = New-Object Windows.Documents.Run " · $($m.Desc)"; $r2.Foreground = Pincel "#B9BFD3"; $tb.Inlines.Add($r2)
        if ($m.Apps) { $tb.ToolTip = (@($m.Apps) -join "`n") }
        $tag = New-Object Windows.Controls.TextBlock; $tag.Text = $m.Tag; $tag.FontSize = 11; $tag.Margin = '12,0,0,0'; $tag.VerticalAlignment = 'Center'
        $tag.Foreground = Pincel $(switch ($m.Tag) { 'RECOMENDADO' { "#3DDC84" } 'ROOT' { "#E2BD78" } 'NO RECOMENDADO' { "#FF8A8E" } default { "#B9BFD3" } })
        [Windows.Controls.Grid]::SetColumn($tag, 1); [void]$g.Children.Add($tb); [void]$g.Children.Add($tag)
        $chk.Content = $g
        $chk.Add_Checked({ Contar-Elegidos }); $chk.Add_Unchecked({ Contar-Elegidos })
        [void]$U.Modulos.Children.Add($chk)
    }
    Llenar-Ficha
    Contar-Elegidos
}
function Contar-Elegidos {
    $n = @($U.Modulos.Children | Where-Object { $_.IsChecked -and $_.IsEnabled }).Count
    $U.BtnEjecutar.IsEnabled = ($n -gt 0) -and $App.PlanId
    Set-Texto $U.BtnEjecutarTexto $(if ($n -eq 1) { "EJECUTAR 1 MÓDULO" } elseif ($n) { "EJECUTAR $n MÓDULOS" } else { "ELEGÍ AL MENOS UN MÓDULO" })
}

# ---------------------------------------------------------------- pantalla 3: optimizando
function Armar-Filas {
    $U.Filas.Children.Clear()
    $ids = @($ModInfo.Keys | Where-Object { $_ -ne 'reinicio' }) + @('reinicio')
    foreach ($id in $ids) {
        $sel = $App.Elegidos -contains $id -or $id -eq 'reinicio'
        $b = New-Object Windows.Controls.Border; $b.Padding = '12,10'; $b.Margin = '0,0,0,12'
        $b.Background = Pincel $(if ($sel) { "#2E1944F1" } else { "#141944F1" })
        $g = New-Object Windows.Controls.Grid
        foreach ($w in 'Auto', '*', 'Auto') { $c = New-Object Windows.Controls.ColumnDefinition; $c.Width = $w; $g.ColumnDefinitions.Add($c) }
        $caja = New-Object Windows.Controls.Border; $caja.Width = 18; $caja.Height = 18; $caja.CornerRadius = 2; $caja.BorderThickness = 1
        if ($sel) {
            $caja.Background = Pincel "#1944F1"; $caja.BorderBrush = Pincel "#1944F1"
            $tilde = New-Object Windows.Shapes.Path; $tilde.Data = [Windows.Media.Geometry]::Parse("M3.5,9 L7.5,13 L14.5,5"); $tilde.Stroke = Pincel "White"; $tilde.StrokeThickness = 2.2
            $tilde.StrokeStartLineCap = 'Round'; $tilde.StrokeEndLineCap = 'Round'; $caja.Child = $tilde
        } else { $caja.Background = Pincel "White"; $caja.BorderBrush = Pincel "#767676" }
        $txt = $ModInfo[$id].Fila
        if ($id -eq 'desinstalar') { $n = @($App.Pasos.Keys | Where-Object { $_ -like 'desinstalar:*' }).Count; if (-not $n) { $n = @($App.Modulos | Where-Object { $_.Id -eq 'desinstalar' } | ForEach-Object { @($_.Apps).Count })[0] }; if ($n) { $txt = "Limpieza: $n app$(if ($n -ne 1) {'s'}) basura" } }
        if ($id -eq 'ajustes' -and $App.Modulos.Count) { $m = $App.Modulos | Where-Object { $_.Id -eq 'ajustes' }; if ($m.Desc -match '^animaciones ([\d.]+x)') { $txt = "Velocidad: animaciones $($Matches[1]) + hora"; $ModInfo.ajustes.Res = $txt } }
        $tb = New-Object Windows.Controls.TextBlock; $tb.Text = $txt; $tb.FontSize = 14; $tb.FontWeight = 'Bold'; $tb.Margin = '12,0,0,0'; $tb.VerticalAlignment = 'Center'
        $tag = New-Object Windows.Controls.TextBlock; $tag.FontSize = 11; $tag.VerticalAlignment = 'Center'; $tag.Margin = '12,0,0,0'; $tag.Name = "Tag_$id"
        [Windows.Controls.Grid]::SetColumn($tb, 1); [Windows.Controls.Grid]::SetColumn($tag, 2)
        [void]$g.Children.Add($caja); [void]$g.Children.Add($tb); [void]$g.Children.Add($tag)
        $b.Child = $g; $b.DataContext = $id
        [void]$U.Filas.Children.Add($b)
    }
    Actualizar-Filas
}
function Estado-Modulo([string]$id) {
    $sel = $App.Elegidos -contains $id -or $id -eq 'reinicio'
    $ps = @($App.Pasos.Keys | Where-Object { (Modulo-DePaso $_) -eq $id } | ForEach-Object { $App.Pasos[$_].Estado })
    if (-not $sel -and -not $ps.Count) { return 'OPCIONAL' }
    if ($App.ModActual -eq $id -and -not $App.Terminado) { return 'EN CURSO' }
    if (-not $ps.Count) { return $(if ($App.Terminado) { 'SALTEADO' } else { 'EN COLA' }) }
    if ($ps -contains 'FALLÓ') { return 'FALLÓ' }
    if ($ps -contains 'PENDIENTE') { return $(if ($App.Terminado) { 'SALTEADO' } else { 'EN COLA' }) }
    if ($ps -contains 'OK') { return 'LISTO' }
    return 'SALTEADO'
}
function Actualizar-Filas {
    $hechos = 0; $total = 0
    foreach ($b in $U.Filas.Children) {
        $id = $b.DataContext; $e = Estado-Modulo $id
        $tag = $b.Child.Children[2]; $tag.Text = $e
        $tag.Foreground = Pincel $(switch ($e) { 'LISTO' { "#3DDC84" } 'EN CURSO' { "#D2A75A" } 'FALLÓ' { "#FF8A8E" } default { "#B9BFD3" } })
        if ($e -ne 'OPCIONAL') { $total++; if ($e -in 'LISTO', 'FALLÓ', 'SALTEADO') { $hechos++ } }
    }
    if ($total -and -not $App.Terminado) { Progreso ([math]::Round(100 * $hechos / $total)) }
}
function Progreso([int]$p) {
    $U.ProgresoTexto.Text = "$p %"
    $ancho = $U.ProgresoPista.ActualWidth
    $U.ProgresoBarra.Width = [math]::Max(0, $ancho * $p / 100)
    $App.Progreso = $p
}

# ---------------------------------------------------------------- pantalla 4: resultado
function Armar-Resultado {
    # Datos medidos (los de estado.json si están: también sirven para un reintento)
    $e = $null; if ($App.EstadoRuta -and (Test-Path $App.EstadoRuta)) { $e = Leer-Estado $App.EstadoRuta }
    $antes = if ($e -and $e.mediciones -and $e.mediciones.antes) { $e.mediciones.antes } else { $App.MedAntes }
    $despues = if ($App.MedDespues) { $App.MedDespues } elseif ($e -and $e.mediciones) { $e.mediciones.despues } else { $null }
    $ba = if ($null -ne $App.BasuraAntes) { $App.BasuraAntes } elseif ($e -and $e.mediciones) { $e.mediciones.apps_basura_antes } else { $null }
    $bd = if ($null -ne $App.BasuraDespues) { $App.BasuraDespues } elseif ($e -and $e.mediciones) { $e.mediciones.apps_basura_despues } else { $null }
    $U.AntesDespues.Children.Clear()
    $v = { param($x, $suf) if ($null -ne $x -and "$x" -ne '') { "$x$suf" } else { "—" } }
    Tarjeta-AD "TEMPERATURA EN REPOSO" (& $v $antes.TempC " °C") (& $v $despues.TempC " °C") $false $(if (Calienta $despues) { "Calienta demasiado: mejorar ventilación" }) "#FF8A8E"
    Tarjeta-AD "CPU EN REPOSO" (& $v $antes.CpuPct " %") (& $v $despues.CpuPct " %") $false $(if (Texto-ProcesoTop $despues) { "Más consume: $(Texto-ProcesoTop $despues)" })
    Tarjeta-AD "RAM LIBRE" (& $v $antes.RamLibreMb " MB") (& $v $despues.RamLibreMb " MB") $false
    Tarjeta-AD "APPS BASURA" (& $v $ba "") (& $v $bd "") ($null -ne $bd -and [int]$bd -eq 0)
    # Resumen por módulo
    $U.Resumen.Children.Clear()
    $ok = 0; $tot = 0; $fallas = 0
    foreach ($id in $ModInfo.Keys) {
        # Todos los módulos con pasos en estado.json (en un reintento también los que ya estaban OK)
        $pasos = @($App.Pasos.Keys | Where-Object { (Modulo-DePaso $_) -eq $id } | ForEach-Object { $App.Pasos[$_] })
        if (-not $pasos.Count -and ($App.Elegidos -notcontains $id -or $id -eq 'reinicio')) { continue }
        $st = Estado-Modulo $id
        $tot++
        $txt = $ModInfo[$id].Res; $ojo = $false
        $det = @($pasos | Where-Object { $_.Estado -eq 'FALLÓ' } | ForEach-Object { "$($_.Nombre): $($_.Error)" })
        if ($id -eq 'desinstalar') { $q = @($pasos | Where-Object { $_.Estado -eq 'OK' }).Count; if ($q) { $txt = "Limpieza: $q app$(if ($q -ne 1) {'s'}) quitada$(if ($q -ne 1) {'s'}) (backup guardado)" } }
        elseif ($id -eq 'flauncher' -and $st -eq 'LISTO') {      # solo se afirma lo que quedó comprobado en el box
            if ($App.Pasos['flauncher_resaltado'].Estado -eq 'OK') { $txt += " · animación desactivada (comprobado)" } else { $ojo = $true; $txt += " · la animación sigue PRENDIDA: apagala a mano (engranaje de FLauncher)" }
        }
        elseif ($id -in 'ajustes', 'reinicio' -and @($pasos | Where-Object { $_.Detalle }).Count -and $st -ne 'FALLÓ') { $txt += " · " + ((@($pasos | Where-Object { $_.Detalle } | ForEach-Object { $_.Detalle }) | Select-Object -First 1)) }
        $fila = New-Object Windows.Controls.Grid; $fila.Margin = '0,0,0,0'
        foreach ($w in '*', 'Auto') { $c = New-Object Windows.Controls.ColumnDefinition; $c.Width = $w; $fila.ColumnDefinitions.Add($c) }
        $panel = New-Object Windows.Controls.StackPanel
        switch ($st) {
            'LISTO'  { $ok++; $l = Linea-Terminal $(if ($ojo) { 'AVISO' } else { 'OK' }) $txt $panel 13 }
            'FALLÓ'  { $fallas++; $l = Linea-Terminal 'MAL' "$txt$(if ($det.Count) { ': ' + ($det -join ' | ') })" $panel 13 }
            default  { $l = Linea-Terminal 'INFO' "[--] $txt · salteado" $panel 13 }
        }
        $l.LineHeight = 26
        [void]$fila.Children.Add($panel)
        if ($st -eq 'FALLÓ') {
            $btn = New-Object Windows.Controls.Button; $btn.Style = $Recursos["BtnOro"]; $btn.Foreground = Pincel "#FF8A8E"; $btn.BorderBrush = Pincel "#FF8A8E"
            $btn.FontFamily = $Recursos["FMontX"]; $btn.FontSize = 11; $btn.Padding = '12,4'; $btn.Margin = '12,0,0,0'; $btn.VerticalAlignment = 'Center'
            $tb = New-Object Windows.Controls.TextBlock; $tb.Text = "REINTENTAR"; $tb.Tag = 'ls:1'; Espaciar $tb; $btn.Content = $tb
            $btn.Add_Click({ Reintentar-Esta })
            [Windows.Controls.Grid]::SetColumn($btn, 1); [void]$fila.Children.Add($btn)
        }
        [void]$U.Resumen.Children.Add($fila)
    }
    $nav = "$($App.Modelo.ToUpper()) · $ok DE $tot MÓDULOS OK"
    $U.NavResultado.Text = $nav
    $App.Fallas = $fallas
    $U.BtnInforme.IsEnabled = Test-Path (Join-Path $App.Informe "informe_cliente.html")
    $U.BtnRestaurar.IsEnabled = $App.Rest -and (Test-Path $App.Rest)
    $U.BtnDesactivar.IsEnabled = $App.Depuracion; Set-Texto $U.BtnDesactivarTexto $(if ($App.Depuracion) { "DESACTIVAR DEPURACIÓN" } else { "DEPURACIÓN DESACTIVADA ✓" })
}
function Tarjeta-AD([string]$titulo, [string]$a, [string]$d, [bool]$verde, [string]$nota = "", [string]$notaColor = "#D2A75A") {
    $b = New-Object Windows.Controls.Border; $b.Tag = 'cut:tl:16'; $b.BorderBrush = Pincel "#991944F1"; $b.BorderThickness = 1; $b.Background = Pincel "#8C0B1A4A"; $b.Padding = '20,18'; $b.Margin = '7'
    $sp = New-Object Windows.Controls.StackPanel
    $t = New-Object Windows.Controls.TextBlock; $t.Text = $titulo; $t.FontSize = 12; $t.FontWeight = 'Bold'; $t.Foreground = Pincel "#B9BFD3"; $t.Tag = 'ls:2'; Espaciar $t
    $fila = New-Object Windows.Controls.TextBlock; $fila.Margin = '0,8,0,0'
    $r1 = New-Object Windows.Documents.Run $a; $r1.FontSize = 22; $r1.Foreground = Pincel "#B9BFD3"
    $r2 = New-Object Windows.Documents.Run "  →  "; $r2.Foreground = Pincel "#D2A75A"; $r2.FontSize = 18; $r2.BaselineAlignment = 'Center'
    $r3 = New-Object Windows.Documents.Run $d; $r3.FontSize = 40; $r3.FontFamily = $Recursos["FMontX"]; if ($verde) { $r3.Foreground = Pincel "#3DDC84" }
    $fila.Inlines.Add($r1); $fila.Inlines.Add($r2); $fila.Inlines.Add($r3)
    [void]$sp.Children.Add($t); [void]$sp.Children.Add($fila)
    if ($nota) { $n = New-Object Windows.Controls.TextBlock; $n.Text = $nota; $n.FontSize = 12; $n.TextWrapping = 'Wrap'; $n.Margin = '0,6,0,0'; $n.Foreground = Pincel $notaColor; [void]$sp.Children.Add($n) }
    $b.Child = $sp
    $b.Add_SizeChanged({ param($s, $e) Clip-Cortes $s })
    [void]$U.AntesDespues.Children.Add($b)
}
function Ver-Resultado {
    Ir-A 'P4'
    $hayFallas = $App.Fallas -gt 0
    Titulo-Enc "OPTIMIZACIÓN " $(if ($hayFallas) { "CON PENDIENTES" } else { "COMPLETA" }) "" $(if ($hayFallas) { "#FF8A8E" } else { "#3DDC84" })
}
function Reintentar-Esta {
    if (-not $App.Out) { return }
    if (-not (Confirmar-App "REINTENTAR LO QUE FALLÓ" "Se vuelven a probar SOLO los pasos que fallaron, con las mismas preguntas antes de cada cambio. El box tiene que seguir con la depuración activada.")) { return }
    $ip = $App.Ip
    Iniciar-Motor $ip $App.Out
    Ir-A 'P3'
}

# ---------------------------------------------------------------- reintentar desde la lista de corridas (pantalla 1 y Herramientas)
function Elegir-Reintento {
    $l = @(Corridas-ConFallas (Buscar-Corridas $Salida))
    if (-not $l.Count) { Aviso-App "REINTENTAR LO QUE FALLÓ" "No hay corridas con pasos fallidos o sin terminar en la carpeta salida."; return }
    $b = @(); $n = 0; $lineas = @()
    foreach ($c in $l) {
        $n++; $e = $c.Estado
        $b += @{ Texto = "$($e.box.modelo) · $(Fecha-Corta $e.creado) · IP $($e.box.ip)"; Valor = $n; Estilo = $(if ($n -eq 1) { 'azul' } else { 'linea' }); Defecto = ($n -eq 1) }
        foreach ($x in (Textos-PasosAReintentar $e)) { $lineas += "$n) $x" }
    }
    $b += @{ Texto = "CANCELAR"; Valor = 0; Estilo = 'linea'; Cancelar = $true }
    $r = Dialogo -Titulo "REINTENTAR LO QUE FALLÓ" -Texto "Elegí la corrida. Me conecto a la IP que tenía el box (si cambió, la cambiás después)." -Lineas $lineas -Botones $b -Vertical
    if (-not $r) { return }
    $c = $l[[int]$r - 1]
    $ip = Dialogo -Titulo "IP DEL BOX" -Texto "Confirmá la IP del box $($c.Estado.box.modelo)." -ConEntrada -Entrada ([string]$c.Estado.box.ip) -EntradaEtiqueta "IP DEL BOX" `
          -Botones @(@{ Texto = "CANCELAR"; Valor = ""; Estilo = 'linea'; Cancelar = $true }, @{ Texto = "CONECTAR Y REINTENTAR"; Valor = "ok"; Estilo = 'azul'; Defecto = $true })
    if (-not $ip) { return }
    if (-not (Ip-Valida $ip)) { Aviso-App "IP NO VÁLIDA" "Tiene que ser 4 números separados por puntos, como 192.168.1.50." -Tipo 'alerta'; return }
    $App.Modelo = [string]$c.Estado.box.modelo
    Ir-A 'P1'; $U.IpBox.Text = $ip
    Iniciar-Motor $ip $c.Carpeta
}

# ================================================================== herramientas (las mismas funciones de herramientas.ps1)
function Pedir-Ip {
    if ($App.Ip) { return $App.Ip }
    $ini = if (Ip-Valida $U.IpBox.Text.Trim()) { $U.IpBox.Text.Trim() } else { "" }
    $ip = Dialogo -Titulo "¿A QUÉ BOX?" -Texto "Escribí la IP del TV Box (en el box: Ajustes → Red). Tiene que tener la depuración activada." -ConEntrada -Entrada $ini -EntradaEtiqueta "IP DEL BOX" `
          -Botones @(@{ Texto = "CANCELAR"; Valor = ""; Estilo = 'linea'; Cancelar = $true }, @{ Texto = "CONECTAR"; Valor = "ok"; Estilo = 'azul'; Defecto = $true })
    if (-not $ip) { return "" }
    if (-not (Ip-Valida $ip)) { Aviso-App "IP NO VÁLIDA" "Tiene que ser 4 números separados por puntos, como 192.168.1.50." -Tipo 'alerta'; return "" }
    return $ip
}
# Ventana con el registro de la herramienta (no bloquea: las preguntas salen encima).
function Ventana-Tarea([string]$Titulo) {
    $x = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
  WindowStyle="None" AllowsTransparency="True" Background="Transparent" ResizeMode="NoResize" Width="680" Height="460"
  ShowInTaskbar="False" WindowStartupLocation="CenterOwner" UseLayoutRounding="True">
  <Border Tag="cut:tlbr:16" BorderBrush="#1944F1" BorderThickness="1" Background="#0A1640" Padding="28,24">
    <DockPanel TextElement.FontFamily="$((Fuente 'Montserrat'))" TextElement.Foreground="#F5F3F3">
      <TextBlock x:Name="TTitulo" DockPanel.Dock="Top" FontFamily="$((Fuente 'Cinzel'))" FontWeight="Bold" FontSize="22" Tag="ls:3"/>
      <StackPanel DockPanel.Dock="Bottom" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,18,0,0">
        <Button x:Name="TAbrir" Visibility="Collapsed" Margin="0,0,12,0" Padding="20,13"><TextBlock Text="ABRIR" Tag="ls:2"/></Button>
        <Button x:Name="TCerrar" IsEnabled="False" Padding="24,14" Tag="cut:para:14" FontSize="14"><TextBlock x:Name="TCerrarTexto" Text="TRABAJANDO..." Tag="ls:2"/></Button>
      </StackPanel>
      <Border Margin="0,16,0,0" BorderBrush="#991944F1" BorderThickness="1" Background="#D902040E" Padding="16,12">
        <ScrollViewer x:Name="TScroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel x:Name="TLista"/></ScrollViewer>
      </Border>
    </DockPanel>
  </Border>
</Window>
"@
    $w = [Windows.Markup.XamlReader]::Parse($x)
    try { $w.Resources.MergedDictionaries.Add($Recursos) } catch {}
    $T = @{ W = $w }; foreach ($n in 'TTitulo', 'TAbrir', 'TCerrar', 'TCerrarTexto', 'TScroll', 'TLista') { $T[$n] = $w.FindName($n) }
    $T.TAbrir.Style = $Recursos["BtnLinea"]; $T.TCerrar.Style = $Recursos["BtnAzul"]; $T.TCerrar.FontSize = 14; $T.TCerrar.Padding = '24,14'
    $T.TTitulo.Text = $Titulo
    Preparar-Arbol $w
    $T.TCerrar.Add_Click({ param($s, $e) [Windows.Window]::GetWindow($s).Close() })
    $w.Add_MouseLeftButtonDown({ param($s, $e) try { $s.DragMove() } catch {} })
    $w.Add_Closed({ $Win.IsEnabled = $true; [void]$Win.Activate() })
    $w.Owner = $Win; $Win.IsEnabled = $false; $U.Velo.Visibility = 'Visible'
    $w.Add_Closed({ $U.Velo.Visibility = 'Collapsed' })
    $w.Show()
    return $T
}
function Log-Tarea($T, [string]$Nivel, [string]$Texto) { [void](Linea-Terminal $Nivel $Texto $T.TLista); $T.TScroll.ScrollToEnd() }
function Fin-VentanaTarea($T) { $T.TCerrar.IsEnabled = $true; Set-Texto $T.TCerrarTexto "CERRAR"; [void]$T.TCerrar.Focus() }

# Corre $Codigo (con herramientas.ps1 cargado y conectado al box) en segundo plano, con su ventana de registro.
function Usar-Herramienta([string]$Titulo, [string]$Codigo, [scriptblock]$AlTerminar = $null, [hashtable]$Vars = @{}) {
    $ip = Pedir-Ip; if (-not $ip) { return }
    $Vars['IpBox'] = $ip
    $T = Ventana-Tarea $Titulo
    $pre = @'
$ErrorActionPreference = "Continue"
$HerramientasSinMenu = $true
. (Join-Path $Raiz "herramientas.ps1")
$script:Ip = $IpBox
if ($IpBox) {
    if (-not (Conectar-Box)) { UI-Log 'MAL' "No pude conectar con $IpBox. ¿El box está prendido, en la misma red y con la depuración activada?"; return [pscustomobject]@{ Conectado = $false } }
    UI-Evento 'conectado' ([pscustomobject]@{ Ip = $IpBox; Modelo = $script:Modelo })
}
'@
    $ctx = @{ T = $T; Fin = $AlTerminar }
    $null = Iniciar-Tarea ($pre + "`n" + $Codigo) $Vars {
        param($tarea, $ev)
        $V = $tarea.Ctx.T
        if (Atender-Pregunta $tarea $ev) { return }
        switch ($ev.Tipo) {
            'log' { $n = switch ($ev.Datos.Nivel) { 'OK' { 'OK' } 'AVISO' { 'AVISO' } 'MAL' { 'MAL' } 'TITULO' { 'TITULO' } default { 'INFO' } }; if ($ev.Datos.Texto.Trim()) { Log-Tarea $V $n $ev.Datos.Texto.Trim() } }
            'conectado' { $App.Ip = $ev.Datos.Ip; $App.Modelo = $ev.Datos.Modelo; $script:Ip = $App.Ip; $script:Modelo = $App.Modelo; Log-Tarea $V 'OK' "Conectado a $($App.Modelo) ($($App.Ip))."; if ($App.Pantalla -eq 'P5') { Pie-Herramientas } }
        }
    } {
        param($tarea, $res, $errs)
        $V = $tarea.Ctx.T
        foreach ($e in $errs) { Log-Tarea $V 'MAL' $e }
        $r = @($res) | Select-Object -Last 1
        if ($r -and $r.PSObject.Properties['Conectado'] -and -not $r.Conectado) { $App.Ip = ""; $App.Modelo = ""; if ($App.Pantalla -eq 'P5') { Pie-Herramientas } }
        elseif ($tarea.Ctx.Fin) { & $tarea.Ctx.Fin $V $r }
        Fin-VentanaTarea $V
    } | ForEach-Object { $_ | Add-Member -NotePropertyName Ctx -NotePropertyValue $ctx -PassThru }
}

function Herr-Ver { Usar-Herramienta "VER Y MANEJAR PANTALLA" 'Abrir-Scrcpy; UI-Log "OK" "Listo: la pantalla del box se abre en otra ventana. Cerrala cuando termines."' }
function Herr-Control {
    $ip = Pedir-Ip; if (-not $ip) { return }
    $script:Ip = $ip
    if (-not (Conectar-Box)) { Aviso-App "NO CONECTA" "No pude conectar con $ip. ¿El box está prendido, en la misma red y con la depuración activada?" -Tipo 'alerta'; $App.Ip = ""; Pie-Herramientas; return }
    $App.Ip = $ip; $App.Modelo = $script:Modelo; Pie-Herramientas
    $U.Velo.Visibility = 'Visible'; try { Control-Remoto } finally { $U.Velo.Visibility = 'Collapsed' }
}
function Herr-Captura {
    Usar-Herramienta "CAPTURA DE PANTALLA" 'Sacar-Captura' {
        param($T, $r)
        if ($r -and (Test-Path ([string]$r))) {
            $T.TAbrir.Visibility = 'Visible'; $T.TAbrir.DataContext = [string]$r
            $T.TAbrir.Add_Click({ param($s, $e) Start-Process -FilePath $s.DataContext })
        }
    }
}
function Herr-Estado {
    Usar-Herramienta "ESTADO DEL BOX" 'UI-Log "INFO" "Leyendo el estado (solo lectura)..."; Leer-EstadoBox $Adb (Dev)' {
        param($T, $e)
        if (-not $e) { return }
        Log-Tarea $T 'TITULO' "$($e.Modelo) · Android $($e.Android) (SDK $($e.Sdk))"
        Log-Tarea $T 'INFO' ("RAM        : {0:N0} MB libres de {1:N0} MB reales" -f $e.RamLibreMb, $e.RamTotalMb)
        Log-Tarea $T 'INFO' ("CPU        : {0} % en uso, {1} núcleos activos. El que más consume: {2}" -f $e.CpuPct, $e.Nucleos, (Texto-ProcesoTop $e))
        foreach ($a in $e.Almacenamiento) { Log-Tarea $T $(if ($a.LibreGb / [math]::Max($a.TotalGb, 0.001) -lt 0.1) { 'AVISO' } else { 'INFO' }) ("{0}: {1:N1} GB libres de {2:N1} GB ({3})" -f $a.Nombre, $a.LibreGb, $a.TotalGb, $a.Uso) }
        foreach ($z in $e.Temperaturas) { Log-Tarea $T $(if ($z.C -ge 85) { 'MAL' } elseif ($z.C -ge 75) { 'AVISO' } else { 'OK' }) ("Temperatura {0}: {1:N1} °C {2}" -f $z.Zona, $z.C, $(if ($z.C -ge 85) { "MUY CALIENTE: revisar ventilación" } elseif ($z.C -ge 75) { "caliente" } else { "normal" })) }
        if (-not @($e.Temperaturas).Count) { Log-Tarea $T 'INFO' "Temperatura: este box no la informa" }
        if ($e.Red -and $e.Red.Tipo -eq 'wifi') { Log-Tarea $T $(if ($e.Red.Rssi -ge -67) { 'OK' } elseif ($e.Red.Rssi -ge -75) { 'AVISO' } else { 'MAL' }) ("Wi-Fi: señal {0} dBm ({1}), {2} Mbps, {3}" -f $e.Red.Rssi, $e.Red.Calidad, $e.Red.Mbps, $e.Red.Banda) }
        elseif ($e.Red) { Log-Tarea $T 'OK' "Red: cable (Ethernet) $($e.Red.Mbps) Mbps" } else { Log-Tarea $T 'AVISO' "Red: no pude leer el estado del Wi-Fi" }
    }
}
function Herr-Apks { Usar-Herramienta "INSTALAR APKS" 'Instalar-Apks' }
function Herr-Google { Usar-Herramienta "SESIÓN DE GOOGLE ASISTIDA" '[void](Iniciar-SesionGoogleAsistido $Adb (Dev) $Scrcpy)' }
function Desactivar-Depuracion-App {
    $ip = Pedir-Ip; if (-not $ip) { return }
    if (-not (Confirmar-App "DESACTIVAR DEPURACIÓN" (($TextoSeguridadDepuracion -join ' ') -replace '\s+', ' ') -Si "DESACTIVAR" -No "DEJARLA ACTIVADA" -Tipo 'seguridad')) { return }
    $informe = if ($App.Informe -and $App.Ip -eq $ip) { $App.Informe } else { "" }
    Usar-Herramienta "DESACTIVAR DEPURACIÓN" @'
Desactivar-Depuracion $Adb (Dev)
UI-Log 'OK' "Depuración desactivada. La conexión con el box se cerró."
UI-Log 'INFO' "Nota: algunos firmwares la vuelven a activar solos al reiniciar; si pasa, se puede desactivar a mano."
if ($InformeDep) { Registrar-DepuracionDesactivada $InformeDep; UI-Log 'OK' "Quedó anotado en el informe del cliente." }
[pscustomobject]@{ Desactivada = $true }
'@ {
        param($T, $r)
        if ($r -and $r.Desactivada) {
            $App.Depuracion = $false; $App.Ip = ""; $App.Modelo = ""; $script:Ip = ""
            if ($App.Pantalla -eq 'P4') { Armar-Resultado } elseif ($App.Pantalla -eq 'P5') { Pie-Herramientas }
        }
    } @{ InformeDep = $informe }
}

# ================================================================== eventos de la ventana
$U.BtnHerramientas.Add_Click({ Ir-A 'P5' })
$U.BtnVolver.Add_Click({ Ir-A 'P1' })
$U.BtnGuia.Add_Click({ $g = Join-Path $Raiz "GUIA_TECNICOS.html"; if (Test-Path $g) { Start-Process -FilePath $g } else { Aviso-App "GUÍA" "No encuentro GUIA_TECNICOS.html en la carpeta del programa." } })
$U.BtnConectar.Add_Click({
    $ip = $U.IpBox.Text.Trim()
    if (-not (Ip-Valida $ip)) { $U.EstadoConexion.Foreground = Pincel "#FF8A8E"; $U.EstadoConexion.Text = "Escribí la IP del box (4 números separados por puntos, como 192.168.1.50) o tocá BUSCAR EN LA RED."; return }
    Ocultar-Ayuda; $App.Modelo = ""
    Iniciar-Motor $ip
})
$U.IpBox.Add_KeyDown({ param($s, $e) if ($e.Key -eq 'Return' -and $U.BtnConectar.IsEnabled) { $U.BtnConectar.RaiseEvent((New-Object Windows.RoutedEventArgs ([Windows.Controls.Primitives.ButtonBase]::ClickEvent))) } })
$U.BtnBuscar.Add_Click({
    Bloquear-Conexion $true; Ocultar-Ayuda
    $U.EstadoConexion.Foreground = Pincel "#B9BFD3"; $U.EstadoConexion.Text = "Buscando TV Box en la red (puerto 5555)..."
    $null = Iniciar-Tarea '$HerramientasSinMenu = $true; . (Join-Path $Raiz "herramientas.ps1"); @(Buscar-Boxes $Adb 5555)' @{} {
        param($t, $ev) if ($ev.Tipo -eq 'log' -and $ev.Datos.Texto.Trim()) { $U.EstadoConexion.Text = $ev.Datos.Texto.Trim() }
    } {
        param($t, $res, $errs)
        Bloquear-Conexion $false
        $l = @($res | Where-Object { $_ -and $_.Ip })
        if (-not $l.Count) {
            $U.EstadoConexion.Text = ""
            Mostrar-Ayuda ([pscustomobject]@{ Titulo = "No encontré ningún box con la depuración por red activada."; Lineas = @("Revisá que esté en el mismo router y con 'Depuración USB' / 'ADB por red' activados.") })
            return
        }
        $ip = $l[0].Ip
        if ($l.Count -gt 1) {
            $b = @(); foreach ($x in $l) { $b += @{ Texto = "$($x.Ip) · $($x.Modelo)"; Valor = $x.Ip; Estilo = 'linea' } }
            $b += @{ Texto = "CANCELAR"; Valor = ""; Estilo = 'linea'; Cancelar = $true }
            $ip = Dialogo -Titulo "ENCONTRÉ $($l.Count) BOXES" -Texto "Elegí cuál querés conectar." -Botones $b -Vertical
        }
        if ($ip) { $U.IpBox.Text = $ip; $U.EstadoConexion.Foreground = Pincel "#3DDC84"; $U.EstadoConexion.Text = "Encontrado: $ip $(($l | Where-Object { $_.Ip -eq $ip }).Modelo). Tocá CONECTAR." } else { $U.EstadoConexion.Text = "" }
    }
})
$U.BtnReintentarP1.Add_Click({ Elegir-Reintento })
$U.BtnEjecutar.Add_Click({
    $sel = @($U.Modulos.Children | Where-Object { $_.IsChecked -and $_.IsEnabled } | ForEach-Object { [string]$_.DataContext })
    if (-not $sel.Count -or -not $App.PlanId) { return }
    $App.Elegidos = $sel
    $t = $App.PlanTarea; $ev = $App.PlanEvento; $App.PlanId = ""
    Responder $t $ev ([string[]]$sel)
    Ir-A 'P3'; Armar-Filas
    Nav-Estado "$($App.Modelo.ToUpper()) · $($App.Ip) · ONLINE"
})
$U.BtnPieVolver.Add_Click({
    if ($App.PlanId) {
        if (-not (Confirmar-App "VOLVER" "¿Volver a CONECTAR sin cambiar nada en el box? El diagnóstico queda guardado en salida\." -PorDefecto $true)) { return }
        $t = $App.PlanTarea; $ev = $App.PlanEvento; $App.PlanId = ""; Responder $t $ev $null
    } elseif ($App.Motor) { Detener-Tarea $App.Motor }
    else { Ir-A 'P1' }
})
$U.BtnInformeP2.Add_Click({ $f = Join-Path $App.Informe "informe_cliente.html"; if (Test-Path $f) { Start-Process -FilePath $f } })
$U.BtnVerResultado.Add_Click({ Ver-Resultado })
$U.BtnInforme.Add_Click({ $f = Join-Path $App.Informe "informe_cliente.html"; if (Test-Path $f) { Start-Process -FilePath $f } })
$U.BtnCarpeta.Add_Click({ if ($App.Out -and (Test-Path $App.Out)) { Start-Process -FilePath "explorer.exe" -ArgumentList "`"$($App.Out)`"" } })
$U.BtnRestaurar.Add_Click({
    if (-not ($App.Rest -and (Test-Path $App.Rest))) { return }
    if (-not (Confirmar-App "RESTAURAR CAMBIOS" "Se abre restaurar.bat en una ventana aparte: te pide la IP del box y pregunta antes de deshacer cada cosa (launcher, SmartTube, arranque...). El box tiene que tener la depuración activada." -Si "ABRIR RESTAURAR" -No "CANCELAR")) { return }
    Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"`"$($App.Rest)`"`"" -WorkingDirectory (Split-Path $App.Rest)
})
$U.BtnDesactivar.Add_Click({ Desactivar-Depuracion-App })
$U.BtnOtroBox.Add_Click({
    if ($App.Depuracion -and $App.Ip -and -not (Confirmar-App "¿Y LA DEPURACIÓN?" "Este box todavía tiene la depuración activada: cualquiera en el mismo WiFi lo puede controlar. ¿Seguir igual con otro box?" -Si "SEGUIR CON OTRO BOX" -No "VOLVER" -PorDefecto $false -Tipo 'seguridad')) { return }
    Reiniciar-Corrida; $App.Ip = ""; $App.Modelo = ""; $U.IpBox.Text = ""; $U.EstadoConexion.Text = ""; Ocultar-Ayuda; Ir-A 'P1'; Cargar-Corridas
})
$U.TVer.Add_Click({ Herr-Ver }); $U.TControl.Add_Click({ Herr-Control }); $U.TCaptura.Add_Click({ Herr-Captura }); $U.TEstado.Add_Click({ Herr-Estado })
$U.TApks.Add_Click({ Herr-Apks }); $U.TGoogle.Add_Click({ Herr-Google }); $U.TReintentar.Add_Click({ Ir-A 'P1'; Elegir-Reintento }); $U.TDepuracion.Add_Click({ Desactivar-Depuracion-App })
$U.ProgresoPista.Add_SizeChanged({ if ($null -ne $App.Progreso) { Progreso $App.Progreso } })

$Win.Add_Closing({
    param($s, $e)
    $cambiando = $App.Motor -and $App.Pasos.Count -and -not $App.Terminado
    if ($cambiando -and -not (Confirmar-App "HAY UNA OPTIMIZACIÓN EN CURSO" "Si cerrás ahora, el paso que se está haciendo puede quedar a medias (después se puede reintentar). ¿Cerrar igual?" -Si "CERRAR" -No "SEGUIR" -PorDefecto $false -Tipo 'alerta')) { $e.Cancel = $true; return }
    foreach ($t in @($Tareas)) { Detener-Tarea $t }
    $Timer.Stop()
})

# ---------------------------------------------------------------- animaciones (escaneo, punto ONLINE, cursor)
$animOk = [Windows.SystemParameters]::ClientAreaAnimation
function Animar-Escaneo {
    $h = $U.Escaneo.ActualHeight; if ($h -le 0 -or -not $animOk) { return }
    $a = New-Object Windows.Media.Animation.DoubleAnimation (-$h), $h, ([Windows.Duration][TimeSpan]::FromSeconds(3))
    $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
    $U.EscaneoY.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $a)
}
$U.Escaneo.Add_SizeChanged({ Animar-Escaneo })
if ($animOk) {
    $a = New-Object Windows.Media.Animation.DoubleAnimation 1, 0.25, ([Windows.Duration][TimeSpan]::FromSeconds(1))
    $a.AutoReverse = $true; $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever; $a.EasingFunction = New-Object Windows.Media.Animation.SineEase
    $U.PuntoOnline.BeginAnimation([Windows.UIElement]::OpacityProperty, $a)
    $c = New-Object Windows.Media.Animation.DoubleAnimationUsingKeyFrames; $c.Duration = [Windows.Duration][TimeSpan]::FromSeconds(0.6); $c.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
    [void]$c.KeyFrames.Add((New-Object Windows.Media.Animation.DiscreteDoubleKeyFrame 1, ([Windows.Media.Animation.KeyTime]::FromTimeSpan([TimeSpan]::Zero))))
    [void]$c.KeyFrames.Add((New-Object Windows.Media.Animation.DiscreteDoubleKeyFrame 0.25, ([Windows.Media.Animation.KeyTime]::FromTimeSpan([TimeSpan]::FromSeconds(0.3)))))
    $U.Cursor.BeginAnimation([Windows.UIElement]::OpacityProperty, $c)
}

# ---------------------------------------------------------------- tamaño: área útil de 1280x800 (o maximizada si no entra)
$Win.Add_ContentRendered({
    if ($App.Medida) { return }; $App.Medida = $true
    $dx = 1280 - $U.Raiz.ActualWidth; $dy = 800 - $U.Raiz.ActualHeight
    $wa = [Windows.SystemParameters]::WorkArea
    if ($Win.Width + $dx -gt $wa.Width -or $Win.Height + $dy -gt $wa.Height) { $Win.WindowState = 'Maximized' }
    else { $Win.Width += $dx; $Win.Height += $dy; $Win.Left = $wa.Left + ($wa.Width - $Win.Width) / 2; $Win.Top = $wa.Top + ($wa.Height - $Win.Height) / 2 }
    [void]$U.IpBox.Focus()
})

$ico = Join-Path $Raiz "marca\troya-logo-blanco.png"
if (Test-Path $ico) { try { $Win.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([Uri]$ico) } catch {} }
Ir-A 'P1'; Cargar-Corridas; Mostrar-Mediciones $null
if (-not $Adb) { $Win.Add_ContentRendered({ Aviso-App "FALTA ADB" "No encuentro herramientas\platform-tools\adb.exe. Con internet, ejecutá descargas.bat una vez (o copiá de nuevo la carpeta completa del pendrive)." -Tipo 'alerta' }) }
[void]$Win.ShowDialog()
