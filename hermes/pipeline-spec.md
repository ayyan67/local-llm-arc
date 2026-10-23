# Hermes Agent — Personal Automation Pipeline (v1 Spec)

**Status:** Blueprint — this is the v1 spec as written *before* the build.
**Hardware:** a laptop for the TUI · Arc PC (i7-13700K + Arc A770 16GB, always-on host)
**License/cost:** Hermes is MIT and free. Local inference = zero per-token cost. OpenRouter optional fallback only.

> **What actually got built (added after the fact):** the spec below assumed Ollama via IPEX-LLM
> and an 8B model at 64K context. The implemented stack is llama.cpp (Vulkan) serving
> Qwen3.6-35B-A3B (MoE, ~3B active) with vision and tool calling at 64K context — see
> `notes/arc-benchmarks.md` and `launchers/start-agent.bat`. The Telegram gateway, the
> `gmail-receipts` skill and the `marketplace-lister` skill were exercised end to end; the
> `job-digest` skill and its morning cron are specified here but were not deployed.

---

## 1. Goal

Replace the daily fetch-and-triage grind in a job search with a scheduled agent that does the mechanical work — pull listings, dedupe, score against your profile, deliver a ranked brief — while every apply/no-apply decision stays with you.

The job digest is v1. Once the skeleton runs reliably, the same cron → search → summarize → deliver loop gets pointed at other topics for near-zero marginal effort. Those are expansions, not v1 scope.

The hard design constraint: Hermes requires a model with a **64k-token context window minimum**, and KV cache for that window competes with model weights for the A770's 16GB. That single fact drives the model-size choice in §6.

---

## 2. System Topology

The Arc PC is both the always-on host and the inference engine. A laptop is where you talk to the agent. Telegram is the delivery and command channel.

```mermaid
flowchart TB
    subgraph mac["Laptop"]
        tui["Hermes TUI<br/>where you chat / configure"]
    end

    subgraph pc["Arc PC — i7-13700K + A770 16GB — runs 24/7"]
        hermes["Hermes Agent<br/>cron · skills · memory"]
        ollama["Ollama via IPEX-LLM<br/>8B model @ 64k ctx"]
        store["Local store<br/>seen.json · profile.md · digests/"]
    end

    web["Web layer<br/>Firecrawl or self-hosted SearXNG"]
    tg["Telegram"]

    tui -->|LAN: OpenAI-compatible endpoint| hermes
    hermes --> ollama
    hermes --> store
    hermes --> web
    hermes -->|morning digest| tg
    tg -->|slash commands| hermes
```

Everything stays on your hardware. No data leaves the LAN unless you opt into OpenRouter or a hosted Firecrawl key for the web layer.

---

## 3. v1 Data Flow — Morning Job Digest

```mermaid
flowchart LR
    cron["Cron fires<br/>~7:30am"] --> search["Run X-ray + LinkedIn<br/>queries / web_search"]
    search --> extract["Extract postings<br/>to clean markdown"]
    extract --> dedupe{"URL in<br/>seen.json?"}
    dedupe -->|yes| drop["Skip"]
    dedupe -->|no| score["LLM scores each role<br/>against profile.md"]
    score --> rank["Rank"]
    rank --> digest["Write ranked digest"]
    digest --> tg["Deliver to Telegram"]
    digest --> save["Append URLs<br/>to seen.json"]
```

The LLM-scoring step is where the agent earns its place over raw Google X-ray. It reads the posting **body**, so it catches the cases your `intitle:` operators structurally cannot: a "Software Engineer" titled role that's actually remote-from-another-country, or a "Software Engineer II" that's a genuine mid-level fit you'd otherwise exclude by keyword.

---

## 4. Human-in-the-Loop Boundary

What the agent does vs. what stays yours. This boundary is deliberate — auto-applying torches your reputation and trips ATS spam filters, so it's out of scope by design.

```mermaid
flowchart TB
    subgraph agent["Agent handles"]
        a1["Fetch listings on schedule"]
        a2["Dedupe against history"]
        a3["Score + rank vs profile"]
        a5["Deliver brief"]
    end

    subgraph human["You handle"]
        h1["Read the brief"]
        h2["Decide what to apply to"]
        h3["Tailor the resume bullet"]
        h4["Send any outreach yourself"]
    end

    a5 --> h1
```

---

## 5. Use Cases

All of these ride the same skeleton. Build v1, prove it for a week, then each expansion is an afternoon of skill-writing.

```mermaid
flowchart TB
    skel["Shared skeleton<br/>cron → search → extract → summarize → deliver"]
    skel --> uc1["1 · Job digest (v1)"]
    skel --> uc2["2 · Product-drop watcher"]
    skel --> uc3["3 · Topic feed"]
    skel --> uc4["4 · Travel-deal watch"]
    skel --> uc5["5 · AI/ML industry brief"]
    skel --> uc6["6 · Second profile, same engine"]
```

**1 · Job digest** *(v1 flagship)*
Morning brief of new roles matching your profile, scored and ranked. Reuses your existing X-ray and LinkedIn URLs as seed queries. Doubles as a clean portfolio artifact: "self-hosted agent that triages my own job hunt."

**2 · Product-drop watcher**
Weekly scan for new releases and restocks from a wishlist of brands, plus deals. Delivered as a short Saturday brief. Pure quality-of-life; low stakes, high delight.

**3 · Topic feed**
Scheduled pull for new lectures, articles, or course drops on the topics you follow. Filter by source quality so it surfaces substance, not aggregator noise.

**4 · Travel-deal watch**
Fare-price and seasonal-event watch for a home airport → destination pair. Notify only when a fare crosses a threshold you set, so it stays signal.

**5 · AI/ML industry brief**
A 3-bullet weekly on relevant model/agent developments — keeps you current without a daily reading habit.

**6 · Second profile, same engine**
The job skill, re-pointed at a different role family for a second person. Same scoring engine, different profile file. One build, two beneficiaries.

**Deliberately out of scope:**
Time-based reminders (a dedicated app does this better and more reliably than an LLM agent) and auto-applying to jobs (reputation and ATS risk). Keep those off the agent.

---

## 6. Stack & Model Choice

| Layer | Choice | Notes |
|---|---|---|
| Host | Arc PC, headless, 24/7 | Drives cron without leaving the laptop awake |
| Inference | Ollama via **IPEX-LLM portable zip** | Intel's fork; exposes standard OpenAI-compatible API |
| Model | **8B, Q4_K_M or Q5, 64k ctx** | e.g. Qwen3 8B or Llama 3.1 8B — fits 16GB with KV headroom |
| Agent | Hermes Agent (MIT) | cron, skills, persistent memory, messaging gateway |
| Web | Firecrawl (free tier) or self-hosted SearXNG | SearXNG = zero keys, fully local |
| Delivery | Telegram gateway | Two-way: receives digest, accepts commands |
| Fallback model | OpenRouter cheap tier (optional) | Only if 8B summaries read rough |

**Why 8B and not 14B:** the 64k context window's KV cache eats VRAM on top of weights. An 8B quant leaves room for the full window on 16GB; a 14B at full context gets tight and may spill to system RAM, which tanks throughput. Start at 8B, measure, only climb if you have headroom to spare.

**Throughput planning number:** 40–55 tok/s on 8B via the SYCL backend. Intel markets ~70 tok/s on 7B; independent testing doesn't reliably reproduce that, so plan on the lower band. The 13700K won't bottleneck the card.

*(In practice the MoE route won: a 35B-A3B MoE at 64K with vision runs at ~19–21 t/s on this card because only ~3B parameters are active per token and the experts offload to RAM cleanly — see the benchmark notes.)*

---

## 7. Setup Checklist

**A. Inference on the Arc box**
- [ ] Update Arc GPU drivers to latest.
- [ ] On kernel ≥6.7, force the i915 driver (`module_blacklist=xe`) so xe and i915 stop fighting over the card.
- [ ] Download the IPEX-LLM Ollama portable zip; extract; run the bundled start script (sets `SYCL_CACHE_PERSISTENT`, `USE_XETLA`, etc. for you).
- [ ] Pull an 8B model at Q4_K_M; confirm it loads fully onto the GPU (watch for `offloaded N/N layers`).
- [ ] Set the context window to 64k; confirm no OOM at load.
- [ ] Verify the OpenAI-compatible endpoint responds on the LAN.

**B. Hermes**
- [ ] Install Hermes on the Arc box: `curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash`.
- [ ] `hermes model` → point at the local endpoint.
- [ ] Connect the Telegram gateway.
- [ ] Configure the web backend (Firecrawl key, or self-hosted SearXNG instance).

**C. v1 skill + schedule**
- [ ] Write `profile.md` (see §8).
- [ ] Create `seen.json` (empty array to start).
- [ ] Author the job-digest skill: search → extract → dedupe → score → rank → deliver.
- [ ] Set the cron: "Every weekday at 7:30am, run the job digest and send it to my Telegram."
- [ ] Dry-run once manually; inspect the digest; tune the scoring prompt.

**D. Headless-service gotchas** *(the documented time-sinks)*
- [ ] `OLLAMA_HOST` does not propagate inside the IPEX container — pass it via `-e` at run, not the host shell.
- [ ] oneAPI env vars are per-shell — a systemd unit needs an `EnvironmentFile=` pointing at a sourced env dump, not a `source` call.
- [ ] Run the card headless if possible; driving a display off the same GPU costs a few percent of decode throughput.

---

## 8. profile.md — the scoring rubric

The agent scores each role against this. Write it once, refine as results come in. The
full template is in `profile.template.md`; the shape is:

```markdown
# Candidate Profile (for role scoring)

## Hard filters (auto-reject if violated)
- Location: <your acceptable locations / remote policy>. Reject roles whose
  body location is elsewhere, even if the title is generic and says "Remote."
- Seniority: <your band>. Accept <titles you want>. Reject <titles you don't>.

## Strong positives (rank higher)
- <your primary strength / stack>
- <role types you are actively exploring>
- <company stage / product-leaning preferences>

## Context
- <location, mobility, anything else the scorer should weigh>

## Output per role
- score 1–10 and a one-line why.
```

---

## 9. seen.json — dedupe logic

A flat URL ledger keeps the digest free of repeats across daily runs and across the daily/weekly query overlap.

```mermaid
flowchart LR
    new["New posting URL"] --> check{"Exists in<br/>seen.json?"}
    check -->|yes| skip["Drop — already shown"]
    check -->|no| keep["Include in digest"]
    keep --> append["Append URL + date"]
```

Keep it append-only; prune entries older than ~60 days so it doesn't grow unbounded. The date field also lets you answer "how long has this role been open" later if you want it.

---

## 10. Build-Order & Timing

1. Inference working on the Arc box (model loads, endpoint responds).
2. Hermes installed, pointed at local model, Telegram connected.
3. v1 job-digest skill + cron, dry-run, tune.
4. Run it untouched for one week — fix what breaks.
5. *Then* clone the skill into expansions 2–6, one at a time.

**Timing reality:** Step 1 alone can be a weekend of driver-stack debugging on Arc — that's the honest tax for 16GB at this price point. The blueprint doesn't expire.
