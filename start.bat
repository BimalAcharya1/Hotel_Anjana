@echo off
setlocal
cd /d "%~dp0"
start "Anjana API" cmd /k "cd /d ""%~dp0server"" && npm run dev"
timeout /t 4 /nobreak >nul
start "Anjana Client" cmd /k "cd /d ""%~dp0client"" && npm run dev"
timeout /t 6 /nobreak >nul
start "" http://localhost:5173