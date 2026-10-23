@echo off
REM Stops ALL llama-server instances.
taskkill /F /IM llama-server.exe >NUL 2>&1
if errorlevel 1 ( echo No llama-server was running. ) else ( echo llama-server stopped. )
pause
