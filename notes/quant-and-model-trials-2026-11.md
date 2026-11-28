# Quant, model and heat trials on the A770 (2026-11-28)

Same machine as the rest of this repo: i7-13700K, 32 GB RAM, one Arc A770 16 GB, Windows 11, driver
32.0.101.9150, llama.cpp build 10472 on Vulkan with `GGML_VK_DISABLE_COOPMAT=1`, `-fa on -b 4096 -ub 4096`,
`--load-mode none`, vision projector loaded. One box, one afternoon, mostly single runs: read the numbers as
data points.

## 1. Qwen3.6-35B-A3B: the 3-bit file is the better daily build on 16 GB + 32 GB

One prompt for every row: a 10,382-token script file plus a one-line instruction, thinking off, up to 400
tokens out. Server RAM is the working set of `llama-server.exe` after load.

| File | Context | Server RAM | Prompt | Generation |
|---|---|---|---|---|
| UD-Q4_K_XL (22.4 GB) | 64K | 13.2 GB | 228 t/s | 23 t/s |
| UD-Q4_K_XL | 32K | 11.9 GB | 228 t/s | 22 t/s |
| UD-IQ3_S (13.7 GB) | 64K | 4.9 GB | 192 t/s | 26 t/s |
| UD-IQ3_S | 32K | 3.5 GB | 195 t/s | 29 t/s |

- The 3-bit file gives back about 8 GB of system RAM and generates a little faster, for about 15% slower
  prompt intake. On a 32 GB machine that RAM is the difference between "close the browser first" and not.
- Halving the context changes little for this model: about 1.3 GB of RAM and no speed on Q4, 3 t/s on IQ3_S.
- Why context is cheap here: the GGUF metadata gives 40 blocks with full attention on every fourth
  (`full_attention_interval = 4`), 2 KV heads, key length 256. FP16 KV for the 10 full-attention layers is
  2 x 10 x 2 x 256 x 2 bytes = 20 KB per token, so about 1.25 GiB at 64K. (An earlier note of mine assumed
  every layer kept a cache and called 64K "several GB". It is not.)
- Quality, one real job each (a structured review of the same 10.7K-token script with thinking on: summarise
  one of three interleaved branches, quote lines that read badly, list contradictions): both files quoted the
  source word for word (Q4: 13 of 14 quotes exact, one with a changed verb tense; IQ3_S: 9 of 9), neither
  invented a scene id or strayed into another branch, and both over-reported problems to about the same degree.
  Q4 reasoned for 10,174 tokens (8 min 40 s), IQ3_S for 6,494 (5 min 48 s). One job cannot separate their
  judgement; it did not show the 3-bit file falling apart.
- Hermes (tool calling) completed the same two-step file task correctly on both: 160 s on Q4, 135 s on IQ3_S.
  Most of that is the agent's own prompt and tool schema, not the task.
- One unexplained number: IQ3_S at 64K took a long prompt in at 114 t/s once, after several jobs back to
  back, and at 192 t/s when re-run from a fresh load. Heat is the suspect (section 3); not confirmed.

## 2. Qwen3.8-27B (dense) on stock llama.cpp Vulkan: slower, and it cooks the card

File: ISTA-DASLab `Qwen3.8-27B-GSQ-RCO-IQ3_S-mtp.gguf` (12.1 GB) with its BF16 vision projector.

| Setup | Server RAM | Prompt | Generation | GPU |
|---|---|---|---|---|
| 32K, `--fit on` | 4.1 GB | 20 t/s (10K prompt) | 6 t/s | 90 C |
| 16K, `--fit on` (64 of 66 layers on the card) | 3.2 GB | | 10 t/s | 82 C |
| 16K, `--fit off -ngl 99` (all 66 layers) | 2.6 GB | | 11 t/s | 82 C |
| 16K, all layers, `--spec-type draft-mtp --spec-draft-n-max 2` | 4.6 GB | | 7 t/s | 80 C |
| 24K, all layers, 10.8K prompt | | 57 t/s falling to 26 t/s | stopped | 94 C |

- Memory at 16K with everything on the card: 10.8 GB weights + 1.0 GB KV + 1.2 GB compute buffers, plus the
  projector. KV is 64 KB per token here (every layer keeps one), so 32K costs 2 GB and 64K 4 GB: context is
  expensive on this model in a way it is not on the 35B MoE.
- With everything on the card it still generates at 11 t/s: about half the 35B-A3B MoE, which only touches
  about 3B of weights per token. That matches the older dense-model rows in `arc-benchmarks.md`.
- `--fit on` leaves its default 1 GB margin, pushes two layers to the CPU, and on a dense model every token
  pays for that.
- MTP speculative decoding made it **slower** here: the log shows 100% draft acceptance (99 of 99 tokens) and
  generation still fell from 11 to 7 t/s. On this backend the verification pass costs more than the drafts save.
  Reports of MTP gains on the A770 are from other backends (a custom SYCL fork, inferzero); none of those were
  run here.
- The 24K run was stopped by hand at 94 C, above the driver's own 90 C limit, with prompt speed already halved.
  No quality comparison was made for this model: it never finished the review job.

Verdict for this card and this backend: stay on Qwen3.6-35B-A3B. A newer dense 27B is not an upgrade if it
runs at half the speed, a quarter of the context and ten degrees hotter.

## 3. Heat

- The Level Zero sysman library that ships with the Arc driver (`ze_loader.dll`) reads the card's temperature
  with no extra software: `zesDeviceEnumTemperatureSensors` + `zesTemperatureGetState`, and
  `zesTemperatureGetProperties` returns the driver's own maximum: **90 C** on this card. `local_agent.py` has
  a 20-line ctypes reader.
- This card idles at 60 to 78 C drawing 40 to 48 W, reaches 80 to 86 C under back-to-back MoE jobs, and 90 to
  94 C under the dense 27B or long image-generation batches. A review of the reference A770 measured a 75 C
  peak, so this is a warm card or a warm case, not a rule for every A770.
- What the guard does now: a new job waits while the card is at 84 C or more; during a job the card is read
  every 15 s and at 88 C `llama-server.exe` is suspended (`NtSuspendProcess`) until 78 C, then resumed, so the
  job is delayed rather than lost. A resume target below about 76 C only adds waiting on a card that idles
  there.

## 4. Things that bit while wiring the server into other tools

- **WebP images are dropped without an error.** Sent as a `data:image/webp` URL to `/v1/chat/completions`, the
  request succeeds, the prompt is about 40 tokens instead of about 1,700 to 2,100, and the model describes a
  picture it never saw, confidently. PNG and JPEG are read and described accurately. Convert first, and treat a
  prompt-token count that is too small for the images sent as a failure.
- **`response_format: {"type": "json_object"}` still comes back inside a Markdown code fence** from this model
  with `--jinja`. Strip the fence before parsing.
- **`chat_template_kwargs: {"enable_thinking": false}` does switch reasoning off** per request: 2 tokens out for
  a one-word answer, against about 400 for a small sum with thinking on.
- **`max_tokens` counts reasoning.** A cap that looks generous can be spent before the answer starts; the
  response then has `finish_reason: length` and little or no content. Treat that as a failed call.
- **A server started from a script inherits the script's stdout.** Launch it with the standard handles
  redirected, or whatever captured the script's output waits until the server exits.
- **Hermes `--ignore-rules` skips the project's `AGENTS.md` as well as the personal persona and memory.** If the
  agent is doing project work, hand it the project rules in the prompt.
- **Two quantizations behind one alias are indistinguishable to the client.** Ask the server: `/props` returns
  `model_path` and the context size.

## 5. Not tried

- inferzero and the A770 SYCL/ESIMD fork: both report much higher A770 numbers than stock llama.cpp, for both
  model families. They are the obvious next experiment; nothing here measures them.
- A llama.cpp build new enough for the MoE expert cache (`--moe-cache-mib`). Build 10472 does not have the flag.
- Qwen3.8-27B answer quality, Inkling-2-Mini, LFM2.5-24B-A2B, any small helper model.
- SYCL for any of the above.
