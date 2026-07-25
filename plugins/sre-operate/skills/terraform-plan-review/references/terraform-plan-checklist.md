# Terraform Plan Review Checklist

Source references:
- HashiCorp, Terraform plan and apply docs: https://developer.hashicorp.com/terraform/cli/commands/plan
- HashiCorp, Sentinel/policy-as-code: https://developer.hashicorp.com/terraform/cloud-docs/policy-enforcement
- Google Cloud Well-Architected Reliability/Security: https://docs.cloud.google.com/architecture/framework
- AWS Well-Architected Framework: https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html

Use this checklist during semantic review, after deterministic checks (`fmt`, `validate`,
policy-as-code) have already run. Every item you flag must cite a plan resource address, diff
hunk, or policy ID — do not report a finding you cannot point to in the plan.

## 1. Destroy / Replace Detection

- [ ] Any `-` (destroy-only) action on a resource holding state (database, disk, bucket, DNS
      zone, KMS key, certificate).
- [ ] Any `-/+` (replace) action; identify the forcing attribute (`# forces replacement` in plan
      output) and whether it was intentional.
- [ ] Replacement of a resource with dependents (e.g., a security group referenced elsewhere, a
      DNS record other systems point to, an IAM role assumed by other resources).
- [ ] Whether `create_before_destroy` is set for resources where downtime during replacement is
      unacceptable (e.g., load balancer target groups, launch templates).
- [ ] Whether `prevent_destroy` was removed from a resource that previously had it.

## 2. Public Exposure

- [ ] New/widened ingress CIDR `0.0.0.0/0` or `::/0` on security groups / firewall rules.
- [ ] Storage buckets/objects: public ACL, `allUsers`/`allAuthenticatedUsers` IAM bindings,
      disabled `public_access_prevention` / `uniform_bucket_level_access`, S3 `BlockPublicAcls`
      disabled.
- [ ] Load balancers/API gateways switching from internal to external/public scheme.
- [ ] Kubernetes API server / managed database endpoints changed from private to public.
- [ ] Compute instances gaining a public IP where they previously had none.
- [ ] Secrets Manager / KMS resource policies opened to broader principals.

## 3. IAM / RBAC Changes

(For a deep IAM review, hand off to `iam-change-review`; use this as a first-pass filter.)

- [ ] New IAM role/policy/binding with wildcard `Action: "*"`, `Resource: "*"`, or wildcard
      principal (`Principal: "*"`, GCP `allUsers`).
- [ ] Trust policy (`assume_role_policy` / GCP resource-level IAM) principal changed to include
      a new account, external account, or broadened service.
- [ ] Kubernetes RBAC `ClusterRole`/`ClusterRoleBinding` granting `cluster-admin` or wildcard
      verbs/resources.
- [ ] Conditions removed or weakened on an existing IAM binding (e.g., `aws:SourceIp`,
      `aws:MultiFactorAuthPresent`, GCP IAM Conditions).

## 4. Secret Exposure

- [ ] Plan diff shows a plaintext value for an attribute that is secret-shaped
      (`password`, `secret`, `token`, `key`, `credential`, `connection_string`,
      `private_key`) instead of `(sensitive value)`.
- [ ] Secret passed as a `variable` default (visible in source) rather than via a secret
      manager reference.
- [ ] Secrets embedded in `user_data` / `metadata_startup_script` / `cloud-init` in plaintext.
- [ ] `.tfstate` or plan JSON artifacts referenced as being committed to version control or
      shared outside the CI pipeline.
- [ ] Terraform provider credentials or backend access keys appearing anywhere in the reviewed
      material.

## 5. Kubernetes-Adjacent Resources (via `kubernetes_*` / `helm_release`)

- [ ] Liveness/readiness/startup probe removed or thresholds widened enough to mask real
      failures (e.g., very long `failureThreshold` × `periodSeconds`).
- [ ] Resource `requests`/`limits` removed, or `limits` set far above `requests` in a way that
      risks node-level noisy-neighbor issues.
- [ ] `PodDisruptionBudget` removed, or `minAvailable`/`maxUnavailable` changed to allow full
      quorum loss during voluntary disruption.
- [ ] `HorizontalPodAutoscaler` min replicas lowered below safe floor, max replicas lowered
      below expected peak, or target metric changed without matching capacity validation.
- [ ] Update strategy changed from rolling to recreate (or vice versa) for a resource on a
      user-facing path.

## 6. Rollout Strategy / Lifecycle

- [ ] `lifecycle { ignore_changes }` blocks added/removed — understand whether this hides drift
      that was previously visible or intentionally allows an external controller to manage a
      field.
- [ ] Deployment/instance group rollout parameters (max surge/unavailable, min healthy percent)
      changed in a way that reduces safety margin during rollout.
- [ ] Blue/green or canary infrastructure (target groups, weighted routing) removed or bypassed.

## 7. SLO / Reliability Impact

- [ ] Change touches a resource on a protected user journey (see the `sre` skill's SLO-first
      Review Template for journey/SLO definitions).
- [ ] Autoscaling bounds, instance class/tier, or region/zone count reduced.
- [ ] Load balancer health check parameters changed (interval, threshold, timeout) in a way
      that could delay detection of an unhealthy backend.
- [ ] Multi-AZ/Multi-region redundancy reduced (e.g., fewer zones, single-AZ database).

## Blast Radius, Reversibility, Rollback

For every finding above severity "low", answer:

- **Blast radius**: which environment/account/region/service is affected, and how many
  downstream resources or tenants depend on the changed resource?
- **Reversibility**: can this be reverted by re-applying the previous Terraform state (in-place
  update), or does reverting require another destroy/replace (e.g., because the forward change
  already destroyed something)?
- **Rollback plan**: what is the exact rollback path — revert commit + re-plan + re-apply via
  existing GitOps/CD, or does rollback require manual intervention (e.g., restoring a deleted
  resource from backup)? If rollback requires manual steps, call this out explicitly as elevated
  risk.
- **Data safety**: could reverting this change or the change itself cause data loss (e.g.,
  destroying a database, disk, or bucket with `force_destroy = true`)?

## Review Output Discipline

- Cite the exact plan resource address and, where possible, the specific diff line/attribute.
- Distinguish "policy violation" (maps to a specific policy ID from Sentinel/OPA/conftest) from
  "judgment call" (semantic risk without an automated rule) — both are valid findings, but label
  them differently so the human reviewer knows which gate would have caught it automatically.
- Do not recommend or imply that the reviewing assistant should proceed to apply/merge/deploy —
  the output is a review artifact for a human approver and the existing CI/CD pipeline.
