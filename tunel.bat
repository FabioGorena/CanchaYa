@echo off
REM Abre CanchaYa en internet con HTTPS (gratis, sin cuenta) para usarlo desde el iPhone u otro celular.
REM La direccion https://....trycloudflare.com aparece en tunel.log y cambia cada vez que lo abres.
REM Cierra la ventana "CanchaYa Tunel" para apagarlo.
cd /d "%~dp0"
start "CanchaYa Tunel" /min "%~dp0tunel_correr.bat"
