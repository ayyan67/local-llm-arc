@echo off
REM Orion-26B-A4B-v1 (IQ4_XS) - creative-writing MoE with a thinking channel. SYCL backend.
REM MoE (4B active): experts offload to RAM like Qwen. Gemma-4-style template (--jinja for the stock web UI).
echo Cleaning up any existing llama-server instances...
taskkill /F /IM llama-server.exe >NUL 2>&1
timeout /t 2 /nobreak >NUL
REM LLM_HOME = the folder that holds bin\, models\ and logs\ (defaults to the parent of this launchers\ folder)
if not defined LLM_HOME set "LLM_HOME=%~dp0.."
cd /d "%LLM_HOME%"
set ONEAPI_DEVICE_SELECTOR=level_zero:0
echo.
echo Starting llama-server (Orion 26B MoE). Model load takes ~1-2 minutes.
echo NOTE: this window stays quiet - output goes to logs\server-orion.log
echo When ready, open:  http://localhost:8080
echo.
bin\sycl\llama-server.exe -m models\Orion-26B-A4B-v1-IQ4_XS.gguf --fit on --load-mode none -c 32768 -ctk q8_0 -ctv q8_0 -fa on -ub 2048 -t 12 --jinja --temp 1.0 --top-p 0.95 --top-k 64 --min-p 0.0 --host 127.0.0.1 --port 8080 -np 1 --log-file logs\server-orion.log
echo.
echo llama-server has exited. See logs\server-orion.log for details.
pause
