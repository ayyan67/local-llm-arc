# local-llm-arc

Notes, launchers and agent skills from running local LLMs on an Intel Arc A770 16GB.
The machine is an i7-13700K with 32GB RAM and a single Arc A770 16GB, running Windows 11.
Everything here was measured on that one box, so treat the numbers as one data point, not a
benchmark suite.

## Headline results

- **Qwen3.6-35B-A3B (MoE, ~3B active) with vision and tool calling at 64K context runs at
  ~19–21 t/s on a 16GB card** (llama.cpp Vulkan, `-fa on -b 4096 -ub 4096`, expert weights
  offloaded to RAM with `--fit on --load-mode none`). Prompt ingest 197 t/s on a 32K-token
  prompt. This is the always-on model behind the Hermes agent.
- **SYCL vs Vulkan at 32K:** SYCL ingests prompts much faster (410 t/s vs 197 t/s) but generates
  slower at depth (9 vs 19 t/s), and 64K + mmproj OOMs on SYCL. Vulkan for anything
  interactive; SYCL for huge one-shot prompts.
- **The coopmat bug:** Intel's Windows driver advertises `VK_KHR_cooperative_matrix` but the
  implementation corrupts long prompts (~10K+ tokens) into endless `//////`. `GGML_VK_DISABLE_COOPMAT=1`
  fixes it at a ~13% prompt-speed cost (llama.cpp issues #20554, #16188; flash attention on
  Vulkan had a related failure, #17628, which cleared up on driver 9150 as long as `-ub` is 4096,
  not 2048).
- **Dense vs MoE on 16GB:** a dense model must fit entirely in VRAM or the driver silently spills
  to system RAM and speed collapses (24B at Q4_K_M 13.4GB = 5 t/s; same model at IQ4_XS 11.9GB =
  14 t/s). MoE models can be far larger than VRAM because the experts offload cleanly.
- **Driver regression:** Windows Update quietly rolled the Arc driver back from 8864 to the
  April-2025 6790, whose Level Zero made the SYCL build die silently at "threadpool init".
  Installing 32.0.101.9150 (Level Zero 1.33.1) fixed it.

- **3-bit vs 4-bit of the same MoE (Nov 2026):** Qwen3.6-35B-A3B UD-IQ3_S (13.7GB) holds 4.9GB of system
  RAM at 64K + vision where UD-Q4_K_XL (22.4GB) holds 13.2GB, generates at 26 vs 23 t/s, and ingests prompts
  at 192 vs 228 t/s. On one real long-document review both quoted the source accurately. On a 32GB machine
  the 3-bit file is the easier daily build.
- **inferzero vs llama.cpp Vulkan, same 3-bit file (Nov 2026):** a 10K-token prompt goes in at 1,358 t/s
  instead of 192 and comes out at 40 t/s instead of 26; a 49.6K-token prompt takes 75 s end to end; the card
  runs cooler (66-80C). Exact-quote retrieval, vision, JSON, a tool call and one short Hermes task all
  checked out. Experimental backend, one afternoon, no long agent sessions yet.
- **A newer dense model is not an upgrade on this backend:** Qwen3.8-27B (IQ3_S, 12.1GB) runs at 11 t/s with
  every layer on the card at 16K, 6 t/s at 32K with `--fit on`, and its MTP speculative decoding made it slower
  (7 t/s at 100% draft acceptance). It also pushed the card to 94C. On inferzero the same file does 13 t/s,
  17 with MTP, and still overheats on a long reasoning job; the 35B MoE stays the daily model.
- **Hermes on a one-slot local server loses about 30 s per model call to its own session-title request:**
  a three-call file task took 98 s on inferzero and 17 s with `auxiliary.title_generation` off. When the title
  request times out, Hermes moves to a paid hosted fallback if a key for one is set.
- **llama-server drops WebP images without an error** and the model then describes a picture it never saw.
  PNG and JPEG work. Check the prompt-token count.
- **Heat:** the Arc driver's Level Zero library reports the card's temperature and its own 90C limit with no
  extra software. This card idles at 60-78C and reaches 80-86C on back-to-back jobs, so the worker script
  holds new jobs at 84C and suspends the server at 88C.

The November trials are in `notes/quant-and-model-trials-2026-11.md`. All earlier tables and the full history
are in `notes/arc-benchmarks.md`.

## What's in here

| Folder | What |
|---|---|
| `notes/arc-benchmarks.md` | llama.cpp on the A770: every config tried, with prompt/generation speeds, the coopmat and flash-attention findings, flags explained, driver notes. |
| `notes/image-gen.md` | ComfyUI on PyTorch XPU: Anima / Z-Image / Qwen-Image-Edit timings, VRAM coexistence rules, Open WebUI image loop, first-run checklist. |
| `notes/quant-and-model-trials-2026-11.md` | Nov 2026: 3-bit vs 4-bit of the 35B MoE, context cost and the KV arithmetic, inferzero vs llama.cpp on the same file, Qwen3.8-27B dense and MTP on Vulkan and on inferzero, Hermes on inferzero and its title-request stall, heat limits, and the integration pitfalls (WebP, JSON fences, reasoning and `max_tokens`). |
| `local-agent/` | `local_agent.py`: one stdlib script that lets other tools and coding agents call the local model (`ask` for one answer, `agent` for a Hermes run in a folder), with RAM, GPU-contention and heat guards; plus a `SKILL.md` that makes Claude Code and Codex aware of it. |
| `launchers/` | The `.bat`/`.ps1` launchers: one per model config, plus `start-all` / `stop-all` / `kill-all` for the ComfyUI + model server + Open WebUI stack. They expect `bin\`, `models\` and `logs\` under `%LLM_HOME%` (defaults to the parent of `launchers\`). |
| `hermes/` | The spec, profile template and three skills I wrote on top of NousResearch's [hermes-agent](https://github.com/NousResearch/hermes-agent). |

The speech side of the same machine (the whisper.cpp SYCL build, LocalFlow dictation and the
Scribe meeting transcriber, whose review pass talks to the Qwen server launched from here) is in
[arc-whisper](https://github.com/ayyan67/arc-whisper).

Not included: model weights, llama.cpp / whisper.cpp binaries, ComfyUI, Open WebUI, recordings,
logs, or any third-party repo. See `.gitignore`.

## Status notes

- Hermes is NousResearch's agent; I wrote the skills, the pipeline spec and the launchers,
  not the agent. The Telegram gateway and the `gmail-receipts` + `marketplace-lister` skills
  were exercised end to end. The `job-digest` morning cron is specified but was not deployed.
- The pipeline spec was written before the build and assumed Ollama/IPEX-LLM with an 8B model;
  what got built is llama.cpp Vulkan with the 35B MoE. The spec is kept as written, with a note.
- Some launchers (`start-cydonia`, `start-sunfall`, `start-orion`) are for other models I
  tried for creative writing; they are here mainly as dense-vs-MoE and SYCL-vs-Vulkan data points.
- Scripts are Windows-specific (cmd, PowerShell, pywin32, WASAPI loopback).

## License

MIT, see `LICENSE`.
