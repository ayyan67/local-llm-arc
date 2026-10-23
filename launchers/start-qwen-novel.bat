@echo off
REM Qwen3.6-35B-A3B for long-form writing (64K context) - Vulkan, tuned 2026-10-08.
REM   Vulkan, not SYCL: SYCL works again on Arc driver 32.0.101.9150 (2026-10-17) but generates slower at
REM   depth (9 vs 16 t/s at 32K; prompt 410 vs 144 t/s). Vulkan wins for chapter writing.
REM   -fa on + 4096 batch: measured 213 t/s prompt ingest at 29K tokens (old flags: 109 t/s),
REM   22-27 t/s writing. -ub 8192 stalls the GPU - don't go higher.
REM   -ub 2048 with -fa on = ////// garbage on driver 9150 (re-measured 2026-10-17) - don't go lower either.
REM   64K context: Qwen3.6's hybrid attention keeps the KV cache small, so this costs little VRAM.
echo Cleaning up any existing llama-server instances...
taskkill /F /IM llama-server.exe >NUL 2>&1
timeout /t 2 /nobreak >NUL
REM LLM_HOME = the folder that holds bin\, models\ and logs\ (defaults to the parent of this launchers\ folder)
if not defined LLM_HOME set "LLM_HOME=%~dp0.."
cd /d "%LLM_HOME%"
REM Intel driver's cooperative_matrix implementation is broken - corrupts long prompts into ////// spam.
set GGML_VK_DISABLE_COOPMAT=1
echo.
echo Starting Qwen3.6 (Vulkan, 64K, long-form tuning). Model load takes ~30-60 s.
echo Output goes to logs\server-novel.log. When ready: http://localhost:8080
echo.
bin\vulkan\llama-server.exe -m models\Qwen3.6-35B-A3B-UD-Q4_K_XL.gguf --device Vulkan0 --fit on --load-mode none -c 65536 -fa on -b 4096 -ub 4096 -t 12 --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0 --host 127.0.0.1 --port 8080 -np 1 --log-file logs\server-novel.log
echo.
echo llama-server has exited. See logs\server-novel.log for details.
pause
