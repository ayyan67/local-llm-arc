@echo off
setlocal enabledelayedexpansion
title Local AI Stack - Launcher

echo ==========================================================
echo   Starting Local AI Stack
echo   ComfyUI 8188  ^|  Hermes 8080  ^|  Open WebUI 8081
echo ==========================================================
echo.
echo Each service opens its own minimized window (check the taskbar for logs).
echo Run stop-all.bat when you are done - it frees VRAM for gaming.
echo.

echo [1/3] ComfyUI (image generation)...
start "ComfyUI" /min cmd /c "%~dp0start-comfyui.bat"

echo [2/3] Hermes model server (Qwen3.6-35B + vision, Vulkan) - ~1 min load...
start "Hermes llama-server" /min cmd /c "%~dp0start-agent.bat"

echo [3/3] Open WebUI (chat frontend)...
start "Open WebUI" /min cmd /c "%~dp0start-openwebui.bat"

echo.
echo Waiting for services to come up...
echo.

call :waitfor 8188 "ComfyUI     " /       40
call :waitfor 8081 "Open WebUI  " health   60
call :waitfor 8080 "Hermes model" health  120

echo.
echo ==========================================================
echo   Ready.  Chat + images:  http://127.0.0.1:8081
echo           ComfyUI direct: http://127.0.0.1:8188
echo ==========================================================
echo.
%SystemRoot%\System32\choice.exe /c YN /n /m "Open Open WebUI in your browser now? [Y/N] "
if errorlevel 2 goto :done
start "" http://127.0.0.1:8081

:done
echo.
echo This launcher window can be closed - the services keep running.
ping -n 9 127.0.0.1 >NUL 2>&1
exit /b 0

REM ---- :waitfor <port> <label> <path> <max_tries> ----
:waitfor
set "_port=%~1"
set "_label=%~2"
set "_path=%~3"
set "_max=%~4"
set /a _try=0
:wf_loop
set /a _try+=1
curl -s -o NUL -m 3 "http://127.0.0.1:%_port%/%_path%" >NUL 2>&1
if not errorlevel 1 (
    echo   [OK]      %_label%  port %_port%
    exit /b 0
)
if !_try! GEQ %_max% (
    echo   [TIMEOUT] %_label%  port %_port% - check its window for errors
    exit /b 1
)
ping -n 4 127.0.0.1 >NUL 2>&1
goto wf_loop
