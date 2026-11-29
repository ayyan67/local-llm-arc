---
name: local-llm
description: Hand work to the free local Qwen model on this PC (Qwen3.6-35B-A3B, text and vision, 64K context, about 19 tokens/s). Use for bulk or repetitive jobs that do not need a frontier model, such as cold reads, first-pass review, summarising or classifying many files, extracting fields, checking images against a description, or drafts you will revise yourself; also when the user asks for the local model, Qwen, Hermes or a "local agent". Do not use for final-quality writing, hard reasoning, or anything you would not check afterwards.
---

# Local LLM (Qwen on this PC)

One script, usable from any folder:

```
python <LLM_HOME>\local-agent\local_agent.py <command>
```

| Command | What it does |
|---|---|
| `status` | Is the model server up, is ComfyUI up, how much RAM is free |
| `ask [prompt]` | One answer, no tools. Text out on stdout |
| `agent [prompt] --in DIR` | Hermes agent working in DIR with file and terminal tools (the local `codex exec`) |
| `start` / `stop` | Start or stop the model server by hand |

The prompt is the argument, or stdin when left out. Pipe long prompts in: `python ...\local_agent.py ask < brief.md`.

## ask

```
python <LLM_HOME>\local-agent\local_agent.py ask "Which of these lines repeat a fact?" -f chapter1.md -f chapter2.md -o review.md
python <LLM_HOME>\local-agent\local_agent.py ask "Does she wear glasses here? Answer yes or no, then one sentence." -i scene.png --no-think
```

- `-f FILE` appends a text file to the prompt (repeatable). `-i IMAGE` attaches an image (repeatable).
- `-s TEXT` system prompt. `--json` asks for a JSON object. `-o FILE` writes the answer to a file.
- `--no-think` skips the reasoning pass: use it for simple yes/no, extraction and classification; leave thinking on for review and judgement.
- `--max-tokens N` caps reasoning plus answer (default 8192). Token counts, speed and the finish reason go to stderr; a finish of `length` means the cap cut it off.

## agent

```
python <LLM_HOME>\local-agent\local_agent.py agent --in C:\path\to\project < task.md
```

- Runs Hermes once in that folder with `file,terminal` tools and prints its final message. `-t file,terminal,web,vision` changes the toolsets; `--max-turns N` (default 40).
- Hermes runs from the script's own home (`local-agent\hermes-home`), not the user's personal one: no persona, memory, skills or API keys from their own agent are in play, and its sessions are kept apart.
- It runs with `--ignore-rules`, so the user's personal agent memory and persona stay out of project work.
- Hermes asks approval for commands it considers dangerous, and nobody is there to approve: such a step fails. Pass `--yolo` only when the user has agreed to that for this task.

## Limits to plan around

- **It shares the GPU with ComfyUI.** `start` refuses while ComfyUI is up (port 8188) or free RAM is under 14 GB. Do not pass `--force` without the user's say-so: loading the model on a full PC can freeze it. If it refuses, tell the user what is in the way.
- **Two builds of Qwen3.6-35B-A3B.** `--build q3` (3-bit, holds about 5 GB of RAM, needs 8 free, 26-29 tokens/s) or `--build q4` (4-bit, holds 13 GB, needs 14 free, 22-24 tokens/s, slightly faster at reading). The default flag is q4; prefer q3 when RAM is short, which is usual on this PC. On one real review job they were equally accurate. The flag only matters when the server has to be started; a running server is used as it is. Every call prints on stderr the model file that answered: report that, not the flag you passed.
- **Speed, measured.** Loading takes about 25 s. Writing runs at 22 to 28 tokens/s and thinking counts: a cold read of one 10,000-token script took 6 to 9 minutes. A trivial two-step `agent` task takes about 20 s on inferzero; on llama.cpp it took over 2 minutes before a stalled Hermes side request was switched off on 2026-11-28, and has not been re-timed since. Budget for it and keep jobs small.
- **Heat.** The script guards the card itself: a new job waits at 84 C, and mid-job the server is paused at 88 C and resumed at 78 C (the driver's limit is 90 C). A job that sits still for minutes may be cooling, not hung; the stderr line says how long it paused. Back-to-back jobs do run the card to 80-86 C, so leave gaps in a long batch.
- **Failures are loud.** A cut-off, empty or non-JSON answer exits with code 2 and writes nothing: raise `--max-tokens` or use `--no-think`, do not retry blindly.
- **Images.** Any format works (WebP is converted for you). The model described a CG and a sprite accurately; still check what it says against the picture when it matters.
- **One request at a time** (`-np 1`). Do not run calls in parallel; queue them.
- **64K tokens of context**, prompt and answer together. Split bigger jobs by file or by day.
- **Weaker than you.** Treat its output as a draft or a list of leads. In a test review of a long script it quoted the source accurately and stayed on the part it was given, but about half of the "problems" it reported were not problems. Verify claims against the files before acting on them or reporting them. It can refuse some fiction content; a system prompt naming the job ("you are reviewing a fiction manuscript for an editor") usually settles it.
- **Stop it when the GPU is needed for something else** (`stop`), and say so. The same server is the brain of the user's Hermes Telegram agent, so leave it running otherwise.

Setup notes, measurements and the model choice are in `the README next to the script`.
