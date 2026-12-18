@echo off
rem optiTECH TV Box by Troya Tech: abre la app de ventanas (sin consola).
rem Si algo falla, usa INICIAR.bat (la misma herramienta, en consola).
set "PSX=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\System32\conhost.exe" (
  start "" "%SystemRoot%\System32\conhost.exe" --headless "%PSX%" -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0app\optitech.ps1"
) else (
  start "" "%PSX%" -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0app\optitech.ps1"
)
