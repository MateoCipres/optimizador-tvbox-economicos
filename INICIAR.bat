@echo off
rem Doble clic aca. Menu principal del optimizador de TV Box (no instala nada en la PC).
chcp 65001 >nul
title Optimizador de TV Box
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
echo   OPTIMIZADOR DE TV BOX
echo ================================================================
echo.
echo   1. Diagnosticar y optimizar un TV Box (paso a paso, pregunta todo)
echo   2. Solo diagnostico (no cambia nada)
echo   3. Herramientas (ver pantalla, control remoto, capturas, estado, instalar APKs...)
echo   4. Abrir la guia para tecnicos
echo   0. Salir
echo.
choice /C 12340 /N /M "  Elegi una opcion: "
if errorlevel 5 exit /b 0
if errorlevel 4 (start "" "%~dp0GUIA_TECNICOS.html" & goto menu)
if errorlevel 3 (powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0herramientas.ps1" & goto menu)
if errorlevel 2 (powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0optimizar.ps1" --diagnostico & pause & goto menu)
if errorlevel 1 (powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0optimizar.ps1" & pause & goto menu)
goto menu
