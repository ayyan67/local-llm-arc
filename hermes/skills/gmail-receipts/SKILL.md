---
name: gmail-receipts
description: "Read-only lookup of purchase/order emails in the user's Gmail via IMAP (app password): product names, models, dimensions, price paid, order dates."
version: 0.1.0
author: ayyan67
license: MIT
platforms: [windows]
metadata:
  hermes:
    tags: [Email, Gmail, Receipts, Purchases, IMAP]
    related_skills: [marketplace-lister]
---

# Gmail Receipts (read-only)

Look up purchase/order emails in the user's Gmail to answer questions like "what are
the dimensions of the desk I bought", or to feed the `marketplace-lister` skill.

## Access

Read-only IMAP against `imap.gmail.com:993` (SSL) using `GMAIL_ADDRESS` and
`GMAIL_APP_PASSWORD` from the environment (`~/.hermes/.env`). This skill NEVER sends,
deletes, moves, labels, or marks mail — search and read only. Use BODY.PEEK when
fetching so messages are not marked as read.

Example (run via Python in the shell tool):

```python
import imaplib, os, email
M = imaplib.IMAP4_SSL("imap.gmail.com", 993)
M.login(os.environ["GMAIL_ADDRESS"], os.environ["GMAIL_APP_PASSWORD"])
M.select('"[Gmail]/All Mail"', readonly=True)
typ, data = M.search(None, 'FROM', '"amazon.com"', 'SUBJECT', '"order"')
# fetch newest few with: M.fetch(msgid, "(BODY.PEEK[])")
```

## How to Search

Prefer narrow IMAP searches over broad ones:
- `FROM "amazon.com" SUBJECT "order"` — Amazon order confirmations
- `FROM "amazon.com" SUBJECT "shipped"`
- `FROM "ikea.com"`, `FROM "bestbuy.com"`, `FROM "wayfair.com"` — other retailers
- Combine `TEXT "<product keyword>"` with FROM to narrow.

Search the last 3 years unless told otherwise. If several orders match, pick by date
hints from the user ("bought it last spring") or ask.

## What to Extract

From the order-confirmation body: exact product title, model number, price paid,
order date. Dimensions often are not in the email — if absent, take the product
title and web-search the product page for official dimensions; cite where the number
came from ("per Amazon listing").

## Hard Rules

- Read-only. No sending, no deleting, no replying — even if asked; explain that this
  skill is deliberately read-only.
- Quote only what's needed (product, price, date). Don't dump whole emails into chat.
- If credentials are missing or IMAP fails, say so plainly and continue without
  receipt data rather than guessing silently.
