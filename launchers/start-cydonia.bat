@echo off
REM Cydonia-24B-v4.3 (IQ4_XS) - dense 24B creative-writing model (Mistral Small base). SYCL backend.
REM Dense model: must fit fully in the 16GB VRAM or the Intel driver spills to RAM (Q4_K_M 13.4GB = 5 t/s; IQ4_XS 11.9GB = 14 t/s).
echo Cleaning up any existing llama-server instances...
taskkill /F /IM llama-server.exe >NUL 2>&1
timeout /t 2 /nobreak >NUL
REM LLM_HOME = the folder that holds bin\, models\ and logs\ (defaults to the parent of this launchers\ folder)
if not defined LLM_HOME set "LLM_HOME=%~dp0.."
cd /d "%LLM_HOME%"
set ONEAPI_DEVICE_SELECTOR=level_zero:0
echo.
echo Starting llama-server (Cydonia 24B). Model load takes ~1 minute.
echo NOTE: this window stays quiet - output goes to logs\server-cydonia.log
echo When ready, open:  http://localhost:8080
echo.
bin\sycl\llama-server.exe -m models\Cydonia-24B-v4.3.i1-IQ4_XS.gguf -ngl 99 --load-mode none -c 16384 -ctk q8_0 -ctv q8_0 -fa on -ub 1024 -t 12 --temp 0.8 --top-p 0.95 --min-p 0.05 --host 127.0.0.1 --port 8080 -np 1 --log-file logs\server-cydonia.log
echo.
echo llama-server has exited. See logs\server-cydonia.log for details.
pause
