# local-agent: the local model as a worker other tools can call

One standard-library Python script that lets any project, and any coding agent (Claude Code, Codex), hand work
to the llama.cpp server from `launchers\start-agent.bat`. It installs nothing: it drives that server and, for
tool-using runs, an existing [hermes-agent](https://github.com/NousResearch/hermes-agent) install.

```
python local_agent.py status
python local_agent.py ask "question" -f notes.md -i picture.png -o answer.md
python local_agent.py agent --in C:\some\project < task.md
python local_agent.py stop
```

| Command | What it does |
|---|---|
| `status` | Which model file is loaded (asked from the server's `/props`), whether ComfyUI is up, GPU temperature, free RAM |
| `ask` | One answer, no tools. Text files are appended to the prompt; images are attached for the vision projector. `--no-think`, `--json`, `-s`, `--max-tokens`, `-o` |
| `agent --in DIR` | One Hermes run in that folder with `file,terminal` tools; prints its final message. The local `codex exec` |
| `start --build q4\|q3` / `stop` | Start `start-agent.bat` or `start-agent-q3.bat` and wait for `/health`; stop the server |

The prompt is the argument, or stdin when left out. `ask` and `agent` start the server themselves.

## What it guards against

Each of these came from a real failure on this machine (details in `notes\quant-and-model-trials-2026-11.md`):

- **Loading on a full PC.** `start` refuses while ComfyUI answers on port 8188 (both want the whole GPU) or when
  free RAM is under the build's floor (14 GB for Q4, 8 GB for IQ3_S), unless `--force`.
- **Heat.** A new job waits at 84 C; mid-job the server is suspended at 88 C and resumed at 78 C. The Arc
  driver's own limit is 90 C; the temperature comes from the driver's Level Zero library.
- **Silent wrong answers.** A cut-off, empty or non-JSON answer exits with code 2 and writes nothing. Images
  that are not PNG or JPEG are converted first (the server drops WebP without an error), and a prompt-token
  count too small for the images sent fails the call.
- **Not knowing what answered.** Every call prints the model file and context size the server reports.
- **Hermes's own config and side requests.** `agent` runs Hermes with `HERMES_HOME` set to `hermes-home\`
  beside the script and writes that folder's `config.yaml` each run. The endpoint is the server in use;
  session titles are off, because that side request stalled every model call for 30 s (section 7 of the
  November notes); and the folder holds no API keys, so no fallback can reach a hosted model. A personal
  Hermes install's persona, memory and skills stay out of project work. The project's `AGENTS.md` is passed
  in the prompt because `--ignore-rules` skips it.
- **A guard that cannot see the server.** From a sandbox Windows may refuse to list or open the server
  process. RAM then reads as "not readable" instead of 0.0 GB, and a heat pause that suspended nothing says so
  and marks the run as having run hot, instead of reporting a pause that did not happen.
- **Two callers starting the server at once** (a lock file), and **callers hanging** on the server's inherited
  stdout.

## Another server on another port

`LOCAL_AGENT_URL` points `ask`, `agent` and `status` at a different OpenAI-compatible server, for example inferzero on
`http://127.0.0.1:8090`. The script reads either server's `/props`, measures and heat-pauses `serverz.exe` as well
as `llama-server.exe`, but only ever starts or stops llama.cpp: start the other server yourself.

## Making coding agents aware of it

`SKILL.md` here is a skill in the format both Claude Code and Codex read. Copy it to
`%USERPROFILE%\.claude\skills\local-llm\SKILL.md` and `%USERPROFILE%\.codex\skills\local-llm\SKILL.md` and fix
the script path inside it. The agent then sees "local-llm" in every project: when to use the local model (bulk,
repetitive, checkable work), when not to, the commands, and the limits.

## Layout it expects

The script sits in a folder next to `bin\`, `models\` and `logs\`; it looks for the launchers in its parent
folder, then in `launchers\` under it. Windows only (`tasklist`, `taskkill`, `ntdll`, the Arc driver's
`ze_loader.dll`). Pillow is optional, used only to convert image formats.

## Checked and not checked

Checked with real answers on both builds: `ask` with text, files, images, `--no-think`, `--json`, a cut-off
answer; `agent` on a two-step file task (also against inferzero); start through a captured pipe; process suspend and resume.
Not checked: the heat pause firing on a live job, two real callers racing to start, `--yolo`, Hermes's `web`
and `vision` toolsets, prompts near the context limit.
