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
  Most of that turned out to be a stalled side request, not the task or the model: section 7.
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

Verdict for this card and stock llama.cpp: stay on Qwen3.6-35B-A3B. A newer dense 27B is not an upgrade if it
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

## 5. inferzero with the same 3-bit file: several times faster at reading, faster at writing, cooler

[inferzero](https://github.com/rizagp/inferzero) is a separate Level Zero inference engine (Apache-2.0) that reads
the same GGUF files and serves an OpenAI-compatible API. It lists discrete Arc cards as experimental. Release
2026.11.28.01, started by hand with
`serverz.exe -m ...UD-IQ3_S.gguf --mmproj ...mmproj-F16.gguf --port 8090 --ctx auto --alias qwen3.6-35b-a3b`;
it chose a 131,072-token context. Same file, same prompts and same client script as section 1.

| | llama.cpp Vulkan b10472 (64K) | inferzero (131K) |
|---|---|---|
| 10,382-token prompt, thinking off | 192 t/s in, 26 t/s out, 61 s | 1,358 t/s in, 40 t/s out, 13 s |
| Same prompt sent again | not measured | 5 s (prefix reused) |
| Structured review, thinking on (10,752 in) | 6,494 tokens out, 5 min 48 s | 2,430 t/s in, 7,134 tokens out at 29 t/s, 4 min 10 s |
| 49,575-token prompt (four files), thinking off | not run | 784 t/s in, 28 t/s out, 75 s |
| Short answers | 26 to 28 t/s | 36 to 43 t/s |
| Server RAM | 4.9 GB at load, 6.3 GB after jobs | 3.3 GB at load, 10.4 to 10.7 GB after jobs |
| GPU after the job | 80 to 86 C | 66 to 80 C |

Correctness checks on inferzero, all passed: a sum with thinking on; JSON extraction; `enable_thinking: false`;
a tool call (`tool_calls` returned with the right function and arguments); a 1920x1080 PNG and a WebP sprite
described accurately (2,082 and 1,739 image tokens); four lines asked for by scene and keyword out of the
10K-token file at temperature 0, all returned word for word; four lines out of the 49.6K-token prompt, one per
file, all word for word, with no invented scene ids; and all six lines quoted in the review exist in the file.
The review's own summary had three factual slips, about the same as the llama.cpp runs at temperature 1.0.

What this does not cover: the 4-bit or MXFP4 files, anything near the 131K limit, and stability over hours
(Qwen3.8-27B and MTP are in section 6, one short Hermes task in section 7). Its RAM use grows to about 10.5 GB (the
expert RAM tier), which gives back most of the 3-bit file's RAM advantage. It is one afternoon on an
experimental backend whose A770 path is still being tuned.

## 6. Qwen3.8-27B on inferzero: faster than on llama.cpp, MTP helps, still slower and hotter than the MoE

Same release as section 5, the 27B IQ3_S file and BF16 projector from section 2, 16,384-token context. One
request per row: the 10K-token script with a summary instruction (10,347 tokens in), temperature 0, thinking
off, 359 tokens out each time.

| 27B setup | Cached input | Prompt | Generation | Wall time |
|---|---|---|---|---|
| Plain | 0 | 379 t/s | 13.3 t/s | 54.3 s |
| Plain, same request again | 10,340 tokens | | 13.3 t/s | 27.2 s |
| Embedded MTP (`--mtp --no-dflash`) | 0 | 719 t/s | 17.0 t/s | 35.6 s |

- Generation is 13 t/s plain against 11 on llama.cpp Vulkan, and here MTP is a gain (17 t/s, 217 of 379 drafts
  accepted) where on llama.cpp it was a loss (7 t/s). The requests differ between the two backends, so read
  the comparison loosely. This did not reproduce the 22 t/s others report for this card.
- The MTP row followed a server restart with kernels already compiled, so its higher prompt speed cannot be
  put down to drafting. All three answers were byte-for-byte identical.
- The 35B MoE on the same engine did the comparable prompt in 13 s (section 5): about a third of the fastest
  27B time.
- Heat: a watcher read the hottest GPU sensor every second and ended the server at 88 C. A long review with
  thinking on hit that limit before answering, plain and again with MTP after a cool-down. The 27B has not
  finished that job on either backend; the MoE finished it on both.
- Vision works: it named a blue square then a red circle in a generated 600x360 PNG (273 image tokens).
- Its short summary blurred a conditional outcome in the script (it reported a refusal where the character
  refuses one thing and can agree to another). One summary is not a quality comparison.

Verdict unchanged: on this card the 35B MoE on inferzero is the daily choice.

## 7. Hermes on inferzero, and the title request that cost every agent run about 90 seconds

The two-step file task from section 1 (read a six-line file, write a result file, rename the original: three
model calls of 5,800 to 6,300 input tokens each, nearly all of it the agent's own prompt and tool schema) on
inferzero with the 3-bit file, 131K context:

| Setup | Wall time | Result |
|---|---|---|
| llama.cpp Vulkan, Hermes's normal config (section 1) | 135 s | correct |
| inferzero, Hermes's normal config | 99 s, 98 s | correct both times |
| inferzero, session titles off | 25 s, 17 s | correct both times |

- Most of the 98 s was not the model. Hermes sends a second request alongside the model calls to name the
  session (`auxiliary.title_generation`, 30 s timeout, three attempts). On a server with one slot the two
  collide: the agent log shows each of the three model calls returning 2 to 5 s after a title attempt timed
  out (latencies 35, 30 and 28 s), while the server's own timing for the last call was 0.8 s of prompt and
  1.4 s of generation.
- The agent log for the llama.cpp runs earlier in the day shows the same pattern (first call 64 s with two
  title timeouts inside it), so the 160 s and 135 s in section 1 include it. Those were not re-timed.
- Sent alone, the title request returns in 1.4 s, and empty: it is capped at 64 tokens and this model spends
  them all on reasoning. With thinking disabled it answers in 0.3 s. Why the two requests stall each other
  instead of queueing was not established.
- After the third timeout Hermes moves to its fallback chain, which its log announces as a paid lane (a
  hosted model through OpenRouter). No key for it is configured on this machine and the log marks it
  unhealthy 2 ms later, so I take it that nothing was sent; there was no network capture. With a key set, a
  local-only session would send its opening exchange to a hosted model to get a title.
- Fix used: `auxiliary.title_generation.enabled: false`. Hermes has no flag or environment variable for it,
  so `local_agent.py` now runs Hermes with `HERMES_HOME` set to a folder of its own and writes that folder's
  config each run: the endpoint is the server in use, titles are off, and there are no API keys in it. That
  also makes `LOCAL_AGENT_URL` apply to `agent`.
- With titles off the three calls took 5.0, 4.7 and 2.6 s (about 5,800 tokens read uncached on the first,
  94 to 98% of the prompt reused on the next two) and the run 17 s end to end. The 25 s run was the first
  from a brand-new Hermes home.
- This is one six-line task, run twice each way. It says nothing about long sessions, large tool outputs or
  context near the limit.

## 8. Not tried

- The A770 SYCL/ESIMD fork of llama.cpp, which reports large gains for Qwen3.8-27B.
- inferzero with a long Hermes session, the 4-bit or MXFP4 files, or anything near the context limit.
- The Hermes task on llama.cpp with session titles off.
- A llama.cpp build new enough for the MoE expert cache (`--moe-cache-mib`). Build 10472 does not have the flag.
- A finished quality comparison for Qwen3.8-27B, Inkling-2-Mini, LFM2.5-24B-A2B, any small helper model.
- SYCL for any of the above.
