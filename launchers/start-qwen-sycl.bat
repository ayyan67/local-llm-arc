@echo off
REM Qwen3.6-35B-A3B (stock) - SYCL backend. 32K context.
REM WORKS AGAIN as of Arc driver 32.0.101.9150 (2026-10-17; the April-2025 6790 driver's old Level Zero
REM made this build die silently at "threadpool init"). Measured on a 32K-token prompt:
REM   SYCL  -fa off: 410 t/s prompt,  9 t/s generation at depth   <- this file. Best for huge one-shot prompts.
REM   Vulkan -fa on: 144 t/s prompt, 16 t/s generation at depth   <- start-qwen.bat. Better for chat/novels.
REM Keep -fa off on SYCL: -fa on + q8 KV measured 4 t/s generation. 64K ctx + mmproj OOMs on SYCL - use Vulkan.
echo Cleaning up any existing llama-server instances...
taskkill /F /IM llama-server.exe >NUL 2>&1
timeout /t 2 /nobreak >NUL
REM LLM_HOME = the folder that holds bin\, models\ and logs\ (defaults to the parent of this launchers\ folder)
if not defined LLM_HOME set "LLM_HOME=%~dp0.."
cd /d "%LLM_HOME%"
set ONEAPI_DEVICE_SELECTOR=level_zero:0
echo.
echo Starting llama-server (Qwen3.6, SYCL). Model load takes 1-2 minutes.
echo NOTE: this window stays quiet - output goes to logs\server-sycl.log
echo When ready, open:  http://localhost:8080
echo.
bin\sycl\llama-server.exe -m models\Qwen3.6-35B-A3B-UD-Q4_K_XL.gguf --fit on --load-mode none -c 32768 -fa off -ub 2048 -t 12 --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0 --host 127.0.0.1 --port 8080 -np 1 --log-file logs\server-sycl.log
echo.
echo llama-server has exited. See logs\server-sycl.log for details.
pause
