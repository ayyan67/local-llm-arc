@echo off
title Hermes model server - live activity
echo ==========================================================
echo   Watching the model server (logs\server-agent.log)
echo ==========================================================
echo.
echo   n_past / n_prompt = reading your prompt (prompt processing)
echo   n_gen             = writing the answer (generation)
echo   tg                = tokens per second
echo.
echo   Blank screen in Open WebUI + rising n_gen = it IS working,
echo   Qwen is in its hidden "thinking" phase.
echo.
echo   Close this window any time - it does not affect the server.
echo ----------------------------------------------------------
echo.
if not defined LLM_HOME set "LLM_HOME=%~dp0.."
powershell -NoProfile -Command ^
  "Get-Content -Path '%LLM_HOME%\logs\server-agent.log' -Wait -Tail 5 |" ^
  "Where-Object { $_ -match 'n_gen|n_past|prompt done|processing task|slot released|new prompt' } |" ^
  "ForEach-Object { ($_ -replace '\x1b\[[0-9;]*m','') }"
