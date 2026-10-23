---
name: marketplace-lister
description: "Turn item photos + a short brief into a Facebook Marketplace listing: identify item, pull receipt data, price it, draft, then autofill the FB form (user clicks Publish)."
version: 0.1.0
author: ayyan67
license: MIT
platforms: [windows]
metadata:
  hermes:
    tags: [Marketplace, Selling, Moving, Facebook, Listings]
    related_skills: [gmail-receipts]
---

# Marketplace Lister

Turn photos + a short spoken/typed brief into a ready-to-publish Facebook Marketplace
listing, for selling household items.

## When to Use

- User sends photos of an item with "list this", "sell the IKEA desk", or similar.
- "Marketplace: monitor, $80ish, pickup only."

## Procedure

### 1. Look at the photos
Identify the item, brand/model if visible, color, and any visible wear or damage.
Be honest about condition — never hide flaws.

### 2. Find the purchase record
Use the `gmail-receipts` skill to search the user's inbox for the matching order
confirmation (Amazon, IKEA, Best Buy, etc.). Pull: exact product name/model,
dimensions, price paid, purchase date. If no receipt is found, say so and estimate
dimensions from the photos instead — clearly flag the estimate.

### 3. Price it
Web-search current listings for the same/similar item used. Suggest an asking price
and a floor price. Rule of thumb: 40–60% of price paid for good condition, less for
visible wear; round to a clean number.

### 4. Draft the listing (send to the user on Telegram)
- **Title** (max 60 chars: brand + item + key spec)
- **Price** (asking) plus a floor-price note for the user only
- **Category** (FB Marketplace category)
- **Condition** (New / Like New / Good / Fair)
- **Description**: 3–6 short lines — what it is, dimensions, age ("bought Mar 2024"),
  honest condition, pickup terms. No emoji spam, no "DM me".

### 5. Wait for approval
The user replies "post it" (or edits first). Never touch the browser without an
explicit go-ahead.

### 6. Autofill in the browser
Open https://www.facebook.com/marketplace/create/item with the browser tool
(persistent profile; the user has logged in there manually once). Fill title, price,
category, condition, description; upload the photo files cached from Telegram.
**STOP before clicking Publish** — tell the user the form is ready for their review
and final click.

### 7. Bail-out rule
If Facebook shows a login page, captcha, checkpoint, or an unexpected form layout:
STOP immediately and tell the user to finish by hand using the step-4 draft. Never
retry the form repeatedly — that pattern looks like a bot.

## Hard Rules

- Never click Publish. Ever. The user does that.
- Never invent dimensions, model numbers, or condition claims.
- One item per listing; if photos show multiple items, ask which one (or offer to do
  them one at a time).
