@echo off
rem OPCIONAL: muestra la pantalla del TV Box en la PC y deja manejarlo con mouse y teclado (scrcpy).
rem Sirve para que el cliente escriba su contrasena con el teclado de la PC o para ver mejor los menus.
rem scrcpy - github.com/Genymobile/scrcpy (oficial, licencia Apache 2.0). No instala nada en el box de forma permanente.
rem Usa el MISMO adb que optimizar.ps1 y herramientas.ps1 (herramientas\platform-tools\adb.exe): si scrcpy usara
rem su propio adb (otra version), se pelearian y saldria "adb server version doesn't match".
title Ver pantalla del TV Box
set "ADB=%~dp0herramientas\platform-tools\adb.exe"
if not exist "%ADB%" (
  echo Falta herramientas\platform-tools\adb.exe. Con internet, ejecuta descargas.bat.
  pause
  exit /b 1
)
set "SCRCPY="
for /r "%~dp0herramientas" %%F in (scrcpy.exe) do if exist "%%F" set "SCRCPY=%%F"
if not defined SCRCPY (
  echo Falta scrcpy en la carpeta herramientas. Con internet, ejecuta descargas.bat.
  pause
  exit /b 1
)
set /p IP=IP del TV Box (ej. 192.168.1.50): 
if "%IP%"=="" exit /b
"%ADB%" connect %IP%:5555
echo.
echo Si en la TV aparece "Permitir depuracion USB", acepta con el control.
echo Controles: clic = OK, clic derecho = ATRAS, clic con la ruedita = HOME, Ctrl+V = pegar, arrastrar un .apk = instalarlo.
echo Cerrar la ventana para salir.
echo.
"%SCRCPY%" -s %IP%:5555 --max-size 1280 --max-fps 30 --video-bit-rate 4M --no-audio --stay-awake --window-title "TV Box %IP%"
if errorlevel 1 (
  echo.
  echo No se pudo abrir. Revisa: misma red que el box, IP correcta, depuracion activada. Si el box es muy viejo o lento, cerrar otras apps en el box.
  pause
)
