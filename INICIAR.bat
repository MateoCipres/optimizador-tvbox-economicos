@echo off
rem Doble clic acá. Pregunta la IP del box y hace todo paso a paso, preguntando antes de cada cambio.
chcp 65001 >nul
title Optimizador de TV Box
if not exist "%~dp0herramientas\platform-tools\adb.exe" (
  echo.
  echo  Falta la herramienta adb. Con internet, ejecuta descargas.bat una vez y despues volve a abrir INICIAR.bat.
  echo.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0optimizar.ps1"
pause
