# Postmortem Template (Google SRE style)

Source references:
- Google SRE Book, "Postmortem Culture: Learning from Failure": https://sre.google/sre-book/postmortem-culture/
- Google SRE Workbook, "Example Postmortem": https://sre.google/workbook/postmortem-culture/

This template follows the Google SRE blameless-postmortem structure. Use it as the field-by-field
skeleton for the draft this skill produces. Every factual field must carry a source and timestamp;
every unconfirmed field must be labeled as a hypothesis (see SKILL.md "Fact vs. Speculation").

## Header

```markdown
# Postmortem: [Incident title]

Status: Draft / In review / Complete
Date: [incident date]
Authors: [drafted with AI assistance; owner: <name/team>]
Severity/Impact: [SEV level, error-budget impact]
Incident Duration: [start] – [end], [total duration]
Incident Commander:
```

## Summary

One paragraph: what broke, why it mattered to users, how it was resolved. No blame language.

## Impact

- Who was affected (users, tenants, internal teams, downstream services).
- What they experienced (errors, latency, data loss, incorrect data, unavailability).
- Quantified impact: request/error counts, duration, revenue/SLA impact, error-budget burn.
- Data integrity: none / suspected / confirmed, and what was done to verify.

## Root Cause(s)

Google SRE guidance: distinguish the **trigger** (what set off the incident) from the **root
cause** (the underlying condition that made the system vulnerable to that trigger). Most
incidents have more than one contributing cause — avoid stopping at the first plausible one.

- Trigger:
- Root cause(s):
- Why existing safeguards did not prevent or catch it sooner (detection gap):

## Trigger

The proximate event: a deploy, a config change, a traffic spike, a dependency failure, a
certificate expiry, etc. Include the exact source (deploy ID, commit, config diff, alert ID).

## Resolution

- What action(s) actually restored the service (rollback, failover, scale-out, config revert).
- Who/what took the action and at what time.
- Why this action was chosen over alternatives, if known.

## Detection

- How the incident was detected (alert, customer report, on-call check, dashboard).
- Time-to-detect (TTD) from trigger to detection.
- Whether detection was timely enough, and if not, why.

## Timeline

Chronological, timestamped (with timezone), one row per meaningful event, each with a source.

```markdown
| Time (UTC) | Event | Source | Register |
|---|---|---|---|
| 09:41 | Deploy of api-gateway v482 completed | deploy-log | fact |
| 09:44 | p99 latency alert fired | alerting system, alert-id=... | fact |
| 09:46 | On-call acknowledged, began investigation | paging system | fact |
| 09:52 | Suspected correlation with v482 deploy | — | hypothesis |
| 10:05 | Rollback to v481 initiated | deploy-log | fact |
| 10:09 | p99 latency returned to baseline | metrics, service=api-gateway | fact |
```

## Contributing Factors

System- and process-level conditions that made the incident worse or more likely — never a
named individual's actions or intent. Examples: missing canary stage, no automated rollback,
alert routed to wrong team, insufficient load testing, unclear runbook, config validated only
at apply time.

## What Went Well

Concrete things that worked: fast detection, effective rollback, good on-call handoff, useful
dashboards.

## What Went Wrong

Concrete gaps: slow detection, unclear ownership, missing dashboards, manual and error-prone
mitigation steps, stale runbook.

## Where We Got Lucky

Anything that limited the blast radius by chance rather than by design (e.g., the incident
happened during low-traffic hours, a canary caught a related bug days earlier). Naming luck
explicitly prevents over-crediting process for what was actually chance.

## Action Items

Google SRE guidance: action items should be concrete, assigned, dated, and tied to Prevent /
Detect / Mitigate categories (Recover, if relevant to future incidents of the same class).

```markdown
| Priority | Action | Type | Owner | Due date | Status |
|---|---|---|---|---|---|
| P0 | Add automated rollback on p99 SLO burn-rate alert | Mitigate | | | Not started |
| P1 | Require canary stage before full rollout for api-gateway | Prevent | | | Not started |
| P2 | Add dashboard for connection-pool saturation | Detect | | | Not started |
```

## Lessons Learned

A short narrative synthesis for readers who only skim this section: what this incident revealed
about the system or process that the team didn't know before.

## Supporting Data / Evidence Bundle References

Link or embed the evidence bundle(s), dashboards, logs, and queries used to build this
postmortem, so a reviewer can independently verify the timeline and root cause.

## Review Status

- Drafted by: AI-assisted draft, pending human review.
- Reviewed by:
- Approved by (Incident Commander / Service Owner):
- Blameless review completed (yes/no):

## Anti-patterns to Avoid

- Naming an individual as the cause ("X pushed a bad config") instead of the system gap that
  allowed it ("config changes were not validated before apply").
- Stopping at the first proximate cause instead of asking "why" until reaching a systemic issue.
- Mixing confirmed facts and guesses in the same sentence without labeling which is which.
- Action items that are vague ("be more careful") instead of concrete and assigned.
- Treating the draft as final without an explicit human review and sign-off step.
