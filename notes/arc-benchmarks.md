# Local LLM on an Intel Arc A770 16GB — llama.cpp benchmark notes

Working notes for running Qwen3.6-35B-A3B (and a few other models) with llama.cpp on an
Intel Arc A770 16GB under Windows 11 (i7-13700K, 32GB RAM). Everything below was measured
on this one machine; dates are given because the Intel driver version changes the results.

Paths in the launchers are relative to `%LLM_HOME%` (the folder holding `bin\`, `models\`
and `logs\`; see `launchers/`).

## Quick start
Double-click `start-qwen.bat`, wait ~1–2 min for the model to load, then open **http://localhost:8080** for the chat UI.
The same port serves an OpenAI-compatible API (`/v1/chat/completions`) for apps like Continue, Open WebUI, Jan, etc.

To shut it down: double-click `stop-qwen.bat` (or close the server console window).
`start-qwen.bat` automatically kills any existing llama-server before launching, so running it twice
can never create two instances (two instances = ~42GB RAM demand = frozen PC).

## The lineup (2026-08-20)
| Launcher | Model | Use for | Speed | Ctx |
|---|---|---|---|---|
| **start-agent.bat** | Qwen3.6-35B-A3B + vision | ALWAYS-ON: powers the Hermes personal agent (Telegram bot) | ~21 t/s | 64K |
| start-qwen-sycl.bat | Qwen3.6-35B-A3B (stock) | daily driver chat: smarts, reasoning, long chats | ~21 t/s | 32K |
| start-cydonia.bat | Cydonia-24B-v4.3 (IQ4_XS) | dense 24B, tried for creative writing | ~14 t/s (7 at deep ctx) | 16K |
| start-sunfall.bat | Sunfall-Stheno 8B (Q6_K) | dense 8B fully in VRAM, tried for creative writing | ~41 t/s | 8K |
| start-orion.bat | Orion-26B-A4B-v1 (IQ4_XS) | creative-writing MoE + thinking (trial, Aug 2026) | TBD | 32K |
Whichever .bat you run last owns http://localhost:8080.

## Agent mode (Hermes personal agent)
`start-agent.bat` is the always-on brain for the Hermes agent (installed at
`%LOCALAPPDATA%\hermes\`, Telegram bot + cron jobs + skills). Differences vs the
daily-driver bat: 64K context (Hermes minimum) via quantized KV cache
(`-ctk/-ctv q8_0 -fa on`), `--jinja` for tool calling, and `--mmproj` + `-ub 512`
for vision (item photos). Skill sources live in `hermes/` in this repo; `profile.md` and
`seen.json` feed the morning job digest.
- Running another model .bat takes over port 8080 and knocks the
  agent's model offline; re-run `start-agent.bat` when done to restore it.
- Gaming / need the RAM back: `stop-qwen.bat` kills whatever llama-server is up.
- The agent server holds ~20GB RAM while loaded. That's the accepted trade-off for
  running the 35B as the agent brain.

Verified 2026-08-20 (all tests passed, log clean, no //// corruption):
| Test | Result |
|---|---|
| Load 64K ctx + vision mmproj | OK, no OOM (q8 KV cache + fa on) |
| Tool calling (`--jinja`) | OK — proper tool_calls JSON returned |
| Vision (image describe) | OK — shapes/colors/positions correct |
| 45,680-token prompt | CLEAN output, PP 183 t/s (ub 512), TG 10.1 t/s deep |
| Short-context generation | ~14–22 t/s |
First request after launch is slow (~2 min warmup) while SYCL compiles kernels — normal.

**Dense vs MoE on 16GB:** dense models (Cydonia) must FULLY fit in 16GB VRAM or Intel's driver silently spills
to RAM and speed collapses (Q4_K_M 13.4GB = 5 t/s; IQ4_XS 11.9GB = 14 t/s). Keep dense
models under ~12.5GB; MoE models (Qwen) can be bigger since experts offload to RAM cleanly.

## Driver 32.0.101.9150 re-test (2026-10-17) — CURRENT GUIDANCE
All runs: Qwen3.6-35B-A3B UD-Q4_K_XL, llama.cpp b10472, one 32K-token prompt, thinking off.
| Config | Prompt | Generation at 32K depth | Output |
|---|---|---|---|
| **Vulkan, `-fa on -b 4096 -ub 4096`, 64K, +mmproj** (start-agent.bat) | **197 t/s** | **19 t/s** | clean |
| Vulkan, `-fa on -b 4096 -ub 4096`, 64K (start-qwen-novel.bat) | 144 t/s | 16 t/s | clean |
| Vulkan, `-fa off -ub 2048`, 32K (old start-qwen.bat) | 140 t/s | 13 t/s | clean |
| Vulkan, `-fa on -ub 2048` | 128 t/s | 16 t/s | **`//////` GARBAGE** |
| Vulkan, `-fa on -ub 4096`, coopmat var NOT set | 97 t/s | 12 t/s | clean (slower) |
| SYCL, `-fa off -ub 2048`, 32K (start-qwen-sycl.bat) | **410 t/s** | 9 t/s | clean |
| SYCL, `-fa on -ctk/-ctv q8_0`, 64K (old start-agent.bat) | 151 t/s | 4 t/s | clean (too slow) |
| SYCL, `-fa off`, 64K f16 KV + mmproj | — | — | OOM at startup |

Takeaways: **Vulkan + `-fa on` + batch 4096 + `GGML_VK_DISABLE_COOPMAT=1`** is the default for everything
interactive (agent, chat, long-form writing). SYCL is back and has the fastest prompt ingest but slower generation —
keep it for huge one-shot prompts. Never pair `-fa on` with `-ub 2048` on Vulkan. Dense 8B fully in VRAM
(Sunfall Q6_K): Vulkan 35 t/s vs SYCL 26 t/s. Flash attention on SYCL costs speed (19 vs 26 t/s).
Everything below this line is the Aug-2026 history on driver 8864.

## (Aug 2026, driver 8864 — superseded above) SYCL backend (`start-qwen-sycl.bat`)
After the Vulkan corruption saga (see below), SYCL proved more reliable on this A770 AND much
faster at prompt processing. Tuned 2026-08-18 on the 22.8K-token torture prompt:
| SYCL config | Prompt processing | Generation | Output |
|---|---|---|---|
| **ub 2048, fa off** (current) | **491 tok/s** | 12.7 tok/s | clean |
| ub 2048, fa on | 408 tok/s | 12.3 tok/s | clean (no benefit) |
| ub 512, fa off | 251 tok/s | 12.8 tok/s | clean |
Vulkan generates faster (~21-25 tok/s vs ~13-19) but corrupted intermittently on real long
conversations even with coopmat disabled. SYCL logs are clean (no warnings). Use SYCL.

## Measured performance (this machine, 2026-08-17)
| Backend | Generation |
|---|---|
| **Vulkan + `--load-mode none` + `-fa off`** (default) | **24.1 tok/s** |
| Vulkan + `--load-mode none` + `-fa on` | 13.6 tok/s + GARBAGE OUTPUT (see below) |
| Vulkan (mmap, `-fa on`) | 11.0 tok/s |
| SYCL | 8.6 tok/s |

**(Aug 2026, driver 8864 — superseded: on 9150 `-fa on` is clean and faster at `-ub 4096`.)**
**IMPORTANT — flash attention must stay OFF (`-fa off`):** with `-fa on`, the A770 Vulkan
driver produces corrupted output (endless `//////`) and is ~2x slower — a known llama.cpp
issue on this GPU (https://github.com/ggml-org/llama.cpp/issues/17628). Re-test after
driver/llama.cpp updates; if fixed, `-fa on` would reduce VRAM use at long context.

## Second model: L3-8B-Sunfall-v0.4-Stheno-v3.2 (`start-sunfall.bat`)
A Llama-3-8B creative-writing finetune, tried as the "small dense model fully in VRAM" data point.
Q6_K imatrix, 6.1GB, runs FULLY in VRAM: ~40 tok/s generation (3x faster than Qwen). Native context is
only 8K — for long documents, periodically ask for a "so far" summary and continue in
a fresh chat. Sampling in the .bat = author-recommended (temp 1.15, min-p 0.075, top-k 50,
repeat-penalty 1.1). Whichever start-*.bat you run last owns http://localhost:8080.

## What's installed
- `models\Qwen3.6-35B-A3B-UD-Q4_K_XL.gguf` — Qwen3.6-35B-A3B, Unsloth dynamic 4-bit quant (22.4GB).
  MoE model: 35B total params, ~3B active per token. 256K max context, hybrid thinking/instruct.
- `bin\vulkan\` — llama.cpp b10472, Vulkan backend (default — fastest on this A770)
- `bin\sycl\` — llama.cpp b10472, SYCL backend (self-contained; measured slower here, kept for re-testing after driver updates)
- `start-qwen.bat` — launch script (Vulkan, tuned)
- `start-qwen-sycl.bat` — SYCL variant

(Model weights and llama.cpp binaries are not part of this repo.)

## Key flags explained
- `--fit on` — auto-tunes GPU layer split + MoE expert CPU-offload to fill the 16GB VRAM
- `--load-mode none` — loads CPU-side expert weights fully into RAM instead of mmap (~24% faster generation, slower startup)
- `--device Vulkan0` — pins to the A770 (avoids the iGPU)
- `-c 32768` — 32K context; raise if needed (max 262144, costs VRAM/RAM)
- `GGML_VK_DISABLE_COOPMAT=1` — CRITICAL. The Intel Windows driver advertises the Vulkan
  `VK_KHR_cooperative_matrix` extension but its implementation is broken: llama.cpp uses it
  for large matrix multiplies, and long prompts (~10K+ tokens) silently corrupt into endless
  `//////` output. Known community workaround (see llama.cpp issues #20554, #16188).
  Verified on this machine with a 22.8K-token prompt:
    coopmat on  + ub 2048 = GARBAGE (133 t/s PP)
    coopmat on  + ub 512  = clean   (87 t/s PP)
    coopmat off + ub 2048 = clean   (118 t/s PP)  <- current config
  After an Intel driver update, re-test by removing the env var and running a 20K+ token
  prompt; if Intel ever fixes coopmat, re-enabling it buys ~13% prompt speed.
- `-ub 2048` — large prompt batch (safe with coopmat disabled)
- `-fa off` — flash attention OFF (broken on A770 Vulkan, see above)
- `-t 12` — 12 CPU threads instead of all 16, so Windows stays responsive while generating
- Sampling = Qwen's recommended *thinking-mode* values (temp 1.0, top-p 0.95, top-k 20).
  For non-thinking chat Qwen recommends temp 0.7, top-p 0.8, presence-penalty 1.5.
  Add `--reasoning off` to the .bat to disable thinking (faster answers, slightly lower quality).
- Note: this GGUF has no MTP (multi-token prediction) layers, so `--spec-type draft-mtp` does NOT work with it.
  If Unsloth publishes an MTP-enabled GGUF later, adding `--spec-type draft-mtp --spec-draft-n-max 2` gives ~1.4–2x speedup.

## Hardware notes
- Resizable BAR: **enabled** (verified via Vulkan memory heaps) — required for full Arc performance.
- Driver: **32.0.101.9150 WHQL installed 2026-10-17**.
  It bundles oneAPI Level Zero 1.33.1 — that is what fixed the SYCL build, which died silently at
  "threadpool init" on the April-2025 6790 driver Windows had quietly regressed to (Windows Update
  had rolled back the 8864 driver installed in August). The 6790 package is
  still in the driver store (Device Manager → Roll Back) if 9150 ever misbehaves. Download page:
  https://www.intel.com/content/www/us/en/download/785597/intel-arc-graphics-windows.html
  Arc driver updates regularly improve compute perf — re-run the SYCL vs Vulkan comparison after updating.
- If you need more speed, smaller quants trade quality for it: UD-Q3_K_XL (16.9GB) or UD-IQ4_XS (17.7GB)
  fit almost entirely in VRAM and should hit 25–40+ tok/s.

## Benchmarking
```
bin\vulkan\llama-bench.exe -m models\Qwen3.6-35B-A3B-UD-Q4_K_XL.gguf -ngl 99 -ncmoe 30 -fa 1
```

## Diagnostic note: not every `////` is the driver

An "abliterated" (refusal-ablated) variant of Qwen was tried briefly and removed: it was
noticeably less capable and produced the same `////` degeneration even with coopmat disabled.
That one is a side effect of the weight edit, not the Vulkan bug, so when output degenerates,
check the model variant before blaming the GPU.
