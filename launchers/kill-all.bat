@echo off
setlocal
title Local AI Stack - FORCE KILL

echo ==========================================================
echo   FORCE-KILLING all Local AI Stack processes
echo   (use stop-all.bat for a graceful shutdown instead)
echo ==========================================================
echo.

REM --- 1. Anything listening on our ports ---
echo Killing by port (8080 Hermes, 8081 Open WebUI, 8188 ComfyUI)...
for %%N in (8080 8081 8188) do (
    for /f "tokens=5" %%P in ('netstat -ano ^| findstr /r /c:"TCP.*:%%N .*LISTENING"') do (
        if not "%%P"=="0" (
            taskkill /PID %%P /T /F >NUL 2>&1
            echo   killed PID %%P on port %%N
        )
    )
)

REM --- 2. Known executables by name ---
echo Killing known executables...
for %%X in (llama-server.exe open-webui.exe) do (
    taskkill /IM %%X /T /F >NUL 2>&1
    if not errorlevel 1 echo   killed %%X
)

REM --- 3. Orphaned python processes belonging to THIS stack only ---
REM     Verified to skip LocalFlow dictation and the Hermes agent gateway.
echo Killing orphaned stack python processes...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0kill-stack-python.ps1"

REM --- 4. Optional: LocalFlow dictation whisper server (holds ~570MB VRAM) ---
tasklist /FI "IMAGENAME eq whisper-server.exe" 2>NUL | findstr /i "whisper-server" >NUL 2>&1
if not errorlevel 1 (
    echo.
    %SystemRoot%\System32\choice.exe /c YN /n /m "LocalFlow whisper-server is running. Kill it too? [Y/N] "
    if not errorlevel 2 (
        taskkill /IM whisper-server.exe /T /F >NUL 2>&1
        echo   killed whisper-server.exe
    )
)

REM --- 5. Verify ---
echo.
echo Verifying...
set "_stuck="
for %%N in (8080 8081 8188) do (
    netstat -ano | findstr /r /c:"TCP.*:%%N .*LISTENING" >NUL 2>&1
    if not errorlevel 1 (
        echo   WARNING: port %%N still listening
        set "_stuck=1"
    )
)
if not defined _stuck echo   All ports clear. No stack processes remain.

echo.
ping -n 9 127.0.0.1 >NUL 2>&1
exit /b 0
