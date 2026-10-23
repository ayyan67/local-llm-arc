@echo off
REM L3-8B-Sunfall-v0.4-Stheno-v3.2 (Q6_K imatrix) - 8B creative-writing model, fully in VRAM. SYCL backend.
REM Sampling = author-recommended Stheno settings. Web UI + OpenAI API at http://localhost:8080
echo Cleaning up any existing llama-server instances...
taskkill /F /IM llama-server.exe >NUL 2>&1
timeout /t 2 /nobreak >NUL
REM LLM_HOME = the folder that holds bin\, models\ and logs\ (defaults to the parent of this launchers\ folder)
if not defined LLM_HOME set "LLM_HOME=%~dp0.."
cd /d "%LLM_HOME%"
set ONEAPI_DEVICE_SELECTOR=level_zero:0
echo.
echo Starting llama-server (Sunfall-Stheno 8B). Load takes ~20-40 seconds.
echo NOTE: this window stays quiet - output goes to logs\server-sunfall.log
echo When ready, open:  http://localhost:8080
echo.
bin\sycl\llama-server.exe -m models\L3-8B-sunfall-v0.4-stheno-v3.2.i1-Q6_K.gguf -ngl 99 -c 8192 -fa off -ub 2048 -t 12 --temp 1.15 --min-p 0.075 --top-k 50 --top-p 1.0 --repeat-penalty 1.1 --host 127.0.0.1 --port 8080 -np 1 --log-file logs\server-sunfall.log
echo.
echo llama-server has exited. See logs\server-sunfall.log for details.
pause
