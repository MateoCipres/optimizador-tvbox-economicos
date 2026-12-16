# Baja las herramientas desde sus fuentes OFICIALES y verifica el SHA256 de cada archivo.
# Necesita internet una sola vez. Después todo funciona sin conexión (por ejemplo, desde un pendrive).
# Los binarios NO están en el repositorio: quedan en herramientas\ (ignorada por git).
$ErrorActionPreference = "Stop"
$Raiz = Split-Path -Parent $MyInvocation.MyCommand.Path
$cfg = Get-Content -Raw -Encoding UTF8 (Join-Path $Raiz "descargas.json") | ConvertFrom-Json
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = "SilentlyContinue"
$fallas = 0

foreach ($a in $cfg.archivos) {
    $dest = Join-Path $Raiz ($a.destino -replace '/','\')
    New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
    Write-Host "`n$($a.nombre)" -ForegroundColor Cyan
    Write-Host "  Fuente: $($a.fuente)"
    $ok = (Test-Path $dest) -and ((Get-FileHash $dest -Algorithm SHA256).Hash -eq $a.sha256.ToUpper())
    if ($ok) { Write-Host "  Ya estaba descargado y verificado." -ForegroundColor Green }
    else {
        $tmp = "$dest.descargando"
        try { Invoke-WebRequest -Uri $a.url -OutFile $tmp -UseBasicParsing } catch { Write-Host "  ERROR al descargar: $($_.Exception.Message)" -ForegroundColor Red; $fallas++; continue }
        $h = (Get-FileHash $tmp -Algorithm SHA256).Hash
        if ($h -ne $a.sha256.ToUpper()) {
            Remove-Item $tmp -Force
            Write-Host "  ERROR: el SHA256 no coincide (esperado $($a.sha256), bajado $h). Archivo descartado." -ForegroundColor Red
            $fallas++; continue
        }
        Move-Item -Force $tmp $dest
        Write-Host "  Descargado y verificado (SHA256 OK)." -ForegroundColor Green
    }
    if ($a.descomprimir_en) {
        $dir = Join-Path $Raiz ($a.descomprimir_en -replace '/','\')
        $chk = if ($a.verificar) { Join-Path $Raiz ($a.verificar -replace '/','\') } else { "" }
        if (-not $chk -or -not (Test-Path $chk)) { Expand-Archive -Force $dest -DestinationPath $dir; Write-Host "  Descomprimido en $($a.descomprimir_en)" }
    }
}
if ($fallas) { Write-Host "`n$fallas archivo(s) con error. Revisá la conexión y volvé a ejecutar." -ForegroundColor Red; exit 1 }
Write-Host "`nListo: herramientas descargadas y verificadas." -ForegroundColor Green
