# Image-Gen Stack (Arc A770) — Overview

Built and GPU-tested 2026-08-30. ComfyUI on native PyTorch XPU (2.13.0+xpu — NOT IPEX, which is EOL).

**Measured (1024x1024):** Anima 6.2s/image steady (24s cold incl. load) · Z-Image 36s steady
(51s cold) · 4x upscale 14s · Open WebUI→ComfyUI inline gen 13.6s · Hermes vision critique
~67s · Anima runs fine WITH the Hermes 35B loaded.

## Launching (use these, not the individual bats)

| Script | What it does |
|---|---|
| **`start-all.bat`** | Starts all three services in their own minimized windows, waits for each health check, offers to open the browser. |
| **`stop-all.bat`** | Graceful: tells ComfyUI to release VRAM, then stops each service politely, force-kills only if it refuses, verifies every port is released. **Run this before gaming.** |
| **`kill-all.bat`** | Nuclear. Kills by port, by exe name, and sweeps orphaned stack python processes. Verified not to touch LocalFlow or the Hermes agent gateway. Asks separately before killing LocalFlow's whisper server. |

The individual `start-comfyui.bat` / `start-agent.bat` / `start-openwebui.bat` still work if you
only want one service (e.g. ComfyUI alone for pure image work — that's the light option).

## Port map

| Port | Service | Launcher |
|------|---------|----------|
| 8080 | Hermes llama.cpp (Qwen3.6-35B + vision) | `start-agent.bat` |
| 8081 | Open WebUI (chat frontend) | `start-openwebui.bat` |
| 8090 | LocalFlow whisper server | LocalFlow tray app |
| 8091 | Scribe whisper server | Scribe app |
| 8188 | ComfyUI | `start-comfyui.bat` |

## VRAM coexistence rules (16GB card that is also used for gaming)

- **Anima (~4.5GB loaded)**: fine alongside Hermes' model or light gaming.
- **Z-Image int8 (~6GB + 5.6GB text encoder)**: encoder loads for the prompt then offloads;
  workable alongside Hermes but tight — close one if it OOMs.
- **Qwen-Image-Edit (~14GB)**: exclusive. Nothing else on the GPU.
- ComfyUI keeps models cached in VRAM after a gen. Free it: Manager menu → "Unload models",
  or just close the ComfyUI window before gaming.

## Model roster (what each thing is for)

| File (models\...) | Use |
|---|---|
| diffusion_models\anima-turbo-v1.1 | Anime/illustration daily driver. 10 steps, **CFG 1**, euler/simple. Knows characters up to Sept 2025. Not for realism. |
| diffusion_models\z_image_turbo_int8_convrot | General + photoreal. 8 steps, CFG 1, res_multistep/simple. |
| text_encoders\qwen_3_06b_base | Anima's text encoder |
| text_encoders\qwen_3_4b_fp8_mixed | Z-Image's text encoder |
| vae\qwen_image_vae | Anima VAE |
| vae\z_image_ae | Z-Image VAE (renamed from generic `ae.safetensors`) |
| upscale_models\4x-AnimeSharp | Upscale anime output |
| upscale_models\4x-UltraSharp | Upscale everything else |
| ultralytics\bbox\face_yolov8m | Face detection for Impact Pack's FaceDetailer |

**Natural-language editing — Qwen-Image-Edit-2511** (downloaded 2026-08-30):
`unet\qwen-image-edit-2511-Q4_K_M.gguf` (12.3GB) + `text_encoders\qwen_2.5_vl_7b_fp8_scaled`
(8.7GB); reuses the `qwen_image_vae` Anima already uses. Load the GGUF with the
**UnetLoaderGGUF** node (not UNETLoader). This is the "change the hair, keep everything else"
model — image in, instruction in, edited image out. It needs the **whole GPU**: stop Hermes
first (`stop-all.bat`, then `start-comfyui.bat` alone). Expect minutes per edit, not seconds.

**Still deferred:** an Illustrious/NoobAI SDXL checkpoint (for the giant Civitai LoRA ecosystem
— LoRAs are base-model-locked, filter Civitai by base model), Anima **LLLite** control models
(depth/pose control — official templates already ship in ComfyUI: Browse Templates → search
"anima lllite").

## Workflows (ComfyUI → Workflows menu)

- **Tutorial** — start here. Every node visible, annotated, three labeled groups.
  Fixed seed reproduces the reference image so you know it's wired right.
- **Anima Hires Fix** — *the quality default.* Two passes: compose at 1024, then re-diffuse at
  1536 with denoise 0.45 to paint in real detail. **~12s** vs 6s single-pass. Includes a
  bypassed **NAG** node — un-bypass it (right-click → Mode → Always) to make negative prompts
  work at CFG 1.
- **Anima Turbo** — plain single-pass (official template, turbo checkpoint, 10 steps, CFG 1)
- **Z-Image Turbo** — text → image (official int8 template, VAE name patched)
- **Upscale 4x** — drop any image in, 4x upscaled PNG out
- More official templates: Workflow → Browse Templates (Anima inpainting, LLLite control,
  Z-Image ControlNet union, etc.)

## Prompting cheatsheet

- **Anima**: natural language AND/OR booru tags both work.
- **Write full prompts.** Anima is a 2B *anime-character* model — feed it something short like
  `a cat` and its prior overwhelms your words and it draws an anime character instead. Give it
  a sentence: `a fluffy orange tabby cat on a windowsill, sunlight, detailed fur, no humans`.
- **Z-Image**: plain descriptive sentences, like you'd write to a chat assistant.
- **Negative prompts do nothing at CFG 1.** Not a bug — ComfyUI skips the negative pass
  entirely when CFG is 1 (`comfy/samplers.py:610`), which is half of why turbo models are fast.
  To get negatives back, enable the NAG node in the Hires Fix workflow.
- Wildcards (`{red|blue|green} hair`) work via Impact Pack nodes if you add them to a workflow.

## Custom nodes installed

ComfyUI-Manager (install anything else from its menu), ComfyUI-GGUF (loads .gguf quantized
models — needed for Qwen-Edit), Impact Pack + Subpack (FaceDetailer, wildcards),
rgthree (QoL widgets used by most workflows people share).

## Open WebUI (ChatGPT-style loop) — configured, tested end-to-end

Config is env-driven from `start-openwebui.bat` (chat = Hermes on 8080, images = ComfyUI on
8188), and the ComfyUI workflow + node mappings were pushed into its database via API on
2026-08-30 — no admin-panel setup needed. Runs in single-user mode (no login).

Usage: start `start-agent.bat` + `start-comfyui.bat` + `start-openwebui.bat`, open
http://127.0.0.1:8081. Type a prompt and use the image button, or ask the model to generate.
Upload/paste any image to have Hermes' vision model critique it, refine, regenerate.
(To change the image workflow later: Admin Panel → Settings → Images.)

## Speed notes for Arc

- First generation after launch ≈ 1–3 min (SYCL/XPU warmup, same as whisper.cpp). Judge speed
  from the SECOND image.
- Nunchaku/SVDQuant, sage-attention, NVFP4: CUDA/NVIDIA-only. Ignore anything Reddit says
  about them.
- Optional flags to try are commented in `start-comfyui.bat`.

## First-run test checklist (what was run on 2026-08-30)

All of the automatable items passed: Anima 6.2s/img steady-state, Z-Image int8-on-XPU works
(36s/img), upscaler 14s, Open WebUI→ComfyUI inline gen works, Hermes vision critique works
(~67s), Anima+Hermes coexist.

1. **ComfyUI + Anima.** Run `start-comfyui.bat`, open http://127.0.0.1:8188, open the
   **Anima Turbo** workflow, Queue. Expect the FIRST image to take 1–3 min (XPU warmup + model
   load). Queue a second image and note the time — that is the real speed. If images look
   noisy/washed out: check CFG is 1 and steps 10 in the sampler settings.
2. **Z-Image Turbo.** Queue something photoreal (e.g. `dramatic studio portrait of an old
   fisherman, rembrandt lighting, 85mm photo`). The 5.6GB text encoder loads on first prompt —
   first run is slow, then fine. If it errors on the model file: the int8_convrot build needs
   comfy_kitchen's eager backend; fallback is the bf16 build (12GB download) or FP8 via GGUF.
3. **Upscaler + FaceDetailer.** Open **Upscale 4x**, load a generated image, Queue — seconds,
   4096px out. Optional: add ImpactPack → FaceDetailer between VAEDecode and SaveImage with
   detector `face_yolov8m.pt`.
4. **Open WebUI loop.** `start-agent.bat` + ComfyUI + `start-openwebui.bat`, open
   http://127.0.0.1:8081 (first launch does a one-time DB init, ~30s). Chat "generate an image
   of X" → image appears inline → paste it back → "what would make this composition better?"
   → refine → regenerate. Vision critique goes through Hermes' mmproj — if it can't see images,
   check the model server was started by `start-agent.bat` (which loads the mmproj), not a
   plain llama-server.
5. Record: steady-state seconds/image for each model, peak VRAM (Task Manager → GPU) during
   each, any errors verbatim, and whether Anima + Hermes coexist without OOM.
