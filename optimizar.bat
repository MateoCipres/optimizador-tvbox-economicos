@echo off
rem Optimizador de TV Box. Ejemplos:
rem   optimizar.bat                                   (pregunta la IP)
rem   optimizar.bat 192.168.1.50 --diagnostico        (solo revisa, no cambia nada)
rem   optimizar.bat 192.168.1.50 --perfil perfiles\q9max-s905w.json
rem   optimizar.bat 192.168.1.50 --modo-seguro
chcp 65001 >nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0optimizar.ps1" %*
pause
