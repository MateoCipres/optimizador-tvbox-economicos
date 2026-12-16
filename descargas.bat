@echo off
rem Baja adb, FLauncher y SmartTube de sus fuentes oficiales y verifica SHA256. Necesita internet una sola vez.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0descargas.ps1"
pause
