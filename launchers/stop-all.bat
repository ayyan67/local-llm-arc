@echo off
setlocal enabledelayedexpansion
title Local AI Stack - Graceful Shutdown

echo ==========================================================
echo   Stopping Local AI Stack (graceful)
echo ==========================================================
echo.

REM --- 1. Ask ComfyUI to unload models from VRAM first ---
curl -s -o NUL -m 3 http://127.0.0.1:8188/system_stats >NUL 2>&1
if not errorlevel 1 (
    echo Unloading ComfyUI models from VRAM...
    curl -s -o NUL -m 15 -X POST http://127.0.0.1:8188/free -H "Content-Type: application/json" -d "{\"unload_models\":true,\"free_memory\":true}" >NUL 2>&1
    ping -n 3 127.0.0.1 >NUL 2>&1
)

REM --- 2. Stop each service on its port ---
call :stopport 8081 "Open WebUI  "
call :stopport 8188 "ComfyUI     "
call :stopport 8080 "Hermes model"

REM --- 3. Sweep leftover launcher consoles / orphaned python ---
echo Cleaning up leftover launcher windows...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0kill-stack-python.ps1"

echo.
echo Verifying all ports are released...
REM give Windows a moment to actually release the sockets before checking
ping -n 4 127.0.0.1 >NUL 2>&1
set "_stuck="
call :checkport 8080 "Hermes model"
call :checkport 8081 "Open WebUI  "
call :checkport 8188 "ComfyUI     "

echo.
if defined _stuck (
    echo   Some services did not release their port.
    echo   Run kill-all.bat to force-terminate them.
) else (
    echo   All services stopped. VRAM is free - game away.
)
echo.
ping -n 7 127.0.0.1 >NUL 2>&1
exit /b 0

REM ---- :stopport <port> <label> ----
:stopport
set "_port=%~1"
set "_label=%~2"
set "_found="
for /f "tokens=5" %%P in ('netstat -ano ^| findstr /r /c:"TCP.*:%_port% .*LISTENING"') do (
    if not "%%P"=="0" (
        set "_found=1"
        REM polite request first
        taskkill /PID %%P >NUL 2>&1
        ping -n 4 127.0.0.1 >NUL 2>&1
        tasklist /FI "PID eq %%P" 2>NUL | findstr /i "%%P" >NUL 2>&1
        if not errorlevel 1 (
            REM still alive - terminate it and its children
            taskkill /PID %%P /T /F >NUL 2>&1
            echo   [forced]  %_label%  port %_port%
        ) else (
            echo   [stopped] %_label%  port %_port%
        )
    )
)
if not defined _found echo   [n/a]     %_label%  port %_port% was not running
exit /b 0

REM ---- :checkport <port> <label> ----
:checkport
netstat -ano | findstr /r /c:"TCP.*:%~1 .*LISTENING" >NUL 2>&1
if not errorlevel 1 (
    echo   STILL LISTENING: %~2 port %~1
    set "_stuck=1"
)
exit /b 0
