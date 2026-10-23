---
name: job-digest
description: "Morning job triage: fetch new postings from seed queries, dedupe vs seen.json, score each against profile.md, deliver a ranked brief to Telegram. Never applies to anything."
version: 0.1.0
author: ayyan67
license: MIT
platforms: [windows]
metadata:
  hermes:
    tags: [Jobs, Digest, Cron, Search, Career]
---

# Morning Job Digest

Scheduled (cron, weekdays 7:30am): fetch new job postings, dedupe, score against the
candidate profile, deliver a ranked brief to Telegram. Every apply/no-apply decision
stays with the user — this skill only triages.

## Inputs

- `%LLM_HOME%\agent\profile.md` — scoring rubric (hard filters, positives,
  per-role output format). Template: `hermes/profile.template.md` in this repo.
- `%LLM_HOME%\agent\seen.json` — flat ledger of already-shown posting URLs
  (append-only entries: `{"url": ..., "date": "YYYY-MM-DD"}`).
- Seed queries — listed at the bottom of profile.md (user-provided X-ray / LinkedIn
  search URLs).

## Procedure

1. Run each seed query via web search; collect posting URLs and bodies (extract to
   clean text).
2. Drop any URL already in seen.json.
3. For each remaining posting, read the BODY (not just the title) and score it
   against profile.md: apply hard filters first (auto-reject), then score 1–10 with
   a one-line why. Catch what keyword search misses — e.g.
   a "Remote" title whose body says it is based in another country (reject), or an
   "SWE II" that is a genuine mid-level fit (keep).
4. Sort by score. Deliver to Telegram: each kept role as score, one-liner, link.
   If nothing new survived: one line saying so ("No new roles today —
   14 seen, all repeats/filtered."). Never pad a thin day.
5. Append the new URLs (+ today's date) to seen.json. Prune entries older than 60
   days while there.

## Hard Rules

- Never apply to anything, never message recruiters, never send outreach of any kind on the
  user's behalf.
- Score only from posting bodies actually fetched — if a page would not load, mark it
  "unread — title only" rather than scoring blind.
- Tone: neutral courier. No streak-tracking, no guilt copy, no "you haven't applied
  to X yet" — deliver the brief and stop.
