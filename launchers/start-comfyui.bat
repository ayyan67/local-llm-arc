@echo off
REM ComfyUI on Intel Arc A770 (PyTorch XPU) - port 8188 (8080=Hermes, 8090=LocalFlow, 8081=OpenWebUI)
REM
REM Optional flags to A/B test once baseline timings are known (add to the line below):
REM   --fp8_e4m3fn-text-enc   halve text-encoder VRAM (dequants on the fly; A770 has no native fp8)
REM   --reserve-vram 1.0      leave 1GB VRAM free if desktop/game stutters during gen
REM   --cache-classic         old node-cache behavior if workflow re-runs re-execute too much
REM   --cpu-vae               only if VAE decode ever produces black images on XPU
if not defined LLM_HOME set "LLM_HOME=%~dp0.."
cd /d "%LLM_HOME%\ComfyUI"
venv\Scripts\python.exe main.py --listen 127.0.0.1 --port 8188 --bf16-vae
