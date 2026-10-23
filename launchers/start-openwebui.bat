@echo off
REM Open WebUI - chat frontend for the image-gen loop, port 8081
REM Talks to: Hermes llama.cpp (8080, chat+vision) and ComfyUI (8188, image gen).
REM Start those first: start-agent.bat and start-comfyui.bat
REM LLM_HOME = the folder that holds bin\, models\ and logs\ (defaults to the parent of this launchers\ folder)
if not defined LLM_HOME set "LLM_HOME=%~dp0.."
cd /d "%LLM_HOME%"

set PORT=8081
set OPENAI_API_BASE_URL=http://127.0.0.1:8080/v1
set OPENAI_API_KEY=none
set ENABLE_OLLAMA_API=false
set ENABLE_IMAGE_GENERATION=true
set IMAGE_GENERATION_ENGINE=comfyui
set COMFYUI_BASE_URL=http://127.0.0.1:8188
set WEBUI_AUTH=false
set DATA_DIR=%LLM_HOME%\open-webui-data

open-webui-venv\Scripts\open-webui.exe serve --port 8081
