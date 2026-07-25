# Evidence Bundle

Use this to keep troubleshooting evidence complete, reproducible, and useful for incident review.

## Minimum Bundle

```markdown
## Evidence Bundle
- Time window:
- Timezone:
- User journey / SLO:
- Affected scope:
- Recent changes:
- Metrics:
- Logs:
- Traces:
- Audit/config events:
- Deploy/version data:
- Dependency signals:
- Provider health/status:
- Negative findings:
- Commands/queries run:
- Console/dashboard links:
```

## Collection Rules

- Record the exact time range for every query.
- Keep dimensions attached: region, zone/AZ, version, endpoint, tenant, target group, revision, pod/task, instance.
- Include negative findings such as "no target 5xx in app logs" or "no CloudTrail IAM changes in window".
- Prefer structured logs and exported datasets for high-volume queries.
- Do not run broad expensive queries without narrowing project/account, service, and time range.
- Preserve evidence before destructive mitigation or data restore actions.

## Evidence Quality Bar

Good evidence:

- Directly supports or rules out a hypothesis.
- Has a source and time range.
- Is reproducible by another responder.
- Separates observation from interpretation.

Weak evidence:

- "It looks normal" without a metric or query.
- Dashboard screenshots with no filters/time window.
- Average latency without p95/p99.
- Provider status page alone without workload-local telemetry.

## Timeline Format

```markdown
| Time | Event | Evidence | Decision |
|---|---|---|---|
| 09:42 | p99 latency exceeded SLO | LB metric, service=api, region=... | Start SEV review |
| 09:45 | rollback started | deploy event ... | Mitigate first |
```

## Negative Findings

Negative findings are first-class. Record them when they narrow scope:

- No application logs for LB 5xx.
- No deploy/config change in the incident window.
- No CloudTrail/Cloud Audit Logs IAM change.
- No VPC Flow Logs for expected traffic.
- No replica lag despite read latency.
- No Redis evictions despite cache miss spike.

## Evidence Envelope (Machine-Readable Form)

Each individual observation in the Evidence Bundle should be attachable to a machine-readable
envelope, so that observations returned by read-only tools/MCP servers can be correlated,
audited, and checked for completeness. Use this shape whenever an observation is captured from a
typed query tool (metrics/logs/audit/deploy query) rather than manual note-taking:

```json
{
  "source": "cloud-logging",
  "observed_at": "2026-07-25T12:34:56Z",
  "window": {
    "start": "2026-07-25T12:00:00Z",
    "end": "2026-07-25T12:35:00Z"
  },
  "query_hash": "sha256:...",
  "revision": "config-or-deploy-revision",
  "result": {
    "summary": "..."
  },
  "truncated": false,
  "redactions": ["credential-pattern"],
  "trust_level": "internal-data"
}
```

Field notes:

- `source`: the system the observation came from (e.g. `cloud-logging`, `cloud-monitoring`,
  `cloudtrail`, `cloudwatch`, `github-deployments`).
- `observed_at`: when the query/tool call was executed, not the event time.
- `window`: the exact start/end of the queried time range (see "Collection Rules" above).
- `query_hash`: a stable hash of the query/filter used, so the same query can be re-run or
  audited later without re-pasting the full query text into every artifact.
- `revision`: the config/deploy/app revision the observation applies to, when relevant.
- `result.summary`: a minimized summary — avoid embedding raw log lines or large payloads;
  prefer counts, percentiles, and short excerpts.
- `truncated`: whether the result was cut off by a row/size/time limit — a truncated result is
  weaker evidence and should be flagged as such wherever it's cited.
- `redactions`: what categories of data were removed/masked before the result reached this
  session (e.g. `credential-pattern`, `pii`, `authorization-header`).
- `trust_level`: the data classification of this observation (e.g. `internal-data`,
  `confidential-data`), so downstream handling (what can leave this session, what can be
  attached to a ticket) matches the source's sensitivity.

Attach this envelope form to each row of the Evidence Bundle or Timeline when the source system
can supply these fields; when it cannot (e.g. a manually observed dashboard), note which fields
are unavailable rather than fabricating them.
