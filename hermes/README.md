# Hermes agent: spec, profile template and skills

Hermes is NousResearch's [hermes-agent](https://github.com/NousResearch/hermes-agent) (MIT). I did not
write Hermes; what is in this folder is what I wrote on top of it: the v1 pipeline spec
(`pipeline-spec.md`), the scoring-rubric template the job-digest skill reads
(`profile.template.md`), and three skills in Hermes' `SKILL.md` format (`skills/`). The model
behind the agent is Qwen3.6-35B-A3B with vision and tool calling, served by
`launchers/start-agent.bat` on port 8080.

Status, honestly: the Telegram gateway, `gmail-receipts` and `marketplace-lister` were exercised
end to end (photo in over Telegram → receipt lookup → priced draft → browser autofill, stopping
before Publish). `job-digest` and its weekday-morning cron are specified but were never deployed.
The skills are deliberately conservative: gmail-receipts is read-only IMAP (`BODY.PEEK`, never
sends/deletes/labels), marketplace-lister never clicks Publish and bails out on any login page,
captcha or unexpected form, and job-digest never applies to anything or messages anyone.
Credentials come from environment variables (`GMAIL_ADDRESS`, `GMAIL_APP_PASSWORD` in Hermes'
`.env`); none are in this repo.
