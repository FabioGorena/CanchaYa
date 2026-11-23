@echo off
REM Borra la base y la vuelve a crear con los datos de prueba originales
cd /d "%~dp0"
echo Reiniciando la base de datos...
docker compose down -v > "%~dp0reiniciar.log" 2>&1
docker compose up -d >> "%~dp0reiniciar.log" 2>&1
timeout /t 8 /nobreak >nul
echo LISTO >> "%~dp0reiniciar.log"
