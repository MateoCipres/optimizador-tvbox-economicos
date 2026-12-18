@echo off
rem optiTECH TV Box by Troya Tech - version de consola. La app de ventanas es "optiTECH TV Box.bat" (no instala nada en la PC).
chcp 65001 >nul
title optiTECH TV Box by Troya Tech (consola)
if not exist "%~dp0herramientas\platform-tools\adb.exe" (
  echo.
  echo  Falta la herramienta adb. Con internet, ejecuta descargas.bat una vez y despues volve a abrir INICIAR.bat.
  echo.
  pause
  exit /b 1
)
:menu
cls
echo ================================================================
echo   optiTECH TV Box  -  by Troya Tech   (version de consola)
echo ================================================================
echo.
echo   ANTES DE EMPEZAR:
echo    - La PC y el TV Box conectados al MISMO WiFi / router.
echo    - Depuracion (ADB) activada en el box.
echo    - La IP del box anotada.
echo   (Detalles de cada cosa en la opcion 4: guia para tecnicos.)
echo   La app de ventanas es "optiTECH TV Box.bat" (hace lo mismo, con botones).
echo.
echo   1. Diagnosticar y optimizar un TV Box (paso a paso, pregunta todo)
echo   2. Solo diagnostico (no cambia nada)
echo   3. Herramientas (ver pantalla, control remoto, capturas, estado, instalar APKs...)
echo   4. Abrir la guia para tecnicos
echo   5. Modo manual (abrir la guia para hacerlo a mano, sin script)
echo   6. Reintentar lo que fallo en un box (lista las corridas con pasos fallidos)
echo   0. Salir
echo.
choice /C 1234560 /N /M "  Elegi una opcion: "
if errorlevel 7 exit /b 0
if errorlevel 6 (powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0optimizar.ps1" --reintentar & pause & goto menu)
if errorlevel 5 goto manual
if errorlevel 4 (start "" "%~dp0GUIA_TECNICOS.html" & goto menu)
if errorlevel 3 (powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0herramientas.ps1" & goto menu)
if errorlevel 2 (powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0optimizar.ps1" --diagnostico & pause & goto menu)
if errorlevel 1 (powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0optimizar.ps1" & pause & goto menu)
goto menu

:manual
if exist "%~dp0GUIA MANUAL TV BOX.txt" (
  start "" notepad "%~dp0GUIA MANUAL TV BOX.txt"
) else (
  start "" notepad "%~dp0GUIA_MANUAL.md"
)
goto menu
