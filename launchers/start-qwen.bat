@echo off
REM Qwen3.6-35B-A3B on Intel Arc A770 16GB - Vulkan backend. Web UI + OpenAI API at http://localhost:8080
REM Kills any existing llama-server first so exactly ONE instance ever runs (two = RAM overload = PC freeze).
REM
REM Re-tuned 2026-10-17 on Arc driver 32.0.101.9150 with a 32K-token prompt:
REM   -fa on  -b/-ub 4096 : 144 t/s prompt, 16 t/s generation, clean   <- current
REM   -fa off -ub 2048    : 140 t/s prompt, 13 t/s generation, clean   (previous config)
REM   -fa on  -ub 2048    : "//////" garbage. Do not combine flash attention with 2048 on this driver.
REM   -ub 8192            : stalls the GPU.
echo Cleaning up any existing llama-server instances...
taskkill /F /IM llama-server.exe >NUL 2>&1
timeout /t 2 /nobreak >NUL
REM LLM_HOME = the folder that holds bin\, models\ and logs\ (defaults to the parent of this launchers\ folder)
if not defined LLM_HOME set "LLM_HOME=%~dp0.."
cd /d "%LLM_HOME%"
REM Intel's Vulkan cooperative_matrix path is still unreliable on 9150 (97 t/s prompt with it vs 144 without).
set GGML_VK_DISABLE_COOPMAT=1
echo.
echo Starting llama-server. Model load takes ~30-60 s.
echo NOTE: this window stays quiet - all output goes to logs\server.log
echo When ready, open:  http://localhost:8080
echo (If the page does not load yet, wait a minute and refresh.)
echo.
bin\vulkan\llama-server.exe -m models\Qwen3.6-35B-A3B-UD-Q4_K_XL.gguf --device Vulkan0 --fit on --load-mode none -c 32768 -fa on -b 4096 -ub 4096 -t 12 --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0 --host 127.0.0.1 --port 8080 -np 1 --log-file logs\server.log
echo.
echo llama-server has exited. See logs\server.log for details.
pause
