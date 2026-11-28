@echo off
REM Revisa si Flutter esta instalado y listo
cd /d "%~dp0"
(where flutter & call flutter --version & call flutter doctor -v) > flutter_check.log 2>&1
echo FIN >> flutter_check.log
