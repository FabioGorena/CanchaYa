@echo off
cd /d "%~dp0"
(docker ps -a --filter name=canchaya-db
docker logs canchaya-db --tail 40
netstat -ano ^| findstr :5432) > "%~dp0diagnostico.log" 2>&1
