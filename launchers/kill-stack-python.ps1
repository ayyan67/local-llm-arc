# Helper for stop-all.bat / kill-all.bat — terminates leftover processes belonging ONLY to
# the local AI stack:
#   1. python running ComfyUI (its command line is relative: "venv\Scripts\python.exe main.py --port 8188")
#      or Open WebUI
#   2. the cmd.exe wrappers left hanging by our launcher .bats (start-agent.bat ends in `pause`,
#      so its console sits there forever after the server exits)
# Deliberately does NOT match LocalFlow dictation, the Hermes agent gateway, or unrelated python.
# NOTE: the patterns below assume the stack lives in a folder named Local_LLM (ComfyUI\ and
# open-webui-venv\ directly under it); adjust $pyPat / $cmdPat if yours is named differently.
# NOTE: the patterns below assume the stack lives in a folder named Local_LLM (ComfyUI\ and
# open-webui-venv\ directly under it); adjust $pyPat / $cmdPat if yours is named differently.
param([switch]$WhatIf)

$pyPat  = 'Local_LLM\\ComfyUI|open-webui-venv|main\.py.*--port\s+8188'
$cmdPat = 'Local_LLM\\start-(all|agent|comfyui|openwebui)\.bat'

$targets = @()

$targets += Get-CimInstance Win32_Process -Filter "Name='python.exe' OR Name='pythonw.exe'" |
    Where-Object {
        ($_.CommandLine -match $pyPat) -or
        ($_.ExecutablePath -match 'Local_LLM\\(ComfyUI|open-webui-venv)')
    }

# leftover launcher consoles (skip the one we are running inside, if any)
$me = $PID
$targets += Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" |
    Where-Object { $_.CommandLine -match $cmdPat -and $_.ProcessId -ne $me }

if (-not $targets) {
    Write-Host '   no orphaned stack processes'
    return
}

foreach ($p in $targets) {
    if ($WhatIf) {
        Write-Host ('   WOULD KILL PID {0} ({1})' -f $p.ProcessId, $p.Name)
    } else {
        Write-Host ('   killed PID {0} ({1})' -f $p.ProcessId, $p.Name)
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
    }
}
