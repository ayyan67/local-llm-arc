@echo off
REM AGENT MODE, 3-BIT BUILD - same flags as start-agent.bat with the UD-IQ3_S file (13.7 GB instead of 22.4 GB).
REM Measured 2026-11-28 at 64K + vision: 4.9 GB of system RAM held (13.2 GB for Q4), 26 t/s generation (23 for Q4),
REM 192 t/s prompt on a 10K-token prompt (228 for Q4). See notes\quant-and-model-trials-2026-11.md.
REM The measurements below are the 4-bit build's.
REM Qwen3.6-35B-A3B + vision (mmproj), 64K context, tool calling (--jinja)
REM This is the always-on brain for the Hermes personal agent (Telegram bot).
REM Creative .bats (Cydonia/Sunfall) take over port 8080 when run; re-run this to restore agent duty.
REM
REM 2026-10-17 (Arc driver 32.0.101.9150): switched SYCL -> Vulkan. Measured on a 32K-token prompt:
REM   Vulkan, -fa on, -b/-ub 4096, f16 KV, mmproj:  197 t/s prompt, 19 t/s generation, clean output
REM   SYCL,   -fa on, q8 KV (previous config):     151 t/s prompt,  4 t/s generation at depth
REM   SYCL,   -fa off, f16 KV 64K + mmproj:        out of GPU memory at startup
REM   Vulkan -ub 2048 with -fa on = "//////" garbage on this driver. Keep 4096 (and never 8192: GPU stalls).
echo Cleaning up any existing llama-server instances...
taskkill /F /IM llama-server.exe >NUL 2>&1
timeout /t 2 /nobreak >NUL
REM LLM_HOME = the folder that holds bin\, models\ and logs\ (defaults to the parent of this launchers\ folder)
if not defined LLM_HOME set "LLM_HOME=%~dp0.."
cd /d "%LLM_HOME%"
REM Intel's Vulkan cooperative_matrix path is still unreliable on 9150 (97 t/s prompt with it vs 144 without).
set GGML_VK_DISABLE_COOPMAT=1
echo.
echo Starting llama-server (AGENT MODE 3-bit: Qwen3.6 IQ3_S + vision, 64K ctx, Vulkan). Load takes ~30-60 s.
echo NOTE: this window stays quiet - output goes to logs\server-agent-q3.log
echo When ready: http://localhost:8080  (Hermes talks to http://127.0.0.1:8080/v1)
echo.
bin\vulkan\llama-server.exe -m models\Qwen3.6-35B-A3B-UD-IQ3_S.gguf -a qwen3.6-35b-a3b --mmproj models\Qwen3.6-35B-A3B-mmproj-F16.gguf --jinja --device Vulkan0 --fit on --load-mode none -c 65536 -fa on -b 4096 -ub 4096 -t 12 --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0 --host 127.0.0.1 --port 8080 -np 1 --log-file logs\server-agent-q3.log
echo.
echo llama-server has exited. See logs\server-agent-q3.log for details.
pause
